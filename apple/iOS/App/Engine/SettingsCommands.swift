import Foundation
import Observation
import TaskeniKit

/// Server calls of the settings screens, with the web demo's answers in the sample workspace
/// (src/app-view/demo/DemoApp.jsx `cannedQuery`, `demoError`).
enum SettingsCall { case query, mutation, action }

struct DemoOnlyError: LocalizedError {
    var errorDescription: String? { "This is a live demo with sample data. Sign up free to use this in your own workspace." }
}

extension Engine {
    /// Runs one server function. In the sample workspace: queries get the web demo's answers, background
    /// writes succeed quietly, and what a person starts explains that this is a demo.
    @discardableResult
    func settingsCall(_ kind: SettingsCall, _ name: String, _ args: [String: JSONValue] = [:]) async throws -> JSONValue {
        if isDemo {
            #if DEBUG
            if SettingsSamples.isRequested, let answer = SettingsSamples.answer(name, args) { return answer }
            #endif
            if kind == .query { return Self.demoAnswer(name) }
            throw DemoOnlyError()
        }
        switch kind {
        case .query: return try await query(name, args)
        case .mutation: return try await mutation(name, args)
        case .action: return try await action(name, args)
        }
    }

    static func demoAnswer(_ name: String) -> JSONValue {
        switch name {
        case "ai:status":
            ["configured": true, "enabled": true, "plan": "business", "planName": "Business", "exhausted": false,
             "allowance": 8000, "used": 124, "topup": 0, "canManage": true]
        case "dataExport:backups":
            ["business": true, "canManage": true, "rows": [[
                "id": "demo", "createdAt": .number(Clock.nowMs - 6 * 3_600_000), "size": 182_000,
                "counts": ["boards": 6, "tasks": 87, "comments": 30], "boards": [],
            ]]]
        case "audit:list": ["page": [], "isDone": true, "continueCursor": ""]
        case "platform:trash", "audit:exportRows": []
        default: .null
        }
    }

    /// The words of a failed call: the function's own message, or what to do about the connection.
    static func errorText(_ error: Error) -> String {
        let text = (error as? LocalizedError)?.errorDescription ?? ""
        return text.isEmpty ? "Something went wrong. Check your connection and try again." : text
    }
}

/// A live server value for a settings section: loading, the value, or why it couldn't load.
/// One plain request goes first, so being offline shows at once instead of an endless spinner; the
/// live query then keeps the value current.
@MainActor
@Observable
final class ServerValue {
    enum Phase: Equatable { case loading, ready(JSONValue), failed(String) }

    private(set) var phase: Phase = .loading
    /// Counts up to ask again (Try again, or after a change).
    var attempt = 0

    var value: JSONValue? { if case .ready(let v) = phase { v } else { nil } }

    func retry() {
        phase = .loading
        attempt += 1
    }

    func run(_ engine: Engine, _ name: String, _ args: [String: JSONValue]) async {
        do {
            let v = try await engine.settingsCall(.query, name, args)
            if Task.isCancelled { return }
            phase = .ready(v)
        } catch {
            if Task.isCancelled { return }
            phase = .failed(Engine.errorText(error))
        }
        guard !engine.isDemo else { return }
        for await v in engine.watch(name, args) {
            if Task.isCancelled { return }
            phase = .ready(v)
        }
    }
}

// MARK: the controller's settings commands

extension Engine {
    static let planNames = ["free": "Free", "pro": "Pro", "business": "Business"]

    static func canManageWorkspace(_ s: AppState) -> Bool {
        let r = T.roleOf(s, s.userId)
        return r == "owner" || r == "admin"
    }

    /// `S.prefs[key] = value`.
    func setPref(_ key: String, _ value: JSONValue) { edit { $0.prefs[key] = value } }

    func setNotifyPref(_ key: String, _ on: Bool) {
        edit { s in var n = s.prefs.doc("notify"); n[key] = .bool(on); s.prefs["notify"] = .object(n) }
    }

