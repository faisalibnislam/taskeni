import SwiftUI
import TaskeniKit

// MARK: - Model

/// One automation rule: a trigger and up to three actions (convex/automations.ts), as the web's
/// Automations.jsx edits it. Copied from the iPhone/iPad app and given the web's "a task sits in a
/// list for N days" trigger (`idle_in_list`) and the Nudge stalled reviews recipe.
struct BoardAutomationRule: Identifiable, Equatable {
    struct Trigger: Equatable {
        var type = "moved_to_list"
        var listId: String?
        var labelId: String?
        var days = 3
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

    static let maxActions = 3

    static let triggers: [(value: String, label: String)] = [
        ("moved_to_list", String(localized: "A task moves to a list")), ("created_in_list", String(localized: "A task is created in a list")),
        ("label_added", String(localized: "A label is added")), ("completed", String(localized: "A task is completed")),
        ("checklist_completed", String(localized: "Its checklist is finished")), ("due_passed", String(localized: "The due date passes")),
        ("idle_in_list", String(localized: "A task sits in a list for a while")),
    ]

    static let actionTypes: [(value: String, label: String)] = [
        ("assign", String(localized: "Assign")), ("unassign", String(localized: "Unassign")), ("add_label", String(localized: "Add Label")),
        ("remove_label", String(localized: "Remove Label")), ("set_priority", String(localized: "Set Priority")), ("set_due", String(localized: "Set Due Date")),
        ("move_to_list", String(localized: "Move to List")), ("mark_done", String(localized: "Mark as Done")), ("comment", String(localized: "Post a Comment")),
        ("notify", String(localized: "Notify")),
    ]

    static let listTriggers: Set<String> = ["moved_to_list", "created_in_list", "idle_in_list"]

    init() {}

