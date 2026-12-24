import Foundation
import Observation
import TaskeniKit
import UIKit

/// Where the app is: signing in, choosing a workspace, or in the app with its data engine.
///
/// Signing in talks to Convex Auth directly (`TaskeniKit.NativeAuth`): no web view, every step with
/// a time limit, so a slow network shows an error on the sign-in screen at once instead of a long
/// spinner. A signed-in account then links this device to a workspace (`devices:link`), and the
/// engine runs on that device's own session from then on.
@MainActor
@Observable
final class AppModel {
    enum Route: Equatable {
        case auth
        case chooseWorkspace(workspaces: [NativeAuth.WorkspaceChoice], invitations: [NativeAuth.InvitationChoice], current: String?, name: String)
        case createWorkspace(name: String)
        case app
    }

    /// The one signed-in app: windows, notifications, links and quick actions all act on it.
    static let shared = AppModel()

    private(set) var route: Route = .auth
    /// A link, notification or quick action waiting for the app to be on screen.
    var pending: Pending?
    /// Something from signing in to say once the app is open ("Backup code used. 7 left.").
    var notice: String?
    @ObservationIgnored private var relinking = false
    @ObservationIgnored var lastWidgetTasks: [TaskSummary]?
    @ObservationIgnored var lastWidgetRefresh: Date?
    private(set) var engine: Engine?
    /// Signing out with edits not sent yet asks first.
    var confirmingSignOut = false

    let session = TaskeniSession()
    @ObservationIgnored private(set) lazy var auth = NativeAuth(server: session.server)

    /// A sign-in step may take this long before it is shown as an error.
    static let stepTimeout: Duration = .seconds(20)

    init() {
        if DemoData.isRequested { startDemo() } else if session.isLinked { startEngine() }
    }

    /// Development and UI tests: the web demo's sample workspace, no account (DemoData).
    private func startDemo() {
        let http = KitClient(server: session.server, deviceToken: "tk_demo")
        let storage = FileManager.default.temporaryDirectory.appendingPathComponent("TaskeniDemo", isDirectory: true)
        let engine = Engine(http: http, deploymentURL: KitClient.cloudURL(for: session.server.apiURL).absoluteString, storage: storage, demo: true)
        self.engine = engine
        route = .app
        Task { await engine.start() }
    }

    var server: ServerConfig { session.server }

    // MARK: after a sign-in step

    /// Moves on from what Convex Auth said: the two-step code, or the workspace to link.
    func proceed(_ stage: NativeAuth.Stage) async throws -> AuthFlow.Step? {
        switch stage {
        case .secondStep:
            return .twofa
        case .ready(let workspaces, let current, let onboarding, let name):
            let invitations = await auth.invitations
            if workspaces.isEmpty && invitations.isEmpty {
                route = .createWorkspace(name: name)
            } else if workspaces.count == 1 && invitations.isEmpty {
                try await link(workspaces[0].id)
            } else if let current, workspaces.contains(where: { $0.id == current }), invitations.isEmpty, !onboarding {
                try await link(current)
            } else {
                route = .chooseWorkspace(workspaces: workspaces, invitations: invitations, current: current, name: name)
            }
            return nil
        }
    }

    /// Links this device to a workspace and opens the app on it.
    func link(_ workspace: String) async throws {
        let (token, name) = try await AppModel.withTimeout {
            try await self.auth.link(workspace: workspace, deviceId: Self.deviceId, deviceName: UIDevice.current.name, platform: "ios")
        }
        try session.relink(token: token, workspaceId: workspace, workspaceName: name, userName: nil)
        CrashReporter.setWorkspace(workspace)
        startEngine()
        Task { await refreshWidgets(force: true) }
        Task { await PushRegistrar.shared.registerIfPossible() }
    }

    func createWorkspace(named name: String) async throws {
        let id = UID.make("ws")
        try await AppModel.withTimeout {
            try await self.auth.createWorkspace(id: id, name: name, timezone: TimeZone.current.identifier)
        }
        try await link(id)
    }