    /// `saveProfile`: false when the value is refused.
    @discardableResult
    func saveProfile(name: String? = nil, title: String? = nil, timezone: String? = nil, toasts: Toasts) -> Bool {
        var patch: Doc = [:]
        if let name {
            let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
            if n.isEmpty { toasts.push(Toast(tone: .error, title: "Your name can’t be empty")); return false }
            patch["name"] = .string(n)
        }
        if let title { patch["title"] = .string(title.trimmingCharacters(in: .whitespacesAndNewlines)) }
        if let timezone { patch["timezone"] = .string(timezone) }
        edit { s in for (k, v) in patch { s.users[s.userId]?[k] = v } }
        return true
    }

    /// `saveWs`: false when the value is refused.
    @discardableResult
    func saveWorkspace(name: String? = nil, timezone: String? = nil, visibility: String? = nil, toasts: Toasts) -> Bool {
        guard Self.canManageWorkspace(state) else {
            toasts.push(Toast(tone: .error, title: "Only owners and admins can change workspace settings"))
            return false
        }
        var patch: Doc = [:]
        if let name {
            let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
            if n.isEmpty { toasts.push(Toast(tone: .error, title: "The workspace name can’t be empty")); return false }
            patch["name"] = .string(n)
            patch["icon"] = .string(String(n.prefix(1)).uppercased())
        }
        if let timezone { patch["timezone"] = .string(timezone) }
        if let visibility { patch["defaultVisibility"] = .string(visibility) }
        edit { s in
            guard let ws = s.currentWorkspaceId else { return }
            for (k, v) in patch { s.workspaces[ws]?[k] = v }
        }
        return true
    }

    /// `saveAvatar` / `removeAvatar`: a person's or a workspace's picture, a small JPEG `data:` address.
    func setPicture(_ subject: PictureSubject, _ dataURL: String?) {
        edit { s in
            switch subject {
            case .user(let id): s.users[id]?["avatar"] = dataURL.map(JSONValue.string)
            case .workspace(let id): s.workspaces[id]?["avatar"] = dataURL.map(JSONValue.string)
            }
        }
    }

    func markAllRead() {
        edit { s in for i in s.notifications.indices { s.notifications[i]["read"] = true } }
    }

    /// `onTransfer`: hands the open workspace to a member; I stay on as an admin.
    func transferOwnership(to id: String) {
        edit { s in
            guard let ws = s.currentWorkspaceId, var w = s.workspaces[ws] else { return }
            var roles = w.doc("roles")
            roles[w.string("ownerId")] = "admin"
            roles[id] = "owner"
            w["ownerId"] = .string(id)
            w["roles"] = .object(roles)
            s.workspaces[ws] = w
        }
    }

    /// My workspaces, as the web lists them.
    static func myWorkspaces(_ s: AppState) -> [Doc] {
        s.workspaces.values.filter { !$0.bool("invitedOnly") && $0.strings("memberIds").contains(s.userId) }
            .sorted { $0.string("name").localizedCaseInsensitiveCompare($1.string("name")) == .orderedAscending }
    }

    /// `leaveWorkspace`: gives up my place and opens another of my workspaces. Nil when none is left.
    @discardableResult
    func leaveWorkspace(_ id: String) -> String? {
        let me = state.userId
        guard let ws = state.workspaces[id], ws.str("ownerId") != me else { return state.currentWorkspaceId }
        let next = Self.myWorkspaces(state).first { $0.id != id }?.id
        let wasOpen = state.currentWorkspaceId == id
        edit { s in
            Self.dropMember(&s, workspace: id, person: me)
            if wasOpen && next == nil { s.currentWorkspaceId = nil }
        }
        if wasOpen, let next { switchWorkspace(next) }
        return wasOpen ? next : state.currentWorkspaceId
    }

    /// `onDeleteWs`: the workspace and everything in it. Returns the workspace opened instead.
    @discardableResult
    func deleteWorkspace(_ id: String) -> String? {
        guard let next = Self.myWorkspaces(state).first(where: { $0.id != id })?.id else { return nil }
        edit { s in
            let boards = Set(s.boards.values.filter { $0.str("wsId") == id }.map(\.id))
            s.tasks = s.tasks.filter { !boards.contains($0.value.string("boardId")) }
            s.lists = s.lists.filter { !boards.contains($0.value.string("boardId")) }
            s.series = s.series.filter { !boards.contains($0.value.string("boardId")) }
            for b in boards { s.boards[b] = nil }
            s.workspaces[id] = nil
        }
        switchWorkspace(next)
        return next
    }

