import SwiftUI
import TaskeniKit

// The board's popovers, sheets and the bulk action bar.

// MARK: - Filter popover

/// People, labels, priority, a due range and done, as the web's Filter popover.
struct BoardFilterPopover: View {
    @Bindable var model: BoardModel

    var body: some View {
        Form {
            Section("Assignees") {
                if model.people.isEmpty { Text("No one on this board yet").foregroundStyle(Palette.tertiary) }
                ForEach(model.people) { p in
                    Toggle(isOn: member(p.id, \.assignees)) {
                        HStack(spacing: 6) {
                            Avatar(name: p.name, color: p.color, image: p.avatar, size: 18)
                            Text(p.id == model.me ? String(localized: "\(p.name) (me)") : p.name)
                        }
                    }
                }
            }
            if !model.labels.isEmpty {
                Section("Labels") {
                    ForEach(model.labels) { l in
                        Toggle(isOn: member(l.id, \.labels)) { LabelChip(name: l.name, tone: l.tone) }
                    }
                }
            }
            Section("Priority") {
                ForEach(Palette.priorities.filter { $0 != "none" }, id: \.self) { p in
                    Toggle(isOn: member(p, \.priority)) { PriorityFlag(priority: p, showsLabel: true) }
                }
            }
            Section {
                Picker("Due", selection: $model.filters.due) {
                    ForEach(BoardFilterSpec.Due.allCases) { Text($0.label).tag($0) }
                }
                Picker("Show", selection: $model.filters.done) {
                    ForEach(BoardFilterSpec.Done.allCases) { Text($0.label).tag($0) }
                }
            }
        }
        .formStyle(.grouped)
        .toggleStyle(.checkbox)
        .frame(width: 320)
        .frame(maxHeight: 520)
        .safeAreaBar(edge: .bottom) {
            HStack {
                Button("Clear All") { model.filters = BoardFilterSpec() }
                    .disabled(model.filters.isEmpty)
                Spacer()
                Button("Save Filter…") { model.sheet = .saveFilter }
                    .disabled(model.filters.isEmpty && model.search.isEmpty)
            }
            .padding(12)
        }
        .accessibilityIdentifier("board.filterPopover")
    }

    private func member(_ id: String, _ key: WritableKeyPath<BoardFilterSpec, [String]>) -> Binding<Bool> {
        Binding(get: { model.filters[keyPath: key].contains(id) }, set: { on in
            if on { if !model.filters[keyPath: key].contains(id) { model.filters[keyPath: key].append(id) } } else { model.filters[keyPath: key].removeAll { $0 == id } }
        })
    }
}

// MARK: - Bulk action bar

/// Two or more tasks selected: Move, Also show on, Assign, Labels, Priority, Due, Done, Archive,
/// Delete, Clear. Liquid Glass, floating over the board's bottom edge.
struct BoardBulkBar: View {
    let model: BoardModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shown = model.selection.count >= 2
        // The animation lives outside the conditional so removal animates too. The glass bar
        // slides up from the edge (never a fade on glass); with Reduce Motion it simply appears.
        ZStack {
            if shown { bar.transition(reduceMotion ? .identity : .move(edge: .bottom)) }
        }
        .motion(Motion.standard, value: shown)
    }

    @ViewBuilder private var bar: some View {
        let ids = model.targets
        Group {
            HStack(spacing: 4) {
                Text("\(model.selection.count) selected")
                    .font(.callout.weight(.semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(model.selection.count)))
                    .motion(Motion.reduced, value: model.selection.count)
                    .padding(.horizontal, 8)
                Divider().frame(height: 18)
                button("Move…", "arrow-right") { model.sheet = .move(ids) }
                button("Also Show On…", "layout-grid") { model.sheet = .alsoShow(ids) }
                button("Assign…", "users") { model.sheet = .assign(ids) }
                button("Labels…", "tag") { model.sheet = .labels(ids) }
                Menu {
                    ForEach(Palette.priorities, id: \.self) { p in Button(Palette.priority(p).label) { model.setPriority(ids, p) } }
                } label: { Label("Priority", lucide: "flag") }
                    .menuStyle(.button).buttonStyle(.borderless).fixedSize()
                button("Due…", "calendar") { model.sheet = .due(ids) }
                button("Done", "circle-check") { model.setDone(ids) }
                button("Archive", "archive") { model.archive(ids) }
                button(ids.count >= BoardModel.confirmDeleteAt ? "Move to Trash…" : "Move to Trash", "trash") { model.requestDelete(ids) }
                Divider().frame(height: 18)
                Button("Clear") { model.clearSelection() }
                    .buttonStyle(.borderless)
                    .keyboardShortcut(.cancelAction)
            }
            .labelStyle(.titleAndIcon)
            .controlSize(.regular)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .glassEffect(.regular, in: Capsule())
            .padding(.bottom, 18)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(String(localized: "\(model.selection.count) tasks selected"))
            .accessibilityIdentifier("board.bulkBar")
        }
    }

    private func button(_ title: LocalizedStringKey, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(title, lucide: icon) }
            .buttonStyle(.borderless)
    }
}