    func acceptInvitation(_ id: String) async throws {
        let ws = try await AppModel.withTimeout { try await self.auth.acceptInvitation(id) }
        try await link(ws)
    }

    // MARK: the app

    /// `seed`: the data already on screen, when the engine is replaced by one with a new device token.
    private func startEngine(seed: ServerParts? = nil) {
        guard let http = session.convex() else { route = .auth; return }
        let storage = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Taskeni", isDirectory: true)
            .appendingPathComponent(session.cacheKey ?? "default", isDirectory: true)
        let engine = Engine(http: http, deploymentURL: KitClient.cloudURL(for: session.server.apiURL).absoluteString, storage: storage, seed: seed)
        self.engine = engine
        route = .app
        Task { await engine.start() }
    }

    /// The device's token belongs to one workspace: widgets, sharing, Shortcuts and push follow it.
    /// When another workspace is opened, the device is linked again to that one (as the web app does
    /// for its native shells). Linking ends the old token's session, so a new engine takes over with
    /// the data already on screen. Offline or with edits waiting, this runs again later.
    func followWorkspace() async {
        guard !relinking, let engine, !engine.isDemo, engine.online, engine.pendingCount == 0, let ws = engine.state.workspace,
              !ws.bool("invitedOnly"), session.linkInfo?.workspaceId != ws.id, let seed = engine.settledParts else { return }
        relinking = true
        defer { relinking = false }
        guard let r = try? await engine.http.mutation("devices:link", [
            "wsId": .string(ws.id), "deviceId": .string(Self.deviceId), "deviceName": .string(UIDevice.current.name), "platform": "ios",
        ]), let token = r["token"].string else { return }
        do {
            try session.relink(token: token, workspaceId: ws.id, workspaceName: r["workspaceName"].string ?? ws.string("name"), userName: nil)
        } catch { return }
        CrashReporter.setWorkspace(ws.id)
        await engine.stop()
        await engine.http.signOut()
        startEngine(seed: seed)
        await refreshWidgets(force: true)
        await PushRegistrar.shared.registerIfPossible()
    }

    /// Signs out on this device: the device session is revoked, the saved copy and unsent edits go.
    func signOut() async {
        await clearSystemState()
        if let engine { await engine.signOutLocally() }
        _ = await session.revokeAndUnlink()
        KitClient.forgetSession(for: session.server)
        engine = nil
        route = .auth
    }

    /// The engine found the device unlinked (revoked elsewhere): back to sign-in.
    func deviceWasUnlinked() {
        Task { await clearSystemState() }
        session.unlinkLocally()
        KitClient.forgetSession(for: session.server)
        engine = nil
        route = .auth
    }

    // MARK: helpers

    /// This install's id for `devices:link`, which takes letters, digits and hyphens only
    /// (convex/devices.ts). Builds before 1.5.10 saved one with an underscore, which it refused.
    static var deviceId: String {
        let key = "taskeni.deviceId"
        if let id = UserDefaults.standard.string(forKey: key), isValidDeviceId(id) { return id }
        let id = "ios-" + UUID().uuidString.lowercased()
        UserDefaults.standard.set(id, forKey: key)
        return id
    }

    static func isValidDeviceId(_ id: String) -> Bool { id.wholeMatch(of: /[A-Za-z0-9-]{8,80}/) != nil }

    /// Runs a sign-in step with a time limit; past it, the step fails with a message saying so.
    static func withTimeout<T: Sendable>(_ work: @escaping @Sendable () async throws -> T) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask { try await work() }
            group.addTask {
                try await Task.sleep(for: stepTimeout)
                throw NativeAuth.Failure.message("Signing in is taking longer than usual. Check your connection and try again.")
            }
            let first = try await group.next()!
            group.cancelAll()
            return first
        }
    }
}
