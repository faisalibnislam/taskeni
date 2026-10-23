import SwiftUI
import TaskeniKit

/// What the board-level screens need to know about a board: its open lists in order, labels,
/// custom fields and the workspace's people (from app.workspaceCore, as the web app reads it).
struct BoardFacts {
    struct Item: Identifiable, Hashable {
        let id: String
        let name: String
    }

    var name = ""
    var lists: [Item] = []
    var labels: [Item] = []
    var fields: [Item] = []
    var isPrivate = false

    @MainActor
    static func load(_ boardId: String) async throws -> BoardFacts {
        guard let client = AppState.shared.session.convex(), let wsId = AccountStore.shared.wsId else { throw ConvexClient.Failure.signedOut }
        let core = try await client.query("app:workspaceCore", ["wsId": .string(wsId)])
        guard let board = core["boards"].array.first(where: { $0["id"].string == boardId }) else {
            throw ConvexClient.Failure.function("That board no longer exists.")
        }
        let open = Dictionary(uniqueKeysWithValues: core["lists"].array
            .filter { $0["boardId"].string == boardId && $0["archived"].bool != true }
            .compactMap { l in l["id"].string.map { ($0, l["name"].string ?? "List") } })
        var facts = BoardFacts()
        facts.name = board["name"].string ?? "Board"
        facts.isPrivate = board["visibility"].string == "private"
        facts.lists = board["listOrder"].array.compactMap(\.string).compactMap { id in open[id].map { Item(id: id, name: $0) } }
        facts.labels = board["labels"].array.compactMap { l in l["id"].string.map { Item(id: $0, name: l["name"].string ?? "Label") } }
        facts.fields = board["fields"].array.compactMap { f in f["id"].string.map { Item(id: $0, name: f["name"].string ?? "Field") } }
        return facts
    }

    func listName(_ id: String?) -> String { lists.first { $0.id == id }?.name ?? "a list" }
    func labelName(_ id: String?) -> String { labels.first { $0.id == id }?.name ?? "a label" }
}

/// Plan-limit errors read as a plain statement in the app (no upgrade prompts).
func planAwareError(_ error: Error, feature: String) -> String {
    let text = errorText(error)
    return text.contains("part of the Pro plan") ? "\(feature) aren't included in this workspace's plan." : text
}

// MARK: - rules

/// One automation rule: a trigger and up to three actions (convex/automations.ts).
struct AutomationRule: Identifiable, Equatable {
    struct Trigger: Equatable {
        var type = "moved_to_list"
        var listId: String?
        var labelId: String?
    }

    struct Action: Identifiable, Equatable {
        let id = UUID()
        var type = "assign"
        var userId: String?
        var labelId: String?
        var priority = "high"
        var days = 2
        var listId: String?
        var text = ""
        var who = "assignees"
    }

    var id: String?
    var name = ""
    var enabled = true
    var trigger = Trigger()
    var actions: [Action] = [Action()]
    var runs = 0
    var lastRunAt: Double?
    var lastError: String?

    static let triggers: [(value: String, label: String)] = [
        ("moved_to_list", "A task moves to a list"), ("created_in_list", "A task is created in a list"), ("label_added", "A label is added"),
        ("completed", "A task is completed"), ("checklist_completed", "Its checklist is finished"), ("due_passed", "The due date passes"),
    ]

    static let actionTypes: [(value: String, label: String)] = [
        ("assign", "Assign"), ("unassign", "Unassign"), ("add_label", "Add label"), ("remove_label", "Remove label"),
        ("set_priority", "Set priority"), ("set_due", "Set due date"), ("move_to_list", "Move to list"), ("mark_done", "Mark done"),
        ("comment", "Post a comment"), ("notify", "Notify"),
    ]

    init() {}

