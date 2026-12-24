import SwiftUI
import TaskeniKit

/// The property rows (TaskOpen.jsx): the whole row opens its control.
struct TaskProperties: View {
    @Bindable var page: TaskPage
    let t: Doc
    let s: AppState

    var body: some View {
        let b = page.board
        VStack(alignment: .leading, spacing: 2) {
            assignees(b).modifier(TaskFlash(page: page, anchor: "tf-assignees")).id("tf-assignees")
            priority
            labels(b)
            start
            due.modifier(TaskFlash(page: page, anchor: "tf-due")).id("tf-due")
            repeats
            list(b)
            TaskPropertyRow("clock", "Created") {
                Text(T.fmtLong(T.toISO(Date(timeIntervalSince1970: (t.num("createdAt") ?? 0) / 1000)))).tkFont(.bodySm).foregroundStyle(TK.textTertiary)
            }
            .accessibilityElement(children: .combine)
            reminder
            TaskCustomFields(page: page, t: t, s: s)
        }
    }

    private func shown(_ f: TaskPage.Field) -> Binding<Bool> {
        Binding { page.popover == f } set: { if $0 { page.popover = f } else if page.popover == f { page.popover = nil } }
    }

    /// A row that opens a popover from its value.
    private func row<V: View, P: View>(_ icon: String, _ label: String, _ field: TaskPage.Field, value: String, width: CGFloat, padding: CGFloat = 0,
                                       @ViewBuilder trigger: () -> V, @ViewBuilder panel: @escaping () -> P) -> some View {
        Button { page.popover = field } label: {
            TaskPropertyRow(icon, label) { trigger().tkPopover(isPresented: shown(field), width: width, padding: padding, content: panel) }
        }
        .buttonStyle(TaskRowStyle())
        .accessibilityLabel(Text(label)).accessibilityValue(Text(value))
    }

    private func empty(_ text: String) -> some View { Text(text).tkFont(.bodySm).foregroundStyle(TK.textTertiary) }

    // MARK: people, priority, labels