// MARK: - Sheets

struct BoardSheetHost: View {
    let model: BoardModel
    let sheet: BoardModel.Sheet

    var body: some View {
        switch sheet {
        case .moveToBoard(let ids): BoardPlacePicker(model: model, ids: ids, also: false)
        case .alsoShow(let ids): BoardPlacePicker(model: model, ids: ids, also: true)
        case .newList: NameSheet(title: "New List", field: "List name", confirm: "Add List") { model.store.addList($0) }
        case .saveFilter:
            NameSheet(title: "Save Filter", field: "My open bugs", confirm: "Save Filter",
                      note: "Everyone on this board can apply it from Saved Filters.") { model.extras.saveFilter(name: $0, filters: model.filters, q: model.search) }
        case .renameList(let id):
            NameSheet(title: "Rename List", field: "List name", confirm: "Rename", initial: model.store.listName(id)) { model.store.renameList(id, to: $0) }
        case .limit(let id): LimitSheet(model: model, listId: id)
        case .guide: BoardGuideSheet(model: model)
        case .legend: BoardLegendSheet(model: model)
        case .archived: BoardArchivedSheet(model: model)
        case .due(let ids): DueSheet(model: model, ids: ids)
        case .assign(let ids): PickSheet(title: "Assign", model: model, ids: ids, kind: .people)
        case .labels(let ids): PickSheet(title: "Labels", model: model, ids: ids, kind: .labels)
        case .move(let ids): MoveSheet(model: model, ids: ids)
        }
    }
}

/// A one-field sheet: new list, rename, save filter.
private struct NameSheet: View {
    let title: LocalizedStringKey
    let field: LocalizedStringKey
    let confirm: LocalizedStringKey
    var note: LocalizedStringKey?
    var initial = ""
    let done: (String) -> Void
    @State private var text = ""
    @Environment(\.dismiss) private var dismiss

    init(title: LocalizedStringKey, field: LocalizedStringKey, confirm: LocalizedStringKey, note: LocalizedStringKey? = nil, initial: String = "", done: @escaping (String) -> Void) {
        self.title = title; self.field = field; self.confirm = confirm; self.note = note; self.initial = initial; self.done = done
        _text = State(initialValue: initial)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            TextField(field, text: $text).textFieldStyle(.roundedBorder).onSubmit(submit)
            if let note { Text(note).font(.callout).foregroundStyle(Palette.secondary) }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(confirm, action: submit).keyboardShortcut(.defaultAction).buttonStyle(.prominent)
                    .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 380)
    }

    private func submit() {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        done(t)
        dismiss()
    }
}

private struct LimitSheet: View {
    let model: BoardModel
    let listId: String
    @State private var limit = 0
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Limit for \(model.store.listName(listId))").font(.headline)
            Text("The count turns red when the list holds more tasks than this. 0 means no limit.")
                .font(.callout).foregroundStyle(Palette.secondary)
            Stepper(value: $limit, in: 0...200) {
                TextField("Limit", value: $limit, format: .number).textFieldStyle(.roundedBorder).frame(width: 70)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Set Limit") {
                    model.extras.setLimit(listId, limit > 0 ? limit : nil)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction).buttonStyle(.prominent)
            }
        }
        .padding(20)
        .frame(width: 360)
        .onAppear { limit = model.extras.listMeta[listId]?.wipLimit ?? model.lists.first { $0.id == listId }?.wipLimit ?? 0 }
    }
}

private struct DueSheet: View {
    let model: BoardModel
    let ids: [String]
    @State private var date = Date()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let today = model.store.today
        VStack(alignment: .leading, spacing: 12) {
            Text(ids.count == 1 ? "Due Date" : "Due Date for \(ids.count) Tasks").font(.headline)
            HStack {
                Button("Today") { set(today) }
                Button("Tomorrow") { set(DueText.add(1, to: today)) }
                Button("Next Week") { set(DueText.nextWeek(from: today)) }
            }
            DatePicker("Date", selection: $date, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
            HStack {
                Button("Remove Due Date", role: .destructive) { set(nil) }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Set") { set(DueText.day(fromPicker: date)) }.keyboardShortcut(.defaultAction).buttonStyle(.prominent)
            }
        }
        .padding(20)
        .frame(width: 340)
        .onAppear {
            if let d = ids.first.flatMap(model.task)?.dueDate, let p = DueText.pickerDate(d) { date = p }
        }
    }

    private func set(_ day: String?) {
        model.setDue(ids, day)
        dismiss()
    }
}

