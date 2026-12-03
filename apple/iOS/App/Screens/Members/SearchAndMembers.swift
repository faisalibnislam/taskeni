import SwiftUI
import TaskeniKit

/// Search (generated/ScrSearch.jsx + `findVM`): boards and tasks matching the words typed. Signed
/// in, the server's full-text search (`platform:search`) adds matches from comments and older tasks.
struct SearchScreen: View {
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(\.pageWidth) private var width
    @State private var q = ""
    @FocusState private var focused: Bool

    var body: some View {
        let s = engine.state
        let query = q.trimmingCharacters(in: .whitespaces).lowercased()
        let has = { (v: String?) in (v ?? "").lowercased().contains(query) }
        let boards = query.isEmpty ? [] : T.visibleBoards(s, s.userId).filter { !$0.bool("archived") && (has($0.str("name")) || has($0.str("description"))) }
        let tasks = query.isEmpty ? [] : T.visibleTasks(s, s.userId).filter { s.boards[$0.string("boardId")] != nil && (has($0.str("title")) || has($0.str("description")) || has($0.str("key"))) }
        Page {
            Text("Search").tkFont(PageTitle.type(width)).foregroundStyle(TK.textPrimary).padding(.bottom, 16)
            TKSearchField(placeholder: "Boards, tasks, or a key such as TSK-214", text: $q)
                .focused($focused)
                .padding(.bottom, 20)
            if query.isEmpty {
                TKEmptyState(icon: "search", title: "Search your workspace", description: "Type a board name, a task title, or a task key such as TSK-214.", big: true)
            } else if boards.isEmpty && tasks.isEmpty {
                TKEmptyState(icon: "search", title: "No results for “\(q)”",
                             description: "Nothing in the boards you can access matches. Private boards you are not a member of are never searched.", big: true)
            } else {
                VStack(alignment: .leading, spacing: 24) {
                    if !boards.isEmpty {
                        group("Boards", boards.count) {
                            ForEach(boards, id: \.id) { b in
                                resultRow(title: b.string("name"), context: b.string("description"), leading: AnyView(TKBoardIcon(board: b, size: .md))) {
                                    router.go(.board(b.id, view: nil))
                                }
                            }
                        }
                    }
                    if !tasks.isEmpty {
                        group("Tasks", tasks.count) {
                            ForEach(tasks.prefix(100), id: \.id) { t in
                                resultRow(title: t.string("title"),
                                          context: [t.string("key"), s.boards[t.string("boardId")]?.string("name") ?? "", s.lists[t.string("listId")]?.string("name") ?? ""].filter { !$0.isEmpty }.joined(separator: " · "),
                                          leading: AnyView(TKIcon(t.bool("done") ? "circle-check" : "list", size: 16).foregroundStyle(TK.textTertiary).frame(width: 24))) {
                                    router.go(.task(t.id))
                                }
                            }
                        }
                    }
                }
            }
        }
        .onAppear { focused = true }
    }

    private func group<C: View>(_ title: String, _ n: Int, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Text(title).tkFont(.label).foregroundStyle(TK.textSecondary)
                Text("\(n)").tkFont(.labelSm).foregroundStyle(TK.textTertiary)
            }
            VStack(spacing: 0) { content() }
                .background(TK.surfaceDefault, in: .rect(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(TK.borderSubtle, lineWidth: 1))
                .clipShape(.rect(cornerRadius: 7))
                .tkShadow(.xs)
        }
    }

    private func resultRow(title: String, context: String, leading: AnyView, open: @escaping () -> Void) -> some View {
        Button(action: open) {
            HStack(spacing: 12) {
                leading
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).tkFont(.bodySm).foregroundStyle(TK.textPrimary).lineLimit(1)
                    if !context.isEmpty { Text(context).tkFont(.meta).foregroundStyle(TK.textTertiary).lineLimit(1) }
                }
                Spacer(minLength: 0)
                TKIcon("chevron-right", size: 14).foregroundStyle(TK.textTertiary)
            }
            .padding(.horizontal, 12).frame(minHeight: 52)
            .overlay(alignment: .bottom) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// Members (generated/ScrMembers.jsx + `teamVM`): people with roles, and invitations.
struct MembersScreen: View {
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(\.pageWidth) private var width
    @State private var inviting = false
    @State private var removing: String?