    private func assignees(_ b: Doc) -> some View {
        let on = t.strings("assigneeIds"), people = on.compactMap { s.users[$0] }
        return row("users", "Assignees", .assignees, value: people.isEmpty ? "No one" : people.map { $0.string("name") }.joined(separator: ", "), width: 264) {
            if people.isEmpty { empty("Assign someone") } else {
                TKAvatarGroup(people: people.map { ($0.string("name"), $0.str("avatar"), $0.str("color")) }, max: 4, size: .sm)
            }
        } panel: {
            let roles = (s.workspaces[b.string("wsId")] ?? s.workspace ?? [:]).doc("roles")
            TaskPopoverPanel("Assignees") {
                VStack(spacing: 1) {
                    ForEach(TaskOps.people(s, board: b), id: \.id) { u in
                        let ids = page.task?.strings("assigneeIds") ?? [], picked = ids.contains(u.id)
                        let title = u.string("title")
                        TaskPickRow(selected: picked) { page.setAssignees(picked ? ids.filter { $0 != u.id } : ids + [u.id]) } content: {
                            TKAvatar(name: u.string("name"), src: u.str("avatar"), color: u.str("color"), size: .sm).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(u.string("name")).tkFont(.bodySm).foregroundStyle(TK.textPrimary)
                                Text(title.isEmpty ? ["owner": "Owner", "admin": "Admin", "guest": "Guest"][roles.string(u.id)] ?? "Member" : title)
                                    .tkFont(.meta).foregroundStyle(TK.textTertiary)
                            }
                            .lineLimit(1)
                        }
                    }
                }
            }
        }
    }

    private var priority: some View {
        let p = TKPriority(t.str("priority"))
        return Menu {
            ForEach([TKPriority.none, .low, .medium, .high, .urgent], id: \.self) { o in
                Button { page.scoped(["priority": .string(o.rawValue)], "set the priority to " + o.label) } label: {
                    Label(o.label, systemImage: o == p ? "checkmark" : "flag")
                }
            }
        } label: {
            TaskPropertyRow("flag", "Priority") { TKPriorityBadge(level: p) }
        }
        .buttonStyle(TaskRowStyle())
        .accessibilityLabel(Text("Priority")).accessibilityValue(Text(p.label))
    }

    private func labels(_ b: Doc) -> some View {
        let ids = t.strings("labelIds"), mine = b.docs("labels").filter { ids.contains($0.id) }
        return row("tag", "Labels", .labels, value: mine.isEmpty ? "No labels" : mine.map { $0.string("name") }.joined(separator: ", "), width: 264) {
            if mine.isEmpty { empty("No labels") } else {
                FlowRow(spacing: 4) { ForEach(mine, id: \.id) { TKTag(text: $0.string("name"), tone: $0.str("tone"), size: .sm, dot: true) } }
            }
        } panel: { TaskLabelPanel(page: page) }
    }

    // MARK: dates

    private var start: some View {
        let iso = t.str("startDate")
        return row("calendar", "Start date", .start, value: iso.map { T.fmtLong($0) } ?? "No start date", width: 300, padding: 12) {
            if let iso { Text(T.fmtLong(iso)).tkFont(.bodySm).foregroundStyle(TK.textPrimary) } else { empty("No start date") }
        } panel: {
            TKDatePicker(value: page.task?.str("startDate"), shortcuts: false, emptyLabel: "No start date", onClear: page.clearStart, onSelect: page.setStart)
        }
    }

    private var due: some View {
        let iso = t.str("dueDate"), time = t.str("dueTime").map { T.fmtTime($0) }
        return row("calendar-days", "Due date", .due, value: iso.map { T.fmtLong($0) + (time.map { ", " + $0 } ?? "") } ?? "No due date", width: 380, padding: 8) {
            if let iso {
                HStack(spacing: 8) {
                    TKDueBadge(date: T.fmtLong(iso), status: T.dueStatus(iso, today: T.todayISO(), done: t.bool("done")))
                    if let time { Text(time).tkFont(.meta).foregroundStyle(TK.textTertiary) }
                }
            } else { empty("No due date") }
        } panel: {
            TKDatePicker(value: page.task?.str("dueDate"), emptyLabel: "No due date", time: page.task?.str("dueTime"), onTime: page.setDueTime,
                         onClear: page.clearDue, onSelect: page.setDue)
        }
    }

    private var repeats: some View {
        let series = TaskRecurrence.series(s, of: t)
        let text = series.map { TaskRecurrence.summary($0.doc("rule")) + ($0.bool("paused") ? " (paused)" : "") } ?? "Does not repeat"
        return Button { page.show(.repeats(nil)) } label: {
            TaskPropertyRow("repeat", "Repeats") {
                HStack(spacing: 4) { TKIcon("repeat", size: 13); Text(text).multilineTextAlignment(.leading) }
                    .tkFont(.control(12)).foregroundStyle(series == nil ? TK.textTertiary : TK.textAccent)
                    .padding(.horizontal, 7).padding(.vertical, 3).frame(minHeight: 22)
                    .background(series == nil ? TK.surfaceMuted : TK.melon50, in: .rect(cornerRadius: 4))
            }
        }
        .buttonStyle(TaskRowStyle())
        .accessibilityLabel(Text("Repeats")).accessibilityValue(Text(text))
    }

    // MARK: list, reminder

    private func list(_ b: Doc) -> some View {
        let lists = b.strings("listOrder").compactMap { s.lists[$0] }.filter { !$0.bool("archived") }
        let name = s.lists[t.string("listId")]?.string("name") ?? "No list"
        return Menu {
            Section("Move to") {
                ForEach(lists, id: \.id) { l in
                    let here = l.id == t.str("listId")
                    Button { page.move(to: l.id) } label: { Label(l.string("name"), systemImage: here ? "checkmark" : "arrow.right") }.disabled(here)
                }
            }
        } label: { TaskPropertyRow("columns-3", "List") { TaskTrigger(text: name) } }
            .buttonStyle(TaskRowStyle())
            .accessibilityLabel(Text("List")).accessibilityValue(Text(name))
    }

    static let reminders = [("none", "No reminder"), ("0", "On the due date"), ("1", "1 day before"), ("2", "2 days before"), ("7", "1 week before")]

    private var reminder: some View {
        let has = t.str("dueDate") != nil
        let now = t.str("reminder") ?? t.int("reminder").map(String.init) ?? "none"
        let text = has ? Self.reminders.first { $0.0 == now }?.1 ?? "No reminder" : "Set a due date first"
        return Menu {
            if has {
                ForEach(Self.reminders, id: \.0) { value, label in
                    Button { page.setReminder(value, label) } label: { if value == now { Label(label, systemImage: "checkmark") } else { Text(label) } }
                }
            } else {
                Button("Add a due date to set a reminder") {}.disabled(true)
            }
        } label: { TaskPropertyRow("bell", "Reminder") { TaskTrigger(text: text) } }
            .buttonStyle(TaskRowStyle())
            .accessibilityLabel(Text("Reminder")).accessibilityValue(Text(text))
    }
}

/// A pressed property row takes the web's hover fill, 8 wider on each side.
struct TaskRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background { if configuration.isPressed { RoundedRectangle(cornerRadius: 4).fill(TK.surfaceHover).padding(.horizontal, -8) } }
    }
}

/// A row in a picker popover: ticked and tinted when on.
struct TaskPickRow<Content: View>: View {
    let selected: Bool
    let toggle: () -> Void
    @ViewBuilder let content: Content