    init(_ v: JSONValue) {
        id = v["id"].string
        name = v["name"].string ?? ""
        enabled = v["enabled"].bool ?? true
        let t = v["trigger"]
        trigger = Trigger(type: t["type"].string ?? "moved_to_list", listId: t["listId"].string, labelId: t["labelId"].string, days: t["days"].int ?? 3)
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

    private static func str(_ s: String?) -> JSONValue { s.map { .string($0) } ?? .null }

    var triggerJSON: JSONValue {
        var o: [String: JSONValue] = ["type": .string(trigger.type)]
        if Self.listTriggers.contains(trigger.type) { o["listId"] = Self.str(trigger.listId) }
        if trigger.type == "idle_in_list" { o["days"] = .number(Double(max(1, min(trigger.days, 365)))) }
        if trigger.type == "label_added" { o["labelId"] = Self.str(trigger.labelId) }
        return .object(o)
    }

    /// Only the fields each action type uses, as the server expects.
    var actionsJSON: JSONValue {
        .array(actions.map { a in
            var o: [String: JSONValue] = ["type": .string(a.type)]
            switch a.type {
            case "assign", "unassign": o["userId"] = Self.str(a.userId)
            case "add_label", "remove_label": o["labelId"] = Self.str(a.labelId)
            case "set_priority": o["priority"] = .string(a.priority)
            case "set_due": o["days"] = .number(Double(a.days))
            case "move_to_list": o["listId"] = Self.str(a.listId)
            case "comment": o["text"] = .string(a.text)
            case "notify":
                o["who"] = .string(a.who)
                if !a.text.isEmpty { o["text"] = .string(a.text) }
            default: break
            }
            return .object(o)
        })
    }

    /// "When a task moves to Review: assign Jonas and set due in 2 days." (as the web app writes it)
    @MainActor func describe(_ facts: BoardFacts) -> String {
        let person = { (id: String?) in BoardSettingsModel.shared.personName(id) ?? String(localized: "someone") }
        let when: String
        switch trigger.type {
        case "moved_to_list": when = String(localized: "moves to \(facts.listName(trigger.listId))")
        case "created_in_list": when = String(localized: "is created in \(facts.listName(trigger.listId))")
        case "label_added": when = String(localized: "gets \(facts.labelName(trigger.labelId))")
        case "completed": when = String(localized: "is completed")
        case "checklist_completed": when = String(localized: "finishes its checklist")
        case "due_passed": when = String(localized: "passes its due date")
        case "idle_in_list":
            when = trigger.days == 1 ? String(localized: "sits in \(facts.listName(trigger.listId)) for 1 day")
                                     : String(localized: "sits in \(facts.listName(trigger.listId)) for \(trigger.days) days")
        default: when = "…"
        }
        let what = actions.map { a -> String in
            switch a.type {
            case "assign": return String(localized: "assign \(person(a.userId))")
            case "unassign": return String(localized: "unassign \(person(a.userId))")
            case "add_label": return String(localized: "add \(facts.labelName(a.labelId))")
            case "remove_label": return String(localized: "remove \(facts.labelName(a.labelId))")
            case "set_priority": return String(localized: "set priority \(Palette.priority(a.priority).label.lowercased())")
            case "set_due": return a.days == 0 ? String(localized: "set due today") : String(localized: "set due in \(a.days) days")
            case "move_to_list": return String(localized: "move to \(facts.listName(a.listId))")
            case "mark_done": return String(localized: "mark it done")
            case "comment": return String(localized: "comment “\(String(a.text.prefix(30)))”")
            case "notify":
                let who = switch a.who {
                case "assignees": String(localized: "assignees")
                case "followers": String(localized: "followers")
                case "creator": String(localized: "whoever created it")
                default: person(a.who)
                }
                return String(localized: "notify \(who)")
            default: return a.type
            }
        }.formatted(.list(type: .and))
        return String(localized: "When a task \(when): \(what).")
    }

    /// Ready-made rules fitted to the board's lists and labels (the web app's recipes, first six).
    static func recipes(_ facts: BoardFacts, me: String) -> [BoardAutomationRule] {
        func find(_ pattern: String) -> String? { facts.lists.first { $0.name.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil }?.id }
        let second = facts.lists.count > 1 ? facts.lists[1].id : facts.lists.first?.id
        let review = find("review|qa|check") ?? second
        let doing = find("progress|doing|active") ?? second
        let bug = facts.labels.first { $0.name.range(of: "bug|issue|defect", options: [.regularExpression, .caseInsensitive]) != nil }
        func rule(_ name: String, _ t: Trigger, _ actions: [Action]) -> BoardAutomationRule {
            var r = BoardAutomationRule()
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
        var out: [BoardAutomationRule] = [
            rule(String(localized: "Review handoff"), Trigger(type: "moved_to_list", listId: review), [act("assign") { $0.userId = me }, act("set_due") { $0.days = 2 }]),
        ]
        if let first = facts.labels.first {
            out.append(rule(String(localized: "Triage new tasks"), Trigger(type: "created_in_list", listId: facts.lists.first?.id),
                            [act("add_label") { $0.labelId = first.id }, act("notify") { $0.who = me }]))
        }
        out.append(rule(String(localized: "Nudge stalled reviews"), Trigger(type: "idle_in_list", listId: review, days: 3),
                        [act("notify") { $0.who = "assignees"; $0.text = "has waited in review for 3 days" }]))
        out.append(rule(String(localized: "Escalate overdue work"), Trigger(type: "due_passed"),
                        [act("set_priority") { $0.priority = "urgent" }, act("notify") { $0.who = "assignees"; $0.text = "is overdue" }]))
        out.append(rule(String(localized: "Checklist done → review"), Trigger(type: "checklist_completed"), [act("move_to_list") { $0.listId = review }]))
        if let bug { out.append(rule(String(localized: "Bugs are high priority"), Trigger(type: "label_added", labelId: bug.id), [act("set_priority") { $0.priority = "high" }])) }
        out.append(rule(String(localized: "Tell the requester it's done"), Trigger(type: "completed"),
                        [act("notify") { $0.who = "creator"; $0.text = "finished the task you created" }]))
        out.append(rule(String(localized: "Start work → assign me"), Trigger(type: "moved_to_list", listId: doing), [act("assign") { $0.userId = me }]))
        return Array(out.prefix(6))
    }
}

// MARK: - Page

/// Automations: the board's rules (switch each on or off, edit, delete), recipes to start from, and
/// New Rule (⌘N while the page is open is the app's New Task, so it's a button and a menu item here).
struct BoardAutomationsPage: View {
    let boardId: String
    @State private var rules: [BoardAutomationRule]?
    @State private var editing: BoardSettingsEditingRule?
    @State private var deleting: BoardAutomationRule?
    @State private var error: String?

    private var model: BoardSettingsModel { .shared }
    private var facts: BoardFacts { model.facts(boardId) }

    var body: some View {
        BoardSettingsForm {
            Section {
                if let rules {
                    if rules.isEmpty {
                        BoardSettingsNote(String(localized: "No rules yet. Start from a recipe or write your own."))
                    }
                    ForEach(rules) { r in
                        BoardRuleRow(rule: r, facts: facts) { editing = .init(rule: r) } toggle: { setEnabled(r, $0) } delete: { deleting = r }
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            } header: {
                HStack {
                    Text("Rules")
                    Spacer()
                    Button {
                        var blank = BoardAutomationRule()
                        blank.trigger.listId = facts.lists.first?.id
                        blank.actions[0].userId = model.me
                        editing = .init(rule: blank)
                    } label: {
                        Label("New Rule", lucide: "plus")
                    }
                    .buttonStyle(.borderless)
                    .disabled(rules == nil)
                    .accessibilityIdentifier("boardsettings.automations.new")
                }
            } footer: {
                Text("Rules run right after a change, never trigger each other, and every run is logged in the task's activity.")
            }
            Section("Recipes") {
                ForEach(BoardAutomationRule.recipes(facts, me: model.me), id: \.name) { recipe in
                    LabeledContent {
                        Button("Use…") { editing = .init(rule: recipe) }
                            .accessibilityLabel("Use \(recipe.name)")
                    } label: {
                        Text(recipe.name)
                        Text(recipe.describe(facts))
                    }
                    .accessibilityIdentifier("boardsettings.recipe.\(recipe.name)")
                }
            }
        }
        .debugModal(delay: 2.5) { name in
            if name == "bs.rule", let r = rules?.first { editing = .init(rule: r) }
            if name == "bs.ruleDelete" { deleting = rules?.first }
        }
        .sheet(item: $editing) { e in
            BoardRuleEditor(boardId: boardId, facts: facts, initial: e.rule) { Task { await load() } }
        }
        .confirmationDialog(String(localized: "Delete \(deleting?.name ?? "")?"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            presenting: deleting) { r in
            Button("Delete Rule", role: .destructive) { remove(r) }
        } message: { _ in
            Text("It stops running. Its past runs stay in the tasks' activity.")
        }
        .boardSettingsError($error, title: "Something Went Wrong")
        .task { await load() }
    }

    private func load() async {
        do {
            rules = try await model.query("automations:list", ["boardId": .string(boardId)]).array.map(BoardAutomationRule.init)
        } catch {
            if rules == nil { rules = [] }
            self.error = boardSettingsPlanError(error, feature: String(localized: "Automations"))
        }
    }

    private func setEnabled(_ r: BoardAutomationRule, _ on: Bool) {
        guard let id = r.id else { return }
        if let i = rules?.firstIndex(where: { $0.id == id }) { rules?[i].enabled = on }
        Task {
            do {
                try await model.mutation("automations:setEnabled", ["id": .string(id), "enabled": .bool(on)])
            } catch {
                if let i = rules?.firstIndex(where: { $0.id == id }) { rules?[i].enabled = !on }
                self.error = boardSettingsPlanError(error, feature: String(localized: "Automations"))
            }
        }
    }

    private func remove(_ r: BoardAutomationRule) {
        guard let id = r.id else { return }
        Motion.perform { rules?.removeAll { $0.id == id } }
        Task {
            do {
                try await model.mutation("automations:remove", ["id": .string(id)])
                AppState.shared.toast = ToastMessage(text: String(localized: "Rule deleted"), icon: "trash")
            } catch { self.error = errorText(error) }
            await load()
        }
    }
}

/// Which rule the editor sheet shows (a recipe has no id yet).
struct BoardSettingsEditingRule: Identifiable {
    let id = UUID()
    let rule: BoardAutomationRule
}

private struct BoardRuleRow: View {
    let rule: BoardAutomationRule
    let facts: BoardFacts
    let open: () -> Void
    let toggle: (Bool) -> Void
    let delete: () -> Void

    private var title: String { rule.name.isEmpty ? String(localized: "Untitled rule") : rule.name }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(Palette.ink)
                Text(rule.describe(facts)).font(.callout).foregroundStyle(Palette.secondary)
                Group {
                    if let err = rule.lastError {
                        Text("Last run failed: \(err)").foregroundStyle(Palette.danger)
                    } else {
                        Text(runs).foregroundStyle(Palette.tertiary)
                    }
                }
                .font(.subheadline)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture(count: 2, perform: open)
            Button("Edit…", action: open)
                .accessibilityLabel("Edit \(title)")
            Button(action: delete) { Image(lucide: "trash", size: 14) }
                .buttonStyle(.borderless)
                .foregroundStyle(Palette.secondary)
                .help("Delete rule")
                .accessibilityLabel("Delete \(title)")
            Toggle(isOn: Binding(get: { rule.enabled }, set: { toggle($0) })) { Text(title) }
                .toggleStyle(TaskeniSwitchStyle())
                .labelsHidden()
                .accessibilityLabel(String(localized: "\(title) on"))
        }
        .padding(.vertical, 2)
        .contextMenu {
            Button("Edit…", action: open)
            Button(rule.enabled ? "Turn Off" : "Turn On") { toggle(!rule.enabled) }
            Divider()
            Button("Delete…", role: .destructive, action: delete)
        }
    }

    private var runs: String {
        let times = rule.runs == 1 ? String(localized: "Ran 1 time") : String(localized: "Ran \(rule.runs) times")
        guard let at = rule.lastRunAt else { return times }
        return String(localized: "\(times) · last \(Date(ms: at).formatted(.relative(presentation: .named)))")
    }
}

// MARK: - Editor

/// New or edited rule: a name, when it runs, and then up to three actions.
private struct BoardRuleEditor: View {
    let boardId: String
    let facts: BoardFacts
    let onSaved: () -> Void
    @State private var rule: BoardAutomationRule
    @State private var saving = false
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss

    init(boardId: String, facts: BoardFacts, initial: BoardAutomationRule, onSaved: @escaping () -> Void) {
        self.boardId = boardId
        self.facts = facts
        self.onSaved = onSaved
        _rule = State(initialValue: initial)
    }

    private var model: BoardSettingsModel { .shared }
    private var people: [AccountStore.Profile] { model.members }

    var body: some View {
        BoardSettingsSheet(title: rule.id == nil ? String(localized: "New Rule") : String(localized: "Edit Rule"),
                           working: saving, width: 540, error: error, save: save) {
            Section {
                TextField("Name", text: $rule.name, prompt: Text("Review handoff"))
                    .accessibilityIdentifier("boardsettings.rule.name")
                Toggle("On", isOn: $rule.enabled).toggleStyle(TaskeniSwitchStyle())
            }
            Section("When") {
                Picker("Trigger", selection: $rule.trigger.type) {
                    ForEach(BoardAutomationRule.triggers, id: \.value) { Text($0.label).tag($0.value) }
                }
                .accessibilityIdentifier("boardsettings.rule.trigger")
                if BoardAutomationRule.listTriggers.contains(rule.trigger.type) {
                    listPicker("List", $rule.trigger.listId)
                }
                if rule.trigger.type == "idle_in_list" {
                    Stepper(value: $rule.trigger.days, in: 1...365) {
                        LabeledContent("For", value: rule.trigger.days == 1 ? String(localized: "1 day") : String(localized: "\(rule.trigger.days) days"))
                            .monospacedDigit()
                    }
                    .accessibilityIdentifier("boardsettings.rule.days")
                }
                if rule.trigger.type == "label_added" {
                    labelPicker("Label", $rule.trigger.labelId)
                }
            }
            ForEach($rule.actions) { $a in
                let index = rule.actions.firstIndex { $0.id == a.id } ?? 0
                Section {
                    Picker("Action", selection: $a.type) {
                        ForEach(BoardAutomationRule.actionTypes, id: \.value) { Text($0.label).tag($0.value) }
                    }
                    .onChange(of: a.type) { _, _ in fillDefaults(&a) }
                    parameter($a)
                } header: {
                    HStack {
                        Text(index == 0 ? "Then" : "And")
                        Spacer()
                        if rule.actions.count > 1 {
                            Button("Remove") { Motion.perform { rule.actions.removeAll { $0.id == a.id } } }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Remove this action")
                        }
                    }
                }
            }
            Section {
                if rule.actions.count < BoardAutomationRule.maxActions {
                    Button {
                        var a = BoardAutomationRule.Action()
                        fillDefaults(&a)
                        Motion.perform { rule.actions.append(a) }
                    } label: {
                        Label("Add an Action", lucide: "plus")
                    }
                    .accessibilityIdentifier("boardsettings.rule.addAction")
                }
            } footer: {
                Text(rule.describe(facts))
                    .accessibilityIdentifier("boardsettings.rule.summary")
            }
        }
        .onAppear {
            if rule.trigger.listId == nil { rule.trigger.listId = facts.lists.first?.id }
            if rule.trigger.labelId == nil { rule.trigger.labelId = facts.labels.first?.id }
            for i in rule.actions.indices { fillDefaults(&rule.actions[i]) }
        }
    }

    /// A new action type starts with a sensible choice, so the rule is always valid to save.
    private func fillDefaults(_ a: inout BoardAutomationRule.Action) {
        if a.userId == nil { a.userId = model.me.isEmpty ? people.first?.id : model.me }
        if a.labelId == nil { a.labelId = facts.labels.first?.id }
        if a.listId == nil { a.listId = facts.lists.first?.id }
    }

    @ViewBuilder
    private func parameter(_ a: Binding<BoardAutomationRule.Action>) -> some View {
        switch a.wrappedValue.type {
        case "assign", "unassign":
            Picker("Person", selection: a.userId) {
                ForEach(people) { Text($0.name).tag(Optional($0.id)) }
            }
        case "add_label", "remove_label":
            labelPicker("Label", a.labelId)
        case "set_priority":
            Picker("Priority", selection: a.priority) {
                ForEach(Palette.priorities, id: \.self) { Text(Palette.priority($0).label).tag($0) }
            }
        case "set_due":
            Stepper(value: a.days, in: 0...365) {
                LabeledContent("Due", value: a.wrappedValue.days == 0 ? String(localized: "Today")
                    : a.wrappedValue.days == 1 ? String(localized: "In 1 day") : String(localized: "In \(a.wrappedValue.days) days"))
                    .monospacedDigit()
            }
        case "move_to_list":
            listPicker("List", a.listId)
        case "comment":
            TextField("Comment", text: a.text, prompt: Text("Ready for review"), axis: .vertical).lineLimit(1...4)
        case "notify":
            Picker("Who", selection: a.who) {
                Text("Assignees").tag("assignees")
                Text("Followers").tag("followers")
                Text("Whoever Created It").tag("creator")
                Divider()
                ForEach(people) { Text($0.name).tag($0.id) }
            }
            TextField("Message", text: a.text, prompt: Text("Optional"))
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private func listPicker(_ title: LocalizedStringKey, _ selection: Binding<String?>) -> some View {
        if facts.lists.isEmpty {
            BoardSettingsNote(String(localized: "This board has no lists."))
        } else {
            Picker(title, selection: selection) {
                ForEach(facts.lists) { Text($0.name).tag(Optional($0.id)) }
            }
        }
    }

    @ViewBuilder
    private func labelPicker(_ title: LocalizedStringKey, _ selection: Binding<String?>) -> some View {
        if facts.labels.isEmpty {
            BoardSettingsNote(String(localized: "This board has no labels yet. Add them in Labels."))
        } else {
            Picker(title, selection: selection) {
                ForEach(facts.labels) { Text($0.name).tag(Optional($0.id)) }
            }
        }
    }

    private func save() {
        saving = true
        Task {
            defer { saving = false }
            do {
                var args: [String: JSONValue] = [
                    "boardId": .string(boardId),
                    "name": .string(rule.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? String(localized: "Untitled rule") : rule.name),
                    "enabled": .bool(rule.enabled), "trigger": rule.triggerJSON, "actions": rule.actionsJSON,
                ]
                if let id = rule.id { args["id"] = .string(id) }
                try await model.mutation("automations:save", args)
                AppState.shared.toast = ToastMessage(text: String(localized: "Rule saved"), icon: "zap")
                onSaved()
                dismiss()
            } catch {
                self.error = boardSettingsPlanError(error, feature: String(localized: "Automations"))
            }
        }
    }
}
