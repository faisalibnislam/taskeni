import SwiftUI
import TaskeniKit

// The task's properties: list, people, dates, priority, labels, estimate, repeats, reminder and
// followers; then the board's custom fields. Each value opens a popover (or a menu) to change it.

struct TaskPropertiesSection: View {
    @Bindable var store: TaskStore
    let task: TaskDoc

    private var engine: TaskEngine { .shared }
    private var board: TaskBoardInfo? { engine.board(task.boardId) }
    private var today: String { engine.today }

    var body: some View {
        Section {
            row("List", icon: "columns-3", id: "list", picker: .move) {
                Text(board?.lists.first { $0.id == task.listId }?.name ?? String(localized: "No list"))
            } popover: {
                TaskListPopover(task: task, board: board) { store.picker = nil }
            }
            row("Assignees", icon: "users", id: "assignees", picker: .assignees, flash: store.flash == "tf-assignees") {
                if task.assigneeIds.isEmpty {
                    TaskPlaceholder("Add People")
                } else {
                    HStack(spacing: 6) {
                        AvatarStack(names: task.assigneeIds.map(engine.name), size: 20)
                        if task.assigneeIds.count == 1 { Text(engine.name(task.assigneeIds[0])).lineLimit(1) }
                    }
                }
            } popover: {
                TaskPeoplePopover(task: task, board: board)
            }
            .id("tf-assignees")
            row("Due Date", icon: "calendar", id: "due", picker: .due, flash: store.flash == "tf-due") {
                if task.dueDate != nil {
                    let s = DueStatus(due: task.dueDate, time: task.dueTime, done: task.done, today: today)
                    Text(s.text).foregroundStyle(s.kind == .overdue || s.kind == .today ? s.color : Palette.ink)
                        .accessibilityLabel(s.spoken)
                } else {
                    TaskPlaceholder("Add a Date")
                }
            } popover: {
                TaskDatePopover(title: String(localized: "Due Date"), day: task.dueDate, time: task.dueTime, allowsTime: true, today: today) { day, time in
                    engine.setDue(task, day: day, time: time)
                } close: { store.picker = nil }
            }
            .id("tf-due")
            row("Start Date", icon: "calendar-days", id: "start", picker: .start) {
                if let s = task.startDate { Text(DueText.label(s, today: today)) } else { TaskPlaceholder("Add a Date") }
            } popover: {
                TaskDatePopover(title: String(localized: "Start Date"), day: task.startDate, time: nil, allowsTime: false, today: today) { day, _ in
                    engine.setStart(task, day)
                } close: { store.picker = nil }
            }
            LabeledContent {
                Picker("Priority", selection: Binding(get: { Palette.priorities.contains(task.priority) ? task.priority : "none" }, set: { engine.setPriority(task, $0) })) {
                    ForEach(Palette.priorities, id: \.self) { p in
                        Text(Palette.priority(p).label).tag(p)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
                .tint(Palette.priority(task.priority).ink)
                .disabled(!store.canEdit)
            } label: {
                TaskRowLabel("Priority", icon: "flag")
            }
            .accessibilityIdentifier("property.priority")
            row("Labels", icon: "tag", id: "labels", picker: .labels) {
                if task.labelIds.isEmpty {
                    TaskPlaceholder("Add Labels")
                } else {
                    TaskFlow(spacing: 4) {
                        ForEach(labelTags, id: \.id) { LabelChip(name: $0.name, tone: $0.tone) }
                    }
                }
            } popover: {
                TaskLabelsPopover(task: task, board: board)
            }
            row("Estimate", icon: "clock", id: "estimate", picker: .estimate) {
                if let e = task.estimate { Text(TimerStore.format(e)).monospacedDigit() } else { TaskPlaceholder("None") }
            } popover: {
                TaskDurationPopover(title: String(localized: "Estimate"), prompt: String(localized: "How long should this take? Leave it empty to clear it."),
                                    initial: task.estimate.map(TimerStore.format) ?? "", allowsEmpty: true, action: String(localized: "Save")) { m in
                    engine.setEstimate(task, minutes: m)
                    store.picker = nil
                }
            }
            LabeledContent {
                Button { store.editingSeries = true } label: {
                    if let (rule, paused) = engine.seriesRule(task) {
                        Text(rule.summary + (paused ? String(localized: " (paused)") : "")).lineLimit(2).multilineTextAlignment(.trailing)
                    } else {
                        TaskPlaceholder("Doesn't Repeat")
                    }
                }
                .buttonStyle(.plain)
                .disabled(!store.canEdit)
            } label: {
                TaskRowLabel("Repeats", icon: "repeat")
            }
            .accessibilityIdentifier("property.repeats")
            LabeledContent {
                Picker("Reminder", selection: Binding(get: { task.reminder }, set: { engine.setReminder(task, $0) })) {
                    Text("None").tag("none")
                    Divider()
                    Text("On the Due Date").tag("0")
                    Text("1 Day Before").tag("1")
                    Text("2 Days Before").tag("2")
                    Text("1 Week Before").tag("7")
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
                .disabled(!store.canEdit || task.dueDate == nil)
                .help(task.dueDate == nil ? "Add a due date to set a reminder" : "Remind the assignees before it's due")
            } label: {
                TaskRowLabel("Reminder", icon: "bell")
            }
            .accessibilityIdentifier("property.reminder")
            LabeledContent {
                HStack(spacing: 8) {
                    if !task.followers.isEmpty {
                        AvatarStack(names: task.followers.map(engine.name), size: 18)
                            .help(task.followers.map(engine.name).formatted(.list(type: .and)))
                    }
                    let following = task.followers.contains(engine.me ?? "")
                    Button(following ? "Unfollow" : "Follow") { engine.toggleFollow(task) }
                        .controlSize(.small)
                        .help(following ? "Stop getting updates about this task" : "Get updates about this task in your Inbox")
                        .accessibilityIdentifier("task.follow")
                }
            } label: {
                TaskRowLabel("Followers", icon: "eye")
            }
        } header: {
            Text("Details")
        }
    }

    private var labelTags: [LabelTag] {
        task.labelIds.compactMap { id in board?.labels.first { $0.id == id } }
    }

    /// A property whose value opens a popover (also opened by its keyboard shortcut).
    private func row<V: View, P: View>(_ title: LocalizedStringKey, icon: String, id: String, picker: TaskStore.Picker, flash: Bool = false,
                                       @ViewBuilder value: () -> V, @ViewBuilder popover: @escaping () -> P) -> some View {
        LabeledContent {
            Button {
                store.picker = picker
            } label: {
                value()
                    .foregroundStyle(Palette.ink)
                    .frame(minHeight: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!store.canEdit)
            .popover(isPresented: Binding(get: { store.picker == picker }, set: { if !$0, store.picker == picker { store.picker = nil } }), arrowEdge: .leading) {
                popover()
            }
        } label: {
            TaskRowLabel(title, icon: icon)
        }
        .listRowBackground(flash ? Palette.highlightFill : nil)
        .accessibilityIdentifier("property.\(id)")
    }
}

/// A property's name with its icon.
struct TaskRowLabel: View {
    let title: LocalizedStringKey
    let icon: String
    init(_ title: LocalizedStringKey, icon: String) {
        self.title = title
        self.icon = icon
    }
    var body: some View {
        // The name steps back so the value (Today 3:00 PM, Urgent) is what the eye lands on.
        Label {
            Text(title).foregroundStyle(Palette.secondary)
        } icon: {
            Icon(icon, size: 13).foregroundStyle(Palette.secondary)
        }
    }
}

/// A missing value ("Add a Date").
struct TaskPlaceholder: View {
    let text: LocalizedStringKey
    init(_ text: LocalizedStringKey) { self.text = text }
    var body: some View { Text(text).foregroundStyle(Palette.placeholder) }
}

// MARK: - Popovers

/// The board's lists; picking one moves the task there.
struct TaskListPopover: View {
    let task: TaskDoc
    let board: TaskBoardInfo?
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Move To").font(.subheadline).foregroundStyle(Palette.secondary).padding(.horizontal, 8).padding(.bottom, 4)
                .accessibilityAddTraits(.isHeader)
            ForEach(board?.lists ?? []) { l in
                Button {
                    TaskEngine.shared.move(task, toList: l.id)
                    close()
                } label: {
                    HStack {
                        Text(l.name)
                        Spacer(minLength: 16)
                        if l.id == board?.completionListId { Icon("circle-check", size: 13).foregroundStyle(Palette.secondary).help("Moving a task here completes it") }
                        if l.id == task.listId { Icon("check", size: 13) }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .rowHighlight(selected: l.id == task.listId)
            }
        }
        .padding(8)
        .frame(minWidth: 220)
    }
}

/// Who's on the task: everyone who can see the board, ticked when assigned.
struct TaskPeoplePopover: View {
    let task: TaskDoc
    let board: TaskBoardInfo?
    @State private var query = ""
    @FocusState private var focused: Bool

    var body: some View {
        let engine = TaskEngine.shared
        let live = engine.task(task.id) ?? task
        let people = engine.people(for: board).filter { query.isEmpty || engine.name($0).localizedCaseInsensitiveContains(query) }
        VStack(alignment: .leading, spacing: 6) {
            TextField("Find People", text: $query)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
            ScrollView {
                VStack(spacing: 1) {
                    ForEach(people, id: \.self) { id in
                        let p = engine.person(id)
                        let on = live.assigneeIds.contains(id)
                        Button { engine.toggleAssignee(live, id) } label: {
                            HStack(spacing: 8) {
                                Avatar(name: p.name, color: p.color, image: p.avatar, size: 22)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(p.name)
                                    if id == engine.me { Text("You").font(.subheadline).foregroundStyle(Palette.secondary) }
                                }
                                Spacer(minLength: 12)
                                if on { Icon("check", size: 13) }
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .rowHighlight(selected: on)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                    if people.isEmpty {
                        Text("No one matches.").font(.callout).foregroundStyle(Palette.secondary).padding(8)
                    }
                }
            }
            .frame(maxHeight: 280)
            Divider()
            Button { engine.assignToMe(live) } label: {
                Label(live.assigneeIds.contains(engine.me ?? "") ? String(localized: "Unassign Me") : String(localized: "Assign to Me"), lucide: "user")
            }
            .buttonStyle(.borderless)
        }
        .padding(10)
        .frame(width: 260)
        .onAppear { focused = true }
        .accessibilityIdentifier("task.peoplePicker")
    }
}

/// The board's labels to tick, a field that makes a new one, and Manage Labels.
struct TaskLabelsPopover: View {
    let task: TaskDoc
    let board: TaskBoardInfo?
    @State private var newName = ""
    @Environment(Router.self) private var router

    var body: some View {
        let engine = TaskEngine.shared
        let live = engine.task(task.id) ?? task
        let labels = engine.board(task.boardId)?.labels ?? board?.labels ?? []
        VStack(alignment: .leading, spacing: 6) {
            if labels.isEmpty {
                Text("This board has no labels yet.").font(.callout).foregroundStyle(Palette.secondary).padding(.horizontal, 6)
            }
            ScrollView {
                VStack(spacing: 1) {
                    ForEach(labels) { l in
                        let on = live.labelIds.contains(l.id)
                        Button { engine.toggleLabel(live, l.id) } label: {
                            HStack {
                                LabelChip(name: l.name, tone: l.tone)
                                Spacer(minLength: 12)
                                if on { Icon("check", size: 13) }
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .rowHighlight(selected: on)
                        .accessibilityLabel(l.name)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            .frame(maxHeight: 240)
            Divider()
            HStack(spacing: 6) {
                TextField("New Label", text: $newName)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(add)
                    .accessibilityIdentifier("task.newLabel")
                Button("Add", action: add).disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            Button {
                router.currentPath.append(.boardSettings(task.boardId))
            } label: {
                Label("Manage Labels…", lucide: "settings")
            }
            .buttonStyle(.borderless)
        }
        .padding(10)
        .frame(width: 260)
        .accessibilityIdentifier("task.labelPicker")
    }

    private func add() {
        guard let live = TaskEngine.shared.task(task.id) else { return }
        TaskEngine.shared.createLabel(live, name: newName)
        newName = ""
    }
}

/// A day (and optionally a time): quick picks, a calendar, Clear and Done.
struct TaskDatePopover: View {
    let title: String
    let day: String?
    let time: String?
    let allowsTime: Bool
    let today: String
    let save: (String?, String?) -> Void
    let close: () -> Void
    /// Shown as a sheet (Task › Due Date › Pick a Date…): a sheet title, Cancel and Set.
    var sheet = false
    @State private var date = Date()
    @State private var withTime = false
    @State private var clock = Date()
    @State private var touched = false

    var body: some View {
        VStack(alignment: .leading, spacing: sheet ? 14 : 10) {
            if sheet {
                DialogHeader(title: title)
            } else {
                DialogPopoverTitle(title)
            }
            HStack {
                quick(String(localized: "Today"), today)
                quick(String(localized: "Tomorrow"), DueText.add(1, to: today))
                quick(String(localized: "Next Week"), DueText.nextWeek(from: today))
            }
            .controlSize(sheet ? .regular : .small)
            DatePicker(title, selection: Binding(get: { date }, set: { date = $0; touched = true }), displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
                .frame(maxWidth: .infinity)
            if allowsTime {
                HStack {
                    Toggle("Time", isOn: Binding(get: { withTime }, set: { withTime = $0; touched = true }))
                    Spacer()
                    if withTime {
                        DatePicker("Time", selection: Binding(get: { clock }, set: { clock = $0; touched = true }), displayedComponents: .hourAndMinute)
                            .labelsHidden()
                    }
                }
            }
            HStack(spacing: 8) {
                if day != nil {
                    Button(sheet ? String(localized: "Remove Due Date") : String(localized: "Clear"), role: .destructive) {
                        save(nil, nil)
                        touched = false
                        close()
                    }
                }
                Spacer()
                if sheet {
                    Button("Cancel", role: .cancel) { touched = false; close() }
                        .keyboardShortcut(.cancelAction)
                }
                DialogDefaultButton(title: sheet ? String(localized: "Set Due Date") : String(localized: "Done")) { commit(); close() }
            }
            .padding(.top, sheet ? 4 : 0)
        }
        .padding(sheet ? DialogMetrics.margin : DialogMetrics.popoverPadding)
        .frame(width: sheet ? DialogSize.small.width : 280)
        .onAppear {
            date = DueText.pickerDate(day) ?? DueText.pickerDate(today) ?? Date()
            if let time, let d = Self.clock(time) { clock = d; withTime = true } else { clock = Self.clock("09:00") ?? Date() }
        }
        .onDisappear { if touched { commit() } }
    }

    private func quick(_ label: String, _ d: String) -> some View {
        Button(label) {
            save(d, allowsTime && withTime ? Self.hhmm(clock) : (allowsTime ? time : nil))
            touched = false
            close()
        }
    }

    private func commit() {
        guard touched else { return }
        touched = false
        save(DueText.day(fromPicker: date), allowsTime && withTime ? Self.hhmm(clock) : nil)
    }

    static func clock(_ hhmm: String) -> Date? {
        guard hhmm.count == 5, let h = Int(hhmm.prefix(2)), let m = Int(hhmm.suffix(2)) else { return nil }
        return Calendar.current.date(bySettingHour: h, minute: m, second: 0, of: Date())
    }

    static func hhmm(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return String(format: "%02d:%02d", c.hour ?? 9, c.minute ?? 0)
    }
}

/// A duration ("45m", "1h 30m"): log time or set the estimate.
struct TaskDurationPopover: View {
    let title: String
    let prompt: String
    let initial: String
    var allowsEmpty = false
    let action: String
    let save: (Int?) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            DialogPopoverTitle(title)
            Text(prompt).font(.callout).foregroundStyle(Palette.secondary).fixedSize(horizontal: false, vertical: true)
            TextField("1h 30m", text: $text)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit(commit)
                .accessibilityIdentifier("task.duration")
            HStack {
                Spacer()
                DialogDefaultButton(title: action, action: commit)
                    .disabled(!allowsEmpty && TimerStore.parse(text) == 0)
            }
        }
        .dialogPopover(width: 260)
        .onAppear { text = initial; focused = true }
    }

    private func commit() {
        let m = TimerStore.parse(text)
        if m == 0 && !allowsEmpty {
            AppState.shared.toast = ToastMessage(text: String(localized: "Enter a duration such as 45m or 1h 30m"), isError: true)
            return
        }
        save(m > 0 ? m : nil)
    }
}

// MARK: - Custom fields

/// The board's custom fields: text, number, URL and date fields to type in, a menu for select
/// fields, a switch for checkboxes, and worked-out formulas (with subtask rollups).
struct TaskFieldsSection: View {
    @Bindable var store: TaskStore
    let task: TaskDoc

    var body: some View {
        let engine = TaskEngine.shared
        let fields = engine.board(task.boardId)?.fields ?? []
        if !fields.isEmpty {
            let formulas = TaskFormula.values(fields: fields, custom: task.custom)
            let subs = engine.subtasks(of: task.id)
            Section("Fields") {
                ForEach(fields) { f in
                    LabeledContent {
                        HStack(spacing: 6) {
                            editor(f, formulas: formulas)
                            if let r = rollup(f, subs: subs, fields: fields) {
                                Text("+ \(TaskFormula.format(r))").font(.subheadline).foregroundStyle(Palette.secondary)
                                    .help(String(localized: "In \(subs.count) subtasks"))
                            }
                        }
                    } label: {
                        TaskRowLabel(LocalizedStringKey(f.name), icon: Self.icon(f.type))
                    }
                    .accessibilityIdentifier("field.\(f.name)")
                }
            }
        }
    }

    @ViewBuilder
    private func editor(_ f: TaskBoardInfo.Field, formulas: [String: Double]) -> some View {
        let engine = TaskEngine.shared
        let v = task.custom[f.id] ?? .null
        switch f.type {
        case "checkbox":
            Toggle(f.name, isOn: Binding(get: { v.bool ?? false }, set: { engine.setCustom(task, field: f, .bool($0)) }))
                .labelsHidden()
                .toggleStyle(.checkbox)
                .disabled(!store.canEdit)
        case "select":
            Picker(f.name, selection: Binding(get: { v.string ?? "" }, set: { engine.setCustom(task, field: f, .string($0)) })) {
                Text("Empty").tag("")
                ForEach(f.options, id: \.self) { Text($0).tag($0) }
            }
            .labelsHidden()
            .fixedSize()
            .disabled(!store.canEdit)
        case "formula":
            Text(formulas[f.id].map(TaskFormula.format) ?? String(localized: "Empty"))
                .monospacedDigit()
                .foregroundStyle(formulas[f.id] == nil ? Palette.placeholder : Palette.ink)
                .help(String(localized: "Worked out from \(f.expr ?? ""). Empty when a field it uses is empty."))
        case "date":
            TaskFieldDate(value: v.string) { engine.setCustom(task, field: f, .from($0)) }
                .disabled(!store.canEdit)
        default:
            TaskFieldText(field: f, value: v) { engine.setCustom(task, field: f, $0) }
                .disabled(!store.canEdit)
        }
    }

    private func rollup(_ f: TaskBoardInfo.Field, subs: [TaskDoc], fields: [TaskBoardInfo.Field]) -> Double? {
        guard f.type == "number" || f.type == "formula", !subs.isEmpty else { return nil }
        let vals = subs.compactMap { s -> Double? in
            f.type == "formula" ? TaskFormula.values(fields: fields, custom: s.custom)[f.id] : (s.custom[f.id]?.double ?? s.custom[f.id]?.string.flatMap(Double.init))
        }
        return vals.isEmpty ? nil : vals.reduce(0, +)
    }

    static func icon(_ type: String) -> String {
        ["text": "pencil", "number": "sliders-horizontal", "select": "list", "date": "calendar", "checkbox": "circle-check", "url": "link", "formula": "calculator"][type] ?? "tag"
    }
}

/// A text, number or URL field that saves when you press Return or leave it.
private struct TaskFieldText: View {
    let field: TaskBoardInfo.Field
    let value: JSONValue
    let save: (JSONValue) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 4) {
            TextField(field.name, text: $text, prompt: Text("Empty"))
                .labelsHidden()
                .textFieldStyle(.plain)
                .multilineTextAlignment(.trailing)
                .focused($focused)
                .onSubmit { focused = false }
                .frame(minWidth: 80)
            if field.type == "url", let url = URL(string: text), url.scheme?.hasPrefix("http") == true {
                Link(destination: url) { Icon("arrow-up-right", size: 12) }.help("Open the link")
            }
        }
        .onAppear { text = Self.text(value) }
        .onChange(of: value) { _, v in if !focused { text = Self.text(v) } }
        .onChange(of: focused) { _, f in
            guard !f, text != Self.text(value) else { return }
            if field.type == "number" {
                let n = Double(text.replacingOccurrences(of: ",", with: "."))
                save(text.isEmpty ? .string("") : n.map(JSONValue.number) ?? .string(text))
            } else {
                save(.string(text))
            }
        }
    }

    static func text(_ v: JSONValue) -> String {
        switch v {
        case .number(let n): TaskFormula.format(n)
        case .string(let s): s
        default: ""
        }
    }
}

/// A date field: a compact date picker, with Clear.
private struct TaskFieldDate: View {
    let value: String?
    let save: (String?) -> Void

    var body: some View {
        HStack(spacing: 4) {
            if let value, let d = DueText.pickerDate(value) {
                DatePicker("Date", selection: Binding(get: { d }, set: { save(DueText.day(fromPicker: $0)) }), displayedComponents: .date)
                    .labelsHidden()
                    .datePickerStyle(.field)
                Button { save(nil) } label: { Icon("x", size: 11) }.buttonStyle(.borderless).help("Clear")
            } else {
                Button("Set Date") { save(DueText.local(Date())) }.controlSize(.small)
            }
        }
    }
}

// MARK: - Flow

/// Chips that wrap onto more lines when they don't fit (labels), trailing-aligned.
struct TaskFlow: Layout {
    var spacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: min(width, proposal.width ?? width), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.maxX - row.width
            for i in row.items {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var items: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified)
            let extra = rows[rows.count - 1].items.isEmpty ? size.width : size.width + spacing
            if rows[rows.count - 1].width + extra > width, !rows[rows.count - 1].items.isEmpty { rows.append(Row()) }
            let r = rows.count - 1
            rows[r].width += rows[r].items.isEmpty ? size.width : size.width + spacing
            rows[r].height = max(rows[r].height, size.height)
            rows[r].items.append(i)
        }
        return rows.filter { !$0.items.isEmpty }
    }
}