    init(selected: Bool, toggle: @escaping () -> Void, @ViewBuilder content: () -> Content) { self.selected = selected; self.toggle = toggle; self.content = content() }

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 8) {
                content
                Spacer(minLength: 0)
                if selected { TKIcon("check", size: 15).foregroundStyle(TK.accent) }
            }
            .padding(8).frame(minHeight: 44)
            .background(selected ? TK.surfaceAccentSubtle : .clear, in: .rect(cornerRadius: 4))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The Labels popover: a tip once per board, the labels, New label, Manage labels.
private struct TaskLabelPanel: View {
    let page: TaskPage
    @State private var name = ""
    @State private var tipSeen = true

    var body: some View {
        let b = page.board, labels = b.docs("labels"), ids = page.task?.strings("labelIds") ?? []
        let canCreate = T.roleOf(page.state, page.state.userId) != "guest" && !b.bool("archived") && !b.bool("stub")
        let problem = TaskOps.labelProblem(name, labels), trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        TaskPopoverPanel("Labels") {
            VStack(alignment: .leading, spacing: 0) {
                if !tipSeen {
                    HStack(alignment: .top, spacing: 8) {
                        Text("Labels group tasks by type or theme, like Bug or Client A. Filters, rules and reports use them.")
                            .tkFont(.meta).foregroundStyle(TK.textSecondary).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                        TKIconButton("x", label: "Dismiss tip", size: .sm) { UserDefaults.standard.set(true, forKey: "tk.labelTip." + b.id); tipSeen = true }
                    }
                    .padding(.vertical, 8).padding(.trailing, 8).padding(.leading, 12)
                    .background(TK.surfaceSubtle, in: .rect(cornerRadius: 4)).padding(.bottom, 8)
                }
                if labels.isEmpty { Text("No labels yet").tkFont(.bodySm).foregroundStyle(TK.textTertiary).padding(6) }
                VStack(spacing: 1) {
                    ForEach(labels, id: \.id) { l in
                        let on = ids.contains(l.id)
                        TaskPickRow(selected: on) { page.setLabels(on ? ids.filter { $0 != l.id } : ids + [l.id]) } content: {
                            TKTag(text: l.string("name"), tone: l.str("tone"), size: .sm, dot: true)
                        }
                    }
                }
                if canCreate {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 8) {
                            TKIcon("plus", size: 15).foregroundStyle(TK.textTertiary)
                            TextField("New label name", text: $name, prompt: Text("New label").foregroundStyle(TK.textPlaceholder))
                                .tkFont(.control(16, .regular)).submitLabel(.done).onSubmit(add)
                            if !name.isEmpty { TKButton("Add", variant: .primary, size: .sm, action: add).disabled(trimmed.isEmpty || problem != nil) }
                        }
                        .frame(minHeight: 44)
                        if let problem { Text(problem).tkFont(.meta).foregroundStyle(TK.textDanger).padding(.leading, 23).padding(.bottom, 4) }
                        Button { page.show(.labels) } label: {
                            HStack(spacing: 8) { TKIcon("sliders-horizontal", size: 15).foregroundStyle(TK.textTertiary); Text("Manage labels") }
                                .tkFont(.bodySm).foregroundStyle(TK.textSecondary).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 4).padding(.top, 8)
                    .overlay(alignment: .top) { Rectangle().fill(TK.borderSubtle).frame(height: 1).padding(.top, 4) }
                }
            }
        }
        .onAppear { tipSeen = UserDefaults.standard.bool(forKey: "tk.labelTip." + b.id) }
    }

    private func add() {
        let n = name
        guard TaskOps.labelProblem(n, page.board.docs("labels")) == nil else { return }
        name = ""
        page.createLabel(n)
    }
}

/// The board's custom fields: typed inputs, choices, checkboxes, and formulas worked out here;
/// numbers show what subtasks add.
private struct TaskCustomFields: View {
    let page: TaskPage
    let t: Doc
    let s: AppState

    private static let icons = ["text": "pencil", "number": "sliders-horizontal", "select": "list", "date": "calendar", "checkbox": "circle-check", "url": "link", "formula": "calculator"]

