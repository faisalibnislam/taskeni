import AppKit
import SwiftUI
import TaskeniKit

/// The Board view: lists as columns side by side, scrolling sideways, with cards dragged between
/// and within them; or, with Rows on, swimlanes across the columns. Columns and lanes draw lazily.
struct BoardColumnsView: View {
    let model: BoardModel

    static let columnWidth: CGFloat = 284

    var body: some View {
        if model.effectiveLaneBy == .none {
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(Array(model.lists.enumerated()), id: \.element.id) { i, list in
                        BoardColumn(model: model, list: list, index: i)
                            .frame(width: Self.columnWidth)
                    }
                    AddListColumn(model: model)
                        .frame(width: Self.columnWidth)
                }
                .padding(.horizontal, Metrics.pageMargin)
                .padding(.vertical, 12)
                .frame(maxHeight: .infinity, alignment: .top)
            }
            .scrollIndicators(.visible)
        } else {
            BoardLanesView(model: model)
        }
    }
}

// MARK: - Drop helper

extension View {
    /// Accepts tasks dragged from a card or row (Taskeni's own type only, never text); `targeted`
    /// follows the drag over this view.
    func taskDrop(targeted: Binding<Bool>, _ action: @escaping ([TaskDragItem]) -> Void) -> some View {
        dropDestination(for: TaskDragItem.self) { items, _ in
            targeted.wrappedValue = false
            action(items)
        }
        .onDropSessionUpdated { s in
            switch s.phase {
            case .entering, .active: if !targeted.wrappedValue { targeted.wrappedValue = true }
            default: if targeted.wrappedValue { targeted.wrappedValue = false }
            }
        }
    }

    /// A card that can be dragged (a `TaskDragItem`: moves inside Taskeni, a link or "KEY Title —
    /// link" in other apps), with the card itself as the preview. While the drag lasts the board
    /// knows which cards are moving, so they dim in place.
    func taskDrag(_ task: BoardTask, model: BoardModel) -> some View {
        let item = TaskDragItem(task, boardId: model.boardId)
        return draggable(item) {
            BoardCard(task: task, model: model)
                .frame(width: BoardColumnsView.columnWidth - 20)
                .rotationEffect(.degrees(-1.5))
        }
        .onDragSessionUpdated { s in
            switch s.phase {
            case .initial, .active:
                let ids = Set(model.dragged([task.id]))
                if model.dragging != ids { model.dragging = ids }
            default:
                if !model.dragging.isEmpty { model.dragging = [] }
                if model.dropMarker != nil { model.dropMarker = nil }
            }
        }
    }
}

extension View {
    /// A task's clicks: a click selects it at once (⌘ adds or removes it, ⇧ selects the range) and
    /// the second click of a double-click opens its page. One single-tap gesture reads the click
    /// count from the event, as AppKit views do, so a click never waits for the double-click
    /// interval (a count-2 gesture beside it makes the single tap wait).
    func boardTaps(_ model: BoardModel, _ id: String) -> some View {
        onTapGesture {
            let event = NSApp.currentEvent
            let flags = event?.modifierFlags ?? NSEvent.modifierFlags
            let modifiers: EventModifiers = flags.contains(.command) ? .command : flags.contains(.shift) ? .shift : []
            if (event?.clickCount ?? 1) >= 2, modifiers.isEmpty {
                model.openPage(id)
            } else {
                model.click(id, modifiers: modifiers)
            }
        }
    }
}

extension BoardModel {
    /// Where dropped ids go: the whole selection when the dragged card is part of it.
    func dragged(_ items: [String]) -> [String] {
        guard let id = items.first, task(id) != nil, !id.hasPrefix("pending-") else { return [] }
        return selection.contains(id) && selection.count > 1 ? targets : items.filter { task($0) != nil }
    }

    /// The index a card dropped on `target` takes: its place, or after it when coming from above
    /// in the same list (so a card can move down by one).
    func dropIndex(_ id: String, onto target: BoardTask) -> Int? {
        let all = store.tasks.filter { $0.listId == target.listId }.sorted { $0.order < $1.order }
        let siblings = all.filter { $0.id != id }
        guard let at = siblings.firstIndex(where: { $0.id == target.id }) else { return nil }
        if let from = all.firstIndex(where: { $0.id == id }), let to = all.firstIndex(where: { $0.id == target.id }), from < to { return at + 1 }
        return at
    }
}

