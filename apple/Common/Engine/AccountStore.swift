import Observation
import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif
import TaskeniKit

/// Light, dark, or following the system. Per device (owner, 2026-11-24): kept in this device's
/// UserDefaults (Automatic until chosen), applied at launch, and never read from or written to the
/// account's `prefs.theme`, which stays the web app's own setting.
enum AppearanceChoice: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: return "Automatic"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
    #if os(iOS)
    var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: return .unspecified
        case .light: return .light
        case .dark: return .dark
        }
    }
    #else
    var appearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
    #endif
}

/// The signed-in person's account and workspace, read and changed through the same Convex
/// functions as the web app (app.bootstrap, app.workspaceCore, sync.apply, account.*, …).
@MainActor
@Observable
final class AccountStore {
    static let shared = AccountStore()

    struct Profile: Codable, Identifiable, Hashable {
        var id: String
        var name: String
        var email: String?
        var title: String?
        var color: String?
        var avatar: String?
        var timezone: String?
        var deleted: Bool?
    }

    struct Workspace: Codable, Identifiable, Hashable {
        var id: String
        var name: String
        var icon: String?
        var avatar: String?
        var timezone: String?
        var defaultVisibility: String?
        var ownerId: String?
        var plan: String?
        var roles: [String: String]?
        var memberIds: [String]?
        var invitedOnly: Bool?
    }

    struct Invitation: Codable, Identifiable, Hashable {
        var id: String
        var wsId: String
        var email: String
        var role: String
        var status: String
        var invitedBy: String?
        var sentAt: Double?
        var expiresAt: Double?
        var emailStatus: String?
        var token: String?
        var boardId: String?
    }

    struct TwoStep: Codable, Hashable {
        var enabled: Bool
        var backupLeft: Int?
    }

    struct Account: Codable, Hashable {
        var email: String
        var verified: Bool?
        var tfa: TwoStep?
        var sessionStartedAt: Double?
        var hasPassword: Bool?
    }

    private(set) var me: Profile?
    private(set) var users: [String: Profile] = [:]
    private(set) var workspaces: [Workspace] = []
    private(set) var myInvitations: [Invitation] = []
    private(set) var account: Account?
    private(set) var prefs: [String: JSONValue] = [:]
    /// Invitations of the workspace this device is in (owners and admins see their links).
    private(set) var invitations: [Invitation] = []
    private(set) var boardCount = 0
    private(set) var privateBoardCount = 0
    private(set) var billing: JSONValue?
    private(set) var ai: JSONValue?
    private(set) var loadError: String?
    private(set) var loaded = false

    var appearance: AppearanceChoice {
        didSet {
            guard appearance != oldValue else { return }
            // Sample data (tests, screenshots) never saves it: a Debug build shares its defaults
            // with an installed Taskeni on the same Mac.
            if !ProcessInfo.processInfo.arguments.contains("--demo-data") {
                UserDefaults.standard.set(appearance.rawValue, forKey: Self.appearanceKey)
            }
            applyAppearance()
        }
    }

    private static let appearanceKey = "appearance"

    private init() {
        appearance = AppearanceChoice(rawValue: UserDefaults.standard.string(forKey: Self.appearanceKey) ?? "") ?? .system
    }

    private var app: AppState { AppState.shared }
    private var client: ConvexClient? { app.session.convex() }
    private func requireClient() throws -> ConvexClient {
        guard let c = client else { throw ConvexClient.Failure.signedOut }
        return c
    }

    /// The workspace this device's token belongs to (a pasted token has no saved link, but Home knows it).
    var wsId: String? { app.linkInfo?.workspaceId ?? app.home?.workspace.id }
    var workspace: Workspace? { workspaces.first { $0.id == wsId } }

    /// A workspace's picture: its own, else its owner's profile photo (a personal workspace shows
    /// you), as on the web.
    func picture(of ws: Workspace?) -> String? {
        guard let ws else { return nil }
        return ws.avatar ?? ws.ownerId.flatMap { users[$0]?.avatar }
    }

    /// The current workspace's picture, with the same fallback.
    var workspacePicture: String? { picture(of: workspace) }
    var myRole: String? { me.flatMap { workspace?.roles?[$0.id] } }
    var canManage: Bool { myRole == "owner" || myRole == "admin" }
    var isOwner: Bool { myRole == "owner" }

