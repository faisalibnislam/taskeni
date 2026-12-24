import SwiftUI
import TaskeniKit

/// Members (generated/ScrMembers.jsx + `teamVM`): people and their roles, invitations, workload.
struct MembersScreen: View {
    enum Sheet: Identifiable { case invite, title(String), picture(String)
        var id: String { switch self { case .invite: "i"; case .title(let u): "t" + u; case .picture(let u): "p" + u } }
    }

    @Environment(Engine.self) private var engine
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts
    @Environment(\.pageWidth) private var width
    @State private var sheet: Sheet?
    @State private var ask: SettingsAsk?

    /// The web hides or wraps some columns under 640.
    private var narrow: Bool { width <= 640 }

    var body: some View {
        let s = engine.state
        let manages = Engine.canManageWorkspace(s)
        let invites = Engine.workspaceInvitations(s)
        Page {
            WrapPair(basis: 220, gap: 16, lineGap: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Members").tkFont(PageTitle.type(width)).foregroundStyle(TK.textPrimary).accessibilityAddTraits(.isHeader)
                    Text(Engine.membersSubtitle(s)).tkFont(.bodySm).foregroundStyle(TK.textSecondary)
                }
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                if manages { TKButton("Invite people", icon: "plus", variant: .primary) { sheet = .invite } }
            }
            .padding(.bottom, 20)
            card { ForEach(s.workspace?.strings("memberIds") ?? [], id: \.self) { id in if let u = s.users[id] { member(id, u, s, manages) } } }
                .padding(.bottom, 28)
            Text("INVITATIONS").tkFont(.section).foregroundStyle(TK.textPrimary).padding(.bottom, 12)
                .accessibilityLabel(Text("Invitations")).accessibilityAddTraits(.isHeader)
            if invites.isEmpty {
                Text("No invitations yet. Invite people by email and they show here until they join.").tkFont(.bodySm).foregroundStyle(TK.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(21).frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(TK.borderDefault, style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
            } else {
                card { ForEach(invites, id: \.id) { invitation($0, s, manages) } }
            }
            WorkloadSection().padding(.top, 28)
        }
        .sampleTheme(engine)
        .settingsAsk($ask)
        .sheet(item: $sheet) { which in
            switch which {
            case .invite: InviteDialog()
            case .title(let id): JobTitleDialog(person: id)
            case .picture(let id): PictureDialog(subject: .user(id))
            }
        }
    }

    @Environment(\.dynamicTypeSize) private var textSize

    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(spacing: 0) { content() }.clipShape(.rect(cornerRadius: 7)).tkCard(radius: 7, shadow: .xs)
    }

    // MARK: people