// MARK: - How a card is drawn

/// The board-wide state a card shows, read once per column (not once per card), so moving the
/// keyboard or the selection re-draws only the cards whose look changes.
struct BoardMarks {
    let focused: String?
    let selection: Set<String>
    let ring: Bool
    let dragging: Set<String>
    let marker: BoardModel.DropMarker?
    let flashed: String?

    @MainActor init(_ model: BoardModel) {
        self.init(focused: model.focused, selection: model.selection, ring: model.hasKeyFocus, dragging: model.dragging,
                  marker: model.dropMarker, flashed: model.flashed)
    }

    init(focused: String?, selection: Set<String>, ring: Bool, dragging: Set<String> = [], marker: BoardModel.DropMarker? = nil, flashed: String? = nil) {
        self.focused = focused
        self.selection = selection
        self.ring = ring
        self.dragging = dragging
        self.marker = marker
        self.flashed = flashed
    }

    /// Selected: in the selection, or the clicked card when nothing else is selected.
    func selected(_ id: String) -> Bool { selection.contains(id) || (selection.isEmpty && focused == id) }

    func look(_ id: String) -> CardLook {
        CardLook(selected: selected(id),
                 ring: ring && focused == id && !selection.isEmpty,
                 dimmed: dragging.contains(id),
                 marker: marker?.id == id ? (marker!.after ? .bottom : .top) : nil,
                 flashed: flashed == id)
    }
}

/// A card's selection, keyboard focus ring (only while the board has keyboard focus and several
/// cards are selected, to show where the arrows move from), drag dimming, insertion line and flash.
struct CardLook: Equatable {
    var selected = false
    var ring = false
    var dimmed = false
    var marker: VerticalEdge?
    var flashed = false
}

// MARK: - A card in place

/// A card with its click, double-click, menu, drag and drop. Equatable on what it shows, so a
/// column re-draws only the cards that changed.
struct BoardCardCell: View, Equatable {
    let model: BoardModel
    let task: BoardTask
    /// The lane the card sits in (Rows on), so a drop on it can change that lane's field.
    var lane: String?
    var look = CardLook()

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.model === b.model && a.task == b.task && a.lane == b.lane && a.look == b.look
    }

    var body: some View {
        BoardCard(task: task, model: model, look: look)
            .boardTaps(model, task.id)
            .contextMenu { BoardTaskMenu(model: model, task: task) }
            .taskDrag(task, model: model)
            .dropDestination(for: TaskDragItem.self) { items, _ in
                model.dropMarker = nil
                let local = items.filter { $0.boardId == model.boardId || $0.boardId == nil }.map(\.id)
                let ids = model.dragged(local).filter { $0 != task.id }
                if let first = ids.first {
                    model.drop(ids, list: task.listId, lane: lane, index: model.dropIndex(first, onto: task))
                }
                let foreign = items.filter { $0.boardId != nil && $0.boardId != model.boardId }
                if !foreign.isEmpty { model.receive(foreign, list: task.listId) }
            }
            .onDropSessionUpdated { s in
                switch s.phase {
                case .entering, .active: model.markDrop(over: task, active: true)
                default: model.markDrop(over: task, active: false)
                }
            }
            .accessibilityAction(named: task.done ? "Mark as Not Done" : "Mark as Done") { model.setDone([task.id]) }
            .accessibilityAction(named: "Open") { model.openPage(task.id) }
            .accessibilityAction(named: "Select") { model.click(task.id, modifiers: .command) }
            .id(task.id)
    }
}

// MARK: - Column

private struct BoardColumn: View {
    let model: BoardModel
    let list: BoardDetail.List
    let index: Int
    @State private var targeted = false

