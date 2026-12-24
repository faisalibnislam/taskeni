import SwiftUI
import TaskeniKit

/// The words of the automation rules (Automations.jsx).
enum BoardRules {
    static let triggers: [(value: String, label: String)] = [
        ("moved_to_list", "A task moves to a list"), ("created_in_list", "A task is created in a list"), ("label_added", "A label is added"),
        ("completed", "A task is completed"), ("checklist_completed", "Its checklist is finished"), ("due_passed", "The due date passes"),
        ("idle_in_list", "A task sits in a list for a while"),
    ]
    static let actions: [(value: String, label: String)] = [
        ("assign", "Assign"), ("unassign", "Unassign"), ("add_label", "Add label"), ("remove_label", "Remove label"), ("set_priority", "Set priority"),
        ("set_due", "Set due date"), ("move_to_list", "Move to list"), ("mark_done", "Mark done"), ("comment", "Post a comment"), ("notify", "Notify"),
    ]
    static let priorities: [(value: String, label: String)] = [("urgent", "Urgent"), ("high", "High"), ("medium", "Medium"), ("low", "Low"), ("none", "None")]

    /// "When a task moves to Review: assign Jonas, set due in 2 days."
    static func describe(_ rule: Doc, _ board: Doc, _ s: AppState) -> String {
        let list = { (id: String?) in id.flatMap { s.lists[$0]?.str("name") } ?? "a list" }
        let label = { (id: String?) in board.docs("labels").first { $0.id == id }?.str("name") ?? "a label" }
        let person = { (id: String?) in id.flatMap { s.users[$0]?.str("name") } ?? "someone" }
        let t = rule.doc("trigger"), days = t.int("days") ?? 0
        let when = switch t.string("type") {
        case "moved_to_list": "moves to " + list(t.str("listId"))
        case "created_in_list": "is created in " + list(t.str("listId"))
        case "label_added": "gets " + label(t.str("labelId"))
        case "completed": "is completed"
        case "checklist_completed": "finishes its checklist"
        case "due_passed": "passes its due date"
        case "idle_in_list": "sits in \(list(t.str("listId"))) for " + boardPlural(days, "day")
        default: "…"
        }
        let what = rule.docs("actions").map { a -> String in
            switch a.string("type") {
            case "assign": return "assign " + person(a.str("userId"))
            case "unassign": return "unassign " + person(a.str("userId"))
            case "add_label": return "add " + label(a.str("labelId"))
            case "remove_label": return "remove " + label(a.str("labelId"))
            case "set_priority": return "set priority " + a.string("priority", "high")
            case "set_due": let d = a.int("days") ?? 2; return d == 0 ? "set due today" : "set due in \(d) days"
            case "move_to_list": return "move to " + list(a.str("listId"))
            case "mark_done": return "mark it done"
            case "comment": return "comment “\(a.string("text").prefix(30))”"
            case "notify": let who = a.string("who", "assignees"); return "notify " + (["assignees", "followers", "creator"].contains(who) ? who : person(who))
            default: return a.string("type")
            }
        }
        return "When a task \(when): \(what.joined(separator: ", "))."
    }

