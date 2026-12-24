import SwiftUI
import TaskeniKit

/// Settings › Your account: workspaces and invitations, my data, signing out, deleting the account.
struct AccountPage: View {
    enum Sheet: String, Identifiable { case newWorkspace, delete, invite; var id: String { rawValue } }

    @Environment(Engine.self) private var engine
    @Environment(AppModel.self) private var model
    @Environment(Toasts.self) private var toasts
    @Environment(Router.self) private var router
    @Environment(\.settingsGo) private var go
    @State private var sheet: Sheet?
    @State private var ask: SettingsAsk?
    @State private var file: SharedFile?
    @State private var joining: String?

    var body: some View {
        let s = engine.state
        let mine = Engine.myWorkspaces(s)
        let owned = mine.count { $0.str("ownerId") == s.userId }
        let invites = Engine.myInvitations(s)
        SettingsSection("Your workspaces", description: "\(mine.count) workspace\(mine.count == 1 ? "" : "s") · you own \(owned). Open one to change its settings.",
                        anchor: "set-workspaces") {
            VStack(spacing: 8) { ForEach(mine, id: \.id) { workspace($0, s) } }
            if !invites.isEmpty {
                Text("Invitations for you").tkFont(TKType.bodySm.with(weight: .medium)).foregroundStyle(TK.textPrimary).padding(.top, 16).padding(.bottom, 8)
                ForEach(invites, id: \.id) { invitation($0, s, first: $0.id == invites.first?.id) }
            }
        } actions: { TKButton("New workspace", icon: "plus", size: .sm) { sheet = .newWorkspace } }
        SettingsSection("Download my data", description: "Your profile, tasks and comments, as JSON.", anchor: "set-mydata") { EmptyView() } actions: {
            TKButton("Download", icon: "download", size: .sm) {
                do { file = try SharedFile.write("taskeni-my-data.json", json: Engine.myData(engine.state)) } catch {
                    toasts.push(Toast(tone: .error, title: "Couldn’t make the file", description: Engine.errorText(error)))
                }
            }
        }
        SettingsSection("Sign out", description: "On this \(NotificationsPage.device) only.", anchor: "set-signout") { EmptyView() } actions: {
            TKButton("Sign out", icon: "arrow-right", size: .sm) {
                let n = engine.pendingCount
                ask = SettingsAsk(title: "Sign out?", message: n > 0 ? "\(n) change\(n == 1 ? " hasn’t" : "s haven’t") synced yet and will be lost." : "You can sign in again any time.",
                                  action: "Sign out", danger: n > 0) { await model.signOut(); return nil }
            }
        }
        SettingsSection("Danger zone", description: "This can’t be undone.", danger: true, anchor: "set-danger") {
            SettingControlRow("Delete your account", help: "Removes you from every workspace.", first: true) {
                TKButton("Delete account", icon: "trash", variant: .destructiveSubtle, size: .sm, action: deleteAccount)
            }
        }
        .settingsAsk($ask)
        .sharesFile($file)
        .sheet(item: $sheet) { which in
            switch which {
            case .newWorkspace: NewWorkspaceDialog()
            case .delete: DeleteAccountDialog()
            case .invite: InviteDialog()
            }
        }
    }