    var members: [Profile] {
        (workspace?.memberIds ?? []).compactMap { users[$0] }.uniquedByID()
            .sorted { (rank($0.id), $0.name.lowercased()) < (rank($1.id), $1.name.lowercased()) }
    }

    private func rank(_ id: String) -> Int {
        switch workspace?.roles?[id] {
        case "owner": return 0
        case "admin": return 1
        case "member": return 2
        default: return 3
        }
    }

    func role(of userId: String) -> String { workspace?.roles?[userId] ?? "member" }

    var memberWorkspaces: [Workspace] { workspaces.filter { $0.invitedOnly != true } }

    // MARK: - loading

    func reset() {
        me = nil
        users = [:]
        workspaces = []
        myInvitations = []
        account = nil
        prefs = [:]
        invitations = []
        billing = nil
        ai = nil
        loaded = false
        loadError = nil
    }

    func load() async {
        guard let client else { return }
        do {
            let b = try await client.query("app:bootstrap")
            guard b["signedIn"].bool == true, b["mfaRequired"].bool != true else {
                await client.signOut()
                throw ConvexClient.Failure.signedOut
            }
            users = (try? b["users"].decode([String: Profile].self)) ?? [:]
            me = b["userId"].string.flatMap { users[$0] }
            workspaces = b["workspaces"].object.values.compactMap { try? $0.decode(Workspace.self) }
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            myInvitations = (try? b["myInvitations"].decode([Invitation].self)) ?? []
            account = try? b["account"].decode(Account.self)
            prefs = b["prefs"].object
            loaded = true
            loadError = nil
            await loadWorkspace()
        } catch {
            loadError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    func loadWorkspace() async {
        guard let client, let wsId else { return }
        if let core = try? await client.query("app:workspaceCore", ["wsId": .string(wsId)]) {
            invitations = (try? core["invitations"].decode([Invitation].self)) ?? []
            let boards = core["boards"].array.filter { $0["archived"].bool != true }
            boardCount = boards.count
            privateBoardCount = boards.filter { $0["visibility"].string == "private" }.count
        }
        async let billingStatus = try? client.query("billing:status", ["wsId": .string(wsId)])
        async let aiStatus = try? client.query("ai:status", ["wsId": .string(wsId), "now": .number(Date().timeIntervalSince1970 * 1000)])
        billing = await billingStatus
        ai = await aiStatus
    }

    // MARK: - appearance

    /// Applies the choice to every window right away (sheets and alerts included).
    func applyAppearance() {
        #if os(iOS)
        for scene in UIApplication.shared.connectedScenes {
            for window in (scene as? UIWindowScene)?.windows ?? [] { window.overrideUserInterfaceStyle = appearance.interfaceStyle }
        }
        #else
        NSApp.appearance = appearance.appearance
        #endif
    }

    /// Sets this device's appearance. The account's `prefs.theme` (the web's setting) is left as it is.
    func setAppearance(_ choice: AppearanceChoice) {
        appearance = choice
    }

    // MARK: - profile and preferences

    /// Prefs are stored whole: send the merged object, like the web app does.
    func setPref(_ key: String, _ value: JSONValue) async throws {
        guard let me else { return }
        var next = prefs
        next[key] = value
        let before = prefs
        prefs = next
        do {
            try await requireClient().apply([ConvexClient.op("users", me.id, ["prefs": .object(next)])])
        } catch {
            prefs = before
            throw error
        }
    }

    var notify: [String: Bool] {
        prefs["notify"]?.object.compactMapValues(\.bool) ?? [:]
    }

    func setNotify(_ key: String, _ on: Bool) async throws {
        var n = prefs["notify"]?.object ?? [:]
        n[key] = .bool(on)
        try await setPref("notify", .object(n))
    }

    func saveProfile(name: String, title: String, timezone: String) async throws {
        guard let me else { return }
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { throw ConvexClient.Failure.function("Your name can't be empty.") }
        try await requireClient().apply([ConvexClient.op("users", me.id, [
            "name": .string(n), "title": .string(title.trimmingCharacters(in: .whitespacesAndNewlines)), "timezone": .string(timezone),
        ])])
        await load()
        await app.refreshHome()
    }

    /// A square JPEG small enough for the profile field (data URL, under 400k characters).
    func setAvatar(_ image: PlatformImage?, workspace: Bool = false) async throws {
        let value: JSONValue = image.flatMap(Self.avatarDataURL).map { .string($0) } ?? .null
        if workspace {
            guard let wsId else { return }
            try await requireClient().apply([ConvexClient.op("workspaces", wsId, ["avatar": value])])
        } else {
            guard let me else { return }
            try await requireClient().apply([ConvexClient.op("users", me.id, ["avatar": value])])
        }
        await load()
        await app.refreshHome()
    }

    static func avatarDataURL(_ image: PlatformImage) -> String? {
        let square = image.squareCropped(256)
        for q in [0.85, 0.7, 0.5] {
            if let data = square.jpeg(q) {
                let url = "data:image/jpeg;base64," + data.base64EncodedString()
                if url.count < 380_000 { return url }
            }
        }
        return nil
    }

    // MARK: - security

    func changePassword(current: String, new: String) async throws {
        try await requireClient().action("account:changePassword", ["current": .string(current), "next": .string(new)])
    }

    func startTwoStep() async throws -> (secret: String, url: String) {
        let r = try await requireClient().mutation("account:startTotpSetup")
        return (r["secret"].string ?? "", r["otpauthUrl"].string ?? "")
    }

    func confirmTwoStep(_ code: String) async throws -> [String] {
        let r = try await requireClient().mutation("account:confirmTotpSetup", ["code": .string(code)])
        await load()
        return r["codes"].array.compactMap(\.string)
    }

    func disableTwoStep(_ code: String) async throws {
        try await requireClient().mutation("account:disableTotp", ["code": .string(code)])
        await load()
    }

    func newBackupCodes() async throws -> [String] {
        let r = try await requireClient().mutation("account:regenerateBackupCodes")
        await load()
        return r["codes"].array.compactMap(\.string)
    }

    /// Ends every other session (web, other devices). This device keeps working.
    func signOutOtherSessions() async throws {
        try await requireClient().action("account:signOutOtherSessions")
    }

    func deleteAccount(confirmEmail: String) async throws {
        try await requireClient().mutation("account:deleteAccount", ["confirmEmail": .string(confirmEmail)])
        await app.signOut()
        reset()
    }

    // MARK: - workspace

    func saveWorkspace(name: String, timezone: String, visibility: String) async throws {
        guard let wsId else { return }
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { throw ConvexClient.Failure.function("The workspace needs a name.") }
        try await requireClient().apply([ConvexClient.op("workspaces", wsId, [
            "name": .string(n), "icon": .string(String(n.prefix(1)).uppercased()), "timezone": .string(timezone), "defaultVisibility": .string(visibility),
        ])])
        await load()
        await app.refreshHome()
    }

    func transferOwnership(to userId: String) async throws {
        guard let wsId else { return }
        try await requireClient().apply([ConvexClient.op("workspaces", wsId, ["ownerId": .string(userId)])])
        await load()
    }

    func setAI(_ on: Bool) async throws {
        guard let wsId else { return }
        try await requireClient().mutation("ai:setEnabled", ["wsId": .string(wsId), "enabled": .bool(on)])
        await loadWorkspace()
    }

    /// Creates a workspace (you own it) and moves this device into it.
    func createWorkspace(name: String, timezone: String) async throws {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { throw ConvexClient.Failure.function("Give the workspace a name.") }
        let id = Self.uid("ws")
        try await requireClient().apply([ConvexClient.op("workspaces", id, [
            "name": .string(n), "icon": .string(String(n.prefix(1)).uppercased()), "timezone": .string(timezone), "defaultVisibility": "workspace",
        ])])
        try await switchWorkspace(to: id, name: n)
    }

    /// The app follows one workspace at a time: switching links this device to the other one
    /// (a new device token for it, the old one is revoked) and reloads everything.
    func switchWorkspace(to id: String, name: String? = nil) async throws {
        let client = try requireClient()
        let r = try await client.mutation("devices:link", [
            "wsId": .string(id), "deviceId": .string(DeviceIdentity.id()),
            "deviceName": .string(Platform.deviceName), "platform": .string(Platform.platform),
        ])
        guard let token = r["token"].string else { throw ConvexClient.Failure.server("") }
        await client.signOut()
        if let me { try? await requireClient().apply([ConvexClient.op("users", me.id, ["currentWorkspaceId": .string(id)])]) }
        try app.switchLink(token: token, workspaceId: id, workspaceName: r["workspaceName"].string ?? name ?? "", userName: me?.name)
        reset()
        await load()
        // Revoking the old link removed this phone's push registration with it: register again,
        // or notifications stop until the next launch.
        await PushRegistrar.shared.registerIfPossible()
    }

    func leaveWorkspace() async throws {
        guard let wsId, let me else { return }
        try await requireClient().apply([ConvexClient.deleteOp("members", "\(wsId):\(me.id)")])
        try await moveToAnotherWorkspace(leaving: wsId)
    }

    func deleteWorkspace() async throws {
        guard let wsId else { return }
        try await requireClient().apply([ConvexClient.deleteOp("workspaces", wsId)])
        try await moveToAnotherWorkspace(leaving: wsId)
    }

    private func moveToAnotherWorkspace(leaving id: String) async throws {
        if let next = memberWorkspaces.first(where: { $0.id != id }) {
            try await switchWorkspace(to: next.id, name: next.name)
        } else {
            await app.signOut()
            reset()
        }
    }

    // MARK: - members and invitations

    func setRole(_ userId: String, _ role: String) async throws {
        guard let wsId else { return }
        try await requireClient().apply([ConvexClient.op("members", "\(wsId):\(userId)", ["role": .string(role)])])
        await load()
    }

    func removeMember(_ userId: String) async throws {
        guard let wsId else { return }
        try await requireClient().apply([ConvexClient.deleteOp("members", "\(wsId):\(userId)")])
        await load()
    }

    func invite(_ emails: [String], role: String) async throws {
        guard let wsId else { return }
        let ops = emails.map { email in
            ConvexClient.op("invitations", Self.uid("inv"), ["wsId": .string(wsId), "email": .string(email), "role": .string(role)])
        }
        guard !ops.isEmpty else { return }
        try await requireClient().apply(ops)
        await loadWorkspace()
    }

    func resend(_ inv: Invitation) async throws {
        try await requireClient().apply([ConvexClient.op("invitations", inv.id, ["sentAt": .number(Date().timeIntervalSince1970 * 1000)])])
        await loadWorkspace()
    }

    func revoke(_ inv: Invitation) async throws {
        try await requireClient().apply([ConvexClient.op("invitations", inv.id, ["status": "revoked"])])
        await loadWorkspace()
    }

    func inviteLink(_ inv: Invitation) -> URL? {
        inv.token.map { app.server.appURL(path: "/invite/\($0)") }
    }

    func accept(_ inv: Invitation) async throws {
        let r = try await requireClient().mutation("account:acceptInvitation", ["invitationId": .string(inv.id)])
        let ws = workspaces.first { $0.id == inv.wsId }
        try await switchWorkspace(to: r["wsId"].string ?? inv.wsId, name: ws?.name)
    }

    func decline(_ inv: Invitation) async throws {
        try await requireClient().mutation("account:declineInvitation", ["invitationId": .string(inv.id)])
        await load()
    }

    // MARK: - your data

    /// The workspace as JSON: its settings, boards, lists, tasks, comments and recent history.
    func exportWorkspace() async throws -> URL {
        let client = try requireClient()
        guard let wsId, let ws = workspace else { throw ConvexClient.Failure.signedOut }
        let args: [String: JSONValue] = ["wsId": .string(wsId)]
        async let core = client.query("app:workspaceCore", args)
        async let tasks = client.query("app:workspaceTasks", args)
        async let comments = client.query("app:workspaceComments", args)
        async let activity = client.query("app:workspaceActivity", args)
        let out: JSONValue = [
            "exportedAt": .string(ISO8601DateFormatter().string(from: Date())),
            "workspace": (try? JSONValue(encoding: ws)) ?? .null,
            "users": (try? JSONValue(encoding: members)) ?? .null,
            "core": try await core, "tasks": try await tasks, "comments": try await comments, "activity": try await activity,
        ]
        return try write(out, name: "taskeni-" + Self.slug(ws.name) + ".json")
    }

    /// What Taskeni holds about you: profile, workspaces, the tasks assigned to you, your comments
    /// and notifications.
    func exportMyData() async throws -> URL {
        let client = try requireClient()
        guard let me, let wsId else { throw ConvexClient.Failure.signedOut }
        let args: [String: JSONValue] = ["wsId": .string(wsId)]
        async let core = client.query("app:workspaceCore", args)
        async let tasksQ = client.query("app:workspaceTasks", args)
        async let commentsQ = client.query("app:workspaceComments", args)
        async let notesQ = client.query("app:myNotifications")
        let boards = Dictionary(try await core["boards"].array.compactMap { b in b["id"].string.map { ($0, b["name"]) } }, uniquingKeysWith: { a, _ in a })
        let tasks = try await tasksQ.array
        let keys = Dictionary(tasks.compactMap { t in t["id"].string.map { ($0, t["key"]) } }, uniquingKeysWith: { a, _ in a })
        let out: JSONValue = [
            "exportedAt": .string(ISO8601DateFormatter().string(from: Date())),
            "profile": (try? JSONValue(encoding: me)) ?? .null,
            "workspaces": .array(memberWorkspaces.map { ["id": .string($0.id), "name": .string($0.name), "role": .from($0.roles?[me.id])] }),
            "assignedTasks": .array(tasks.filter { $0["assigneeIds"].array.contains(.string(me.id)) }.map { t in
                ["key": t["key"], "title": t["title"], "board": boards[t["boardId"].string ?? ""] ?? .null, "dueDate": t["dueDate"], "done": .bool(t["done"].bool ?? false)]
            }),
            "comments": .array(try await commentsQ.array.filter { $0["authorId"].string == me.id }.map { c in
                ["task": keys[c["taskId"].string ?? ""] ?? .null, "body": c["body"], "at": c["createdAt"]]
            }),
            "notifications": try await notesQ,
        ]
        return try write(out, name: "taskeni-my-data.json")
    }

    private func write(_ value: JSONValue, name: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try value.prettyData().write(to: url, options: .atomic)
        return url
    }

    // MARK: - helpers

    /// Same shape as the web app's ids (src/shared/core.ts `uid`).
    static func uid(_ prefix: String) -> String {
        let ms = String(Int(Date().timeIntervalSince1970 * 1000), radix: 36)
        let rand = String(UInt32.random(in: 0...UInt32.max), radix: 36)
        return "\(prefix)_\(ms)_\(rand)"
    }

    static func slug(_ s: String) -> String {
        let parts = s.lowercased().split { !$0.isLetter && !$0.isNumber }
        return parts.isEmpty ? "workspace" : parts.joined(separator: "-")
    }

    #if DEBUG
    /// Sample account for `--demo-data` (Settings screenshots and UI tests). Never touches a server.
    func loadDemo(me: Profile, users: [String: Profile], workspaces: [Workspace], myInvitations: [Invitation], account: Account,
                  prefs: [String: JSONValue], invitations: [Invitation], boardCount: Int, privateBoardCount: Int, billing: JSONValue?, ai: JSONValue?) {
        self.me = me
        self.users = users
        self.workspaces = workspaces
        self.myInvitations = myInvitations
        self.account = account
        self.prefs = prefs
        self.invitations = invitations
        self.boardCount = boardCount
        self.privateBoardCount = privateBoardCount
        self.billing = billing
        self.ai = ai
        loaded = true
        loadError = nil
    }

    /// Demo only: changes a preference on the device without saving it anywhere.
    func setDemoPref(_ key: String, _ value: JSONValue) { prefs[key] = value }
    #endif
}

#if DEBUG
// MARK: - Demo mode (`--demo-data`)

extension AccountStore {
    /// The sample workspace's people and roles (Features/Team/TeamDemo.swift), for screens that
    /// read members (Team, Activity, Reports, Analytics). Fills only what's empty, so another
    /// screen's demo data isn't replaced. Debug builds only, used only when `AppState.shared.isDemo`.
    func demoSeedPeople(me: Profile, people: [Profile], workspace: Workspace) {
        guard AppState.shared.isDemo else { return }
        if self.me == nil { self.me = me }
        for p in [me] + people where users[p.id] == nil { users[p.id] = p }
        if !workspaces.contains(where: { $0.id == workspace.id }) { workspaces.append(workspace) }
    }
}
#endif
