import SwiftUI
import TaskeniKit

/// Workspace › Members: everyone with their role, invitations waiting, and inviting more people.
/// Owners and admins change roles, remove people and manage invitations.
struct WorkspaceMembersPage: View {
    private var account: AccountStore { AccountStore.shared }
    @Environment(Router.self) private var router
    @State private var inviting = false
    @State private var confirm: SettingsConfirm?
    @State private var error: String?

    private var pending: [AccountStore.Invitation] {
        account.invitations.filter { $0.status == "pending" }.sorted { ($0.sentAt ?? 0) > ($1.sentAt ?? 0) }
    }

    var body: some View {
        Form {
            Section {
                ForEach(account.members) { memberRow($0) }
            } header: {
                HStack {
                    let n = account.members.count
                    Text("\(n) \(n == 1 ? "Member" : "Members")")
                    Spacer()
                    if account.canManage {
                        Button { inviting = true } label: { Label("Invite People…", lucide: "user-plus") }
                            .controlSize(.small)
                            .help("Invite people by email")
                            .accessibilityIdentifier("workspace.members.invite")
                    }
                }
            }

            if account.canManage {
                Section {
                    if pending.isEmpty {
                        Text("No invitations waiting.").foregroundStyle(Palette.secondary)
                    }
                    ForEach(pending) { invitationRow($0) }
                } header: {
                    Text("Invitations")
                } footer: {
                    Text("Links last 7 days. Right-click an invitation to copy its link.").foregroundStyle(Palette.secondary)
                }
            }

            Section {
                LabeledContent {
                    Button("Open Workload") { router.go(.workload) }
                        .accessibilityIdentifier("workspace.members.workload")
                } label: {
                    SettingsTwoLine(String(localized: "Workload"), detail: String(localized: "Who has what on their plate this week and the next five, by person."))
                }
            }
        }
        .workspacePage()
        .task { await SettingsLoader.load() }
        .sheet(isPresented: $inviting) { WorkspaceInviteSheet() }
        .settingsConfirm($confirm)
        .settingsError($error)
    }

    // MARK: members

    private func canChange(_ p: AccountStore.Profile) -> Bool {
        account.canManage && account.role(of: p.id) != "owner" && p.id != account.me?.id
    }