    var body: some View {
        let s = engine.state
        let ws = s.workspace ?? [:]
        let myRole = T.roleOf(s, s.userId)
        let canAdmin = myRole == "owner" || myRole == "admin"
        let ids = ws.strings("memberIds")
        let invites = s.invitations.filter { $0.str("wsId") == ws.id && !$0.bool("mine") && ["pending", "expired"].contains($0.string("status")) }
        Page {
            FlowRow(spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Members").tkFont(PageTitle.type(width)).foregroundStyle(TK.textPrimary)
                    Text("\(ids.count) people · you are \(myRole == "owner" ? "the owner" : myRole == "admin" ? "an admin" : "a \(myRole)"). "
                         + (canAdmin ? "You can change roles and invite people." : "Only owners and admins can change roles."))
                        .tkFont(.bodySm).foregroundStyle(TK.textSecondary)
                }
                .frame(width: width < TKSize.compactMax ? width - 2 * TKSpace.pagePadX(width: width) : nil, alignment: .leading)
                if canAdmin { TKButton("Invite people", icon: "user-plus", variant: .primary) { inviting = true } }
            }
            .padding(.bottom, 20)

            VStack(spacing: 0) {
                ForEach(ids, id: \.self) { id in
                    if let u = s.users[id] { memberRow(id, u, role: ws.doc("roles").str(id) ?? "member", canAdmin: canAdmin, me: s.userId) }
                }
            }
            .background(TK.surfaceDefault, in: .rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(TK.borderSubtle, lineWidth: 1))
            .clipShape(.rect(cornerRadius: 8))
            .tkShadow(.xs)

            if !invites.isEmpty {
                Text("INVITATIONS").tkFont(.section).foregroundStyle(TK.textPrimary).padding(.top, 28).padding(.bottom, 12)
                VStack(spacing: 0) {
                    ForEach(invites, id: \.id) { inv in
                        HStack(spacing: 12) {
                            TKIcon("mail", size: 16).foregroundStyle(TK.textTertiary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(inv.string("email")).tkFont(.bodySm).foregroundStyle(TK.textPrimary).lineLimit(1)
                                Text(inv.string("role").capitalized + " · " + inv.string("status").capitalized).tkFont(.meta).foregroundStyle(TK.textTertiary)
                            }
                            Spacer(minLength: 0)
                            if canAdmin {
                                Menu {
                                    Button("Resend", systemImage: "arrow.clockwise") {
                                        engine.edit { st in
                                            if let i = st.invitations.firstIndex(where: { $0.id == inv.id }) {
                                                st.invitations[i]["sentAt"] = .nowMs; st.invitations[i]["status"] = "pending"
                                                st.invitations[i]["expiresAt"] = .number(Clock.nowMs + 7 * 86_400_000)
                                            }
                                        }
                                        toasts.push(Toast(tone: .success, title: "Invitation sent again"))
                                    }
                                    Button("Revoke", systemImage: "xmark", role: .destructive) {
                                        engine.edit { st in if let i = st.invitations.firstIndex(where: { $0.id == inv.id }) { st.invitations[i]["status"] = "revoked" } }
                                    }
                                } label: { TKIcon("ellipsis", size: 14).foregroundStyle(TK.textTertiary).frame(width: 28, height: 28) }
                                .tkHitSlop()
                            }
                        }
                        .padding(.horizontal, 16).frame(minHeight: 56)
                        .overlay(alignment: .bottom) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
                    }
                }
                .background(TK.surfaceDefault, in: .rect(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(TK.borderSubtle, lineWidth: 1))
                .clipShape(.rect(cornerRadius: 8))
            }
        }
        .sheet(isPresented: $inviting) { InviteSheet() }
        .alert("Remove this person?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) { if let id = removing { remove(id) } }
        } message: { Text("They lose access to every board in \(engine.state.workspace?.string("name") ?? "this workspace").") }
    }

