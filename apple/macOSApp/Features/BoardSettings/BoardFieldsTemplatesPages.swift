import SwiftUI
import TaskeniKit

// MARK: - Custom fields

/// Custom fields (text, number, dropdown, date, checkbox, link, formula), shown on every task and as
/// Table columns, and the list totals that add one number up in each list header.
struct BoardFieldsPage: View {
    let boardId: String
    @State private var editing: BoardField?
    @State private var deleting: BoardField?
    @State private var error: String?

    private var model: BoardSettingsModel { .shared }

    var body: some View {
        if let b = model.board(boardId) {
            BoardSettingsForm {
                Section {
                    if b.fields.isEmpty { BoardSettingsNote(String(localized: "No custom fields yet.")) }
                    ForEach(b.fields) { f in
                        HStack(spacing: 10) {
                            Icon(BoardField.icon(f.type), size: 15).foregroundStyle(Palette.secondary).frame(width: 20)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(f.name).foregroundStyle(Palette.ink)
                                Text(detail(f)).font(.subheadline).foregroundStyle(Palette.secondary).lineLimit(2)
                            }
                            Spacer()
                            Button("Edit…") { editing = f }.buttonStyle(.borderless)
                            Button { remove(f, from: b) } label: { Image(lucide: "trash", size: 14) }
                                .buttonStyle(.icon)
                                .foregroundStyle(Palette.secondary)
                                .help("Remove field")
                                .accessibilityLabel("Remove \(f.name)")
                        }
                        .contentShape(Rectangle())
                        .onTapGesture(count: 2) { editing = f }
                        .contextMenu {
                            Button("Edit…") { editing = f }
                            Button("Remove…", role: .destructive) { remove(f, from: b) }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityAction(named: "Edit") { editing = f }
                        .accessibilityAction(named: "Remove") { remove(f, from: b) }
                    }
                } header: {
                    HStack {
                        Text("Fields")
                        Spacer()
                        Button { editing = BoardField(id: AccountStore.uid("cf"), name: "", type: "text") } label: {
                            Label("Add Field", lucide: "plus")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityIdentifier("boardsettings.fields.add")
                    }
                } footer: {
                    Text("Shown on every task and as Table columns. Formula fields work out a number from other fields (Pro and Business).")
                }

                Section {
                    let sources = [("estimate", String(localized: "Estimate")), ("logged", String(localized: "Time logged"))]
                        + b.fields.filter(\.isNumeric).map { ("field:\($0.id)", $0.name) }
                    Picker("Add Up", selection: Binding(get: { b.totalsSource ?? "none" }, set: { setTotals(b, source: $0, op: b.totalsOp) })) {
                        Text("Nothing").tag("none")
                        Divider()
                        ForEach(sources, id: \.0) { Text($0.1).tag($0.0) }
                    }
                    .accessibilityIdentifier("boardsettings.totals.source")
                    Picker("Show", selection: Binding(get: { b.totalsOp }, set: { setTotals(b, source: b.totalsSource ?? "none", op: $0) })) {
                        Text("Sum").tag("sum")
                        Text("Average").tag("avg")
                    }
                    .pickerStyle(.segmented)
                    .disabled(b.totalsSource == nil)
                } header: {
                    Text("List Totals")
                } footer: {
                    Text("Each list header adds up one number for the tasks it shows, and the Table gets a totals row.")
                }
            }
            .debugModal(delay: 2) { name in
                if name == "bs.field" { editing = model.board(boardId)?.fields.first ?? BoardField(id: "cf_demo", name: "", type: "text") }
                if name == "bs.fieldDelete" { deleting = model.board(boardId)?.fields.first }
            }
            .sheet(item: $editing) { f in
                BoardFieldSheet(field: f, isNew: !b.fields.contains { $0.id == f.id }, all: b.fields) { saved in
                    var next = b.fields
                    if let i = next.firstIndex(where: { $0.id == saved.id }) { next[i] = saved } else { next.append(saved) }
                    try await model.setFields(boardId, next)
                }
            }
            .confirmationDialog(String(localized: "Remove \(deleting?.name ?? "")?"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                                presenting: deleting) { f in
                Button("Remove Field", role: .destructive) {
                    boardSettingsRun($error) {
                        var fields: [String: JSONValue] = ["fields": .array(b.fields.filter { $0.id != f.id }.map(\.json))]
                        if b.totalsSource == "field:\(f.id)" { fields["listTotals"] = .null }
                        try await model.update(boardId, fields)
                        AppState.shared.toast = ToastMessage(text: String(localized: "\(f.name) removed"), icon: "trash")
                    }
                }
            } message: { _ in
                Text("Tasks keep their values hidden; adding a field with the same name doesn't bring them back.")
            }
            .boardSettingsError($error)
        }
    }

    private func detail(_ f: BoardField) -> String {
        var s = BoardField.label(f.type)
        if f.type == "formula", let e = f.expr, !e.isEmpty { s += " · " + e }
        if !f.options.isEmpty { s += " · " + f.options.joined(separator: ", ") }
        return s
    }

    private func remove(_ f: BoardField, from b: BoardRecord) {
        let users = f.usedBy(b.fields)
        if !users.isEmpty {
            error = String(localized: "\(users.map(\.name).formatted(.list(type: .and))) uses \(f.name). Change or remove that formula first.")
            return
        }
        deleting = f
    }

    private func setTotals(_ b: BoardRecord, source: String, op: String) {
        let value: JSONValue = source == "none" ? .null : ["source": .string(source), "op": .string(op)]
        boardSettingsRun($error) { try await model.update(b.id, ["listTotals": value]) }
    }
}

/// A field's name, type, dropdown options or formula. An existing field's type stays (its values
/// are stored by type).
private struct BoardFieldSheet: View {
    let field: BoardField
    let isNew: Bool
    let all: [BoardField]
    let save: (BoardField) async throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft: BoardField
    @State private var options = ""
    @State private var working = false
    @State private var error: String?

    init(field: BoardField, isNew: Bool, all: [BoardField], save: @escaping (BoardField) async throws -> Void) {
        self.field = field
        self.isNew = isNew
        self.all = all
        self.save = save
        _draft = State(initialValue: field)
        _options = State(initialValue: field.options.joined(separator: ", "))
    }

    private var numbers: [BoardField] { all.filter { $0.isNumeric && $0.id != field.id } }

    private var problem: String? {
        let n = draft.name.trimmingCharacters(in: .whitespaces)
        if n.isEmpty { return nil }
        if all.contains(where: { $0.id != field.id && $0.name.trimmingCharacters(in: .whitespaces).lowercased() == n.lowercased() }) {
            return String(localized: "This board already has a field called \(n).")
        }
        if draft.type == "select" && parsedOptions.isEmpty { return String(localized: "Add at least one option.") }
        if draft.type == "formula" {
            let e = (draft.expr ?? "").trimmingCharacters(in: .whitespaces)
            if e.isEmpty { return String(localized: "Write the formula.") }
            let names = Set(numbers.map { $0.name.lowercased() })
            let refs = e.matches(of: /\{\s*([^}]+?)\s*\}/).map { String($0.1).lowercased() }
            if let bad = refs.first(where: { !names.contains($0) }) { return String(localized: "There's no number field called {\(bad)}.") }
        }
        return nil
    }

    private var parsedOptions: [String] {
        options.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    var body: some View {
        BoardSettingsSheet(title: isNew ? String(localized: "New Field") : String(localized: "Edit Field"),
                           saveTitle: isNew ? String(localized: "Add Field") : String(localized: "Save"), working: working,
                           canSave: !draft.name.trimmingCharacters(in: .whitespaces).isEmpty && problem == nil, error: error, save: commit) {
            Section {
                TextField("Name", text: $draft.name, prompt: Text(draft.type == "formula" ? "Cost" : "Story points"))
                    .accessibilityIdentifier("boardsettings.field.name")
                Picker("Type", selection: $draft.type) {
                    ForEach(BoardField.types, id: \.value) { t in
                        Label { Text(t.label) } icon: { Image(lucide: t.icon, size: 14) }.tag(t.value)
                    }
                }
                .disabled(!isNew)
                .accessibilityIdentifier("boardsettings.field.type")
            } footer: {
                if let problem { Text(problem).foregroundStyle(Palette.danger) } else if !isNew { Text("A field's type can't change once tasks use it.") }
            }
            if draft.type == "select" {
                Section {
                    TextField("Options", text: $options, prompt: Text("Small, Medium, Large"))
                } footer: {
                    Text("Separate options with commas.")
                }
            }
            if draft.type == "formula" {
                Section {
                    TextField("Formula", text: Binding(get: { draft.expr ?? "" }, set: { draft.expr = $0 }),
                              prompt: Text(numbers.count >= 2 ? "{\(numbers[0].name)} * {\(numbers[1].name)}" : "{Hours} * 40"))
                        .font(.body.monospaced())
                } footer: {
                    Text(numbers.isEmpty ? "Add a Number field first, then use it here in braces, like {Hours} * 40."
                                         : "Use + − × ÷ and brackets with numbers and these fields: \(numbers.map { "{\($0.name)}" }.joined(separator: ", ")).")
                }
            }
        }
    }

    private func commit() {
        var f = draft
        f.name = f.name.trimmingCharacters(in: .whitespacesAndNewlines)
        f.options = f.type == "select" ? parsedOptions : []
        f.expr = f.type == "formula" ? f.expr?.trimmingCharacters(in: .whitespaces) : nil
        working = true
        Task {
            defer { working = false }
            do {
                try await save(f)
                if isNew { AppState.shared.toast = ToastMessage(text: String(localized: "\(f.name) added")) }
                dismiss()
            } catch { self.error = boardSettingsPlanError(error, feature: String(localized: "Formula fields")) }
        }
    }
}

// MARK: - Task templates

/// Task templates: create, edit, duplicate, delete, and Use (a new task in the first list, opened
/// in the panel). Tasks can also be saved as templates from their menu.
struct BoardTemplatesPage: View {
    let boardId: String
    @Environment(Router.self) private var router
    @State private var editing: BoardTemplate?
    @State private var deleting: BoardTemplate?
    @State private var error: String?

    private var model: BoardSettingsModel { .shared }

    var body: some View {
        if let b = model.board(boardId) {
            BoardSettingsForm {
                Section {
                    if b.templates.isEmpty {
                        BoardSettingsNote(String(localized: "No templates yet. Make one here, or save a task as a template from its menu."))
                    }
                    ForEach(b.templates) { t in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(t.name).foregroundStyle(Palette.ink)
                                Text(t.summary).font(.subheadline).foregroundStyle(Palette.secondary)
                            }
                            Spacer()
                            Button("Edit…") { editing = t }.buttonStyle(.borderless)
                            Button("Use") { use(t, on: b) }
                                .accessibilityLabel("New task from \(t.name)")
                                .accessibilityIdentifier("boardsettings.template.use.\(t.name)")
                        }
                        .contentShape(Rectangle())
                        .onTapGesture(count: 2) { editing = t }
                        .contextMenu {
                            Button("New Task from Template") { use(t, on: b) }
                            Button("Edit…") { editing = t }
                            Button("Duplicate") { duplicate(t, on: b) }
                            Divider()
                            Button("Delete…", role: .destructive) { deleting = t }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityAction(named: "Use") { use(t, on: b) }
                        .accessibilityAction(named: "Edit") { editing = t }
                        .accessibilityAction(named: "Delete") { deleting = t }
                    }
                } header: {
                    HStack {
                        Text("Templates")
                        Spacer()
                        Button { editing = BoardTemplate() } label: { Label("New Template", lucide: "plus") }
                            .buttonStyle(.borderless)
                            .accessibilityIdentifier("boardsettings.templates.new")
                    }
                } footer: {
                    Text("A template fills in a new task's title, description, priority, labels, estimate, checklists and subtasks.")
                }
            }
            .debugModal(delay: 2) { name in
                if name == "bs.template" { editing = model.board(boardId)?.templates.first ?? BoardTemplate() }
                if name == "bs.templateDelete" { deleting = model.board(boardId)?.templates.first }
            }
            .sheet(item: $editing) { t in
                BoardTemplateSheet(template: t, isNew: !b.templates.contains { $0.id == t.id }, labels: b.labels) { saved in
                    var next = b.templates
                    if let i = next.firstIndex(where: { $0.id == saved.id }) { next[i] = saved } else { next.append(saved) }
                    try await model.setTemplates(boardId, next)
                }
            }
            .confirmationDialog(String(localized: "Delete \(deleting?.name ?? "")?"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                                presenting: deleting) { t in
                Button("Delete Template", role: .destructive) {
                    boardSettingsRun($error) { try await model.setTemplates(boardId, b.templates.filter { $0.id != t.id }) }
                }
            } message: { _ in
                Text("Tasks made from it stay as they are.")
            }
            .boardSettingsError($error)
        }
    }

    private func duplicate(_ t: BoardTemplate, on b: BoardRecord) {
        var copy = t
        copy.id = AccountStore.uid("tt")
        copy.name = String(localized: "\(t.name) copy")
        boardSettingsRun($error) { try await model.setTemplates(b.id, b.templates + [copy]) }
    }

    /// The web's useTemplate: a task in the first list with the template's details, and its subtasks.
    private func use(_ t: BoardTemplate, on b: BoardRecord) {
        guard let list = model.lists(of: b.id).first else {
            error = String(localized: "Add a list to the board first.")
            return
        }
        let id = AccountStore.uid("t")
        let order = Date().ms
        let me = model.me
        var fields: [String: JSONValue] = [
            "boardId": .string(b.id), "listId": .string(list.id), "order": .number(order),
            "title": .string(t.title.isEmpty ? t.name : t.title), "description": .string(t.description), "priority": .string(t.priority),
            "labelIds": .array(t.labelIds.filter { l in b.labels.contains { $0.id == l } }.map { .string($0) }),
            "custom": .object(t.custom), "followers": me.isEmpty ? [] : [.string(me)],
            "checklists": .array(t.checklists.map { c in
                ["id": .string(AccountStore.uid("cl")), "title": .string(c.title),
                 "items": .array(c.items.map { ["id": .string(AccountStore.uid("ci")), "text": .string($0), "done": false] })]
            }),
        ]
        if let e = t.estimate { fields["estimate"] = .number(Double(e)) }
        var changes: [BoardSettingsModel.Change] = [.put("tasks", id, fields)]
        for (i, s) in t.subtasks.enumerated() {
            changes.append(.put("tasks", AccountStore.uid("t"), ["boardId": .string(b.id), "listId": .string(list.id), "order": .number(order + Double(i) + 1),
                                                                 "title": .string(s), "parentId": .string(id)]))
        }
        boardSettingsRun($error) {
            try await model.apply(changes, board: b.id)
            let demo = model.isDemo
            AppState.shared.toast = ToastMessage(text: String(localized: "Task created from \(t.name)"), icon: "layout-grid",
                                                 undoTitle: demo ? nil : String(localized: "Open")) { router.openTask(id) }
            if !demo { router.openTask(id) }
        }
    }
}

/// A template's name and the task it makes.
private struct BoardTemplateSheet: View {
    let template: BoardTemplate
    let isNew: Bool
    let labels: [BoardAdmin.Label]
    let save: (BoardTemplate) async throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft: BoardTemplate
    @State private var estimate = ""
    /// A checklist being edited, with an identity of its own so removing one never shifts the
    /// others' fields (or reads past the end of the array).
    private struct ChecklistDraft: Identifiable {
        let id = UUID()
        var title: String
        var items: String
    }
    @State private var checklists: [ChecklistDraft] = []
    @State private var subtasks = ""
    @State private var working = false
    @State private var error: String?

    init(template: BoardTemplate, isNew: Bool, labels: [BoardAdmin.Label], save: @escaping (BoardTemplate) async throws -> Void) {
        self.template = template
        self.isNew = isNew
        self.labels = labels
        self.save = save
        _draft = State(initialValue: template)
        _estimate = State(initialValue: template.estimate.map(BoardSettingsModel.minutes) ?? "")
        _checklists = State(initialValue: template.checklists.map { ChecklistDraft(title: $0.title, items: $0.items.joined(separator: "\n")) })
        _subtasks = State(initialValue: template.subtasks.joined(separator: "\n"))
    }

    private var estimateProblem: Bool { !estimate.trimmingCharacters(in: .whitespaces).isEmpty && BoardSettingsModel.parseMinutes(estimate) == nil }

    var body: some View {
        BoardSettingsSheet(title: isNew ? String(localized: "New Template") : String(localized: "Edit Template"), working: working,
                           canSave: !draft.name.trimmingCharacters(in: .whitespaces).isEmpty && !estimateProblem, width: 540, error: error, save: commit) {
            Section {
                TextField("Template Name", text: $draft.name, prompt: Text("Bug report"))
                    .accessibilityIdentifier("boardsettings.template.name")
            }
            Section("New Task") {
                TextField("Title", text: $draft.title, prompt: Text("Bug: "))
                TextField("Description", text: $draft.description, prompt: Text("Markdown works."), axis: .vertical)
                    .lineLimit(3...10)
                Picker("Priority", selection: $draft.priority) {
                    ForEach(Palette.priorities, id: \.self) { Text(Palette.priority($0).label).tag($0) }
                }
                TextField("Estimate", text: $estimate, prompt: Text("1h 30m"))
                    .foregroundStyle(estimateProblem ? Palette.danger : Palette.ink)
            }
            if !labels.isEmpty {
                Section("Labels") {
                    ForEach(labels) { l in
                        Toggle(isOn: Binding(get: { draft.labelIds.contains(l.id) }, set: { on in
                            if on { draft.labelIds.append(l.id) } else { draft.labelIds.removeAll { $0 == l.id } }
                        })) { LabelChip(name: l.name, tone: l.tone) }
                        .toggleStyle(.checkbox)
                    }
                }
            }
            ForEach($checklists) { $checklist in
                Section {
                    TextField("Checklist Title", text: $checklist.title, prompt: Text("Before launch"))
                    TextField("Items", text: $checklist.items, prompt: Text("One item per line"), axis: .vertical)
                        .lineLimit(2...8)
                } header: {
                    HStack {
                        Text("Checklist")
                        Spacer()
                        Button("Remove") { checklists.removeAll { $0.id == checklist.id } }.buttonStyle(.borderless)
                    }
                }
            }
            Section {
                Button { checklists.append(ChecklistDraft(title: "", items: "")) } label: { Label("Add a Checklist", lucide: "plus") }
            }
            Section {
                TextField("Subtasks", text: $subtasks, prompt: Text("One subtask per line"), axis: .vertical)
                    .lineLimit(2...8)
            } header: {
                Text("Subtasks")
            }
        }
    }

    private func commit() {
        var t = draft
        t.name = t.name.trimmingCharacters(in: .whitespacesAndNewlines)
        t.estimate = BoardSettingsModel.parseMinutes(estimate)
        let lines = { (s: String) in s.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
        t.checklists = checklists.map { BoardTemplate.Checklist(title: $0.title.trimmingCharacters(in: .whitespaces), items: lines($0.items)) }
            .filter { !$0.title.isEmpty || !$0.items.isEmpty }
        t.subtasks = lines(subtasks)
        working = true
        Task {
            defer { working = false }
            do {
                try await save(t)
                AppState.shared.toast = ToastMessage(text: isNew ? String(localized: "Template saved") : String(localized: "Template updated"), icon: "layout-grid")
                dismiss()
            } catch { self.error = errorText(error) }
        }
    }
}