    init(_ v: JSONValue) {
        id = v["id"].string
        name = v["name"].string ?? ""
        enabled = v["enabled"].bool ?? true
        trigger = Trigger(type: v["trigger"]["type"].string ?? "moved_to_list", listId: v["trigger"]["listId"].string, labelId: v["trigger"]["labelId"].string)
        actions = v["actions"].array.map { a in
            var x = Action()
            x.type = a["type"].string ?? "assign"
            x.userId = a["userId"].string
            x.labelId = a["labelId"].string
            x.priority = a["priority"].string ?? "high"
            x.days = a["days"].int ?? 2
            x.listId = a["listId"].string
            x.text = a["text"].string ?? ""
            x.who = a["who"].string ?? "assignees"
            return x
        }
        if actions.isEmpty { actions = [Action()] }
        runs = v["runs"].int ?? 0
        lastRunAt = v["lastRunAt"].double
        lastError = v["lastError"].string
    }

    var triggerJSON: JSONValue {
        var o: [String: JSONValue] = ["type": .string(trigger.type)]
        if ["moved_to_list", "created_in_list"].contains(trigger.type) { o["listId"] = .from(trigger.listId) }
        if trigger.type == "label_added" { o["labelId"] = .from(trigger.labelId) }
        return .object(o)
    }

    var actionsJSON: JSONValue {
        .array(actions.map { a in
            var o: [String: JSONValue] = ["type": .string(a.type)]
            switch a.type {
            case "assign", "unassign": o["userId"] = .from(a.userId)
            case "add_label", "remove_label": o["labelId"] = .from(a.labelId)
            case "set_priority": o["priority"] = .string(a.priority)
            case "set_due": o["days"] = .number(Double(a.days))
            case "move_to_list": o["listId"] = .from(a.listId)
            case "comment": o["text"] = .string(a.text)
            case "notify":
                o["who"] = .string(a.who)
                if !a.text.isEmpty { o["text"] = .string(a.text) }
            default: break
            }
            return .object(o)
        })
    }

    /// "When a task moves to Review: assign Jonas, set due in 2 days." (as the web app writes it)
    @MainActor func describe(_ facts: BoardFacts) -> String {
        let person = { (id: String?) in AccountStore.shared.users[id ?? ""]?.name ?? "someone" }
        let when: String
        switch trigger.type {
        case "moved_to_list": when = "moves to " + facts.listName(trigger.listId)
        case "created_in_list": when = "is created in " + facts.listName(trigger.listId)
        case "label_added": when = "gets " + facts.labelName(trigger.labelId)
        case "completed": when = "is completed"
        case "checklist_completed": when = "finishes its checklist"
        case "due_passed": when = "passes its due date"
        default: when = "…"
        }
        let what = actions.map { a -> String in
            switch a.type {
            case "assign": return "assign " + person(a.userId)
            case "unassign": return "unassign " + person(a.userId)
            case "add_label": return "add " + facts.labelName(a.labelId)
            case "remove_label": return "remove " + facts.labelName(a.labelId)
            case "set_priority": return "set priority " + a.priority
            case "set_due": return a.days == 0 ? "set due today" : "set due in \(a.days) days"
            case "move_to_list": return "move to " + facts.listName(a.listId)
            case "mark_done": return "mark it done"
            case "comment": return "comment “" + String(a.text.prefix(30)) + "”"
            case "notify": return "notify " + (["assignees", "followers", "creator"].contains(a.who) ? a.who : person(a.who))
            default: return a.type
            }
        }.joined(separator: ", ")
        return "When a task \(when): \(what)."
    }