    /// Ready-made rules that fit the board's lists and labels.
    static func recipes(_ board: Doc, _ s: AppState) -> [Doc] {
        let lists = board.strings("listOrder").compactMap { s.lists[$0] }.filter { !$0.bool("archived") }, labels = board.docs("labels")
        func find(_ words: [String]) -> Doc? { lists.first { l in words.contains { l.string("name").lowercased().contains($0) } } }
        let second = lists.count > 1 ? lists[1] : lists.first
        let review = JSONValue.from((find(["review", "qa", "check"]) ?? second)?.id), doing = JSONValue.from((find(["progress", "doing", "active"]) ?? second)?.id)
        let bug = labels.first { l in ["bug", "issue", "defect"].contains { l.string("name").lowercased().contains($0) } }
        let me = JSONValue.string(s.userId)
        var out: [Doc] = [["name": "Review handoff", "trigger": ["type": "moved_to_list", "listId": review], "actions": [["type": "assign", "userId": me], ["type": "set_due", "days": 2]]]]
        if let l = labels.first {
            out.append(["name": "Triage new tasks", "trigger": ["type": "created_in_list", "listId": .from(lists.first?.id)],
                        "actions": [["type": "add_label", "labelId": .string(l.id)], ["type": "notify", "who": me]]])
        }
        out.append(["name": "Nudge stalled reviews", "trigger": ["type": "idle_in_list", "listId": review, "days": 3],
                    "actions": [["type": "notify", "who": "assignees", "text": "has waited in review for 3 days"]]])
        out.append(["name": "Escalate overdue work", "trigger": ["type": "due_passed"],
                    "actions": [["type": "set_priority", "priority": "urgent"], ["type": "notify", "who": "assignees", "text": "is overdue"]]])
        out.append(["name": "Checklist done → review", "trigger": ["type": "checklist_completed"], "actions": [["type": "move_to_list", "listId": review]]])
        if let bug { out.append(["name": "Bugs are high priority", "trigger": ["type": "label_added", "labelId": .string(bug.id)], "actions": [["type": "set_priority", "priority": "high"]]]) }
        out.append(["name": "Tell the requester it’s done", "trigger": ["type": "completed"], "actions": [["type": "notify", "who": "creator", "text": "finished the task you created"]]])
        out.append(["name": "Start work → assign me", "trigger": ["type": "moved_to_list", "listId": doing], "actions": [["type": "assign", "userId": me]]])
        return Array(out.prefix(6))
    }
}

/// Automations (Automations.jsx): simple rules that run on the server after a change.
struct BoardAutomationsDialog: View {
    let board: Doc
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(\.pageWidth) private var width
    @State private var editing: Doc?

    var body: some View {
        TKDialog(editing.map { $0.id.isEmpty ? "New rule" : "Edit rule" } ?? "Automations · " + board.string("name"),
                 description: editing == nil ? "Rules run right after a change, and every run is logged in the task’s activity." : nil, large: true) {
            if let editing { BoardRuleEditor(board: board, rule: editing) { self.editing = nil } } else { list }
        }
    }

    private var list: some View {
        let s = engine.state
        return VStack(alignment: .leading, spacing: 16) {
            BoardServerQuery(name: "automations:list", args: ["boardId": .string(board.id)], demo: .array([])) { rules in
                if rules.array.isEmpty {
                    Text("No rules yet. Start from a recipe or write your own.").tkFont(.bodySm).foregroundStyle(TK.textSecondary)
                } else {
                    VStack(spacing: 0) {
                        ForEach(rules.array.map(\.object), id: \.id) { r in row(r, s, first: r.id == rules.array.first?["id"].string) }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("RECIPES").tkFont(.eyebrow).foregroundStyle(TK.textTertiary).accessibilityLabel(Text("Recipes")).accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 8, alignment: .top)], spacing: 8) {
                    ForEach(BoardRules.recipes(board, s), id: \.["name"]) { r in
                        Button { var r = r; r["enabled"] = true; editing = r } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(r.string("name")).tkFont(TKType.bodySm.with(weight: .medium)).foregroundStyle(TK.textPrimary)
                                Text(BoardRules.describe(r, board, s)).tkFont(.meta).foregroundStyle(TK.textSecondary)
                            }
                            .multilineTextAlignment(.leading).padding(12).frame(maxWidth: .infinity, alignment: .leading)
                            .background(TK.surfaceDefault, in: .rect(cornerRadius: 5))
                            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderSubtle, lineWidth: 1))
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            TKButton("New rule", icon: "plus", variant: .primary) {
                editing = ["name": "", "enabled": true, "trigger": ["type": "moved_to_list", "listId": .from(board.strings("listOrder").first)],
                           "actions": [["type": "assign", "userId": .string(s.userId)]]]
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private func row(_ r: Doc, _ s: AppState, first: Bool) -> some View {
        let runs = r.int("runs") ?? 0
        let status = r.str("lastError").map { "Last run failed: " + $0 } ?? "Ran " + boardPlural(runs, "time") + (r.num("lastRunAt").map { " · last " + boardRelDate($0) } ?? "")
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(r.string("name")).tkFont(TKType.bodySm.with(weight: .medium)).foregroundStyle(TK.textPrimary)
                Text(BoardRules.describe(r, board, s)).tkFont(.meta).foregroundStyle(TK.textSecondary)
                Text(status).tkFont(.meta).foregroundStyle(r.str("lastError") == nil ? TK.textTertiary : TK.textDanger)
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                TKSwitch(label: r.bool("enabled") ? "On" : "Off", isOn: Binding(get: { r.bool("enabled") }, set: { on in
                    run { try await engine.mutation("automations:setEnabled", ["id": .string(r.id), "enabled": .bool(on)]) }
                }))
                .accessibilityLabel(Text(r.string("name")))
                Spacer(minLength: 0)
                TKButton("Edit", size: .sm) { editing = r }
                TKIconButton("trash", label: "Delete " + r.string("name"), size: .sm) {
                    run("Rule deleted") { try await engine.mutation("automations:remove", ["id": .string(r.id)]) }
                }
            }
        }
        .padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { if !first { Rectangle().fill(TK.borderSubtle).frame(height: 1) } }
    }

