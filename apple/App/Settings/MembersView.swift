import SwiftUI
import TaskeniKit

/// People in the workspace, their roles, and invitations.
struct MembersView: View {
    private var account: AccountStore { AccountStore.shared }
    @State private var inviting = false
    @State private var removing: AccountStore.Profile?
    @State private var error: String?

    private var pending: [AccountStore.Invitation] {
        account.invitations.filter { $0.status == "pending" }.sorted { ($0.sentAt ?? 0) > ($1.sentAt ?? 0) }
    }

    var body: some View {
        List {
            Section {
                ForEach(account.members) { p in
                    HStack(spacing: 12) {
                        Avatar(name: p.name, color: p.color ?? "gray", image: p.avatar, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                Text(p.name).foregroundStyle(Theme.ink)
                                if p.id == account.me?.id { Text("(you)").foregroundStyle(Theme.ink3) }
                            }
                            Text([p.title, p.email].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: " · "))
                                .font(.geist(.footnote)).foregroundStyle(Theme.ink3).lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        roleControl(p)
                    }
                    .swipeActions {
                        if canRemove(p) {
                            Button("Remove", role: .destructive) { removing = p }.tint(Theme.destructiveFill)
                        }
                    }
                    .contextMenu {
                        if canRemove(p) {
                            Button(role: .destructive) { removing = p } label: { Label("Remove from workspace", systemImage: "person.badge.minus") }
                        }
                    }
                }
            } header: {
                Text("\(account.members.count) \(account.members.count == 1 ? "member" : "members")")
            }
            Section {
                NavigationLink { WorkloadView() } label: { Label("Workload", systemImage: "chart.bar.doc.horizontal") }
            } footer: {
                Text("Who has what on their plate this week and the next five, by person.")
            }
            if account.canManage {
                Section {
                    if pending.isEmpty {
                        Text("No invitations waiting.").foregroundStyle(Theme.ink3)
                    }
                    ForEach(pending) { inv in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(inv.email).foregroundStyle(Theme.ink).lineLimit(1)
                                Spacer()
                                RoleTag(role: inv.role)
                            }
                            Text(inviteStatus(inv)).font(.geist(.footnote)).foregroundStyle(inv.emailStatus == "failed" ? Theme.danger : Theme.ink3)
                        }
                        .swipeActions {
                            Button("Revoke", role: .destructive) { run { try await account.revoke(inv) } }.tint(Theme.destructiveFill)
                            Button("Resend") { run { try await account.resend(inv) } }.tint(Theme.info)
                        }
                        .contextMenu {
                            if let link = account.inviteLink(inv) {
                                ShareLink(item: link) { Label("Share invite link", systemImage: "square.and.arrow.up") }
                                Button { Clipboard.copy(link); Haptics.success() } label: { Label("Copy invite link", systemImage: "link") }
                            }
                            Button { run { try await account.resend(inv) } } label: { Label("Resend email", systemImage: "envelope.arrow.triangle.branch") }
                            Button(role: .destructive) { run { try await account.revoke(inv) } } label: { Label("Revoke", systemImage: "xmark.circle") }
                        }
                    }
                } header: {
                    Text("Invitations")
                } footer: {
                    Text("Swipe or press and hold an invitation to resend it, share its link, or revoke it. Links last 7 days.")
                }
            }
        }
        .groupedList()
        .settingsPage("Members")
        .toolbar {
            if account.canManage {
                ToolbarItem(placement: .primaryAction) {
                    Button { inviting = true } label: { Label("Invite", systemImage: "person.badge.plus") }
                }
            }
        }
        .confirmationDialog("Remove \(removing?.name ?? "")?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible) {
            Button("Remove from workspace", role: .destructive) {
                guard let p = removing else { return }
                run {
                    try await account.removeMember(p.id)
                    AppState.shared.toast = ToastMessage(text: "\(p.name) removed")
                }
            }
        } message: {
            Text("They lose access to every board here. You can invite them back.")
        }
        .sheet(isPresented: $inviting) { InviteSheet() }
        .errorAlert($error)
        .task {
            await account.load()
        }
        .refreshable { await account.load() }
    }

    @ViewBuilder
    private func roleControl(_ p: AccountStore.Profile) -> some View {
        let role = account.role(of: p.id)
        if account.canManage && role != "owner" && p.id != account.me?.id {
            Menu {
                WebPicker("Role", selection: Binding(get: { role }, set: { next in run { try await account.setRole(p.id, next) } })) {
                    Text("Admin").tag("admin")
                    Text("Member").tag("member")
                    Text("Guest").tag("guest")
                }
            } label: {
                HStack(spacing: 3) {
                    RoleTag(role: role)
                    Image(systemName: "chevron.up.chevron.down").font(.geist(.caption2)).foregroundStyle(Theme.ink3)
                }
            }
            .plainMenu()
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
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if working { ProgressView() } else {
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