/// People or labels to toggle on the tasks (a person or label on every task comes off).
private struct PickSheet: View {
    enum Kind { case people, labels }
    let title: LocalizedStringKey
    let model: BoardModel
    let ids: [String]
    let kind: Kind
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let tasks = ids.compactMap(model.task)
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            List {
                switch kind {
                case .people:
                    ForEach(model.people) { p in
                        Toggle(isOn: Binding(get: { !tasks.isEmpty && tasks.allSatisfy { $0.assigneeIds.contains(p.id) } }, set: { _ in model.toggleAssignee(ids, p.id) })) {
                            HStack(spacing: 6) { Avatar(name: p.name, color: p.color, image: p.avatar, size: 18); Text(p.name) }
                        }
                    }
                case .labels:
                    ForEach(model.labels) { l in
                        Toggle(isOn: Binding(get: { !tasks.isEmpty && tasks.allSatisfy { $0.labelIds.contains(l.id) } }, set: { _ in model.toggleLabel(ids, l.id) })) {
                            LabelChip(name: l.name, tone: l.tone)
                        }
                    }
                }
            }
            .toggleStyle(.checkbox)
            .frame(height: 240)
            HStack { Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.defaultAction).buttonStyle(.prominent) }
        }
        .padding(20)
        .frame(width: 320)
    }
}

/// M: a list on this board, or another board.
private struct MoveSheet: View {
    let model: BoardModel
    let ids: [String]
    @State private var list: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(ids.count == 1 ? "Move To" : "Move \(ids.count) Tasks To").font(.headline)
            List(model.lists, selection: $list) { l in Text(l.name).tag(l.id) }
                .frame(height: 180)
            HStack {
                Button("Another Board…") { model.sheet = .moveToBoard(ids) }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Move") {
                    if let list { model.move(ids, to: list, reveal: true) }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction).buttonStyle(.prominent).disabled(list == nil)
            }
        }
        .padding(20)
        .frame(width: 340)
    }
}

/// Another board and one of its lists: to move tasks there, or to also show them there.
private struct BoardPlacePicker: View {
    let model: BoardModel
    let ids: [String]
    let also: Bool
    @State private var board: String?
    @State private var list: String?
    @State private var lists: [BoardDetail.List] = []
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let boards = BoardSection.glances(.shared).filter { $0.id != model.boardId }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        VStack(alignment: .leading, spacing: 12) {
            Text(also ? "Also Show On" : "Move to Another Board").font(.headline)
            if also {
                Text("The task stays here and shows on the other board too, in the list you pick.")
                    .font(.callout).foregroundStyle(Palette.secondary)
            }
            Picker("Board", selection: $board) {
                Text("Choose a board").tag(String?.none)
                ForEach(boards) { b in Text(b.name).tag(Optional(b.id)) }
            }
            Picker("List", selection: $list) {
                Text("Choose a list").tag(String?.none)
                ForEach(lists) { l in Text(l.name).tag(Optional(l.id)) }
            }
            .disabled(lists.isEmpty)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(also ? "Show There" : "Move") {
                    guard let board, let list else { return }
                    let name = boards.first { $0.id == board }?.name ?? ""
                    if also { model.alsoShow(ids, onBoard: board, list: list, boardName: name) } else { model.moveToBoard(ids, list: list, boardName: name, targetBoard: board) }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction).buttonStyle(.prominent).disabled(list == nil)
            }
        }
        .padding(20)
        .frame(width: 380)
        .task(id: board) {
            list = nil
            lists = []
            guard let board else { return }
            lists = await AppState.shared.boardDetail(board)?.lists ?? []
            list = lists.first?.id
        }
    }
}

// MARK: - Guide and legend

/// The board's guide: Markdown everyone reads, members edit. Opens by itself once per version.
private struct BoardGuideSheet: View {
    let model: BoardModel
    @State private var editing = false
    @State private var draft = ""
    @Environment(\.dismiss) private var dismiss

    private var canEdit: Bool { AccountStore.shared.myRole != "guest" }

