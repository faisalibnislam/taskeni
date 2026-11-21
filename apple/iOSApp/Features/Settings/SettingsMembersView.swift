import SwiftUI
import TaskeniKit

/// Settings › Members: everyone in the workspace with their role, invitations waiting, and
/// inviting more people. Owners and admins change roles, remove people and manage invitations.
struct SettingsMembersView: View {
    private var account: AccountStore { AccountStore.shared }
    @State private var inviting = false
    @State private var confirm: SettingsConfirm?
    @State private var error: String?
    @Environment(\.dynamicTypeSize) private var typeSize

    private var pending: [AccountStore.Invitation] {
        account.invitations.filter { $0.status == "pending" }.sorted { ($0.sentAt ?? 0) > ($1.sentAt ?? 0) }
    }

    var body: some View {
        List {
            if account.canManage {
                Section {
                    Button { inviting = true } label: { Label("Invite People", lucide: "user-plus") }
                        .accessibilityIdentifier("settings.members.invite")
                        .cellBackground()
                }
            }

            Section {
                ForEach(account.members) { p in memberRow(p).cellBackground() }
            } header: {
                let n = account.members.count
                Text("\(n) \(n == 1 ? "Member" : "Members")")
            }

            Section {
                Button {
                    AppState.shared.router.showSettings = false
                    AppState.shared.router.go(.team)
                } label: {
                    HStack {
                        Label("Workload", lucide: "gauge")
                        Spacer()
                        Image(lucide: "arrow-up-right", size: 16).foregroundStyle(Palette.tertiary)
                    }
                }
                .cellBackground()
            } footer: {
                Text("Who has what on their plate this week and the next five, by person. Opens Team.")
            }

            if account.canManage {
                Section {
                    if pending.isEmpty {
                        Text("No invitations waiting.").foregroundStyle(Palette.secondary).cellBackground()
                    }
                    ForEach(pending) { inv in invitationRow(inv).cellBackground() }
                } header: {
                    Text("Invitations")
                } footer: {
                    Text("Links last 7 days.")
                }
            }
        }
        .listStyle(.insetGrouped)
        .settingsPage(String(localized: "Members"))
        .task { await SettingsLoader.load() }
        .refreshable { await SettingsLoader.load(force: true) }
        .sheet(isPresented: $inviting) { SettingsInviteSheet() }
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
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            if !stacked { Avatar(name: p.name, color: p.color, image: p.avatar, size: 36) }
            SettingsTwoLine(isMe ? String(localized: "\(p.name) (you)") : p.name, detail: detail)
                .frame(maxWidth: .infinity, alignment: .leading)
            if canChange(p) {
                Menu {
                    Section("Role") {
                        ForEach(Self.roles, id: \.id) { r in
                            Button { setRole(p, r.id) } label: {
                                if r.id == role {
                                    Label { Text(r.title); Text(r.detail) } icon: { Image(lucide: "check") }
                                } else {
                                    Text(r.title)
                                    Text(r.detail)
                                }
                            }
                        }
                    }
                    Divider()
                    Button(role: .destructive) { askRemove(p) } label: { Label("Remove from Workspace", lucide: "x") }
                } label: {
                    HStack(spacing: 4) {
                        Text(SettingsRoleTag.label(role))
                        Image(lucide: "chevron-down", size: 14)
                    }
                    .font(.subheadline)
                    .frame(minHeight: Metrics.touch)
                    .fixedSize()
                }
                .accessibilityLabel("\(p.name)'s role: \(SettingsRoleTag.label(role))")
            } else {
                SettingsRoleTag(role: role)
            }
        }
        .accessibilityElement(children: .contain)
        .swipeActions(edge: .trailing) {
            if canChange(p) {
                Button(role: .destructive) { askRemove(p) } label: { Label("Remove", lucide: "x") }
            }
        }
        .accessibilityIdentifier("settings.member.\(p.id)")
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
        return HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(inv.email).foregroundStyle(Palette.ink)
                Text(line).font(.subheadline).foregroundStyle(failed ? Palette.danger : Palette.secondary)
            }
            Spacer(minLength: 8)
            SettingsRoleTag(role: inv.role)
        }
        .accessibilityElement(children: .combine)
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) { revoke(inv) } label: { Label("Revoke", lucide: "x") }
            Button { resend(inv) } label: { Label("Resend", lucide: "send") }.tint(Palette.swipeInfo)
        }
        .contextMenu {
            if let url = account.inviteLink(inv) {
                Button { Clipboard.copy(url); SettingsDemo.toast(String(localized: "Invite link copied")) } label: { Label("Copy Invite Link", lucide: "link") }
                ShareLink(item: url) { Label("Share Invite Link", lucide: "share-2") }
            }
            Button { resend(inv) } label: { Label("Resend Email", lucide: "send") }
            Button(role: .destructive) { revoke(inv) } label: { Label("Revoke", lucide: "x") }
        }
        .accessibilityAction(named: "Resend Email") { resend(inv) }
        .accessibilityAction(named: "Revoke") { revoke(inv) }
        .accessibilityAction(named: "Copy Invite Link") {
            if let url = account.inviteLink(inv) { Clipboard.copy(url); SettingsDemo.toast(String(localized: "Invite link copied")) }
        }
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
struct SettingsInviteSheet: View {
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
        NavigationStack {
            Form {
                Section {
                    TextField("Emails", text: $text, prompt: Text(verbatim: "name@company.com"), axis: .vertical)
                        .keyboardType(.emailAddress)
                        .textContentType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .lineLimit(2...6)
                        .focused($focused)
                        .accessibilityIdentifier("settings.invite.emails")
                } footer: {
                    Text("Separate several with commas.")
                }
                .cellBackground()
                Section {
                    Picker("Role", selection: $role) {
                        Text("Member").tag("member")
                        Text("Admin").tag("admin")
                        Text("Guest").tag("guest")
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: {
                    Text("Invite As")
                } footer: {
                    switch role {
                    case "admin": Text("Admins manage members and workspace settings.")
                    case "guest": Text("Guests only see the boards they're added to.")
                    default: Text("Members can see shared boards and make their own.")
                    }
                }
                .cellBackground()
            }
            .groupedPage()
            .navigationTitle("Invite People")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if working { ProgressView() } else {
                        Button("Send", role: .confirm) { send() }.disabled(emails.isEmpty)
                            .accessibilityIdentifier("settings.invite.send")
                    }
                }
            }
            .onAppear { focused = true }
            .settingsError($error, title: String(localized: "Couldn't Send the Invitations"))
        }
        .presentationDetents([.medium, .large])
    }

    private func send() {
        let list = emails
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
