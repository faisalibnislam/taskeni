import Observation
import SwiftUI
import TaskeniKit

/// Signing in on the Mac, natively: email and password (and creating an account and resetting a
/// password), Google and Apple in the system sign-in sheet anchored to the key window, the
/// two-step code, then choosing, creating or joining (an invitation) the workspace this Mac opens
/// on. A copy of the shared `SignInFlow` (Common/Engine) with invitations added; it links the Mac
/// through the same `AppState.switchLink`, so already-linked Macs stay signed in.
@MainActor
@Observable
final class MacSignInFlow {
    enum Step: Equatable {
        case start
        case secondStep(email: String)
        case chooseWorkspace([NativeAuth.WorkspaceChoice], invitations: [NativeAuth.InvitationChoice], current: String?, name: String)
        case createWorkspace(name: String, canGoBack: Bool)
        case finishing
    }

    private(set) var step: Step = .start
    private(set) var busy = false
    /// "apple" or "google" while its sign-in sheet is up.
    private(set) var provider: String?
    var error: String?

    private var auth: NativeAuth
    private var app: AppState { AppState.shared }

    init() {
        auth = NativeAuth(server: AppState.shared.server)
    }

    /// Back to the first screen (after cancelling, or switching server).
    func reset() {
        auth = NativeAuth(server: app.server)
        step = .start
        busy = false
        provider = nil
        error = nil
    }

    /// The server's password rule: 8 or more characters, with a letter and a number.
    static func isStrong(_ p: String) -> Bool {
        p.count >= 8 && p.contains(where: \.isLetter) && p.contains(where: \.isNumber)
    }

    // MARK: ways in

    func signIn(email: String, password: String) async {
        await run { try await self.auth.signIn(email: email.trimmingCharacters(in: .whitespaces), password: password) }
    }

    func signUp(name: String, email: String, password: String) async {
        await run { try await self.auth.signUp(name: name.trimmingCharacters(in: .whitespaces), email: email.trimmingCharacters(in: .whitespaces), password: password) }
    }

    func requestReset(email: String) async -> Bool {
        if isPreview { return true }
        busy = true
        error = nil
        defer { busy = false }
        do {
            try await auth.requestReset(email: email.trimmingCharacters(in: .whitespaces))
            return true
        } catch {
            self.error = errorText(error)
            return false
        }
    }

    func reset(email: String, code: String, newPassword: String) async {
        await run { try await self.auth.reset(email: email.trimmingCharacters(in: .whitespaces), code: code.trimmingCharacters(in: .whitespaces), newPassword: newPassword) }
    }

    /// Google or Apple: the system sign-in sheet (Safari's, sharing its cookies) over the key
    /// window, then back here with a code. Sign in with Apple's own sheet needs an entitlement the
    /// direct-download Mac app doesn't carry, so Apple goes through the same web flow as Google.
    func oauth(_ provider: String) async {
        self.provider = provider
        defer { self.provider = nil }
        await run {
            let (url, verifier) = try await self.auth.oauthStart(provider)
            guard let callback = await SystemSignInSheet.shared.run(url) else { throw NativeAuth.Failure.cancelled }
            return try await self.auth.oauthFinish(callback: callback, verifier: verifier)
        }
    }

    // MARK: after signing in

    func verify(_ code: String) async {
        await run { try await self.auth.verifySecondStep(code) }
    }

    func choose(_ workspace: NativeAuth.WorkspaceChoice) async {
        await finish(workspace.id, name: workspace.name)
    }

    /// Joins the invitation's workspace and opens it.
    func accept(_ invitation: NativeAuth.InvitationChoice) async {
        if isPreview { return }
        busy = true
        error = nil
        do {
            let ws = try await auth.acceptInvitation(invitation.id)
            busy = false
            await finish(ws.isEmpty ? invitation.workspaceId : ws, name: invitation.workspaceName)
        } catch {
            busy = false
            self.error = errorText(error)
        }
    }

    func decline(_ invitation: NativeAuth.InvitationChoice) async {
        guard case .chooseWorkspace(let list, let invitations, let current, let name) = step else { return }
        if !isPreview {
            busy = true
            defer { busy = false }
            do { try await auth.declineInvitation(invitation.id) } catch { self.error = errorText(error); return }
        }
        let left = invitations.filter { $0.id != invitation.id }
        step = list.isEmpty && left.isEmpty ? .createWorkspace(name: name, canGoBack: false)
            : .chooseWorkspace(list, invitations: left, current: current, name: name)
    }