    /// Ready-made rules fitted to the board's lists and labels (the web app's recipes).
    static func recipes(_ facts: BoardFacts, me: String) -> [AutomationRule] {
        func find(_ pattern: String) -> String? { facts.lists.first { $0.name.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil }?.id }
        let second = facts.lists.count > 1 ? facts.lists[1].id : facts.lists.first?.id
        let review = find("review|qa|check") ?? second
        let doing = find("progress|doing|active") ?? second
        let bug = facts.labels.first { $0.name.range(of: "bug|issue|defect", options: [.regularExpression, .caseInsensitive]) != nil }
        func rule(_ name: String, _ t: Trigger, _ actions: [Action]) -> AutomationRule {
            var r = AutomationRule()
            r.name = name
            r.trigger = t
            r.actions = actions
            return r
        }
        func act(_ type: String, _ edit: (inout Action) -> Void = { _ in }) -> Action {
            var a = Action()
            a.type = type
            edit(&a)
            return a
        }
        var out: [AutomationRule] = [
            rule("Review handoff", Trigger(type: "moved_to_list", listId: review), [act("assign") { $0.userId = me }, act("set_due") { $0.days = 2 }]),
        ]
        if let first = facts.labels.first {
            out.append(rule("Triage new tasks", Trigger(type: "created_in_list", listId: facts.lists.first?.id),
                            [act("add_label") { $0.labelId = first.id }, act("notify") { $0.who = me }]))
        }
        out.append(rule("Escalate overdue work", Trigger(type: "due_passed"), [act("set_priority") { $0.priority = "urgent" }, act("notify") { $0.who = "assignees"; $0.text = "is overdue" }]))
        out.append(rule("Checklist done → review", Trigger(type: "checklist_completed"), [act("move_to_list") { $0.listId = review }]))
        if let bug { out.append(rule("Bugs are high priority", Trigger(type: "label_added", labelId: bug.id), [act("set_priority") { $0.priority = "high" }])) }
        out.append(rule("Tell the requester it’s done", Trigger(type: "completed"), [act("notify") { $0.who = "creator"; $0.text = "finished the task you created" }]))
        out.append(rule("Start work → assign me", Trigger(type: "moved_to_list", listId: doing), [act("assign") { $0.userId = me }]))
        return Array(out.prefix(6))
    }
}

/// Board → Automations: rules that run right after a change, each run logged in the task's activity.
struct BoardAutomationsView: View {
    let boardId: String
    @State private var facts = BoardFacts()
    @State private var rules: [AutomationRule]?
    @State private var editing: AutomationRule?
    @State private var error: String?

    private var me: String { AccountStore.shared.me?.id ?? "" }

    var body: some View {
        List {
            if let rules {
                Section {
                    if rules.isEmpty {
                        Text("No rules yet. Start from a recipe or write your own.").foregroundStyle(Theme.ink3)
                    }
                    ForEach(rules) { r in
                        Button { editing = r } label: { row(r) }
                            .buttonStyle(.plain)
                            .swipeActions {
                                Button("Delete", role: .destructive) { remove(r) }.tint(Theme.destructiveFill)
                            }
                            .contextMenu {
                                Button { editing = r } label: { Label("Edit", systemImage: "pencil") }
                                Button(role: .destructive) { remove(r) } label: { Label("Delete", systemImage: "trash") }
                            }
                    }
                } header: {
                    Text("Rules")
                } footer: {
                    Text("Rules run right after a change, and every run is logged in the task’s activity. They never set each other off.")
                }
                Section("Recipes") {
                    ForEach(AutomationRule.recipes(facts, me: me), id: \.name) { rc in
                        Button { editing = rc } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(rc.name).foregroundStyle(Theme.ink)
                                Text(rc.describe(facts)).font(.geist(.footnote)).foregroundStyle(Theme.ink2)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else {
                Section { ProgressView().frame(maxWidth: .infinity) }
            }
        }
        .groupedList()
        .settingsPage("Automations")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    var blank = AutomationRule()
                    blank.trigger.listId = facts.lists.first?.id
                    blank.actions[0].userId = me
                    editing = blank
                } label: { Label("New rule", systemImage: "plus") }
                .disabled(rules == nil)
            }
        }
        .sheet(item: Binding(get: { editing.map(EditingRule.init) }, set: { editing = $0?.rule })) { e in
            AutomationEditor(boardId: boardId, facts: facts, initial: e.rule) { Task { await load() } }
        }
        .errorAlert($error)
        .task { await load() }
        .refreshable { await load() }
    }

