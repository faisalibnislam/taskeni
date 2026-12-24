import SwiftUI
import TaskeniKit

/// Board members (`openBoardMembers`): who's on it, invitations, and people to add.
struct BoardMembersDialog: View {
    let board: Doc
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @State private var email = ""
    @State private var error: String?

    var body: some View {
        let s = engine.state, ws = s.workspaces[board.string("wsId")] ?? [:], roles = ws.doc("roles"), me = s.userId
        let on = board.strings("memberIds").filter { s.users[$0] != nil }, role = T.roleOf(s, me)
        let canManage = role == "owner" || role == "admin" || board.str("creatorId") == me || on.contains(me)
        let pending = s.invitations.filter { $0.str("boardId") == board.id && $0.str("status") == "pending" }
        let others = ws.strings("memberIds").filter { !on.contains($0) && s.users[$0] != nil && roles.str($0) != "guest" }
        TKDialog("Board members", description: board.str("visibility") == "private" ? "This board is private. Only the people on it can open its tasks."
                 : "Everyone in the workspace can open this board. People on it get notified about its tasks.", large: true) {
            VStack(alignment: .leading, spacing: 20) {
                if canManage {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Invite by email").tkFont(.label).foregroundStyle(TK.textSecondary)
                        HStack(alignment: .top, spacing: 8) {
                            TKInput(nil, placeholder: "name@company.com", text: $email, kind: .email, size: .md, error: error, onSubmit: invite)
                            TKButton("Invite", variant: .primary, action: invite).frame(minHeight: 44)
                        }
                        Text("People outside the workspace join as guests and only see this board.").tkFont(.meta).foregroundStyle(TK.textTertiary)
                    }
                }
                BoardRowGroup(title: "On this board", rows: on.map { id in
                    let guest = roles.str(id) == "guest", creator = id == board.str("creatorId")
                    return row(id, badge: guest ? ("Guest", "blue") : creator ? ("Creator", "gray") : nil, action: canManage && !creator ? ("Remove", .subtle, { remove(id) }) : nil)
                }, empty: "No one yet.")
                if !pending.isEmpty {
                    BoardRowGroup(title: "Invited", rows: pending.map { i in
                        BoardRowGroup.Row(id: i.id, name: i.string("email"),
                                          meta: "Guest · expires " + T.fmtLong(T.toISO(Date(timeIntervalSince1970: (i.num("expiresAt") ?? 0) / 1000))),
                                          secondary: canManage ? ("Revoke", { revoke(i.id) }) : nil, action: ("Copy link", .secondary, { copyInvite(i) }))
                    })
                }
                if canManage {
                    BoardRowGroup(title: "Add from workspace", rows: others.map { id in row(id, badge: nil, action: ("Add", .secondary, { setMembers(on + [id]) })) },
                                  empty: "Everyone in the workspace is already on this board.")
                }
            }
        } footer: {
            TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }
            TKButton("Done", variant: .primary, fullWidth: true) { dismiss() }
        }
    }

    private func row(_ id: String, badge: (String, String)?, action: (String, TKButton.Variant, () -> Void)?) -> BoardRowGroup.Row {
        let u = engine.state.users[id] ?? [:], title = u.string("title")
        return .init(id: id, name: u.string("name"), meta: (title.isEmpty ? "" : title + " · ") + u.string("email"), avatar: u.str("avatar"), color: u.str("color"),
                     badge: badge.map { (text: $0.0, tone: $0.1) }, action: action.map { (label: $0.0, variant: $0.1, run: $0.2) })
    }

    private func setMembers(_ ids: [String]) { engine.patchBoard(board.id, ["memberIds": .strings(ids)]) }

    private func remove(_ id: String) {
        setMembers(board.strings("memberIds").filter { $0 != id })
        toasts.push(Toast(title: (engine.state.users[id]?.string("name") ?? "They") + " removed from " + board.string("name")))
    }

    private func revoke(_ id: String) {
        engine.edit { s in if let i = s.invitations.firstIndex(where: { $0.id == id }) { s.invitations[i]["status"] = "revoked" } }
    }

    private func copyInvite(_ i: Doc) {
        // The server makes the link's token; until it answers there is nothing to copy.
        guard let token = i.str("token"), !token.isEmpty else {
            toasts.push(Toast(title: "The link isn’t ready yet", description: "Try again in a moment, once the invitation has been sent."))
            return
        }
        UIPasteboard.general.string = ServerConfig.production.appURL(path: "/invite/" + token).absoluteString
        toasts.push(Toast(tone: .success, title: "Invite link copied"))
    }

    private func invite() {
        let s = engine.state, v = email.trimmingCharacters(in: .whitespaces).lowercased()
        guard v.wholeMatch(of: /[^\s@]+@[^\s@]+\.[^\s@]+/) != nil else { error = "Enter a valid email address"; return }
        error = nil
        let ws = s.workspaces[board.string("wsId")] ?? [:], name = board.string("name")
        if let u = s.users.values.first(where: { $0.string("email").lowercased() == v }), ws.strings("memberIds").contains(u.id) {
            if !board.strings("memberIds").contains(u.id) { setMembers(board.strings("memberIds") + [u.id]) }
            email = ""
            toasts.push(Toast(tone: .success, title: u.string("name") + " added to " + name))
            return
        }
        if s.invitations.contains(where: { $0.str("boardId") == board.id && $0.str("email") == v && $0.str("status") == "pending" }) {
            toasts.push(Toast(title: v + " is already invited"))
            return
        }
        engine.edit { s in
            s.invitations.append(["id": .string(UID.make("inv")), "status": "pending", "invitedBy": .string(s.userId), "sentAt": .nowMs, "expiresAt": .num(Clock.nowMs + 7 * 86_400_000),
                                  "wsId": .string(ws.id), "boardId": .string(board.id), "email": .string(v), "role": "guest"])
        }
        email = ""
        toasts.push(Toast(tone: .success, title: "Invitation sent to " + v))
    }
}