    private func memberRow(_ id: String, _ u: Doc, role: String, canAdmin: Bool, me: String) -> some View {
        let editable = canAdmin && role != "owner" && id != me
        let tone = ["owner": "orange", "admin": "blue", "member": "gray", "guest": "green"][role] ?? "gray"
        return HStack(spacing: 12) {
            TKAvatar(name: u.string("name"), src: u.str("avatar"), color: u.str("color"), size: .lg)
            VStack(alignment: .leading, spacing: 2) {
                Text(u.string("name") + (id == me ? " (you)" : "")).font(.custom("Geist-Medium", size: 14, relativeTo: .body)).foregroundStyle(TK.textPrimary).lineLimit(1)
                Text([u.string("title"), u.string("email")].filter { !$0.isEmpty }.joined(separator: " · ")).tkFont(.meta).foregroundStyle(TK.textTertiary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if editable {
                Menu {
                    Picker("Role", selection: Binding(get: { role }, set: { setRole(id, $0, name: u.string("name")) })) {
                        Text("Admin").tag("admin"); Text("Member").tag("member"); Text("Guest").tag("guest")
                    }
                    Divider()
                    Button("Remove from workspace", systemImage: "trash", role: .destructive) { removing = id }
                } label: {
                    HStack(spacing: 4) { Text(role.capitalized); TKIcon("chevron-down", size: 12) }
                        .tkFont(.control(12)).foregroundStyle(TKTint.named(tone).fg)
                        .padding(.horizontal, 8).frame(height: 24)
                        .background(TKTint.named(tone).bg, in: .rect(cornerRadius: 4))
                }
                .tkHitSlop()
            } else {
                TKTag(text: role.capitalized, tone: tone, size: .sm)
            }
        }
        .padding(.horizontal, 16).frame(minHeight: 64)
        .overlay(alignment: .bottom) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
    }

    private func setRole(_ id: String, _ role: String, name: String) {
        engine.edit { s in
            guard let ws = s.currentWorkspaceId else { return }
            var roles = s.workspaces[ws]?.doc("roles") ?? [:]
            roles[id] = .string(role)
            s.workspaces[ws]?["roles"] = .object(roles)
        }
        toasts.push(Toast(tone: .success, title: name + " is now " + (role == "admin" ? "an admin" : role == "guest" ? "a guest" : "a member")))
    }

    private func remove(_ id: String) {
        engine.edit { s in
            guard let ws = s.currentWorkspaceId, var w = s.workspaces[ws] else { return }
            w["memberIds"] = .strings(w.strings("memberIds").filter { $0 != id })
            var roles = w.doc("roles"); roles[id] = nil; w["roles"] = .object(roles)
            s.workspaces[ws] = w
            for (bid, b) in s.boards where b.strings("memberIds").contains(id) { s.boards[bid]?["memberIds"] = .strings(b.strings("memberIds").filter { $0 != id }) }
            for (tid, t) in s.tasks where t.strings("assigneeIds").contains(id) { s.tasks[tid]?["assigneeIds"] = .strings(t.strings("assigneeIds").filter { $0 != id }) }
        }
        toasts.push(Toast(title: (engine.state.users[id]?.string("name") ?? "They") + " removed"))
    }
}

/// Invite people (controller.jsx `openInvite`): emails, one per line, and a role.
struct InviteSheet: View {
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @State private var emails = ""
    @State private var role = "member"
    @State private var error: String?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("Each gets an email invite.").tkFont(.bodySm).foregroundStyle(TK.textSecondary)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Email addresses").tkFont(.label).foregroundStyle(TK.textSecondary)
                    TextEditor(text: $emails).font(.custom("Geist-Regular", size: 15, relativeTo: .body))
                        .keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .frame(height: 120).padding(6)
                        .background(TK.surfaceDefault, in: .rect(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(error == nil ? TK.borderDefault : TK.borderDanger, lineWidth: 1))
                    Text(error ?? "One per line.").tkFont(.meta).foregroundStyle(error == nil ? TK.textTertiary : TK.textDanger)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Role").tkFont(.label).foregroundStyle(TK.textSecondary)
                    TKSelect(options: [("member", "Member"), ("admin", "Admin")], selection: $role)
                }
                Spacer()
            }
            .padding(20)
            .background(TK.surfacePage)
            .navigationTitle("Invite people").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Send invitations", action: send) }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func send() {
        let list = emails.split(whereSeparator: { "\n,;".contains($0) }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let bad = list.filter { $0.wholeMatch(of: AuthFlow.emailPattern) == nil }
        guard !list.isEmpty, bad.isEmpty else { error = bad.isEmpty ? "Add at least one email address." : "Check: " + bad.joined(separator: ", "); return }
        engine.edit { s in
            guard let ws = s.currentWorkspaceId else { return }
            for e in list {
                s.invitations.append(["id": .string(UID.make("inv")), "wsId": .string(ws), "email": .string(e.lowercased()), "role": .string(role),
                                      "status": "pending", "boardId": .null, "sentAt": .nowMs, "expiresAt": .number(Clock.nowMs + 7 * 86_400_000),
                                      "invitedBy": .string(s.userId)])
            }
        }
        toasts.push(Toast(tone: .success, title: "\(list.count) invitation\(list.count == 1 ? "" : "s") sent"))
        dismiss()
    }
}