    private func row(_ r: AutomationRule) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(r.name).foregroundStyle(Theme.ink)
                Text(r.describe(facts)).font(.geist(.footnote)).foregroundStyle(Theme.ink2)
                Group {
                    if let err = r.lastError {
                        Text("Last run failed: " + err).foregroundStyle(Theme.danger)
                    } else {
                        Text("Ran \(r.runs) \(r.runs == 1 ? "time" : "times")" + (r.lastRunAt.map { " · last " + Date(ms: $0).formatted(.relative(presentation: .named)) } ?? ""))
                            .foregroundStyle(Theme.ink3)
                    }
                }
                .font(.geist(.caption))
            }
            Spacer(minLength: 8)
            Toggle(r.enabled ? "On" : "Off", isOn: Binding(get: { r.enabled }, set: { on in setEnabled(r, on) }))
                .labelsHidden()
                .tint(Theme.success)
                .accessibilityLabel("\(r.name) is \(r.enabled ? "on" : "off")")
        }
        .contentShape(Rectangle())
    }

    private func load() async {
        do {
            guard let client = AppState.shared.session.convex() else { throw ConvexClient.Failure.signedOut }
            facts = try await BoardFacts.load(boardId)
            rules = try await client.query("automations:list", ["boardId": .string(boardId)]).array.map(AutomationRule.init)
        } catch {
            if rules == nil { rules = [] }
            self.error = errorText(error)
        }
    }

    private func setEnabled(_ r: AutomationRule, _ on: Bool) {
        guard let id = r.id else { return }
        if let i = rules?.firstIndex(where: { $0.id == id }) { rules?[i].enabled = on }
        Task {
            do {
                try await AppState.shared.session.convex()?.mutation("automations:setEnabled", ["id": .string(id), "enabled": .bool(on)])
            } catch {
                if let i = rules?.firstIndex(where: { $0.id == id }) { rules?[i].enabled = !on }
                self.error = planAwareError(error, feature: "Automations")
            }
        }
    }

    private func remove(_ r: AutomationRule) {
        guard let id = r.id else { return }
        Task {
            do {
                try await AppState.shared.session.convex()?.mutation("automations:remove", ["id": .string(id)])
                AppState.shared.toast = ToastMessage(text: "Rule deleted")
                await load()
            } catch { self.error = errorText(error) }
        }
    }
}

private struct EditingRule: Identifiable {
    let rule: AutomationRule
    var id: String { rule.id ?? "new-" + rule.name }
}

/// New or edit rule: name, when, then (up to three actions).
private struct AutomationEditor: View {
    let boardId: String
    let facts: BoardFacts
    let onSaved: () -> Void
    @State private var rule: AutomationRule
    @State private var saving = false
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss

    init(boardId: String, facts: BoardFacts, initial: AutomationRule, onSaved: @escaping () -> Void) {
        self.boardId = boardId
        self.facts = facts
        self.onSaved = onSaved
        _rule = State(initialValue: initial)
    }