    var body: some View {
        let tasks = model.tasks(in: list.id)
        let marks = BoardMarks(model)
        VStack(spacing: 0) {
            BoardColumnHeader(model: model, list: list, index: index, shown: tasks)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(tasks) { BoardCardCell(model: model, task: $0, look: marks.look($0.id)).equatable() }
                        if tasks.isEmpty {
                            Text(model.filtersActive || !model.search.isEmpty ? "No matching tasks" : "No tasks yet")
                                .font(.callout)
                                .foregroundStyle(Palette.tertiary)
                                .frame(maxWidth: .infinity, minHeight: 56)
                                .background {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(Palette.separator, style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                                }
                        }
                    }
                    .padding(.horizontal, 8)
                    // Add Task (or the composer) follows the last card, where the next card will
                    // go, as on iPhone and iPad.
                    BoardComposer(model: model, listId: list.id, listName: list.name)
                        .padding(8)
                        .id("end")
                }
                .scrollIndicators(.automatic)
                .onChange(of: model.focused) { _, id in
                    if let id, tasks.contains(where: { $0.id == id }) { Motion.perform(Motion.standard) { proxy.scrollTo(id) } }
                }
                .onChange(of: tasks.count) { old, new in
                    if new > old, model.composerList == list.id { Motion.perform(Motion.move) { proxy.scrollTo("end", anchor: .bottom) } }
                }
                .onChange(of: model.composerList) { _, id in
                    if id == list.id { Motion.perform(Motion.move) { proxy.scrollTo("end", anchor: .bottom) } }
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(targeted ? Palette.highlightFill : Palette.sunken, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay { if targeted { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Palette.highlight, lineWidth: 2) } }
        .motion(Motion.snappy, value: targeted)
        // Dropped on the column (header, gaps, empty space): to the end of this list.
        .taskDrop(targeted: $targeted) { items in
            model.dropMarker = nil
            model.receive(items, list: list.id)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "\(list.name), \(tasks.count) tasks"))
    }
}

/// A column's header: colour dot, name, count (or count/limit, red when over), the completion
/// mark, the list's total, + and the column menu.
struct BoardColumnHeader: View {
    let model: BoardModel
    let list: BoardDetail.List
    let index: Int
    let shown: [BoardTask]

    var body: some View {
        let count = model.derived.totalIn[list.id] ?? 0
        let limit = model.extras.listMeta[list.id]?.wipLimit ?? list.wipLimit
        let over = limit.map { count > $0 } ?? false
        HStack(spacing: 6) {
            Circle().fill(Palette.list(index)).frame(width: 9, height: 9).accessibilityHidden(true)
            Text(list.name)
                .font(.body.weight(.semibold))
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
            Text(limit.map { "\(count)/\($0)" } ?? "\(count)")
                .font(.subheadline.weight(.medium))
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(count)))
                .foregroundStyle(over ? Palette.danger : Palette.secondary)
                .help(limit.map { over ? String(localized: "Over the limit of \($0)") : String(localized: "Limit \($0) tasks") } ?? "")
            if list.id == model.completionListId {
                Icon("circle-check", size: 13, relativeTo: .subheadline, label: String(localized: "Completes tasks moved here"))
                    .foregroundStyle(Palette.success)
                    .help("Tasks moved here are done")
            }
            Spacer(minLength: 4)
            if let total = model.total(shown) {
                Text(total).font(.subheadline.weight(.medium)).monospacedDigit().foregroundStyle(Palette.secondary)
            }
            Button { model.composerList = list.id } label: {
                Image(lucide: "plus", size: 15).frame(width: 22, height: 22).contentShape(Rectangle())
            }
                .buttonStyle(.borderless)
                .foregroundStyle(Palette.secondary)
                .help("Add a task to \(list.name) (N)")
                .accessibilityLabel(String(localized: "Add a task to \(list.name)"))
            Menu {
                BoardColumnMenu(model: model, list: list, index: index)
            } label: {
                Image(lucide: "ellipsis", size: 15).frame(width: 22, height: 22).contentShape(Rectangle())
            }
            .menuStyle(.button).buttonStyle(.borderless)
            .menuIndicator(.hidden)
            .fixedSize()
            .foregroundStyle(Palette.secondary)
            .help("List options")
            .accessibilityLabel(String(localized: "\(list.name) options"))
            .accessibilityIdentifier("board.column.menu.\(list.id)")
        }
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .padding(.vertical, 9)
        .contentShape(Rectangle())
        .contextMenu { BoardColumnMenu(model: model, list: list, index: index) }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The column menu: add, rename, limit, move, sort, totals, archive.
struct BoardColumnMenu: View {
    let model: BoardModel
    let list: BoardDetail.List
    let index: Int