    /// `createWorkspace`. The workspace is made on the server first, then opened, so its live data
    /// has something to load.
    func createWorkspace(name: String, timezone: String) async throws -> String {
        let id = UID.make("ws")
        let fields: Doc = ["name": .string(name), "icon": .string(String(name.prefix(1)).uppercased()),
                           "timezone": .string(timezone), "defaultVisibility": "workspace"]
        if isDemo {
            edit { s in
                var w = fields
                w["id"] = .string(id); w["ownerId"] = .string(s.userId); w["taskSeq"] = 1
                w["roles"] = .object([s.userId: "owner"]); w["memberIds"] = .strings([s.userId])
                s.workspaces[id] = w
            }
            return id
        }
        try await mutation("sync:apply", ["ops": [SyncOp.put("workspaces", id, fields).json]])
        await openWhenListed(id)
        return id
    }

    /// `acceptInvitation` (Settings, or an invite link): joins and opens the workspace. Returns its id.
    func joinWorkspace(invitationId: String? = nil, token: String? = nil) async throws -> String {
        var args: [String: JSONValue] = [:]
        if let invitationId { args["invitationId"] = .string(invitationId) }
        if let token { args["token"] = .string(token) }
        let r = try await settingsCall(.mutation, "account:acceptInvitation", args)
        guard let ws = r["wsId"].string else { throw KitClient.Failure.server("") }
        await openWhenListed(ws)
        return ws
    }

    /// Opens a workspace once the live data lists it (a moment after joining or creating it).
    private func openWhenListed(_ id: String) async {
        for _ in 0..<40 {
            if let w = state.workspaces[id], !w.bool("invitedOnly") { break }
            try? await Task.sleep(for: .milliseconds(150))
        }
        switchWorkspace(id)
    }

    /// `downloadMyData`: my profile, workspaces, assigned tasks, comments and notifications.
    static func myData(_ s: AppState, now: Date = Date()) -> JSONValue {
        let me = s.userId
        let tasks = s.tasks.values.sorted { (s.taskOrder[$0.id] ?? 0) < (s.taskOrder[$1.id] ?? 0) }
        let comments: [JSONValue] = tasks.flatMap { t in
            (s.comments[t.id] ?? []).filter { $0.str("authorId") == me }.map {
                ["task": .string(t.string("key")), "body": $0["body"] ?? "", "at": $0["createdAt"] ?? .null]
            }
        }
        return [
            "exportedAt": .string(now.ISO8601Format(.iso8601(timeZone: .gmt, includingFractionalSeconds: true))),
            "profile": .object(s.me),
            "workspaces": .array(myWorkspaces(s).map { ["id": .string($0.id), "name": .string($0.string("name")), "role": $0.doc("roles")[me] ?? .null] }),
            "assignedTasks": .array(tasks.filter { $0.strings("assigneeIds").contains(me) }.map {
                ["key": .string($0.string("key")), "title": .string($0.string("title")),
                 "board": s.boards[$0.string("boardId")]?["name"] ?? .null, "dueDate": $0["dueDate"] ?? .null, "done": .bool($0.bool("done"))]
            }),
            "comments": .array(comments),
            "notifications": .docs(s.notifications.filter { ($0.str("userId") ?? me) == me }),
        ]
    }

    /// Workspaces I own with other people in them: they need a new owner before my account can go.
    static func workspacesBlockingDeletion(_ s: AppState) -> [Doc] {
        myWorkspaces(s).filter { $0.str("ownerId") == s.userId && $0.strings("memberIds").count > 1 }
    }

    static func passwordProblem(_ next: String, _ again: String) -> String? {
        let ascii = { (r: ClosedRange<Character>) in next.contains { r.contains(Character($0.lowercased())) } }
        guard next.count >= 8, ascii("a"..."z"), ascii("0"..."9") else { return "Use 8 or more characters, with a letter and a number" }
        return next == again ? nil : "The new passwords don't match"
    }
}

/// Whose picture is being changed.
enum PictureSubject: Hashable, Identifiable {
    case user(String), workspace(String)
    var id: String { switch self { case .user(let i): "u:" + i; case .workspace(let i): "w:" + i } }
}