/// Board labels (`openLabelEditor`): names are drafts until Save.
struct BoardLabelsDialog: View {
    let board: Doc
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @State private var drafts: [String: String] = [:]
    @State private var new = ""

    var body: some View {
        let labels = board.docs("labels")
        let name = { (l: Doc) in drafts[l.id] ?? l.string("name") }
        let kept = labels.map { (id: $0.id, name: name($0)) }.filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
        let problem = { (l: Doc) -> String? in
            name(l).trimmingCharacters(in: .whitespaces) == l.string("name").trimmingCharacters(in: .whitespaces) ? nil : BoardLabels.problem(name(l), among: kept, selfId: l.id)
        }
        let newProblem = BoardLabels.problem(new, among: kept)
        let bad = newProblem != nil || labels.contains { problem($0) != nil }
        TKDialog("Board labels", description: "Clear a name to delete that label.") {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(Array(labels.enumerated()), id: \.element.id) { i, l in
                    TKInput("Label \(i + 1)", placeholder: l.string("name"), text: Binding(get: { name(l) }, set: { drafts[l.id] = $0 }), size: .md, error: problem(l))
                }
                TKInput("Add a label", placeholder: "Label name", text: $new, size: .md, error: newProblem) { if !bad { save(labels, name) } }
            }
        } footer: {
            TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }
            TKButton("Save labels", variant: .primary, fullWidth: true) { save(labels, name) }.disabled(bad)
        }
    }

    private func save(_ labels: [Doc], _ name: (Doc) -> String) {
        var next = labels.map { l -> Doc in var l = l; l["name"] = .string(name(l).trimmingCharacters(in: .whitespaces)); return l }
        let added = new.trimmingCharacters(in: .whitespaces)
        if !added.isEmpty { next.append(["id": .string(UID.make("lb")), "name": .string(added), "tone": .string(BoardLabels.nextTone(labels))]) }
        let gone = Set(next.filter { $0.string("name").isEmpty }.map(\.id))
        engine.edit { s in
            s.boards[board.id]?["labels"] = .docs(next.filter { !gone.contains($0.id) })
            if gone.isEmpty { return }
            for (id, t) in s.tasks where t.strings("labelIds").contains(where: gone.contains) {
                s.tasks[id]?["labelIds"] = .strings(t.strings("labelIds").filter { !gone.contains($0) })
            }
        }
        dismiss()
        toasts.push(Toast(tone: .success, title: "Labels saved"))
    }
}

/// Custom fields (`openCustomFields`).
struct BoardFieldsDialog: View {
    let board: Doc
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var type = "text"
    @State private var options = ""
    @State private var expr = ""
    @State private var error: (title: String, detail: String?)?