    private func workspace(_ w: Doc, _ s: AppState) -> some View {
        let current = w.id == s.currentWorkspaceId
        let role = w.doc("roles").str(s.userId) ?? "member"
        let people = w.strings("memberIds").count
        let boards = s.boards.values.count { $0.str("wsId") == w.id && !$0.bool("archived") && !$0.bool("stub") }
        // Only the open workspace's boards are on this device.
        let meta = ["\(people) \(people == 1 ? "person" : "people")", current ? "\(boards) board\(boards == 1 ? "" : "s")" : nil,
                    TimeZones.label(w.str("timezone") ?? "UTC")].compactMap { $0 }.joined(separator: " · ")
        return FlowRow(spacing: 12) {
            HStack(spacing: 12) {
                WorkspaceTile(workspace: w, size: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(w.string("name")).tkFont(TKType.bodySm.with(weight: .medium)).foregroundStyle(TK.textPrimary)
                    SettingsMeta(meta)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                TKTag(text: ["owner": "Owner", "admin": "Admin", "guest": "Guest"][role] ?? "Member", tone: ["owner": "orange", "admin": "teal"][role] ?? "gray", size: .sm)
            }
            if current { SettingsMeta("Current") } else { TKButton("Open", iconRight: "arrow-right", size: .sm) { open(w.id) } }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(current ? TK.surfaceAccentSubtle : TK.surfaceSubtle, in: .rect(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(current ? TK.accent : TK.borderSubtle, lineWidth: 1))
        .contentShape(.contextMenuPreview, .rect(cornerRadius: 6))
        .contextMenu {
            if current {
                Button("Workspace settings", systemImage: "gearshape") { go("general", nil) }
                if Engine.canManageWorkspace(s) { Button("Invite people", systemImage: "plus") { sheet = .invite } }
            } else {
                Button("Switch to " + w.string("name"), systemImage: "arrow.right") { open(w.id) }
            }
            Button("Copy name", systemImage: "doc.on.doc") { toasts.copy(w.string("name")) }
        }
    }

    private func open(_ id: String) {
        engine.switchWorkspace(id)
        router.go(.home)
        toasts.push(Toast(title: "Now in " + (engine.state.workspaces[id]?.string("name") ?? "")))
    }

    private func invitation(_ i: Doc, _ s: AppState, first: Bool) -> some View {
        let ws = s.workspaces[i.string("wsId")] ?? [:]
        let by = s.users[ws.string("ownerId")]?.str("name") ?? "the owner"
        let until = T.fmtLong(T.toISO(Date(timeIntervalSince1970: (i.num("expiresAt") ?? 0) / 1000)))
        return SettingControlRow(ws.string("name"), help: "As \(i.string("role")) · invited by \(by) · expires \(until)", first: first) {
            TKButton("Decline", variant: .subtle, size: .sm) {
                Task {
                    await toasts.run(fail: "Couldn't decline") {
                        let r = try await engine.settingsCall(.mutation, "account:declineInvitation", ["invitationId": .string(i.id)])
                        toasts.push(Toast(title: "Invitation declined"))
                        return r
                    }
                }
            }
            TKButton("Join", variant: .primary, size: .sm, loading: joining == i.id) {
                joining = i.id
                Task {
                    if await toasts.run(ok: "You joined " + ws.string("name"), fail: "Couldn't join", { .string(try await engine.joinWorkspace(invitationId: i.id)) }) != nil {
                        router.go(.home)
                    }
                    joining = nil
                }
            }
        }
        .disabled(joining != nil)
    }

    private func deleteAccount() {
        let blocking = Engine.workspacesBlockingDeletion(engine.state)
        guard !blocking.isEmpty else { sheet = .delete; return }
        ask = SettingsAsk(title: "Transfer ownership first", message: "Make someone else the owner of \(blocking.map { $0.string("name") }.joined(separator: ", ")) first.",
                          action: "Open workspace settings", danger: false) { go("members", "set-owner"); return nil }
    }
}

/// A workspace's picture: its own, else its owner's photo, else its first letter (`wsTile`).
struct WorkspaceTile: View {
    let workspace: Doc
    var size: CGFloat = 32
    @Environment(Engine.self) private var engine

    var body: some View {
        let own = workspace.str("avatar").flatMap { $0.isEmpty ? nil : $0 }
        let src = own ?? engine.state.users[workspace.string("ownerId")]?.str("avatar")
        let letter = (workspace.str("icon") ?? workspace.string("name")).prefix(1).uppercased()
        TKRemoteImage(src: src) {
            Text(letter.isEmpty ? "T" : letter).tkFont(.control((size / 2.1).rounded())).foregroundStyle(TK.textInverse)
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(TK.accent)
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: min(5, (size / 4).rounded())))
        .accessibilityHidden(true)
    }
}

struct NewWorkspaceDialog: View {
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var zone: String?
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        TKDialog("New workspace") {
            VStack(alignment: .leading, spacing: 16) {
                if let error { TKErrorState(title: error) }
                TKInput("Workspace name", placeholder: "Northlight Studio", text: $name, size: .md, onSubmit: create)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Time zone").tkFont(.label).foregroundStyle(TK.textSecondary)
                    TimeZoneSelect(value: chosen) { zone = $0 }
                }
            }
        } footer: {
            TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }.disabled(busy)
            TKButton("Create workspace", variant: .primary, fullWidth: true, loading: busy, action: create)
        }
        .interactiveDismissDisabled(busy)
    }

    private var chosen: String { zone ?? engine.state.workspace?.str("timezone") ?? TimeZone.current.identifier }

    private func create() {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { error = "Give the workspace a name"; return }
        guard !busy else { return }
        busy = true
        error = nil
        Task {
            do {
                _ = try await engine.createWorkspace(name: n, timezone: chosen)
                dismiss()
                router.go(.boards)
                toasts.push(Toast(tone: .success, title: n + " created"))
            } catch { self.error = Engine.errorText(error) }
            busy = false
        }
    }
}

/// `openDeleteAccount`: type your email, then the account is gone and this device is signed out.
struct DeleteAccountDialog: View {
    @Environment(Engine.self) private var engine
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var typed = ""
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        let email = engine.state.account.string("email")
        TKDialog("Delete your account?", description: "Workspaces only you are in go too. Type your email to confirm.", danger: true) {
            VStack(alignment: .leading, spacing: 16) {
                if let error { TKErrorState(title: "Couldn't delete your account", description: error) }
                TKInput("Email address", placeholder: email, text: $typed, kind: .email, size: .md)
            }
        } footer: {
            TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }.disabled(busy)
            TKButton("Delete account", variant: .destructive, fullWidth: true, loading: busy) {
                guard typed.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == email.lowercased(), !email.isEmpty else {
                    error = "That email doesn't match your account"
                    return
                }
                busy = true
                error = nil
                Task {
                    do {
                        try await engine.settingsCall(.mutation, "account:deleteAccount", ["confirmEmail": .string(typed)])
                        dismiss()
                        await model.signOut()
                    } catch { self.error = Engine.errorText(error) }
                    busy = false
                }
            }
        }
        .interactiveDismissDisabled(busy)
    }
}