    private var people: [AccountStore.Profile] { AccountStore.shared.members }
    private var me: String { AccountStore.shared.me?.id ?? "" }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Rule name, e.g. Review handoff", text: $rule.name)
                }
                Section("When") {
                    WebPicker("Trigger", selection: $rule.trigger.type) {
                        ForEach(AutomationRule.triggers, id: \.value) { Text($0.label).tag($0.value) }
                    }
                    if ["moved_to_list", "created_in_list"].contains(rule.trigger.type) {
                        listPicker("List", $rule.trigger.listId)
                    }
                    if rule.trigger.type == "label_added" {
                        labelPicker("Label", $rule.trigger.labelId)
                    }
                }
                ForEach($rule.actions) { $a in
                    let index = rule.actions.firstIndex { $0.id == a.id } ?? 0
                    Section {
                        WebPicker("Action", selection: $a.type) {
                            ForEach(AutomationRule.actionTypes, id: \.value) { Text($0.label).tag($0.value) }
                        }
                        .onChange(of: a.type) { _, _ in fillDefaults(&a) }
                        parameter($a)
                        if rule.actions.count > 1 {
                            Button("Remove this action", role: .destructive) {
                                rule.actions.removeAll { $0.id == a.id }
                            }
                        }
                    } header: {
                        Text(index == 0 ? "Then" : "And")
                    }
                }
                if rule.actions.count < 3 {
                    Section {
                        Button {
                            var a = AutomationRule.Action()
                            a.userId = me
                            rule.actions.append(a)
                        } label: { Label("Add an action", systemImage: "plus") }
                    } footer: {
                        Text("A rule can do up to three things.")
                    }
                }
                Section {
                    Toggle("On", isOn: $rule.enabled).tint(Theme.success)
                }
            }
            .settingsPage(rule.id == nil ? "New rule" : "Edit rule")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if saving { ProgressView() } else { Button("Save", action: save) }
                }
            }
            .onAppear {
                if rule.trigger.listId == nil { rule.trigger.listId = facts.lists.first?.id }
                if rule.trigger.labelId == nil { rule.trigger.labelId = facts.labels.first?.id }
                for i in rule.actions.indices { fillDefaults(&rule.actions[i]) }
            }
            .errorAlert($error)
        }
    }

    /// A new action type starts with a sensible choice, so the rule is always valid to save.
    private func fillDefaults(_ a: inout AutomationRule.Action) {
        if a.userId == nil { a.userId = me }
        if a.labelId == nil { a.labelId = facts.labels.first?.id }
        if a.listId == nil { a.listId = facts.lists.first?.id }
    }

    @ViewBuilder
    private func parameter(_ a: Binding<AutomationRule.Action>) -> some View {
        switch a.wrappedValue.type {
        case "assign", "unassign":
            WebPicker("Person", selection: a.userId) {
                ForEach(people) { Text($0.name).tag(Optional($0.id)) }
            }
        case "add_label", "remove_label":
            labelPicker("Label", a.labelId)
        case "set_priority":
            WebPicker("Priority", selection: a.priority) {
                ForEach(Theme.priorities, id: \.value) { Text($0.label).tag($0.value) }
            }
        case "set_due":
            Stepper(a.wrappedValue.days == 0 ? "Due today" : "Due in \(a.wrappedValue.days) day\(a.wrappedValue.days == 1 ? "" : "s")", value: a.days, in: 0...365)
        case "move_to_list":
            listPicker("List", a.listId)
        case "comment":
            TextField("Comment, e.g. Ready for review", text: a.text, axis: .vertical).lineLimit(1...4)
        case "notify":
            WebPicker("Who", selection: a.who) {
                Text("Assignees").tag("assignees")
                Text("Followers").tag("followers")
                Text("Whoever created it").tag("creator")
                ForEach(people) { Text($0.name).tag($0.id) }
            }
            TextField("Message (optional)", text: a.text)
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private func listPicker(_ title: String, _ selection: Binding<String?>) -> some View {
        if facts.lists.isEmpty {
            Text("This board has no lists.").foregroundStyle(Theme.ink3)
        } else {
            WebPicker(title, selection: selection) {
                ForEach(facts.lists) { Text($0.name).tag(Optional($0.id)) }
            }
        }
    }

    @ViewBuilder
    private func labelPicker(_ title: String, _ selection: Binding<String?>) -> some View {
        if facts.labels.isEmpty {
            Text("This board has no labels yet. Add them in Board settings → Labels.").foregroundStyle(Theme.ink3)
        } else {
            WebPicker(title, selection: selection) {
                ForEach(facts.labels) { Text($0.name).tag(Optional($0.id)) }
            }
        }
    }

    private func save() {
        saving = true
        Task {
            defer { saving = false }
            do {
                guard let client = AppState.shared.session.convex() else { throw ConvexClient.Failure.signedOut }
                var args: [String: JSONValue] = [
                    "boardId": .string(boardId),
                    "name": .string(rule.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Untitled rule" : rule.name),
                    "enabled": .bool(rule.enabled), "trigger": rule.triggerJSON, "actions": rule.actionsJSON,
                ]
                if let id = rule.id { args["id"] = .string(id) }
                try await client.mutation("automations:save", args)
                AppState.shared.toast = ToastMessage(text: "Rule saved", icon: "checkmark.circle.fill")
                onSaved()
                dismiss()
            } catch { self.error = planAwareError(error, feature: "Automations") }
        }
    }
}