    static let types = [("text", "Text"), ("number", "Number"), ("select", "Dropdown"), ("date", "Date"), ("checkbox", "Checkbox"), ("url", "Link"), ("formula", "Formula")]

    var body: some View {
        let fields = board.docs("fields"), nums = fields.filter { ["number", "formula"].contains($0.string("type")) }
        let pro = BoardPlan(engine.state.workspaces[board.string("wsId")]).isPaid
        TKDialog("Custom fields", description: "Shown on every task and as Table columns.", large: true) {
            VStack(alignment: .leading, spacing: 16) {
                BoardRowGroup(title: "Fields", rows: fields.map { f in
                    let opts = f.strings("options")
                    let meta = (Self.types.first { $0.0 == f.str("type") }?.1 ?? "Text") + (f.str("type") == "formula" ? " · " + f.string("expr") : "") + (opts.isEmpty ? "" : " · " + opts.joined(separator: ", "))
                    return .init(id: f.id, name: f.string("name"), meta: meta, action: ("Remove", .subtle, { remove(f, fields) }))
                }, empty: "No custom fields yet.")
                TKInput("New field name", placeholder: type == "formula" ? "Cost" : "Story points", text: $name, size: .md)
                BoardField("Type", width: 260) { TKSelect(options: Self.types.map { ($0.0, $0.0 == "formula" && !pro ? "Formula (Pro)" : $0.1) }, selection: $type) }
                if type == "select" {
                    TKInput("Options", placeholder: "Small, Medium, Large", text: $options, size: .md, hint: "Separate options with commas.")
                }
                if type == "formula" {
                    if pro {
                        TKInput("Formula", placeholder: nums.count >= 2 ? "{\(nums[0].string("name"))} * {\(nums[1].string("name"))}" : "{Hours} * {Rate}", text: $expr, size: .md,
                                hint: nums.isEmpty ? "Add a Number field first, then use it here in braces, like {Hours} * 40."
                                    : "Use + − × ÷ and brackets with numbers and these fields: " + nums.map { "{\($0.string("name"))}" }.joined(separator: ", ") + ".")
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                    } else {
                        TKNote("Formula fields work out a number from other fields, such as {Hours} × {Rate}. They are part of the Pro and Business plans.")
                    }
                }
                if let error { TKErrorState(title: error.title, description: error.detail) }
            }
        } footer: {
            TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }
            TKButton("Add field", variant: .primary, fullWidth: true) { add(fields, pro: pro) }
        }
        .onChange(of: name) { error = nil }
        .onChange(of: type) { error = nil }
    }

    private func remove(_ f: Doc, _ fields: [Doc]) {
        let key = BoardFormula.key(f.string("name"))
        let users = fields.filter { x in
            guard x.str("type") == "formula", x.id != f.id, case .success(let p) = BoardFormula.parse(x.str("expr")) else { return false }
            return p.refs.contains { BoardFormula.key($0) == key }
        }
        if !users.isEmpty {
            error = (users.map { $0.string("name") }.joined(separator: ", ") + " uses " + f.string("name"), "Change or remove " + (users.count == 1 ? "that formula" : "those formulas") + " first.")
            return
        }
        error = nil
        engine.patchBoard(board.id, ["fields": .docs(fields.filter { $0.id != f.id })])
    }

    private func add(_ fields: [Doc], pro: Bool) {
        let n = name.trimmingCharacters(in: .whitespaces)
        if n.isEmpty { error = ("Name the field first", nil); return }
        if fields.contains(where: { BoardFormula.key($0.string("name")) == n.lowercased() }) { error = ("This board already has a field called " + n, nil); return }
        let opts = type == "select" ? options.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } : []
        if type == "select" && opts.isEmpty { error = ("Add at least one option", nil); return }
        var f: Doc = ["id": .string(UID.make("cf")), "name": .string(n), "type": .string(type), "options": .strings(opts)]
        if type == "formula" {
            if !pro { error = ("Formula fields are part of Pro", nil); return }
            f["expr"] = .string(expr.trimmingCharacters(in: .whitespaces))
            if let p = BoardFormula.problem(f, fields) { error = ("That formula doesn't work yet", p); return }
        }
        engine.patchBoard(board.id, ["fields": .docs(fields + [f])])
        name = ""; options = ""; expr = ""; error = nil
        toasts.push(Toast(tone: .success, title: n + " added"))
    }
}