    private func run(_ done: String? = nil, _ work: @escaping () async throws -> Void) {
        Task { if await boardServer(toasts, failed: "Couldn’t update the rule", work), let done { toasts.push(Toast(tone: .success, title: done)) } }
    }
}

private struct BoardRuleEditor: View {
    let board: Doc
    @State var rule: Doc
    let done: () -> Void
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @State private var busy = false

    init(board: Doc, rule: Doc, done: @escaping () -> Void) { self.board = board; _rule = State(initialValue: rule); self.done = done }

    var body: some View {
        let s = engine.state, t = rule.doc("trigger"), type = t.string("type"), acts = rule.docs("actions")
        let lists = board.strings("listOrder").compactMap { s.lists[$0] }.filter { !$0.bool("archived") }.map { (value: $0.id, label: $0.string("name")) }
        let labels = board.docs("labels").map { (value: $0.id, label: $0.string("name")) }
        let people = (s.workspaces[board.string("wsId")]?.strings("memberIds") ?? []).compactMap { id in s.users[id].map { (value: id, label: $0.string("name")) } }
        VStack(alignment: .leading, spacing: 16) {
            TKInput("Rule name", placeholder: "Review handoff", text: Binding(get: { rule.string("name") }, set: { rule["name"] = .string($0) }), size: .md)
            BoardField("When", width: 260) {
                TKSelect(options: BoardRules.triggers, selection: Binding(get: { type }, set: { v in
                    rule["trigger"] = v == "idle_in_list" ? ["type": .string(v), "listId": t["listId"] ?? .from(board.strings("listOrder").first), "days": t["days"] ?? 3] : ["type": .string(v)]
                }))
            }
            if ["moved_to_list", "created_in_list", "idle_in_list"].contains(type) { choice("List", lists, t.string("listId")) { set(trigger: "listId", .string($0)) } }
            if type == "idle_in_list" { number("Days", t.int("days") ?? 3) { set(trigger: "days", .num($0)) } }
            if type == "label_added" { choice("Label", labels, t.string("labelId")) { set(trigger: "labelId", .string($0)) } }
            ForEach(acts.indices, id: \.self) { i in
                let a = acts[i]
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .bottom, spacing: 12) {
                        BoardField(i == 0 ? "Then" : "And") { TKSelect(options: BoardRules.actions, selection: Binding(get: { a.string("type") }, set: { replace(i, ["type": .string($0)]) })) }
                        if acts.count > 1 {
                            TKIconButton("x", label: "Remove this action", size: .sm) { rule["actions"] = .docs(acts.enumerated().filter { $0.offset != i }.map(\.element)) }.padding(.bottom, 4)
                        }
                    }
                    switch a.string("type") {
                    case "assign", "unassign": choice("Person", people, a.string("userId")) { set(i, "userId", .string($0)) }
                    case "add_label", "remove_label": choice("Label", labels, a.string("labelId")) { set(i, "labelId", .string($0)) }
                    case "set_priority": choice("Priority", BoardRules.priorities, a.string("priority", "high")) { set(i, "priority", .string($0)) }
                    case "set_due": number("Days from now", a.int("days") ?? 2) { set(i, "days", .num($0)) }
                    case "move_to_list": choice("List", lists, a.string("listId")) { set(i, "listId", .string($0)) }
                    case "comment": TKInput("Comment", placeholder: "Ready for review", text: Binding(get: { a.string("text") }, set: { set(i, "text", .string($0)) }), size: .md)
                    case "notify": choice("Who", [("assignees", "Assignees"), ("followers", "Followers"), ("creator", "Whoever created it")] + people, a.string("who", "assignees")) { set(i, "who", .string($0)) }
                    default: EmptyView()
                    }
                }
                .padding(12)
                .background(TK.surfaceSubtle, in: .rect(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderSubtle, lineWidth: 1))
            }
            if acts.count < 3 {
                TKButton("Add an action", icon: "plus", variant: .subtle, size: .sm) { rule["actions"] = .docs(acts + [["type": "assign", "userId": .string(s.userId)]]) }
            }
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                TKButton("Cancel", variant: .subtle, action: done)
                TKButton(busy ? "Saving…" : "Save rule", variant: .primary, loading: busy, action: save)
            }
        }
    }

    private func choice(_ label: String, _ options: [(value: String, label: String)], _ value: String, _ set: @escaping (String) -> Void) -> some View {
        BoardField(label, width: 260) { TKSelect(options: options, selection: Binding(get: { value }, set: set), placeholder: "Select") }
    }

    private func number(_ label: String, _ value: Int, _ set: @escaping (Int) -> Void) -> some View {
        TKInput(label, placeholder: "3", text: Binding(get: { value == 0 ? "" : "\(value)" }, set: { set(min(365, Int($0.filter(\.isNumber)) ?? 0)) }), size: .md).keyboardType(.numberPad)
    }

    private func set(trigger k: String, _ v: JSONValue) { var t = rule.doc("trigger"); t[k] = v; rule["trigger"] = .object(t) }
    private func set(_ i: Int, _ k: String, _ v: JSONValue) { var a = rule.docs("actions"); a[i][k] = v; rule["actions"] = .docs(a) }
    private func replace(_ i: Int, _ d: Doc) { var a = rule.docs("actions"); a[i] = d; rule["actions"] = .docs(a) }

    private func save() {
        if engine.isDemo { toasts.push(Toast(title: "This is a sample workspace", description: "Sign in to save rules on your own boards.")); return }
        // What the pickers show counts as chosen, even when it was never touched.
        let actions = rule.docs("actions").map { a -> Doc in
            var a = a
            switch a.string("type") {
            case "set_priority": a["priority"] = .string(a.string("priority", "high"))
            case "set_due": a["days"] = .num(a.int("days") ?? 2)
            case "notify": a["who"] = .string(a.string("who", "assignees"))
            default: break
            }
            return a
        }
        var args: [String: JSONValue] = ["boardId": .string(board.id), "name": .string(rule.string("name").isEmpty ? "Untitled rule" : rule.string("name")),
                                         "enabled": .bool(rule["enabled"]?.bool ?? true), "trigger": rule["trigger"] ?? .null, "actions": .docs(actions)]
        if !rule.id.isEmpty { args["id"] = .string(rule.id) }
        busy = true
        Task {
            let ok = await boardServer(toasts, failed: "Couldn't save the rule") { try await engine.mutation("automations:save", args) }
            busy = false
            if ok { toasts.push(Toast(tone: .success, title: "Rule saved")); done() }
        }
    }
}
