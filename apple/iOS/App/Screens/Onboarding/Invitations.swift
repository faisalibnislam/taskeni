import SwiftUI
import TaskeniKit

/// An invite link (`/invite/<token>`) someone opened. It's kept until it's answered, through signing in
/// or creating an account.
@MainActor
@Observable
final class InviteLink {
    static let shared = InviteLink()
    private(set) var token: String?
    var showing = false

    /// The token in an app path, if it's an invite link.
    nonisolated static func token(in path: String) -> String? {
        let p = path.split(separator: "/")
        guard p.count == 2, p[0] == "invite", p[1].wholeMatch(of: /[A-Za-z0-9_-]{8,200}/) != nil else { return nil }
        return String(p[1])
    }

    func open(_ token: String) {
        self.token = token
        showing = true
    }

    func clear() {
        token = nil
        showing = false
    }
}

/// What an invitation is for (`account:invitationPreview`).
struct InvitePreview: Equatable {
    let workspace: String, inviter: String?, role: String, status: String
    let email: String

    init?(_ v: JSONValue) {
        guard let w = v["workspaceName"].string else { return nil }
        workspace = w
        inviter = v["inviterName"].string
        role = v["role"].string ?? "member"
        status = v["status"].string ?? ""
        email = v["email"].string ?? ""
    }
}

/// Shows an opened invite link over the app, and again once signed in.
struct InviteLinkPresenter: ViewModifier {
    let model: AppModel
    @State private var link = InviteLink.shared

    func body(content: Content) -> some View {
        // Read here, not only inside the binding, so a link opened later is noticed.
        // Signed out, the sign-up form itself is about the invitation (AuthFlow).
        let shown = link.showing && link.token != nil && model.route == .app
        content
            .sheet(isPresented: Binding(get: { shown }, set: { link.showing = $0 })) {
                if let token = link.token { InviteLinkDialog(model: model, token: token) }
            }
            .onChange(of: model.route) { _, route in if route == .app && link.token != nil { link.showing = true } }
    }
}

struct InviteLinkDialog: View {
    let model: AppModel
    let token: String
    @State private var preview: InvitePreview?
    @State private var loaded = false
    @State private var error: String?
    @State private var busy = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let valid = preview?.status == "pending"
        TKDialog(title, description: loaded ? note : nil) {
            if let error { TKErrorState(title: "Couldn't join", description: error) }
            if !loaded { SettingsLoading(label: "Opening the invitation") }
        } footer: {
            if valid && signedIn {
                TKButton("Not now", variant: .subtle, fullWidth: true) { InviteLink.shared.clear(); dismiss() }.disabled(busy)
                TKButton("Join", variant: .primary, fullWidth: true, loading: busy, action: join)
            } else if loaded && preview == nil && error != nil {
                TKButton("Close", variant: .subtle, fullWidth: true) { dismiss() }
                TKButton("Try again", variant: .primary, fullWidth: true) { Task { await load() } }
            } else {
                TKButton(valid ? "Continue" : "Close", variant: .primary, fullWidth: true) {
                    if loaded && !valid { InviteLink.shared.clear() }
                    dismiss()
                }
            }
        }
        .interactiveDismissDisabled(busy)
        .task { await load() }
    }

    private var signedIn: Bool { model.route == .app }
    private var title: String {
        guard loaded else { return "Invitation" }
        guard let p = preview, p.status == "pending" else { return "This invitation can’t be used" }
        return "Join " + p.workspace
    }
    private var note: String? {
        guard let p = preview else { return error == nil ? "That invitation is no longer valid. Ask the workspace owner to send a new one." : nil }
        guard p.status == "pending" else { return "That invitation is no longer valid. Ask the workspace owner to send a new one." }
        let who = (p.inviter.map { $0 + " invited you" } ?? "You were invited") + " to this workspace on Taskeni."
        return signedIn ? who : who + " Sign in or create your account to join."
    }

    private func load() async {
        loaded = false
        error = nil
        do { preview = InvitePreview(try await model.auth.run("query", "account:invitationPreview", ["token": .string(token)])) } catch { self.error = Engine.errorText(error) }
        loaded = true
    }

    private func join() {
        guard let engine = model.engine else { return }
        busy = true
        error = nil
        Task {
            do {
                _ = try await engine.joinWorkspace(token: token)
                InviteLink.shared.clear()
                model.pending = .path("/home")
                dismiss()
            } catch { self.error = Engine.errorText(error) }
            busy = false
        }
    }
}

