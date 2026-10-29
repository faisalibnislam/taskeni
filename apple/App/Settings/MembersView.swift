import SwiftUI
import TaskeniKit

/// People in the workspace, their roles, and invitations.
struct MembersView: View {
    private var account: AccountStore { AccountStore.shared }
    @State private var inviting = false
    @State private var removing: AccountStore.Profile?
    @State private var error: String?
    @State private var roleFor: AccountStore.Profile?
    @State private var inviteMenu: AccountStore.Invitation?

    private var pending: [AccountStore.Invitation] {
        account.invitations.filter { $0.status == "pending" }.sorted { ($0.sentAt ?? 0) > ($1.sentAt ?? 0) }
    }

    var body: some View {
        Form {
            if account.canManage {
                Section {
                    Button { inviting = true } label: {
                        SettingsLabel(title: "Invite people", icon: "users", tone: "green", accessory: "plus")
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            Section {
                ForEach(account.members) { p in
                    HStack(spacing: 12) {
                        Avatar(name: p.name, color: p.color ?? "gray", image: p.avatar, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                Text(p.name).foregroundStyle(TK.ink)
                                if p.id == account.me?.id { Text("(you)").foregroundStyle(TK.ink3) }
                            }
                            Text([p.title, p.email].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: " · "))
                                .font(TK.Font.meta).foregroundStyle(TK.ink3).lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        roleControl(p)
                    }
                    .tkSwipe(trailing: canRemove(p) ? [TKSwipeAction(title: "Remove", icon: "trash", fill: TK.stateDanger, ink: TK.inkFixed) { removing = p }] : [])
                }
            } header: {
                Text("\(account.members.count) \(account.members.count == 1 ? "member" : "members")")
            }
            Section {
                NavigationLink { WorkloadView() } label: { SettingsLabel(title: "Workload", icon: "chart-column", tone: "blue") }
            } footer: {
                Text("Who has what on their plate this week and the next five, by person.")
            }
            if account.canManage {
                Section {
                    if pending.isEmpty {
                        Text("No invitations waiting.").foregroundStyle(TK.ink3)
                    }
                    ForEach(pending) { inv in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(inv.email).foregroundStyle(TK.ink).lineLimit(1)
                                Spacer()
                                RoleTag(role: inv.role)
                            }
                            Text(inviteStatus(inv)).font(TK.Font.meta).foregroundStyle(inv.emailStatus == "failed" ? TK.danger : TK.ink3)
                        }
                        .contentShape(Rectangle())
                        .tkSwipe(trailing: [
                            TKSwipeAction(title: "Revoke", icon: "x", fill: TK.stateDanger, ink: TK.inkFixed) { run { try await account.revoke(inv) } },
                            TKSwipeAction(title: "Resend", icon: "mail", fill: TK.stateInfo, ink: TK.inkFixed) { run { try await account.resend(inv) } },
                        ])
                        .onLongPressGesture(minimumDuration: 0.45) { Haptics.tap(); inviteMenu = inv }
                    }
                } header: {
                    Text("Invitations")
                } footer: {
                    Text("Swipe or press and hold an invitation to resend it, copy its link, or revoke it. Links last 7 days.")
                }
            }
        }
        .settingsPage("Members")
        .tkConfirm(isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), title: "Remove \(removing?.name ?? "")?",
                   message: "They lose access to every board here. You can invite them back.", confirmTitle: "Remove", destructive: true) {
            guard let p = removing else { return }
            run {
                try await account.removeMember(p.id)
                AppState.shared.toast = ToastMessage(text: "\(p.name) removed")
            }
        }
        .tkSheet(item: $roleFor, title: { "\($0.name)'s role" }) { p in
            VStack(spacing: 0) {
                ForEach(["admin", "member", "guest"], id: \.self) { r in
                    TKMenuRow(title: RoleTag.label(r), detail: r == "admin" ? "Manages members and workspace settings" : r == "guest" ? "Only sees the boards they're added to" : "Sees shared boards and makes their own",
                              checked: account.role(of: p.id) == r) {
                        roleFor = nil
                        run { try await account.setRole(p.id, r) }
                    }
                }
                if canRemove(p) {
                    TKMenuRow(icon: "trash", title: "Remove from workspace", danger: true) {
                        roleFor = nil
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { removing = p }
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 16)
        }
        .tkSheet(item: $inviteMenu, title: { $0.email }) { inv in
            VStack(spacing: 0) {
                if let link = account.inviteLink(inv) {
                    TKMenuRow(icon: "link", title: "Copy invite link") {
                        inviteMenu = nil
                        Clipboard.copy(link)
                        AppState.shared.toast = ToastMessage(text: "Invite link copied", icon: "link")
                    }
                }
                TKMenuRow(icon: "mail", title: "Resend email") { inviteMenu = nil; run { try await account.resend(inv) } }
                TKMenuRow(icon: "x", title: "Revoke", danger: true) { inviteMenu = nil; run { try await account.revoke(inv) } }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 16)
        }
        .tkPageCover(isPresented: $inviting) { InviteSheet() }
        .errorAlert($error)
        .task {
            await account.load()
        }
        .refreshable { await account.load() }
    }

    /// The role as a tag; managers tap it to change the role (or remove the person) in a sheet.
    @ViewBuilder
    private func roleControl(_ p: AccountStore.Profile) -> some View {
        let role = account.role(of: p.id)
        if account.canManage && role != "owner" && p.id != account.me?.id {
            Button { roleFor = p } label: {
                HStack(spacing: 3) {
                    RoleTag(role: role)
                    TKIcon("chevron-down", size: 13).foregroundStyle(TK.ink3)
                }
                .frame(minHeight: 36)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(p.name)'s role: \(RoleTag.label(role))")
        } else {
            RoleTag(role: role)
        }
    }

    private func canRemove(_ p: AccountStore.Profile) -> Bool {
        account.canManage && p.id != account.me?.id && account.role(of: p.id) != "owner"
    }

    private func inviteStatus(_ inv: AccountStore.Invitation) -> String {
        if inv.emailStatus == "failed" { return "The email didn't send. Resend it or share the link." }
        guard let exp = inv.expiresAt else { return "Invited" }
        let date = Date(ms: exp)
        return date < Date() ? "Expired" : "Expires \(date.formatted(.relative(presentation: .named)))"
    }

    private func run(_ work: @escaping () async throws -> Void) {
        Task {
            do { try await work() } catch { self.error = errorText(error) }
        }
    }
}

private struct InviteSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var emails = ""
    @State private var role = "member"
    @State private var working = false
    @State private var error: String?
    @FocusState private var focused: Bool

    private var parsed: [String] {
        emails.split { ", \n;".contains($0) }.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            .filter { $0.contains("@") && $0.contains(".") }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("name@company.com", text: $emails, axis: .vertical)
                        .lineLimit(2...6)
                        .keyboard(.email)
                        .noAutocapitalization()
                        .autocorrectionDisabled()
                        .textContentType(.emailAddress)
                        .focused($focused)
                        .onAppear { focused = true }
                } header: {
                    Text("Email addresses")
                } footer: {
                    Text("Separate several with commas. Each person gets an email with a link that lasts 7 days.")
                }
                Section {
                    WebPicker("Role", selection: $role) {
                        Text("Member").tag("member")
                        Text("Admin").tag("admin")
                        Text("Guest").tag("guest")
                    }
                } footer: {
                    Text(role == "admin" ? "Admins manage members and workspace settings." : role == "guest" ? "Guests only see the boards they're added to." : "Members can see shared boards and make their own.")
                }
            }
            .settingsPage("Invite people")
            .settingsActions {
                SettingsAction(.cancellationAction) { Button("Cancel") { dismiss() } }
                SettingsAction(.confirmationAction) {
                    if working { TKSpinner().foregroundStyle(TK.ink3) } else {
                        Button("Send") {
                            let list = parsed
                            working = true
                            Task {
                                defer { working = false }
                                do {
                                    try await AccountStore.shared.invite(list, role: role)
                                    AppState.shared.toast = ToastMessage(text: list.count == 1 ? "Invitation sent to \(list[0])" : "\(list.count) invitations sent", icon: "paperplane.fill")
                                    dismiss()
                                } catch { self.error = errorText(error) }
                            }
                        }
                        .disabled(parsed.isEmpty)
                    }
                }
            }
            .errorAlert($error)
        }
    }
}