    var body: some View {
        let guide = model.extras.guide
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(lucide: "book-open", size: 18)
                Text("How \(model.name) Works").font(.title3.weight(.semibold))
                Spacer()
            }
            if editing {
                TextEditor(text: $draft)
                    .font(.body.monospaced())
                    .frame(minHeight: 280)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .background(Palette.raised, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text("\(draft.count) of \(BoardGuideText.maxLength) characters · Markdown").font(.subheadline).foregroundStyle(Palette.tertiary)
            } else if guide.isEmpty {
                EmptyState("No Guide Yet", icon: "book-open", message: canEdit ? "Write down how this board works: what each list means, who picks up what, which labels to use." : "The board's members haven't written one yet.")
                    .frame(minHeight: 200)
            } else {
                ScrollView {
                    MarkdownText(guide).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
                }
                .frame(minHeight: 200, maxHeight: 420)
            }
            BoardLegendContent(model: model)
            HStack {
                if canEdit && !editing {
                    Button(guide.isEmpty ? "Write a Guide" : "Edit") { draft = guide; editing = true }
                }
                Spacer()
                if editing {
                    Button("Cancel", role: .cancel) { editing = false }.keyboardShortcut(.cancelAction)
                    Button("Save") {
                        model.extras.setGuide(draft)
                        UserDefaults.standard.set(BoardGuideText.hash(model.extras.guide), forKey: "guideSeen.\(model.boardId)")
                        editing = false
                    }
                    .keyboardShortcut(.defaultAction).buttonStyle(.prominent)
                } else {
                    Button("Done") { dismiss() }.keyboardShortcut(.defaultAction).buttonStyle(.prominent)
                }
            }
        }
        .padding(20)
        .frame(width: 560)
        .onAppear { UserDefaults.standard.set(BoardGuideText.hash(guide), forKey: "guideSeen.\(model.boardId)") }
        .accessibilityIdentifier("board.guide")
    }
}

private struct BoardLegendSheet: View {
    let model: BoardModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Legend").font(.title3.weight(.semibold))
            BoardLegendContent(model: model)
            HStack { Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.defaultAction).buttonStyle(.prominent) }
        }
        .padding(20)
        .frame(width: 420)
    }
}

/// The lists in order (with their limits and the completion list) and the labels with colours.
private struct BoardLegendContent: View {
    let model: BoardModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Lists").font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(Array(model.lists.enumerated()), id: \.element.id) { i, l in
                HStack(spacing: 8) {
                    Circle().fill(Palette.list(i)).frame(width: 9, height: 9)
                    Text(l.name)
                    let notes = notes(l)
                    if !notes.isEmpty { Text(notes).foregroundStyle(Palette.secondary) }
                }
                .font(.callout)
            }
            if !model.labels.isEmpty {
                Text("Labels").font(.headline).padding(.top, 4).accessibilityAddTraits(.isHeader)
                BoardFlowLayout(spacing: 6) {
                    ForEach(model.labels) { LabelChip(name: $0.name, tone: $0.tone) }
                }
            }
        }
    }

    private func notes(_ l: BoardDetail.List) -> String {
        var n: [String] = []
        if l.id == model.completionListId { n.append(String(localized: "tasks moved here are done")) }
        if let w = model.extras.listMeta[l.id]?.wipLimit ?? l.wipLimit { n.append(w == 1 ? String(localized: "limit 1 task") : String(localized: "limit \(w) tasks")) }
        if let s = model.extras.listMeta[l.id]?.staleDays { n.append(String(localized: "flags tasks idle for more than \(s) days")) }
        return n.joined(separator: " · ")
    }
}

/// Wraps its children onto lines (label chips).
struct BoardFlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 400
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { y += line + spacing; x = 0; line = 0 }
            x += size.width + spacing
            line = max(line, size.height)
            widest = max(widest, x)
        }
        return CGSize(width: min(widest, width), height: y + line)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, line: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX { y += line + spacing; x = bounds.minX; line = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            line = max(line, size.height)
        }
    }
}

// MARK: - Archived items

/// Archived tasks and lists of this board, each with Restore.
private struct BoardArchivedSheet: View {
    let model: BoardModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let tasks = model.extras.archivedTasks
        let lists = model.extras.archivedLists
        VStack(alignment: .leading, spacing: 12) {
            Text("Archived Items").font(.title3.weight(.semibold))
            if tasks.isEmpty && lists.isEmpty {
                EmptyState("Nothing Archived", icon: "archive", message: "Archived tasks and lists of this board show up here.")
                    .frame(height: 220)
            } else {
                List {
                    if !tasks.isEmpty {
                        Section("Tasks") {
                            ForEach(tasks) { t in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(t.title).font(.taskName)
                                        Text([t.key, model.store.listName(t.listId)].filter { !$0.isEmpty }.joined(separator: " · "))
                                            .font(.subheadline).foregroundStyle(Palette.secondary)
                                    }
                                    Spacer()
                                    Button("Restore") { model.restore([t.id]) }
                                }
                            }
                        }
                    }
                    if !lists.isEmpty {
                        Section("Lists") {
                            ForEach(lists) { l in
                                HStack {
                                    Text(l.name)
                                    Spacer()
                                    Button("Restore") {
                                        Task { try? await model.extras.restoreList(l); await model.load(quietly: true) }
                                    }
                                }
                            }
                        }
                    }
                }
                .frame(height: 320)
            }
            HStack { Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.defaultAction).buttonStyle(.prominent) }
        }
        .padding(20)
        .frame(width: 480)
    }
}
