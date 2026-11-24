import SwiftUI
import TaskeniKit

/// Members: who sees the board, the people on it with their roles, pending guest invitations, and
/// adding people from the workspace or inviting a guest by email (the web's Board members).
struct BoardMembersPage: View {
    let boardId: String
    @State private var email = ""
    @State private var removing: AccountStore.Profile?
    @State private var error: String?

    private var model: BoardSettingsModel { .shared }

    var body: some View {
        if let b = model.board(boardId) {
            let canManage = model.canManagePeople(b)
            let on = b.memberIds.compactMap { model.person($0) }
            let others = model.members.filter { !b.memberIds.contains($0.id) && model.role(of: $0.id) != "guest" && $0.deleted != true }
            let invites = model.invitations(for: boardId)
            BoardSettingsForm {
                if !model.isGuest {
                    Section {
                        Picker("Who Can Open It", selection: Binding(get: { b.visibility }, set: { v in
                            boardSettingsRun($error) {
                                try await model.update(boardId, ["visibility": .string(v)])
                                AppState.shared.toast = ToastMessage(text: v == "private" ? String(localized: "Board is private") : String(localized: "Board is visible to the workspace"))
                            }
                        })) {
                            Text("Everyone in the workspace").tag("workspace")
                            Text("Only the people on this board").tag("private")
                        }
                        .pickerStyle(.radioGroup)
                        .accessibilityIdentifier("boardsettings.members.visibility")
                    } footer: {
                        Text(b.isPrivate ? "This board is private. Only the people on it, plus owners and admins, can open its tasks."
                                         : "Everyone in the workspace can open this board. People on it get notified about its tasks.")
                    }
                }

                Section {
                    if on.isEmpty { BoardSettingsNote(String(localized: "No one yet.")) }
                    ForEach(on) { p in
                        BoardPersonRow(person: p, badges: badges(p, b)) {
                            if canManage && p.id != b.creatorId {
                                Button("Remove") { removing = p }
                                    .buttonStyle(.borderless)
                                    .accessibilityLabel("Remove \(p.name)")
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text("On This Board")
                        Spacer()
                        Text("\(on.count)").monospacedDigit().foregroundStyle(Palette.secondary)
                    }
                }

                if !invites.isEmpty {
                    Section("Invited") {
                        ForEach(invites) { i in
                            HStack(spacing: 10) {
                                Avatar(name: i.email, color: "gray", image: nil, size: 28)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(i.email).foregroundStyle(Palette.ink)
                                    Text(inviteMeta(i)).font(.subheadline).foregroundStyle(Palette.secondary)
                                }
                                Spacer()
                                if let token = i.token {
                                    Button("Copy Link") {
                                        Clipboard.copy(AppState.shared.server.appURL(path: "/invite/\(token)"))
                                        AppState.shared.toast = ToastMessage(text: String(localized: "Invite link copied"), icon: "link")
                                    }
                                    .buttonStyle(.borderless)
                                }
                                if model.canManageWorkspace {
                                    Button("Revoke") {
                                        boardSettingsRun($error) { try await model.apply([.put("invitations", i.id, ["status": "revoked"])], board: nil) }
                                    }
                                    .buttonStyle(.borderless)
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }

                if canManage {
                    Section {
                        Picker("Add from Workspace", selection: Binding(get: { "" }, set: { id in add(id, to: b) })) {
                            Text(others.isEmpty ? "Everyone is on this board" : "Choose a person…").tag("")
                            if !others.isEmpty { Divider() }
                            ForEach(others) { Text($0.name).tag($0.id) }
                        }
                        .disabled(others.isEmpty)
                        .accessibilityIdentifier("boardsettings.members.add")
                        if model.canManageWorkspace {
                            HStack {
                                TextField("Invite a guest", text: $email, prompt: Text("Invite a guest: name@company.com"))
                                    .labelsHidden()
                                    .multilineTextAlignment(.leading)
                                    .textFieldStyle(.roundedBorder)
                                    .textContentType(.emailAddress)
                                    .onSubmit { invite(b) }
                                    .accessibilityIdentifier("boardsettings.members.email")
                                Button("Invite Guest") { invite(b) }
                                    .disabled(!Self.isEmail(email))
                            }
                        }
                    } header: {
                        Text("Add People")
                    } footer: {
                        Text(model.canManageWorkspace ? "Guests see only the boards they're added to. They get an email with a link that works for a week."
                                                      : "Owners and admins can invite guests from outside the workspace.")
                    }
                }
            }
            .debugModal(delay: 2) { if $0 == "bs.memberRemove" { removing = b.memberIds.compactMap { model.person($0) }.last } }
            .confirmationDialog(String(localized: "Remove \(removing?.name ?? "") from \(b.name)?"), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                                presenting: removing) { p in
                Button("Remove", role: .destructive) { remove(p, from: b) }
            } message: { _ in
                Text(b.isPrivate ? "They can't open this private board any more." : "They stop getting notified about its tasks.")
            }
            .boardSettingsError($error)
        }
    }

    private func badges(_ p: AccountStore.Profile, _ b: BoardRecord) -> [(String, String)] {
        var out: [(String, String)] = []
        switch model.role(of: p.id) {
        case "owner": out.append((String(localized: "Owner"), "teal"))
        case "admin": out.append((String(localized: "Admin"), "lavender"))
        case "guest": out.append((String(localized: "Guest"), "blue"))
        default: break
        }
        if p.id == b.creatorId { out.append((String(localized: "Creator"), "gray")) }
        return out
    }

    private func inviteMeta(_ i: BoardInvite) -> String {
        guard let e = i.expiresAt else { return String(localized: "Guest") }
        return String(localized: "Guest · expires \(Date(ms: e).formatted(date: .abbreviated, time: .omitted))")
    }

    static func isEmail(_ s: String) -> Bool {
        s.trimmingCharacters(in: .whitespaces).range(of: #"^[^\s@]+@[^\s@]+\.[^\s@]+$"#, options: .regularExpression) != nil
    }

    private func add(_ id: String, to b: BoardRecord) {
        guard !id.isEmpty, !b.memberIds.contains(id) else { return }
        let name = model.personName(id) ?? ""
        boardSettingsRun($error) {
            try await model.update(b.id, ["memberIds": .array((b.memberIds + [id]).map { .string($0) })])
            AppState.shared.toast = ToastMessage(text: String(localized: "\(name) added to \(b.name)"), icon: "users")
        }
    }

    private func remove(_ p: AccountStore.Profile, from b: BoardRecord) {
        let next = b.memberIds.filter { $0 != p.id }
        if b.isPrivate && next.isEmpty {
            AppState.shared.toast = ToastMessage(text: String(localized: "A private board needs at least one person."), isError: true)
            return
        }
        boardSettingsRun($error) {
            try await model.update(b.id, ["memberIds": .array(next.map { .string($0) })])
            AppState.shared.toast = ToastMessage(text: String(localized: "\(p.name) removed from \(b.name)"), icon: "users")
        }
    }

    private func invite(_ b: BoardRecord) {
        let e = email.trimmingCharacters(in: .whitespaces).lowercased()
        guard Self.isEmail(e) else { return }
        if let u = model.members.first(where: { $0.email?.lowercased() == e }) {
            email = ""
            add(u.id, to: b)
            return
        }
        if model.invitations(for: b.id).contains(where: { $0.email == e }) {
            AppState.shared.toast = ToastMessage(text: String(localized: "\(e) is already invited"))
            return
        }
        email = ""
        boardSettingsRun($error) {
            try await model.apply([.put("invitations", AccountStore.uid("inv"), [
                "wsId": .string(b.wsId), "boardId": .string(b.id), "email": .string(e), "role": "guest", "status": "pending",
                "expiresAt": .number(Date().ms + 7 * 86_400_000),
            ])], board: nil)
            AppState.shared.toast = ToastMessage(text: String(localized: "Invitation sent to \(e)"), icon: "mail")
        }
    }
}

/// A person: avatar, name, title and email, badges, and trailing actions.
struct BoardPersonRow<Actions: View>: View {
    let person: AccountStore.Profile
    var badges: [(String, String)] = []
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(spacing: 10) {
            Avatar(name: person.name, color: person.color ?? "gray", image: person.avatar, size: 28)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(person.name).foregroundStyle(Palette.ink)
                    ForEach(badges, id: \.0) { BoardSettingsTag(text: $0.0, tone: $0.1) }
                }
                if let line = [person.title, person.email].compactMap({ $0 }).filter({ !$0.isEmpty }).joined(separator: " · ").nilIfEmpty {
                    Text(line).font(.subheadline).foregroundStyle(Palette.secondary)
                }
            }
            Spacer(minLength: 8)
            actions
        }
        .accessibilityElement(children: .combine)
    }
}

fileprivate extension String {
    /// nil for an empty string.
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
