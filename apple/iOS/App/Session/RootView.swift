import SwiftUI
import TaskeniKit

/// The whole window: sign-in, choosing a workspace, or the app.
struct RootView: View {
    @Bindable var model: AppModel

    var body: some View {
        Group {
            switch model.route {
            case .auth:
                AuthFlow(model: model)
            case .chooseWorkspace(let workspaces, let invitations, let current, _):
                WorkspaceChoiceView(model: model, workspaces: workspaces, invitations: invitations, current: current)
            case .createWorkspace(let name):
                CreateWorkspaceView(model: model, ownerName: name)
            case .app:
                if let engine = model.engine {
                    AppShell(model: model, engine: engine)
                        .onChange(of: engine.phase) { _, phase in
                            if phase == .signedOut { model.deviceWasUnlinked() }
                        }
                }
            }
        }
        .animation(TKMotion.crossfade, value: model.route)
    }
}

/// The auth card frame shared by the steps after sign-in.
struct AuthCard<Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                HStack(spacing: 6) {
                    Image("TaskeniMark").resizable().frame(width: 32, height: 32)
                    Image("TaskeniWordmark").resizable().renderingMode(.template).scaledToFit()
                        .frame(width: 81, height: 19).foregroundStyle(TK.textPrimary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "Taskeni"))
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).tkFont(TKType.h2.with(tracking: -0.055)).foregroundStyle(TK.textPrimary)
                    Text(subtitle).tkFont(.bodySm).foregroundStyle(TK.textSecondary)
                        .padding(.top, 8).padding(.bottom, 22)
                        .fixedSize(horizontal: false, vertical: true)
                    content
                }
                .padding(32)
                .frame(maxWidth: 420, alignment: .leading)
                .tkCard(radius: 14)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 40)
            .frame(maxWidth: .infinity)
        }
        .background(TK.surfacePage.ignoresSafeArea())
    }
}

struct WorkspaceChoiceView: View {
    let model: AppModel
    let workspaces: [NativeAuth.WorkspaceChoice]
    let invitations: [NativeAuth.InvitationChoice]
    let current: String?
    @State private var busy: String?
    @State private var error = ""

    var body: some View {
        AuthCard(title: "Choose a workspace", subtitle: "This iPhone opens one workspace at a time. You can switch later from the workspace menu.") {
            VStack(spacing: 8) {
                if !error.isEmpty {
                    Text(error).tkFont(.bodySm).foregroundStyle(TK.textDanger)
                        .padding(.vertical, 10).padding(.horizontal, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(TK.surfaceDangerSubtle, in: .rect(cornerRadius: 8))
                }
                ForEach(invitations) { inv in
                    row(title: inv.workspaceName, detail: inv.invitedBy.map { "Invited by \($0)" } ?? "Invitation", icon: "mail",
                        action: "Join", id: inv.id) { try await model.acceptInvitation(inv.id) }
                }
                ForEach(workspaces) { ws in
                    row(title: ws.name, detail: ws.id == current ? "Last opened" : nil, icon: nil, action: "Open", id: ws.id) {
                        try await model.link(ws.id)
                    }
                }
            }
        }
    }

    private func row(title: String, detail: String?, icon: String?, action: String, id: String,
                     run: @escaping () async throws -> Void) -> some View {
        Button {
            guard busy == nil else { return }
            busy = id
            error = ""
            Task {
                do { try await run() } catch { self.error = AuthFlow.message(for: error, step: .signin) }
                busy = nil
            }
        } label: {
            HStack(spacing: 12) {
                Text(String(title.prefix(1)).uppercased())
                    .tkFont(.control(15))
                    .foregroundStyle(TK.textInverse)
                    .frame(width: 32, height: 32)
                    .background(TK.accent, in: .rect(cornerRadius: 6))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).tkFont(.cardTitle).foregroundStyle(TK.textPrimary)
                    if let detail { Text(detail).tkFont(.meta).foregroundStyle(TK.textTertiary) }
                }
                Spacer(minLength: 8)
                if busy == id { ProgressView().controlSize(.small) } else {
                    Text(action).tkFont(.control(13)).foregroundStyle(TK.textSecondary)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(TK.surfaceDefault, in: .rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(TK.borderDefault, lineWidth: 1))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(busy != nil)
    }
}

struct CreateWorkspaceView: View {
    let model: AppModel
    let ownerName: String
    @State private var name = ""
    @State private var busy = false
    @State private var error = ""

    var body: some View {
        AuthCard(title: "Create your workspace", subtitle: "A workspace holds your team's boards. You can rename it any time.") {
            VStack(alignment: .leading, spacing: 14) {
                if !error.isEmpty {
                    Text(error).tkFont(.bodySm).foregroundStyle(TK.textDanger)
                        .padding(.vertical, 10).padding(.horizontal, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(TK.surfaceDangerSubtle, in: .rect(cornerRadius: 8))
                }
                TKInput("Workspace name", placeholder: "Acme Inc.", text: $name, kind: .name, onSubmit: create)
                TKButton(busy ? "Creating…" : "Create workspace", variant: .primary, size: .lg, fullWidth: true, action: create)
                    .disabled(busy)
            }
        }
    }

    private func create() {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { error = "Name your workspace."; return }
        busy = true
        error = ""
        Task {
            do { try await model.createWorkspace(named: n) } catch { self.error = AuthFlow.message(for: error, step: .signin) }
            busy = false
        }
    }
}