    var body: some View {
        Button { model.composerList = list.id } label: { Label("Add Task", lucide: "plus") }
        Button { model.sheet = .renameList(list.id) } label: { Label("Rename List…", lucide: "pencil") }
        Button { model.sheet = .limit(list.id) } label: { Label("Set Limit…", lucide: "gauge") }
        Divider()
        if index > 0 {
            Button { model.moveList(list.id, by: -1) } label: { Label("Move Left", lucide: "arrow-left") }
        }
        if index < model.lists.count - 1 {
            Button { model.moveList(list.id, by: 1) } label: { Label("Move Right", lucide: "arrow-right") }
        }
        Menu {
            ForEach([BoardOrder.due, .priority, .title, .updated] + (model.extras.votesOn ? [.votes] : [])) { o in
                Button(o.label) { model.sortList(list.id, by: o) }
            }
        } label: { Label("Sort List By", lucide: "arrow-up-down") }
        Menu {
            Picker("Totals", selection: Binding(get: { model.extras.listTotals?.source ?? "" }, set: { s in
                model.extras.setListTotals(s.isEmpty ? nil : BoardListTotals(source: s, op: model.extras.listTotals?.op ?? "sum"))
            })) {
                Text("None").tag("")
                ForEach(model.totalChoices, id: \.source) { Text($0.name).tag($0.source) }
            }
            .pickerStyle(.inline)
            if let t = model.extras.listTotals {
                Divider()
                Picker("Show", selection: Binding(get: { t.op }, set: { model.extras.setListTotals(BoardListTotals(source: t.source, op: $0)) })) {
                    Text("Sum").tag("sum")
                    Text("Average").tag("avg")
                }
                .pickerStyle(.inline)
            }
        } label: { Label("List Totals", lucide: "calculator") }
        Divider()
        Button { model.archiveList(list) } label: { Label("Archive List", lucide: "archive") }
    }
}

// MARK: - Composer

/// The column's bottom row: "Add Task", which becomes a field (Return adds and stays open; Esc
/// or an empty field closes it). N opens it on the focused card's list.
struct BoardComposer: View {
    let model: BoardModel
    let listId: String
    let listName: String
    var lane: String?
    @State private var draft = ""
    @FocusState private var focused: Bool

    private var open: Bool { model.composerList == listId && model.composerLane == lane }

    var body: some View {
        if open {
            VStack(alignment: .leading, spacing: 6) {
                TextField("Task name", text: $draft, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.taskName)
                    .lineLimit(1...4)
                    .padding(8)
                    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Palette.accent, lineWidth: 1) }
                    .focused($focused)
                    .onSubmit(add)
                    .onKeyPress(.escape) { close(); return .handled }
                    .accessibilityIdentifier("board.newTask")
                HStack {
                    Button("Add Task", action: add)
                        .buttonStyle(.prominent)
                        .controlSize(.small)
                        .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button("Cancel", action: close)
                        .buttonStyle(.borderless)
                        .controlSize(.small)
                    Spacer()
                }
            }
            .onAppear { focused = true }
            .onChange(of: focused) { _, on in
                if !on, draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, model.composerList == listId { close() }
            }
        } else {
            Button {
                model.composerLane = lane
                model.composerList = listId
            } label: {
                Label("Add Task", lucide: "plus")
                    .font(.callout)
                    .foregroundStyle(Palette.secondary)
                    .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
                    .padding(.horizontal, 6)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .rowHighlight()
            .accessibilityLabel(String(localized: "Add a task to \(listName)"))
            .accessibilityIdentifier("board.column.add.\(listId)")
        }
    }

    private func add() {
        let text = draft.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        model.add(text, list: listId, lane: lane)
        draft = ""
        focused = true
    }

    private func close() {
        draft = ""
        focused = false
        if model.composerList == listId { model.composerList = nil; model.composerLane = nil }
    }
}

// MARK: - Add a list

private struct AddListColumn: View {
    let model: BoardModel
    @State private var name = ""
    @State private var editing = false
    @FocusState private var focused: Bool