    private func memberRow(_ p: AccountStore.Profile) -> some View {
        let role = account.role(of: p.id)
        let isMe = p.id == account.me?.id
        let detail = [p.title, p.email].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        return HStack(spacing: 10) {
            Avatar(name: p.name, color: p.color, image: p.avatar, size: 28)
            SettingsTwoLine(isMe ? String(localized: "\(p.name) (you)") : p.name, detail: detail)
                .frame(maxWidth: .infinity, alignment: .leading)
            if canChange(p) {
                Picker("Role", selection: Binding(get: { role }, set: { setRole(p, $0) })) {
                    ForEach(Self.roles, id: \.id) { r in Text(r.title).tag(r.id) }
                }
                .labelsHidden()
                .fixedSize()
                .help(Self.roles.first { $0.id == role }?.detail ?? "")
                .accessibilityLabel("\(p.name)'s role")
            } else {
                SettingsRoleTag(role: role)
            }
        }
        .contextMenu {
            if canChange(p) {
                Section("Role") {
                    ForEach(Self.roles, id: \.id) { r in
                        Toggle(r.title, isOn: Binding(get: { role == r.id }, set: { if $0 { setRole(p, r.id) } }))
                    }
                }
                Divider()
            }
            if let email = p.email {
                Button { Clipboard.copy(email); SettingsDemo.toast(String(localized: "Email copied")) } label: { Label("Copy Email", lucide: "copy") }
            }
            Button { router.openPerson(p.id) } label: { Label("Show in Team", lucide: "user") }
            if canChange(p) {
                Divider()
                Button(role: .destructive) { askRemove(p) } label: { Label("Remove from Workspace…", lucide: "user-minus") }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("workspace.member.\(p.id)")
    }

    private static let roles: [(id: String, title: String, detail: String)] = [
        ("admin", String(localized: "Admin"), String(localized: "Manages members and workspace settings")),
        ("member", String(localized: "Member"), String(localized: "Sees shared boards and makes their own")),
        ("guest", String(localized: "Guest"), String(localized: "Only sees the boards they're added to")),
    ]

    private func setRole(_ p: AccountStore.Profile, _ role: String) {
        guard role != account.role(of: p.id) else { return }
        Task { if let e = await SettingsDemo.attempt({ try await account.setRole(p.id, role) }) { error = e } }
    }

    private func askRemove(_ p: AccountStore.Profile) {
        confirm = SettingsConfirm(
            title: String(localized: "Remove \(p.name)?"),
            message: String(localized: "They lose access to every board here. You can invite them back."),
            action: String(localized: "Remove")) { _ in
                Task {
                    if let e = await SettingsDemo.attempt({ try await account.removeMember(p.id) }) { error = e }
                    else if !SettingsDemo.isOn { SettingsDemo.toast(String(localized: "\(p.name) removed")) }
                }
            }
    }

    // MARK: invitations

    private func status(_ inv: AccountStore.Invitation) -> (String, Bool) {
        if inv.emailStatus == "failed" { return (String(localized: "The email didn't send. Resend it or share the link."), true) }
        if let exp = inv.expiresAt {
            if exp < Date().ms { return (String(localized: "Expired"), false) }
            return (String(localized: "Expires \(Date(ms: exp).formatted(.relative(presentation: .named)))"), false)
        }
        return (String(localized: "Invited"), false)
    }

    private func invitationRow(_ inv: AccountStore.Invitation) -> some View {
        let (line, failed) = status(inv)
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(inv.email).foregroundStyle(Palette.ink)
                Text(line).font(.subheadline).foregroundStyle(failed ? Palette.danger : Palette.secondary)
            }
            Spacer(minLength: 8)
            SettingsRoleTag(role: inv.role)
            Menu {
                invitationActions(inv)
            } label: {
                Label("Actions", lucide: "ellipsis")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .labelStyle(.iconOnly)
            .fixedSize()
            .help("Resend, copy the link or revoke")
            .accessibilityLabel("Actions for the invitation to \(inv.email)")
        }
        .contextMenu { invitationActions(inv) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("workspace.invitation.\(inv.id)")
    }

    @ViewBuilder
    private func invitationActions(_ inv: AccountStore.Invitation) -> some View {
        if let url = account.inviteLink(inv) {
            Button { Clipboard.copy(url); SettingsDemo.toast(String(localized: "Invite link copied")) } label: { Label("Copy Invite Link", lucide: "link") }
            ShareLink(item: url) { Label("Share Invite Link…", lucide: "share-2") }
        }
        Button { resend(inv) } label: { Label("Resend Email", lucide: "send") }
        Divider()
        Button(role: .destructive) { revoke(inv) } label: { Label("Revoke Invitation", lucide: "x") }
    }

    private func resend(_ inv: AccountStore.Invitation) {
        Task {
            if let e = await SettingsDemo.attempt({ try await account.resend(inv) }) { error = e }
            else if !SettingsDemo.isOn { SettingsDemo.toast(String(localized: "Invitation sent again")) }
        }
    }

    private func revoke(_ inv: AccountStore.Invitation) {
        Task {
            if let e = await SettingsDemo.attempt({ try await account.revoke(inv) }) { error = e }
            else if !SettingsDemo.isOn { SettingsDemo.toast(String(localized: "Invitation revoked")) }
        }
    }
}

/// Invite people by email, as members, admins or guests.
struct WorkspaceInviteSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var role = "member"
    @State private var working = false
    @State private var error: String?
    @FocusState private var focused: Bool

    private var emails: [String] {
        text.split(whereSeparator: { ", \n;".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            .filter { $0.contains("@") && $0.contains(".") }
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("Emails", text: $text, prompt: Text(verbatim: "name@company.com, another@company.com"), axis: .vertical)
                        .textContentType(.emailAddress)
                        .autocorrectionDisabled()
                        .lineLimit(2...6)
                        .focused($focused)
                        .accessibilityIdentifier("workspace.invite.emails")
                    Picker("Invite As", selection: $role) {
                        Text("Member").tag("member")
                        Text("Admin").tag("admin")
                        Text("Guest").tag("guest")
                    }
                    .pickerStyle(.radioGroup)
                } header: {
                    Text("Invite People").font(.headline)
                } footer: {
                    Group {
                        switch role {
                        case "admin": Text("Admins manage members and workspace settings.")
                        case "guest": Text("Guests only see the boards they're added to.")
                        default: Text("Members can see shared boards and make their own.")
                        }
                    }
                    .foregroundStyle(Palette.secondary)
                }
            }
            .workspaceSheet(minHeight: 260)
            WorkspaceSheetButtons(confirm: emails.count > 1 ? String(localized: "Send \(emails.count) Invitations") : String(localized: "Send Invitation"),
                                  working: working, disabled: emails.isEmpty, cancel: { dismiss() }, run: send)
        }
        .onAppear { focused = true }
        .settingsError($error, title: String(localized: "Couldn't Send the Invitations"))
    }

    private func send() {
        let list = emails
        guard !list.isEmpty else { return }
        working = true
        Task {
            defer { working = false }
            if let e = await SettingsDemo.attempt({ try await AccountStore.shared.invite(list, role: role) }) {
                error = e
            } else {
                if !SettingsDemo.isOn {
                    SettingsDemo.toast(list.count == 1 ? String(localized: "Invitation sent to \(list[0])") : String(localized: "\(list.count) invitations sent"))
                }
                dismiss()
            }
        }
    }
}