    private func member(_ id: String, _ u: Doc, _ s: AppState, _ manages: Bool) -> some View {
        let role = s.workspace?.doc("roles").str(id) ?? "member"
        let editable = manages && role != "owner" && id != s.userId
        // Large text: the role goes under the name.
        let row = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        return row {
            HStack(spacing: 12) {
                TKAvatar(name: u.string("name"), src: u.str("avatar"), color: u.str("color"), size: .md).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(u.string("name")).tkFont(TKType.bodySm.with(weight: .medium), line: 1.3).foregroundStyle(TK.textPrimary)
                    Text(u.string("email")).tkFont(.meta).foregroundStyle(TK.textTertiary)
                }
                .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
            if !narrow {
                Text(u.str("title").flatMap { $0.isEmpty ? nil : $0 } ?? "—").tkFont(.meta).foregroundStyle(TK.textTertiary).lineLimit(1).frame(width: 120, alignment: .leading)
            }
            HStack(spacing: 12) {
                if editable { rolePicker(id, u, role) } else {
                    TKTag(text: Engine.roleLabel(role), tone: Engine.roleTone(role), size: .sm).frame(width: narrow ? nil : 140, alignment: .leading)
                }
                Menu { actions(id, u, role, s, manages) } label: {
                    TKIcon("ellipsis", size: 14).foregroundStyle(TK.textTertiary).frame(width: 28, height: 28).contentShape(.rect)
                }
                .tkHitSlop().accessibilityLabel(Text("Actions for \(u.string("name"))"))
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12).frame(minHeight: 59)
        .background(TK.surfaceDefault)
        .overlay(alignment: .bottom) { SettingsLine() }
        .contextMenu {
            Button("Copy email address", systemImage: "doc.on.doc") { toasts.copy(u.string("email"), "Email address copied") }
            Divider()
            actions(id, u, role, s, manages)
        }
    }

    private func rolePicker(_ id: String, _ u: Doc, _ role: String) -> some View {
        Menu {
            Picker("Role", selection: Binding(get: { role }, set: { v in if v != role { engine.setRole(id, v, toasts: toasts) } })) {
                Text("Admin").tag("admin"); Text("Member").tag("member"); Text("Guest").tag("guest")
            }
        } label: {
            SettingsSelectShell(text: Engine.roleLabel(role), hugs: narrow).frame(width: narrow ? nil : 140)
        }
        .tkHitSlop()
        .accessibilityLabel(Text("Role of \(u.string("name"))")).accessibilityValue(Text(Engine.roleLabel(role)))
    }

    @ViewBuilder private func actions(_ id: String, _ u: Doc, _ role: String, _ s: AppState, _ manages: Bool) -> some View {
        let me = id == s.userId
        let hasPhoto = !(u.string("avatar").isEmpty)
        Button("View their tasks", systemImage: "checkmark.circle") { router.searchText = u.string("name"); router.go(.search) }
        Button("Edit job title", systemImage: "pencil") { sheet = .title(id) }.disabled(!manages && !me)
        Button(hasPhoto ? "Change profile picture" : "Add a profile picture", systemImage: "person.crop.circle") { sheet = .picture(id) }.disabled(!manages && !me)
        Divider()
        Button(me ? "Leave workspace" : "Remove from workspace", systemImage: "trash", role: .destructive) { remove(id, u, me: me) }
            .disabled(role == "owner" || (!manages && !me))
    }

    private func remove(_ id: String, _ u: Doc, me: Bool) {
        let ws = engine.state.workspace ?? [:]
        ask = SettingsAsk(title: me ? "Leave this workspace?" : "Remove \(u.string("name"))?",
                          message: me ? "You lose access to every board in \(ws.string("name"))." : "They lose access to every board in \(ws.string("name")).",
                          action: me ? "Leave workspace" : "Remove member") {
            if me {
                let next = engine.leaveWorkspace(ws.id)
                router.open(path: next == nil ? "/settings/my-account" : "/home")
                toasts.push(Toast(title: "You left " + ws.string("name")))
            } else {
                engine.removeMember(id)
                toasts.push(Toast(title: u.string("name") + " removed"))
            }
            return nil
        }
    }

    // MARK: invitations

    private func invitation(_ i: Doc, _ s: AppState, _ manages: Bool) -> some View {
        let status = i.string("status")
        let role = i.str("boardId").map { "Guest · " + (s.boards[$0]?.string("name") ?? "a board") } ?? Engine.roleLabel(i.string("role"))
        let tone = ["pending": "amber", "accepted": "teal", "expired": "gray"][status] ?? "danger"
        let tag = TKTag(text: Engine.roleLabel(status), tone: tone, size: .sm, dot: true)
        let expiry = Engine.invitationExpiry(i)
        return Group {
            if narrow {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        TKIcon("user", size: 16).foregroundStyle(TK.textTertiary)
                        Text(i.string("email")).tkFont(.bodySm).foregroundStyle(TK.textPrimary).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                        Text(role).tkFont(.meta).foregroundStyle(TK.textTertiary).lineLimit(1)
                    }
                    HStack(spacing: 12) {
                        tag
                        // The web leaves the date out here; an email that didn't arrive still has to show.
                        if i.str("emailStatus") == "failed" && status == "pending" { SettingsMeta("Email not delivered", color: TK.textDanger) }
                    }
                    if manages && ["pending", "expired", "revoked"].contains(status) { buttons(i, status).frame(maxWidth: .infinity, alignment: .trailing) }
                }
            } else {
                HStack(spacing: 12) {
                    TKIcon("user", size: 16).foregroundStyle(TK.textTertiary)
                    Text(i.string("email")).tkFont(.bodySm).foregroundStyle(TK.textPrimary).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    Text(role).tkFont(.meta).foregroundStyle(TK.textTertiary).lineLimit(2).frame(width: 80, alignment: .leading)
                    tag.frame(width: 104, alignment: .leading)
                    Text(expiry).tkFont(.meta).foregroundStyle(TK.textTertiary).frame(width: 170, alignment: .leading)
                    if manages { buttons(i, status) }
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(TK.surfaceDefault)
        .overlay(alignment: .bottom) { SettingsLine() }
        .accessibilityElement(children: .contain)
        .contextMenu {
            if status == "pending" && manages, let link = link(i) { Button("Copy invite link", systemImage: "link") { toasts.copy(link, "Invite link copied") } }
            Button("Copy email address", systemImage: "doc.on.doc") { toasts.copy(i.string("email"), "Email address copied") }
            if status == "pending" && manages {
                Divider()
                Button("Revoke invitation", systemImage: "xmark", role: .destructive) { revoke(i.id) }
            }
        }
    }

    private func buttons(_ i: Doc, _ status: String) -> some View {
        HStack(spacing: 8) {
            if status == "expired" || status == "revoked" {
                TKButton("Resend", variant: .subtle, size: .sm) {
                    engine.resendInvitation(i.id)
                    toasts.push(Toast(tone: .success, title: "Invitation resent"))
                }
            }
            if status == "pending" {
                TKButton("Revoke", variant: .subtle, size: .sm) { revoke(i.id) }
                // The server makes the link; a brand-new invitation has it a moment later.
                let link = link(i)
                TKButton("Copy invite link", icon: "link", size: .sm) { if let link { toasts.copy(link, "Invite link copied") } }.disabled(link == nil)
            }
        }
    }

    private func link(_ i: Doc) -> String? {
        i.str("token").flatMap { $0.isEmpty ? nil : model.server.appURL(path: "/invite/" + $0).absoluteString }
    }

    private func revoke(_ id: String) {
        engine.revokeInvitation(id)
        toasts.push(Toast(title: "Invitation revoked"))
    }
}

/// Invite people (controller.jsx `openInvite`): addresses and a role.
struct InviteDialog: View {
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var role = "member"
    @State private var error: String?

    var body: some View {
        TKDialog("Invite people", description: "Each gets an email invite.", large: true) {
            VStack(alignment: .leading, spacing: 16) {
                if let error { TKErrorState(title: "Check the addresses", description: error) }
                TKTextArea("Email addresses", placeholder: "one@company.com\ntwo@company.com", text: $text, rows: 3, hint: "One per line.")
                    .keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .onChange(of: text) { error = nil }
                LabeledSelect(label: "Role", options: [("member", "Member"), ("admin", "Admin")], selection: $role)
            }
        } footer: {
            TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }
            TKButton("Send invitations", variant: .primary, fullWidth: true) {
                let (emails, bad) = Engine.parseEmails(text)
                guard !emails.isEmpty, bad.isEmpty else { error = bad.isEmpty ? "Add at least one email address." : bad.joined(separator: ", "); return }
                engine.invite(emails, role: role)
                toasts.push(Toast(tone: .success, title: "\(emails.count) invitation\(emails.count == 1 ? "" : "s") sent"))
                dismiss()
            }
        }
    }
}

/// `openJobTitle`.
private struct JobTitleDialog: View {
    let person: String
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""

    var body: some View {
        let u = engine.state.users[person] ?? [:]
        TKDialog(person == engine.state.userId ? "Your job title" : u.string("name") + "'s job title") {
            TKInput("Job title", placeholder: "Design lead", text: $text, size: .md, onSubmit: save)
        } footer: {
            TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }
            TKButton("Save title", variant: .primary, fullWidth: true, action: save)
        }
        .onAppear { text = u.string("title") }
    }

    private func save() {
        engine.setJobTitle(person, text)
        toasts.push(Toast(tone: .success, title: "Job title saved"))
        dismiss()
    }
}