    var body: some View {
        let fields = page.board.docs("fields")
        if !fields.isEmpty {
            let custom = t.doc("custom"), formulas = TaskFormula.values(custom: custom, fields: fields)
            let subs = TaskOps.subtasks(s, of: t.id), roll = subs.isEmpty ? nil : TaskNumbers.rollup(subs, fields: fields)
            ForEach(fields, id: \.id) { f in
                let v = custom[f.id], type = f.string("type"), name = f.string("name")
                Group {
                    switch type {
                    case "select":
                        let text = TaskOps.text(v)
                        Menu {
                            Button("Empty") { page.setField(f, "") }
                            ForEach(f.strings("options"), id: \.self) { o in
                                Button { page.setField(f, .string(o)) } label: { if o == text { Label(o, systemImage: "checkmark") } else { Text(o) } }
                            }
                        } label: { TaskPropertyRow(Self.icons[type] ?? "tag", name) { TaskTrigger(text: text.isEmpty ? "Empty" : text) } }
                            .buttonStyle(TaskRowStyle())
                            .accessibilityLabel(Text(name)).accessibilityValue(Text(text.isEmpty ? "Empty" : text))
                    case "checkbox":
                        let on = v?.bool ?? false
                        Button { page.setField(f, .bool(!on)) } label: {
                            TaskPropertyRow(Self.icons[type] ?? "tag", name) { Text(on ? "Yes" : "No").tkFont(.bodySm).foregroundStyle(TK.textPrimary) }
                        }
                        .buttonStyle(TaskRowStyle())
                        .accessibilityLabel(Text(name)).accessibilityValue(Text(on ? "Yes" : "No"))
                    case "date": TaskDateField(page: page, field: f, value: TaskOps.text(v))
                    case "formula":
                        let n = formulas[f.id]
                        TaskPropertyRow(Self.icons[type] ?? "tag", name) {
                            FlowRow(spacing: 8) {
                                Text(n.map { TaskNumbers.fmtNumber($0) } ?? "Empty").tkFont(.bodySm).foregroundStyle(n == nil ? TK.textTertiary : TK.textPrimary)
                                TKInfoTip("Worked out from \(f.string("expr")). Empty when a field it uses is empty.")
                                rolled(f, roll)
                            }
                        }
                    default:
                        TaskPropertyRow(Self.icons[type] ?? "tag", name) {
                            HStack(spacing: 8) { TaskFieldInput(page: page, field: f, value: TaskOps.text(v)); rolled(f, roll) }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private func rolled(_ f: Doc, _ roll: TaskNumbers.Rollup?) -> some View {
        if let roll, let n = roll.fields[f.id], (roll.counted[f.id] ?? 0) > 0 {
            Text("+ \(TaskNumbers.fmtNumber(n)) in subtasks").tkFont(.meta).foregroundStyle(TK.textTertiary).lineLimit(1)
        }
    }
}

/// A text, number or link field, saved when you leave it.
private struct TaskFieldInput: View {
    let page: TaskPage
    let field: Doc
    let value: String
    @State private var draft = ""
    @FocusState private var focused: Bool
    @Environment(\.openURL) private var openURL

    var body: some View {
        let type = field.string("type")
        HStack(spacing: 8) {
            TextField(field.string("name"), text: $draft, prompt: Text("Empty").foregroundStyle(TK.textPlaceholder))
                .font(TKType.control(16, .regular).font).foregroundStyle(TK.textPrimary)
                .keyboardType(type == "number" ? .numbersAndPunctuation : type == "url" ? .URL : .default)
                .textInputAutocapitalization(type == "url" ? .never : .sentences).autocorrectionDisabled(type != "text")
                .focused($focused).submitLabel(.done).onSubmit { focused = false }
                .padding(.horizontal, 8).frame(minHeight: 28)
                .background(focused ? TK.surfaceDefault : .clear, in: .rect(cornerRadius: 4))
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(focused ? TK.accent : .clear, lineWidth: 1))
                .padding(.leading, -8)
            if type == "url", !focused, let href = TaskMarkdown.safeHref(value), let url = URL(string: href) {
                TKIconButton("arrow-up-right", label: "Open link", size: .sm) { openURL(url) }
            }
        }
        .onAppear { draft = value }
        .onChange(of: value) { _, v in if !focused { draft = v } }
        .onChange(of: focused) { _, now in if !now { commit() } }
        .onDisappear { commit() }
    }

    private func commit() {
        guard draft != value else { return }
        if field.str("type") == "number", !draft.isEmpty {
            guard let n = Double(draft.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")), n.isFinite else { draft = value; return }
            page.setField(field, .number(n))
        } else {
            page.setField(field, .string(draft))
        }
    }
}

private struct TaskDateField: View {
    let page: TaskPage
    let field: Doc
    let value: String
    @State private var open = false

    var body: some View {
        let has = TaskRecurrence.isDate(value)
        Button { open = true } label: {
            TaskPropertyRow("calendar", field.string("name")) {
                Text(has ? T.fmtLong(value) : "Empty").tkFont(.bodySm).foregroundStyle(has ? TK.textPrimary : TK.textTertiary)
                    .tkPopover(isPresented: $open, width: 300) {
                        TKDatePicker(value: has ? value : nil, shortcuts: false, onClear: { page.setField(field, ""); open = false }) { page.setField(field, .string($0)); open = false }
                    }
            }
        }
        .buttonStyle(TaskRowStyle())
        .accessibilityLabel(Text(field.string("name"))).accessibilityValue(Text(has ? T.fmtLong(value) : "Empty"))
    }
}