/// Task templates (`openTemplates`).
struct BoardTemplatesDialog: View {
    let board: Doc
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let list = board.docs("templates")
        TKDialog("Task templates", description: "Save any task as a template from its menu.", large: true) {
            BoardRowGroup(title: "Templates", rows: list.map { t in
                let lists = t.docs("checklists").count, subs = t.strings("subtasks").count, est = t.num("estimate") ?? 0
                let meta = [lists > 0 ? "\(lists) checklists" : nil, subs > 0 ? "\(subs) subtasks" : nil, est > 0 ? BoardNumbers.minutes(est) + " estimate" : nil].compactMap { $0 }.joined(separator: " · ")
                return .init(id: t.id, name: t.string("name"), meta: meta.isEmpty ? "Title and description" : meta,
                             secondary: ("Remove", { engine.patchBoard(board.id, ["templates": .docs(list.filter { $0.id != t.id })]) }),
                             action: ("Use", .primary, { use(t) }))
            }, empty: "No templates yet. Open a task menu and choose Save as template.")
        } footer: {
            TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }
            TKButton("Done", variant: .primary, fullWidth: true) { dismiss() }
        }
    }

    private func use(_ t: Doc) {
        guard let id = engine.useTaskTemplate(t, board: board.id, toasts: toasts) else { return }
        dismiss()
        router.go(.task(id))
    }
}

/// Archived lists and tasks (`openArchived`).
struct BoardArchivedDialog: View {
    let board: Doc
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let s = engine.state
        let lists = s.lists.values.filter { $0.str("boardId") == board.id && $0.bool("archived") }.sorted { $0.string("name").localizedCompare($1.string("name")) == .orderedAscending }
        let tasks = s.tasks.values.filter { t in
            t.str("boardId") == board.id && t.bool("archived") && !(t.str("archivedWithList").flatMap { s.lists[$0] }?.bool("archived") ?? false)
        }.sorted { ($0.num("updatedAt") ?? 0) > ($1.num("updatedAt") ?? 0) }
        TKDialog("Archived items", description: "Restored tasks go back to their list.", large: true) {
            VStack(alignment: .leading, spacing: 20) {
                section("Lists", lists, empty: "No archived lists.") { l in
                    let n = s.tasks.values.count { $0.str("archivedWithList") == l.id && $0.bool("archived") }
                    return (l.string("name"), "\(n)" + (n == 1 ? " task comes back with it" : " tasks come back with it"))
                } restore: { l in
                    engine.restoreList(l.id)
                    toasts.push(Toast(tone: .success, title: l.string("name") + " restored"))
                }
                section("Tasks", tasks, empty: "No archived tasks.") { t in
                    (t.string("title"), "Returns to " + (Engine.returnList(s, t)?.string("name") ?? "the first list"))
                } restore: { t in
                    engine.restoreArchivedTask(t.id)
                    toasts.push(Toast(tone: .success, title: "Task restored"))
                }
            }
        } footer: {
            TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }
            TKButton("Done", variant: .primary, fullWidth: true) { dismiss() }
        }
    }

    private func section(_ title: String, _ rows: [Doc], empty: String, text: @escaping (Doc) -> (String, String), restore: @escaping (Doc) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title).tkFont(.label).foregroundStyle(TK.textSecondary).accessibilityAddTraits(.isHeader)
                Text("\(rows.count)").tkFont(.labelSm).foregroundStyle(TK.textTertiary)
            }
            if rows.isEmpty {
                Text(empty).tkFont(.bodySm).foregroundStyle(TK.textTertiary).padding(.horizontal, 16).padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading).background(TK.surfaceMuted, in: .rect(cornerRadius: 6))
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(rows, id: \.id) { r in
                        let (name, meta) = text(r)
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(name).tkFont(TKType.bodySm.with(weight: .medium)).foregroundStyle(TK.textPrimary)
                                Text(meta).tkFont(.meta).foregroundStyle(TK.textTertiary)
                            }
                            .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                            TKButton("Restore", icon: "arrow-up-right", size: .sm) { restore(r) }.fixedSize().accessibilityLabel(Text("Restore " + name))
                        }
                        .padding(12)
                        .overlay(alignment: .top) { if r.id != rows.first?.id { Rectangle().fill(TK.borderSubtle).frame(height: 1) } }
                    }
                }
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(TK.borderSubtle, lineWidth: 1))
            }
        }
    }
}