    /// From the workspace list: make a new one instead.
    func startCreating() {
        guard case .chooseWorkspace(_, _, _, let name) = step else { return }
        previous = step
        step = .createWorkspace(name: name, canGoBack: true)
    }

    /// From creating a workspace back to the list.
    func backToList() {
        if let previous { step = previous }
        previous = nil
        error = nil
    }

    private var previous: Step?

    func createWorkspace(name: String, timezone: String) async {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { error = String(localized: "Give the workspace a name."); return }
        if isPreview { return }
        busy = true
        error = nil
        let id = AccountStore.uid("ws")
        do {
            try await auth.createWorkspace(id: id, name: n, timezone: timezone)
            busy = false
            await finish(id, name: n, isNew: true)
        } catch {
            busy = false
            self.error = errorText(error)
        }
    }

    // MARK: internals

    private func run(_ work: @escaping () async throws -> NativeAuth.Stage) async {
        if isPreview { return }
        busy = true
        error = nil
        do {
            let stage = try await work()
            busy = false
            await advance(stage)
        } catch NativeAuth.Failure.cancelled {
            busy = false
        } catch {
            busy = false
            self.error = errorText(error)
        }
    }

    private func advance(_ stage: NativeAuth.Stage) async {
        switch stage {
        case .secondStep(let email):
            step = .secondStep(email: email)
        case .ready(let workspaces, let current, _, let name):
            let invitations = await auth.invitations
            if workspaces.isEmpty && invitations.isEmpty {
                step = .createWorkspace(name: name, canGoBack: false)
            } else if invitations.isEmpty, let ws = workspaces.first(where: { $0.id == current }) ?? (workspaces.count == 1 ? workspaces.first : nil) {
                await finish(ws.id, name: ws.name)
            } else {
                step = .chooseWorkspace(workspaces, invitations: invitations, current: current, name: name)
            }
        }
    }

    private func finish(_ workspace: String, name: String, isNew: Bool = false) async {
        step = .finishing
        busy = true
        do {
            let linked = try await auth.link(workspace: workspace, deviceId: DeviceIdentity.id(), deviceName: Platform.deviceName, platform: Platform.platform)
            try app.switchLink(token: linked.token, workspaceId: workspace, workspaceName: linked.workspaceName.isEmpty ? name : linked.workspaceName, userName: nil)
            if isNew { await Self.setUpNewWorkspace() }
            busy = false
            reset()
            await PushRegistrar.shared.registerIfPossible()
        } catch {
            busy = false
            step = .start
            self.error = errorText(error)
        }
    }

    /// Someone new: a first board to put tasks on, and the web app's onboarding marked done.
    private static func setUpNewWorkspace() async {
        let account = AccountStore.shared
        await account.load()
        if let general = BoardAdmin.templates.first(where: { $0.id == "general" }) {
            _ = try? await BoardAdmin.shared.createBoard(name: "Getting started", template: general, color: BoardStyle.palette[8].key, icon: general.icon, visibility: "workspace")
        }
        if let me = account.me, let client = AppState.shared.session.convex() {
            try? await client.apply([ConvexClient.op("users", me.id, ["onboarding": .null])])
        }
        await AppState.shared.refreshAll()
    }

    // MARK: preview (Debug screenshots and UI tests)

    /// Set by the Debug welcome preview: steps are shown with sample data and nothing is sent.
    private(set) var isPreview = false

    #if DEBUG
    /// `--welcome-step code|workspaces|create|finishing`: shows a later step with sample data.
    func preview(_ name: String?) {
        isPreview = true
        let mine = [NativeAuth.WorkspaceChoice(id: "ws_demo", name: "Taskeni Team"), NativeAuth.WorkspaceChoice(id: "ws_side", name: "Northlight Studio")]
        let invites = [NativeAuth.InvitationChoice(id: "inv3", workspaceId: "ws_acme", workspaceName: "Acme Partners", invitedBy: "Dana Fisk", role: "member")]
        switch name {
        case "code": step = .secondStep(email: "priya@example.com")
        case "workspaces": step = .chooseWorkspace(mine, invitations: invites, current: "ws_demo", name: "Priya Shah")
        case "create": step = .createWorkspace(name: "Priya Shah", canGoBack: false)
        case "finishing": step = .finishing
        default: step = .start
        }
    }
    #endif
}