    var body: some View {
        Group {
            if editing {
                VStack(alignment: .leading, spacing: 6) {
                    TextField("List name", text: $name)
                        .textFieldStyle(.roundedBorder)
                        .focused($focused)
                        .onSubmit(add)
                        .onKeyPress(.escape) { editing = false; return .handled }
                    HStack {
                        Button("Add List", action: add).buttonStyle(.prominent).controlSize(.small)
                            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                        Button("Cancel") { editing = false; name = "" }.buttonStyle(.borderless).controlSize(.small)
                    }
                }
                .padding(10)
                .background(Palette.sunken, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .onAppear { focused = true }
            } else {
                Button { editing = true } label: {
                    Label("Add List", lucide: "plus")
                        .font(.body.weight(.medium))
                        .foregroundStyle(Palette.secondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Palette.separator, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("board.addList")
            }
        }
    }

    private func add() {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { return }
        model.store.addList(n)
        name = ""
        focused = true
    }
}

// MARK: - Swimlanes

/// Rows on: a header row of list names, then a lane per value (fold, count, total) with a cell
/// per list. Dropping a card in another lane changes that field; lanes draw lazily.
private struct BoardLanesView: View {
    let model: BoardModel

    var body: some View {
        let rows = model.laneRows()
        let lists = model.lists
        ScrollView([.horizontal, .vertical]) {
            LazyVStack(alignment: .leading, spacing: 10, pinnedViews: [.sectionHeaders]) {
                Section {
                    ForEach(rows) { row in
                        LaneRowView(model: model, row: row, lists: lists)
                    }
                } header: {
                    HStack(spacing: 12) {
                        ForEach(Array(lists.enumerated()), id: \.element.id) { i, list in
                            BoardColumnHeader(model: model, list: list, index: i, shown: model.tasks(in: list.id))
                                .frame(width: BoardColumnsView.columnWidth)
                                .background(Palette.sunken, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                    .padding(.vertical, 6)
                    .background(Palette.page)
                }
            }
            .padding(.horizontal, Metrics.pageMargin)
            .padding(.bottom, 16)
        }
    }
}

private struct LaneRowView: View {
    let model: BoardModel
    let row: BoardModel.LaneRow
    let lists: [BoardDetail.List]

    var body: some View {
        let folded = model.collapsedLanes.contains(row.lane.key)
        VStack(alignment: .leading, spacing: 6) {
            Button { Motion.perform(Motion.standard) { model.toggleLane(row.lane.key) } } label: {
                HStack(spacing: 8) {
                    Image(lucide: "chevron-right", size: 13)
                        .rotationEffect(.degrees(folded ? 0 : 90))
                        .foregroundStyle(Palette.secondary)
                    if let user = row.lane.userId, let p = model.people.first(where: { $0.id == user }) {
                        Avatar(name: p.name, color: p.color, image: p.avatar, size: 18)
                    } else if let tone = row.lane.tone {
                        Circle().fill(Tone.of(tone).dot).frame(width: 9, height: 9)
                    } else if model.effectiveLaneBy == .priority, row.lane.key != "none" {
                        PriorityFlag(priority: row.lane.key)
                    }
                    Text(row.lane.name).font(.body.weight(.semibold)).foregroundStyle(row.lane.key == laneNone ? Palette.secondary : Palette.ink)
                    Text("\(row.count)").font(.subheadline).monospacedDigit().foregroundStyle(Palette.secondary)
                        .contentTransition(.numericText(value: Double(row.count)))
                    if let total = model.total(row.cells.values.flatMap { $0 }) {
                        Text(total).font(.subheadline.weight(.medium)).monospacedDigit().foregroundStyle(Palette.secondary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "\(row.lane.name), \(row.count) tasks"))
            .accessibilityValue(folded ? String(localized: "Collapsed") : String(localized: "Expanded"))
            .accessibilityAddTraits(.isHeader)
            if !folded {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(lists) { list in
                        LaneCell(model: model, list: list, lane: row.lane.key, tasks: row.cells[list.id] ?? [])
                            .frame(width: BoardColumnsView.columnWidth)
                    }
                }
            }
        }
        .padding(.top, 4)
    }
}

private struct LaneCell: View {
    let model: BoardModel
    let list: BoardDetail.List
    let lane: String
    let tasks: [BoardTask]
    @State private var targeted = false

    var body: some View {
        let marks = BoardMarks(model)
        VStack(spacing: 8) {
            ForEach(tasks) { BoardCardCell(model: model, task: $0, lane: lane, look: marks.look($0.id)).equatable() }
            BoardComposer(model: model, listId: list.id, listName: list.name, lane: lane)
        }
        .padding(8)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .top)
        .background(targeted ? Palette.highlightFill : Palette.sunken.opacity(0.7), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay { if targeted { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Palette.highlight, lineWidth: 2) } }
        .taskDrop(targeted: $targeted) { items in
            model.dropMarker = nil
            model.receive(items, list: list.id, lane: lane)
        }
    }
}