/// A signed-in person with no workspace yet: join one they're invited to, or set up their own.
struct InvitedStart: View {
    let model: AppModel
    let name: String
    @State private var invitations: [NativeAuth.InvitationChoice]
    @State private var preview: InvitePreview?
    @State private var checked = false
    @State private var own = false
    @State private var busy: String?
    @State private var error = ""

    init(model: AppModel, invitations: [NativeAuth.InvitationChoice], name: String) {
        self.model = model
        self.name = name
        _invitations = State(initialValue: invitations)
    }

    var body: some View {
        let token = InviteLink.shared.token
        if own || (invitations.isEmpty && (token == nil || (checked && preview?.status != "pending"))) {
            OnboardingFlow(model: model, name: name)
        } else {
            AuthCard(title: "You’re invited", subtitle: "Join a workspace, or set up your own.") {
                VStack(alignment: .leading, spacing: 8) {
                    if !error.isEmpty { TKErrorState(title: "Couldn't join", description: error).padding(.bottom, 8) }
                    if let token, preview?.status == "pending", let p = preview {
                        row(p.workspace, p.inviter, id: "link", decline: nil) {
                            let r = try await model.auth.run("mutation", "account:acceptInvitation", ["token": .string(token)])
                            guard let ws = r["wsId"].string else { throw NativeAuth.Failure.message("That invitation is no longer valid.") }
                            InviteLink.shared.clear()
                            try await model.link(ws)
                        }
                    } else if token != nil && !checked { SettingsLoading(label: "Opening the invitation") }
                    ForEach(invitations) { i in
                        row(i.workspaceName, i.invitedBy, id: i.id, decline: {
                            try await model.auth.declineInvitation(i.id)
                            invitations.removeAll { $0.id == i.id }
                        }) { try await model.acceptInvitation(i.id) }
                    }
                    TKButton("Set up my own workspace", icon: "plus", variant: .subtle, fullWidth: true) { own = true }.disabled(busy != nil).padding(.top, 8)
                    TKButton("Use a different account", variant: .subtle, size: .sm, fullWidth: true) { Task { await model.signOut() } }.disabled(busy != nil)
                }
            }
            .task {
                guard let token, !checked else { return }
                preview = (try? await model.auth.run("query", "account:invitationPreview", ["token": .string(token)])).flatMap(InvitePreview.init)
                checked = true
            }
        }
    }

    private func row(_ workspace: String, _ by: String?, id: String, decline: (() async throws -> Void)?, join: @escaping () async throws -> Void) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(workspace).tkFont(.cardTitle).foregroundStyle(TK.textPrimary)
                SettingsMeta(by.map { "Invited by " + $0 } ?? "Invitation")
            }
            HStack(spacing: 8) {
                TKButton("Join", variant: .primary, size: .sm, loading: busy == id) { run(id, join) }
                if let decline { TKButton("Decline", variant: .subtle, size: .sm, loading: busy == "no" + id) { run("no" + id, decline) } }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(TK.surfaceDefault, in: .rect(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(TK.borderDefault, lineWidth: 1))
        .disabled(busy != nil)
    }

    private func run(_ id: String, _ work: @escaping () async throws -> Void) {
        busy = id
        error = ""
        Task {
            do { try await work() } catch { self.error = AuthFlow.message(for: error, step: .signin) }
            busy = nil
        }
    }
}
