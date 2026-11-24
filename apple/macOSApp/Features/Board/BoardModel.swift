import AppKit
import Foundation
import Observation
import SwiftUI
import TaskeniKit

/// One board on the Mac: the shared `BoardStore` (lists, tasks, moves, adds, live refresh) plus
/// `BoardExtras` (the synced store's fields, votes, guide, …), and what the Mac adds on top: the
/// web's full filters, sort, swimlanes, selection and bulk actions.
///
/// Everything the views draw comes from `derived`, worked out once per change of the tasks, the
/// extras or the filters, never in a view's body.
@MainActor
@Observable
final class BoardModel {
    let boardId: String
    let store: BoardStore
    let extras: BoardExtras
    @ObservationIgnored let state: AppState
    @ObservationIgnored private let api: TaskeniAPI?

    init(boardId: String, state: AppState = .shared) {
        self.boardId = boardId
        self.state = state
        let api = BoardDemoAPI.make() ?? state.session.api()
        self.api = api
        store = BoardStore(boardId: boardId, state: state, api: api)
        extras = BoardExtras(boardId: boardId, state: state)
        let d = UserDefaults.standard
        sort = d.string(forKey: "boardSort.\(boardId)").flatMap(BoardOrder.init(rawValue:)) ?? .list
        laneBy = d.string(forKey: "boardLanes.\(boardId)").flatMap(LaneBy.init(rawValue:)) ?? .none
        collapsedLanes = Set(d.stringArray(forKey: "boardLanesCollapsed.\(boardId)") ?? [])
        calendarMode = d.string(forKey: "boardCalendar.\(boardId)").flatMap(CalendarMode.init(rawValue:)) ?? .month
    }

    // MARK: settings the person picks

    var filters = BoardFilterSpec() { didSet { if filters != oldValue { bump() } } }
    var search = "" { didSet { if search != oldValue { bump() } } }
    var showSnoozed = false { didSet { if showSnoozed != oldValue { bump() } } }
    var showOlder = false {
        didSet {
            guard showOlder != oldValue else { return }
            bump()
            Task { await extras.loadCold(showOlder) }
        }
    }
    var sort: BoardOrder { didSet { UserDefaults.standard.set(sort.rawValue, forKey: "boardSort.\(boardId)"); bump() } }
    var laneBy: LaneBy { didSet { UserDefaults.standard.set(laneBy.rawValue, forKey: "boardLanes.\(boardId)"); bump() } }
    var collapsedLanes: Set<String> { didSet { UserDefaults.standard.set(Array(collapsedLanes), forKey: "boardLanesCollapsed.\(boardId)") } }

    enum CalendarMode: String, CaseIterable, Identifiable {
        case month, week, agenda
        var id: String { rawValue }
        var label: String {
            switch self {
            case .month: String(localized: "Month")
            case .week: String(localized: "Week")
            case .agenda: String(localized: "Agenda")
            }
        }
    }
    var calendarMode: CalendarMode { didSet { UserDefaults.standard.set(calendarMode.rawValue, forKey: "boardCalendar.\(boardId)") } }

    var view: BoardViewKind {
        get { store.view }
        set { store.view = newValue }
    }

    /// Quick filter: only my tasks (the people filter holding just me).
    var mine: Bool {
        get { me.map { filters.assignees == [$0] } ?? false }
        set { filters.assignees = newValue ? (me.map { [$0] } ?? []) : [] }
    }
    var dueThisWeek: Bool {
        get { filters.due == .week }
        set { filters.due = newValue ? .week : .any }
    }
    var hideDone: Bool {
        get { filters.done == .open }
        set { filters.done = newValue ? .open : .any }
    }

    var filtersActive: Bool { !filters.isEmpty }
    func clearFilters() { filters = BoardFilterSpec(); search = "" }

    func apply(_ saved: SavedBoardFilter) {
        filters = saved.filters
        search = saved.q ?? ""
    }

    // MARK: local edits shown before the server answers

    /// Tasks changed here (assignees, labels, priority, due) until the board reloads.
    private var overrides: [String: BoardTask] = [:] { didSet { bump() } }
    /// Tasks archived, deleted or snoozed here, hidden until the board reloads without them.
    private var hidden: Set<String> = [] { didSet { bump() } }
    private var revision = 0
    private func bump() { revision += 1 }

    // MARK: derived

    struct Derived {
        /// Every task the board shows before filters (not hidden, snoozed or old).
        var all: [BoardTask] = []
        /// After filters and search.
        var shown: [BoardTask] = []
        /// Shown tasks per list, in the Board view's order (list order, or votes).
        var byList: [String: [BoardTask]] = [:]
        /// Every task in each list before filters (WIP counts).
        var totalIn: [String: Int] = [:]
        var snoozedCount = 0
        var olderCount = 0
        var byId: [String: BoardTask] = [:]
    }

    @ObservationIgnored private var cache: (tasks: [BoardTask], revision: Int, extras: Int, today: String, value: Derived)?

    var derived: Derived {
        let tasks = store.tasks
        let rev = revision
        let ex = extras.revision
        let today = store.today
        if let c = cache, c.revision == rev, c.extras == ex, c.today == today, c.tasks == tasks { return c.value }
        let value = derive(tasks, today: today)
        cache = (tasks, rev, ex, today, value)
        return value
    }

    private func derive(_ source: [BoardTask], today: String) -> Derived {
        var d = Derived()
        let cutoff = Date().timeIntervalSince1970 * 1000 - 60 * 86_400_000
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var all: [BoardTask] = []
        all.reserveCapacity(source.count)
        for raw in source where !hidden.contains(raw.id) {
            let t = overrides[raw.id] ?? raw
            if let s = extras.tasks[t.id]?.snoozedUntil, s > today {
                d.snoozedCount += 1
                if !showSnoozed { continue }
            }
            if t.done, let at = t.completedAt, at < cutoff {
                d.olderCount += 1
                if !showOlder { continue }
            }
            all.append(t)
        }
        d.all = all
        d.shown = all.filter { filters.passes($0, q: q, today: today, description: q.isEmpty ? nil : extras.tasks[$0.id]?.description) }
        for t in all { d.totalIn[t.listId, default: 0] += 1 }
        let byVotes = sort == .votes && extras.votesOn
        d.byList = Dictionary(grouping: d.shown, by: \.listId).mapValues { list in
            let ordered = list.sorted { $0.order < $1.order }
            return byVotes ? BoardOrder.votes.sorted(ordered, listIndex: [:], updated: { _ in 0 }, votes: extras.voteCount) : ordered
        }
        d.byId = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return d
    }

    var lists: [BoardDetail.List] { store.lists }
    @ObservationIgnored private var listIndexCache: (ids: [String], value: [String: Int])?
    /// Each list's position, worked out once per change of the lists.
    var listIndex: [String: Int] {
        let ids = lists.map(\.id)
        if let c = listIndexCache, c.ids == ids { return c.value }
        let value = Dictionary(ids.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        listIndexCache = (ids, value)
        return value
    }
    var me: String? { store.me ?? (state.isDemo ? "u_priya" : nil) }
    var people: [Person] { store.detail?.people ?? [] }
    var labels: [LabelTag] { store.detail?.labels ?? [] }
    var completionListId: String? { store.completionListId }
    var name: String { store.detail?.name ?? glance?.name ?? String(localized: "Board") }
    var glance: HomeData.BoardGlance? { state.home?.boards.first { $0.id == boardId } }
    var laneBoard: LaneBoard {
        LaneBoard(memberIds: extras.memberIds.isEmpty ? people.map(\.id) : extras.memberIds, labels: labels, fields: extras.fields)
    }
    var effectiveLaneBy: LaneBy { Lanes.clean(laneBy, board: laneBoard) }

    func tasks(in listId: String) -> [BoardTask] { derived.byList[listId] ?? [] }
    func task(_ id: String) -> BoardTask? { derived.byId[id] }

    /// Shown tasks in the List and Table order.
    @ObservationIgnored private var sortCache: (revision: Int, extras: Int, sort: BoardOrder, tasks: [BoardTask], rows: [BoardTask])?
    var sortedRows: [BoardTask] {
        let d = derived
        if let c = sortCache, c.revision == revision, c.extras == extras.revision, c.sort == sort, c.tasks == d.shown { return c.rows }
        let rows = sort.sorted(d.shown, listIndex: listIndex, updated: { [extras] in extras.tasks[$0.id]?.updatedAt ?? $0.createdAt }, votes: extras.voteCount)
        sortCache = (revision, extras.revision, sort, d.shown, rows)
        return rows
    }

    /// Shown tasks by due date (Calendar), each day by time then list order.
    @ObservationIgnored private var dueCache: (revision: Int, extras: Int, tasks: [BoardTask], value: [String: [BoardTask]])?
    func tasksByDue() -> [String: [BoardTask]] {
        let d = derived
        if let c = dueCache, c.revision == revision, c.extras == extras.revision, c.tasks == d.shown { return c.value }
        let value = Dictionary(grouping: d.shown.filter { $0.dueDate != nil }, by: { $0.dueDate! })
            .mapValues { $0.sorted { ($0.done ? 1 : 0, $0.dueTime ?? "99", $0.order) < ($1.done ? 1 : 0, $1.dueTime ?? "99", $1.order) } }
        dueCache = (revision, extras.revision, d.shown, value)
        return value
    }

    /// The shown tasks as Timeline bars.
    @ObservationIgnored private var timelineCache: (tasks: [BoardTask], today: String, value: BoardTimeline)?
    func timeline() -> BoardTimeline {
        let shown = derived.shown
        let today = store.today
        if let c = timelineCache, c.today == today, c.tasks == shown { return c.value }
        let value = BoardTimeline(tasks: shown, today: today)
        timelineCache = (shown, today, value)
        return value
    }

    /// Open tasks with no due date (the Calendar's Unscheduled tray).
    var unscheduled: [BoardTask] { derived.shown.filter { $0.dueDate == nil && !$0.done } }

    /// Projected occurrences of the board's recurring series between two days.
    func projected(from: String, to: String) -> [String: [BoardSeries]] {
        var out: [String: [BoardSeries]] = [:]
        for s in extras.series {
            for day in Recurrence.projected(s, from: from, to: to, today: store.today) { out[day, default: []].append(s) }
        }
        return out
    }

    /// The shown tasks grouped by list, each list in the List view's sort.
    func listGroups() -> [(list: BoardDetail.List, tasks: [BoardTask])] {
        let rows = sortedRows
        let grouped = Dictionary(grouping: rows, by: \.listId)
        return lists.map { ($0, grouped[$0.id] ?? []) }
    }

    // MARK: lanes

    struct LaneRow: Identifiable {
        let lane: Lane
        let cells: [String: [BoardTask]]
        let count: Int
        var id: String { lane.key }
    }

    func laneRows() -> [LaneRow] {
        let by = effectiveLaneBy
        guard by != .none else { return [] }
        let board = laneBoard
        let d = derived
        var cells: [String: [String: [BoardTask]]] = [:]
        var keys: [String] = []
        for l in lists {
            for t in d.byList[l.id] ?? [] {
                let k = Lanes.key(of: t, custom: extras.tasks[t.id]?.custom, by: by, board: board)
                keys.append(k)
                cells[k, default: [:]][l.id, default: []].append(t)
            }
        }
        return Lanes.lanes(by, board: board, keys: keys, people: people).map { lane in
            let c = cells[lane.key] ?? [:]
            return LaneRow(lane: lane, cells: c, count: c.values.reduce(0) { $0 + $1.count })
        }
    }

    func toggleLane(_ key: String) {
        if collapsedLanes.contains(key) { collapsedLanes.remove(key) } else { collapsedLanes.insert(key) }
    }

    // MARK: totals

    /// A list's total ("Σ 6h 30m", "avg 3"), from the board's list totals setting.
    func total(_ tasks: [BoardTask]) -> String? {
        guard let t = extras.listTotals, !tasks.isEmpty else { return nil }
        var values: [Double] = []
        var minutes = false
        switch t.source {
        case "estimate": minutes = true; values = tasks.compactMap { extras.tasks[$0.id]?.estimate }
        case "logged": minutes = true; values = tasks.compactMap { extras.tasks[$0.id].map(\.logged) }.filter { $0 > 0 }
        default:
            guard t.source.hasPrefix("field:"), let f = extras.field(String(t.source.dropFirst(6))) else { return nil }
            values = tasks.compactMap { f.number(extras.tasks[$0.id]?.custom[f.id]) }
        }
        guard !values.isEmpty else { return nil }
        let sum = values.reduce(0, +)
        let v = t.op == "avg" ? sum / Double(values.count) : sum
        let text = minutes ? BoardNumbers.duration(minutes: v) : BoardNumbers.format(v)
        return t.op == "avg" ? String(localized: "avg \(text)") : String(localized: "Σ \(text)")
    }

    var totalChoices: [(source: String, name: String)] {
        [("estimate", String(localized: "Estimate")), ("logged", String(localized: "Logged Time"))]
            + extras.fields.filter(\.isNumeric).map { ("field:\($0.id)", $0.name) }
    }

    // MARK: sheets

    enum Sheet: Identifiable, Equatable {
        case moveToBoard([String]), alsoShow([String]), newList, saveFilter, guide, archived, legend
        case renameList(String), limit(String), due([String]), assign([String]), labels([String]), move([String])
        var id: String {
            switch self {
            case .moveToBoard(let ids): "move-\(ids.joined())"
            case .alsoShow(let ids): "also-\(ids.joined())"
            case .newList: "newList"
            case .saveFilter: "saveFilter"
            case .guide: "guide"
            case .archived: "archived"
            case .legend: "legend"
            case .renameList(let id): "rename-\(id)"
            case .limit(let id): "limit-\(id)"
            case .due(let ids): "due-\(ids.joined())"
            case .assign(let ids): "assign-\(ids.joined())"
            case .labels(let ids): "labels-\(ids.joined())"
            case .move(let ids): "movein-\(ids.joined())"
            }
        }
    }

    var sheet: Sheet?
    /// Tasks waiting for Delete's confirmation.
    var confirmDelete: [String]?

    // MARK: selection and keyboard

    /// The selected tasks (X, ⇧X, ⌘A, ⌘-click). Two or more show the bulk action bar.
    var selection: Set<String> = []
    /// The task the keyboard is on (J/K, arrows); its task is in the panel.
    var focused: String?
    @ObservationIgnored private var anchor: String?
    /// Whether the board's content has keyboard focus: the focused card then shows its focus ring.
    var hasKeyFocus = false

    // MARK: drag feedback

    /// The cards being dragged from this board (they dim in place while the drag lasts).
    var dragging: Set<String> = []
    /// Where a dragged card would land: just before or just after this card.
    struct DropMarker: Equatable {
        let id: String
        let after: Bool
    }
    var dropMarker: DropMarker?
    /// A card just moved from a menu or sheet, flashed so the eye finds it.
    var flashed: String?

    /// Shows the insertion line for a drag over `target`: after it when the dragged card comes from
    /// above in the same list (where `dropIndex` puts it), else before it.
    func markDrop(over target: BoardTask, active: Bool) {
        guard active else {
            if dropMarker?.id == target.id { dropMarker = nil }
            return
        }
        let id = dragging.first
        guard id != target.id else { if dropMarker != nil { dropMarker = nil }; return }
        var after = false
        if let id, let t = task(id), t.listId == target.listId, (dragging.count == 1 || !dragging.contains(target.id)) {
            let list = tasks(in: target.listId).map(\.id)
            if let from = list.firstIndex(of: id), let to = list.firstIndex(of: target.id) { after = from < to }
        }
        let marker = DropMarker(id: target.id, after: after)
        if dropMarker != marker { dropMarker = marker }
    }

    /// Keyboard focus on a card moved from a menu (its column scrolls to it) and a brief highlight.
    func reveal(_ id: String) {
        focus(id)
        flashed = id
        Task {
            try? await Task.sleep(for: .milliseconds(120))
            Motion.perform(Motion.highlightFade) { if flashed == id { flashed = nil } }
        }
    }

    /// The tasks in the order the keyboard walks them in the current view.
    var navOrder: [String] {
        switch view {
        case .board:
            if effectiveLaneBy != .none {
                return laneRows().filter { !collapsedLanes.contains($0.lane.key) }.flatMap { row in lists.flatMap { (row.cells[$0.id] ?? []).map(\.id) } }
            }
            return lists.flatMap { tasks(in: $0.id).map(\.id) }
        case .list: return listGroups().flatMap { $0.tasks.map(\.id) }
        default: return sortedRows.map(\.id)
        }
    }

    /// The tasks an action applies to: the selection, else the focused one.
    var targets: [String] {
        if !selection.isEmpty { return navOrder.filter(selection.contains) + selection.subtracting(navOrder).sorted() }
        return focused.map { [$0] } ?? []
    }

    func focus(_ id: String?, inspect: Bool = true) {
        focused = id
        anchor = id ?? anchor
        if inspect, let id, let t = task(id), !t.id.hasPrefix("pending-") { state.router.openTask(ref(t)) }
    }

    /// A click: select just this (and show it in the panel). ⌘ toggles it; ⇧ selects the range.
    func click(_ id: String, modifiers: EventModifiers = []) {
        if modifiers.contains(.command) {
            if selection.isEmpty, let f = focused, f != id { selection.insert(f) }
            if selection.contains(id) { selection.remove(id) } else { selection.insert(id) }
            focused = id
            anchor = id
        } else if modifiers.contains(.shift) {
            selectRange(to: id)
        } else {
            selection = []
            focus(id)
        }
    }

    func step(_ delta: Int) {
        let order = navOrder
        guard !order.isEmpty else { return }
        guard let f = focused, let i = order.firstIndex(of: f) else { focus(delta > 0 ? order.first : order.last); return }
        focus(order[min(max(i + delta, 0), order.count - 1)])
    }

    /// ← / →: the same position in the previous or next list (Board view).
    func stepList(_ delta: Int) {
        let columns = lists.map { tasks(in: $0.id).map(\.id) }
        guard !columns.isEmpty else { return }
        guard let f = focused, let col = columns.firstIndex(where: { $0.contains(f) }) else { focus(columns.first { !$0.isEmpty }?.first); return }
        let row = columns[col].firstIndex(of: f) ?? 0
        var c = col + delta
        while c >= 0, c < columns.count {
            if !columns[c].isEmpty { focus(columns[c][min(row, columns[c].count - 1)]); return }
            c += delta
        }
    }

    func toggleSelected() {
        guard let f = focused else { return }
        if selection.contains(f) { selection.remove(f) } else { selection.insert(f) }
        anchor = f
    }

    func selectRange(to id: String? = nil) {
        let order = navOrder
        guard let end = id ?? focused, let j = order.firstIndex(of: end) else { return }
        let i = anchor.flatMap(order.firstIndex(of:)) ?? j
        selection.formUnion(order[min(i, j)...max(i, j)])
        focused = end
    }

    /// ⇧-arrow: moves the keyboard and selects from the anchor to the new card (Finder's range).
    func extend(_ delta: Int, acrossLists: Bool = false) {
        let start = anchor ?? focused
        if acrossLists { stepList(delta) } else { step(delta) }
        let order = navOrder
        guard let end = focused, let j = order.firstIndex(of: end) else { return }
        let i = start.flatMap(order.firstIndex(of:)) ?? j
        anchor = start ?? end
        selection = Set(order[min(i, j)...max(i, j)])
    }

    func selectAll() { selection = Set(navOrder) }
    func clearSelection() { selection = [] }

    // MARK: opening

    func ref(_ t: BoardTask) -> String { t.key.isEmpty ? t.id : t.key }

    func openPage(_ id: String) {
        guard let t = task(id), !t.id.hasPrefix("pending-") else { return }
        state.router.openTaskPage(ref(t))
    }

    // MARK: loading

    func load(quietly: Bool = false) async {
        async let a: Bool = store.load(quietly: quietly)
        async let b: Void = extras.load()
        _ = await (a, b)
        if !state.isDemo, !overrides.isEmpty, store.pendingEdits.isEmpty { overrides = [:] }
        if !state.isDemo, !hidden.isEmpty, store.pendingEdits.isEmpty {
            let ids = Set(store.tasks.map(\.id))
            hidden.formIntersection(ids)
        }
    }

    // MARK: edits

    private func fail(_ what: String, _ error: Error) {
        Haptics.warning()
        state.toast = ToastMessage(text: "\(what). \(state.message(for: error))", isError: true)
    }

    private func current(_ id: String) -> BoardTask? { overrides[id] ?? store.tasks.first { $0.id == id } }

    /// Changes tasks here at once and on the server; a failure puts each one back. With `undo`,
    /// the change goes on the window's undo stack under that name ("Change Priority").
    func edit(_ ids: [String], what: String, undo name: String? = nil, change: (inout BoardTask) -> Void, request: @escaping (BoardTask) -> TaskEdit) {
        var targets: [BoardTask] = []
        for id in ids where !id.hasPrefix("pending-") {
            guard let before = current(id) else { continue }
            var after = before
            change(&after)
            if after != before { targets.append(after) }
        }
        apply(targets, what: what, undo: name, request: request)
    }

    /// Puts tasks in the given state (here at once, then on the server).
    private func apply(_ targets: [BoardTask], what: String, undo name: String?, request: @escaping (BoardTask) -> TaskEdit) {
        let sent: [(BoardTask, BoardTask)] = targets.compactMap { a in
            guard let b = current(a.id), b != a else { return nil }
            return (b, a)
        }
        guard !sent.isEmpty else { return }
        Motion.perform(Motion.standard) { for (_, a) in sent { overrides[a.id] = a } }
        Task {
            var failed: Error?
            for (before, after) in sent {
                do {
                    guard let api else { throw APIError.missingToken }
                    _ = try await api.editTask(ref(after), request(after))
                } catch {
                    failed = error
                    if overrides[before.id] == after { overrides[before.id] = before }
                }
            }
            if let failed { fail(what, failed) }
            await state.refreshHome()
            await load(quietly: true)
        }
        guard let name else { return }
        let befores = sent.map(\.0), afters = sent.map(\.1)
        MacUndo.register(name, undo: { [weak self] in
            guard let self else { return }
            apply(befores.map(keepingPlace), what: what, undo: nil, request: request)
        }, redo: { [weak self] in
            guard let self else { return }
            apply(afters.map(keepingPlace), what: what, undo: nil, request: request)
        })
    }

    /// A task's fields as given, in the list, place and done state it has now (undoing a priority
    /// change doesn't move the card back).
    private func keepingPlace(_ t: BoardTask) -> BoardTask {
        guard let c = current(t.id) else { return t }
        var m = t
        m.listId = c.listId
        m.order = c.order
        m.done = c.done
        return m
    }

    /// Marks tasks done or not done (`nil` flips: done unless every one is done already).
    func setDone(_ ids: [String], _ done: Bool? = nil, undoable: Bool = true) {
        let tasks = ids.compactMap(current)
        let value = done ?? !tasks.allSatisfy(\.done)
        let changed = tasks.filter { $0.done != value }.map(\.id)
        for t in tasks {
            if overrides[t.id] != nil { overrides[t.id]?.done = value }
            store.setDone(t.id, value)
        }
        guard undoable, !changed.isEmpty else { return }
        MacUndo.register(value ? String(localized: "Mark as Done") : String(localized: "Mark as Not Done"), undo: { [weak self] in
            self?.setDone(changed, !value, undoable: false)
        }, redo: { [weak self] in
            self?.setDone(changed, value, undoable: false)
        })
    }

    /// Where a task sits: its list and its index among that list's tasks.
    private func place(of id: String) -> (list: String, index: Int)? {
        guard let t = store.tasks.first(where: { $0.id == id }) else { return nil }
        let list = store.tasks.filter { $0.listId == t.listId }.sorted { $0.order < $1.order }
        return (t.listId, list.firstIndex { $0.id == id } ?? list.count)
    }

    /// Puts tasks back where `place(of:)` found them (each list from the top down, so the indexes hold).
    private func putBack(_ places: [(id: String, list: String, index: Int)]) {
        for p in places.sorted(by: { $0.index < $1.index }) {
            store.move(p.id, to: p.list, index: p.index)
            if overrides[p.id] != nil { overrides[p.id]?.listId = p.list }
        }
    }

    private func moveName(_ n: Int) -> String { n == 1 ? String(localized: "Move") : String(localized: "Move \(n) Tasks") }

    /// Moves tasks to a list (at `index`, else to the end). `reveal` scrolls to a single moved card
    /// and flashes it (moves made from a menu or sheet, where the eye isn't on the destination).
    func move(_ ids: [String], to listId: String, index: Int? = nil, undoable: Bool = true, reveal: Bool = false) {
        let before = ids.compactMap { id in place(of: id).map { (id: id, list: $0.list, index: $0.index) } }
        var at = index
        for id in ids {
            store.move(id, to: listId, index: at)
            if overrides[id] != nil { overrides[id]?.listId = listId }
            at = at.map { $0 + 1 }
        }
        if reveal, ids.count == 1, let id = ids.first { self.reveal(id) }
        guard undoable, !before.isEmpty, before.contains(where: { $0.list != listId || index != nil }) else { return }
        MacUndo.register(moveName(ids.count), undo: { [weak self] in
            self?.putBack(before)
        }, redo: { [weak self] in
            self?.move(ids, to: listId, index: index, undoable: false)
        })
    }

    func setPriority(_ ids: [String], _ p: String) {
        edit(ids, what: String(localized: "Couldn't change the priority"), undo: String(localized: "Change Priority")) { $0.priority = p } request: { t in
            var e = TaskEdit(); e.priority = .set(t.priority); return e
        }
    }

    func setDue(_ ids: [String], _ day: String?) {
        edit(ids, what: String(localized: "Couldn't change the due date"), undo: String(localized: "Change Due Date")) { $0.dueDate = day; if day == nil { $0.dueTime = nil } } request: { t in
            var e = TaskEdit(); e.dueDate = t.dueDate.map { .set($0) } ?? .clear; return e
        }
    }

    /// Adds the person to every task, or takes them off when every task has them already.
    func toggleAssignee(_ ids: [String], _ person: String) {
        let all = ids.compactMap(current).allSatisfy { $0.assigneeIds.contains(person) }
        edit(ids, what: String(localized: "Couldn't change the assignees"), undo: String(localized: "Change Assignees")) { t in
            if all { t.assigneeIds.removeAll { $0 == person } } else if !t.assigneeIds.contains(person) { t.assigneeIds.append(person) }
        } request: { t in var e = TaskEdit(); e.assignees = .set(t.assigneeIds); return e }
    }

    func setAssignees(_ ids: [String], _ people: [String]) {
        edit(ids, what: String(localized: "Couldn't change the assignees"), undo: String(localized: "Change Assignees")) { $0.assigneeIds = people } request: { t in
            var e = TaskEdit(); e.assignees = .set(t.assigneeIds); return e
        }
    }

    /// A: assign to me, or unassign me when every task is mine.
    func assignToMe(_ ids: [String]) {
        guard let me else { return }
        toggleAssignee(ids, me)
    }

    private func labelRequest(_ t: BoardTask) -> TaskEdit {
        var e = TaskEdit()
        e.labels = .set(labels.filter { t.labelIds.contains($0.id) }.map(\.name))
        return e
    }

    func toggleLabel(_ ids: [String], _ label: String) {
        let all = ids.compactMap(current).allSatisfy { $0.labelIds.contains(label) }
        edit(ids, what: String(localized: "Couldn't change the labels"), undo: String(localized: "Change Labels")) { t in
            if all { t.labelIds.removeAll { $0 == label } } else if !t.labelIds.contains(label) { t.labelIds.append(label) }
        } request: { [weak self] t in self?.labelRequest(t) ?? TaskEdit() }
    }

    /// A card dropped in another lane takes that lane's value, then moves.
    func drop(_ id: String, list: String, lane: String?, index: Int?) {
        if let lane, let t = current(id), let change = Lanes.change(t, custom: extras.tasks[id]?.custom, by: effectiveLaneBy, to: lane, board: laneBoard) {
            switch change {
            case .assignees(let a): setAssignees([id], a)
            case .priority(let p): setPriority([id], p)
            case .labels(let l):
                edit([id], what: String(localized: "Couldn't change the labels"), undo: String(localized: "Change Labels")) { $0.labelIds = l } request: { [weak self] t in
                    self?.labelRequest(t) ?? TaskEdit()
                }
            case .custom(let f, let v): extras.setCustom(id, field: f, v.map(JSONValue.string))
            }
        }
        if current(id)?.listId != list || index != nil { move([id], to: list, index: index) }
    }

    /// Cards dropped together: one Undo step for all of them.
    func drop(_ ids: [String], list: String, lane: String?, index: Int?) {
        guard !ids.isEmpty else { return }
        MacUndo.group(moveName(ids.count)) {
            for (n, id) in ids.enumerated() { drop(id, list: list, lane: lane, index: index.map { $0 + n }) }
        }
    }

    /// Tasks dropped or pasted here: this board's own move; another board's move across to `list`.
    func receive(_ items: [TaskDragItem], list: String, lane: String? = nil, index: Int? = nil) {
        let ids = dragged(items.filter { $0.boardId == boardId || $0.boardId == nil }.map(\.id))
        if !ids.isEmpty { drop(ids, list: list, lane: lane, index: index) }
        let foreign = items.filter { $0.boardId != nil && $0.boardId != boardId }
        if !foreign.isEmpty { BoardTransfer.move(foreign, toBoard: boardId, list: list) }
    }

    func archive(_ ids: [String], undoable: Bool = true) {
        let tasks = ids.compactMap(current).filter { !$0.id.hasPrefix("pending-") }
        guard !tasks.isEmpty else { return }
        let taskIds = tasks.map(\.id)
        Motion.perform(Motion.standard) { hidden.formUnion(taskIds) }
        selection.subtract(taskIds)
        let token = undoable ? MacUndo.register(tasks.count == 1 ? String(localized: "Archive") : String(localized: "Archive \(tasks.count) Tasks"), undo: { [weak self] in
            self?.restore(taskIds)
        }, redo: { [weak self] in
            self?.archive(taskIds, undoable: false)
        }) : nil
        let info = Dictionary(tasks.map { ($0.id, (key: $0.key, title: $0.title, listId: $0.listId)) }, uniquingKeysWith: { a, _ in a })
        Task {
            do {
                try await extras.setArchived(taskIds, true, titles: info)
                state.toast = ToastMessage(text: tasks.count == 1 ? String(localized: "Task archived") : String(localized: "\(tasks.count) tasks archived"), icon: "archive",
                                           undoTitle: token == nil ? nil : String(localized: "Undo"), undo: Self.undoAction(token))
            } catch {
                hidden.subtract(taskIds)
                fail(String(localized: "Couldn't archive"), error)
            }
        }
    }

    /// A toast's Undo: the same entry as Edit › Undo, taken off the stack.
    static func undoAction(_ token: MacUndo.Token?) -> (@MainActor () -> Void)? {
        guard let token else { return nil }
        return { MacUndo.undo(token) }
    }

    func restore(_ ids: [String]) {
        Task {
            do {
                try await extras.setArchived(ids, false)
                hidden.subtract(ids)
                await load(quietly: true)
                state.toast = ToastMessage(text: String(localized: "Restored"), icon: "archive-restore")
            } catch { fail(String(localized: "Couldn't restore"), error) }
        }
    }

    /// Delete / ⌘⌫ / Move to Trash: at once (Undo puts the tasks back); five or more ask first.
    func requestDelete(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        if ids.count >= Self.confirmDeleteAt { confirmDelete = ids } else { delete(ids) }
    }

    /// Deleting this many tasks or more asks first.
    static let confirmDeleteAt = 5

    func delete(_ ids: [String], undoable: Bool = true) {
        let tasks = ids.compactMap(current).filter { !$0.id.hasPrefix("pending-") }
        guard !tasks.isEmpty else { return }
        let taskIds = tasks.map(\.id)
        Motion.perform(Motion.standard) { hidden.formUnion(taskIds) }
        selection.subtract(taskIds)
        if let f = focused, hidden.contains(f) { focused = nil }
        let token = undoable ? MacUndo.register(tasks.count == 1 ? String(localized: "Move to Trash") : String(localized: "Move \(tasks.count) Tasks to Trash"), undo: { [weak self] in
            self?.untrash(taskIds)
        }, redo: { [weak self] in
            self?.delete(taskIds, undoable: false)
        }) : nil
        Task {
            do {
                try await extras.trash(taskIds)
                state.toast = ToastMessage(text: tasks.count == 1 ? String(localized: "Moved to Trash") : String(localized: "\(tasks.count) tasks moved to Trash"), icon: "trash",
                                           undoTitle: token == nil ? nil : String(localized: "Undo"), undo: Self.undoAction(token))
            } catch {
                hidden.subtract(taskIds)
                fail(String(localized: "Couldn't delete"), error)
            }
        }
    }

    /// Takes tasks out of Trash and shows them again.
    func untrash(_ ids: [String]) {
        Task {
            do {
                try await extras.untrash(ids)
                Motion.perform(Motion.standard) { hidden.subtract(ids) }
                await load(quietly: true)
                state.toast = ToastMessage(text: ids.count == 1 ? String(localized: "Task restored") : String(localized: "\(ids.count) tasks restored"), icon: "archive-restore")
            } catch { fail(String(localized: "Couldn't restore"), error) }
        }
    }

    func snooze(_ ids: [String], until: String, undoable: Bool = true) {
        let token = undoable ? MacUndo.register(String(localized: "Snooze"), undo: { [weak self] in
            guard let self else { return }
            Task { try? await self.extras.snooze(ids, until: nil) }
        }, redo: { [weak self] in
            self?.snooze(ids, until: until, undoable: false)
        }) : nil
        Task {
            do {
                try await extras.snooze(ids, until: until)
                state.toast = ToastMessage(text: String(localized: "Snoozed until \(DueText.label(until, today: store.today))"), icon: "alarm-clock",
                                           undoTitle: token == nil ? nil : String(localized: "Undo"), undo: Self.undoAction(token))
            } catch { fail(String(localized: "Couldn't snooze"), error) }
        }
    }

    func duplicate(_ id: String) {
        guard let t = current(id) else { return }
        duplicate(title: t.title + String(localized: " (copy)"), list: t.listId, from: t)
    }

    /// A new task in `list` with `from`'s people, dates, priority and labels (or just the title).
    func duplicate(title: String, list: String, from t: BoardTask?) {
        Task {
            do {
                guard let api else { throw APIError.missingToken }
                _ = try await api.createTask(NewTask(board: boardId, list: list, title: title,
                                                     assignees: t.flatMap { $0.assigneeIds.isEmpty ? nil : $0.assigneeIds }, dueDate: t?.dueDate, dueTime: t?.dueTime,
                                                     priority: t.flatMap { $0.priority == "none" ? nil : $0.priority },
                                                     labels: t.map { t in labels.filter { t.labelIds.contains($0.id) }.map(\.name) }))
                state.toast = ToastMessage(text: String(localized: "Task duplicated"), icon: "copy")
                await load(quietly: true)
            } catch { fail(String(localized: "Couldn't duplicate"), error) }
        }
    }

    /// Moves tasks to a list on another board, with Undo (back to the list and place each came from).
    func moveToBoard(_ ids: [String], list: String, boardName: String, targetBoard: String? = nil, undoable: Bool = true) {
        let tasks = ids.compactMap(current).filter { !$0.id.hasPrefix("pending-") }
        guard !tasks.isEmpty else { return }
        let taskIds = tasks.map(\.id)
        let back = tasks.compactMap { t in place(of: t.id).map { (task: t, list: $0.list, index: $0.index) } }
        Motion.perform(Motion.standard) { hidden.formUnion(taskIds) }
        selection.subtract(taskIds)
        if let f = focused, hidden.contains(f) { focused = nil }
        let token = undoable ? MacUndo.register(moveName(tasks.count), undo: { [weak self] in
            self?.bringBack(back, from: targetBoard)
        }, redo: { [weak self] in
            self?.moveToBoard(taskIds, list: list, boardName: boardName, targetBoard: targetBoard, undoable: false)
        }) : nil
        Task {
            do {
                guard let api else { throw APIError.missingToken }
                for t in tasks { _ = try await api.moveTask(ref(t), list: list, index: nil) }
                state.toast = ToastMessage(text: tasks.count == 1 ? String(localized: "Moved to \(boardName)") : String(localized: "Moved \(tasks.count) tasks to \(boardName)"),
                                           icon: "arrow-right", undoTitle: token == nil ? nil : String(localized: "Undo"), undo: Self.undoAction(token))
                if let targetBoard { NotificationCenter.default.post(name: .taskeniBoardChanged, object: targetBoard) }
                await state.refreshHome()
            } catch {
                hidden.subtract(taskIds)
                fail(String(localized: "Couldn't move"), error)
            }
        }
    }

    /// Undo of a move to another board: each task back to its list and place here.
    private func bringBack(_ back: [(task: BoardTask, list: String, index: Int)], from targetBoard: String?) {
        Task {
            do {
                guard let api else { throw APIError.missingToken }
                for b in back.sorted(by: { $0.index < $1.index }) { _ = try await api.moveTask(ref(b.task), list: b.list, index: b.index) }
                Motion.perform(Motion.standard) { hidden.subtract(back.map(\.task.id)) }
                await load(quietly: true)
                if let targetBoard { NotificationCenter.default.post(name: .taskeniBoardChanged, object: targetBoard) }
                await state.refreshHome()
            } catch { fail(String(localized: "Couldn't move back"), error) }
        }
    }

    /// Also shows tasks on another board (a placement each), with Undo.
    func alsoShow(_ ids: [String], onBoard: String, list: String, boardName: String) {
        Task {
            do {
                let placed = try await extras.place(ids, onBoard: onBoard, list: list)
                let token = MacUndo.register(String(localized: "Also Show On \(boardName)"), undo: { [weak self] in
                    guard let self else { return }
                    Task {
                        try? await self.extras.unplace(placed)
                        NotificationCenter.default.post(name: .taskeniBoardChanged, object: onBoard)
                    }
                }, redo: { [weak self] in
                    self?.alsoShow(ids, onBoard: onBoard, list: list, boardName: boardName)
                })
                state.toast = ToastMessage(text: String(localized: "Also showing on \(boardName)"), icon: "layout-grid",
                                           undoTitle: String(localized: "Undo"), undo: { MacUndo.undo(token) })
                NotificationCenter.default.post(name: .taskeniBoardChanged, object: onBoard)
            } catch { fail(String(localized: "Couldn't show it there"), error) }
        }
    }

    /// Sorts a list's tasks for good (the column menu's Sort by).
    func sortList(_ listId: String, by order: BoardOrder) {
        let rows = order.sorted(store.tasks.filter { $0.listId == listId }, listIndex: [:], updated: { [extras] in extras.tasks[$0.id]?.updatedAt ?? $0.createdAt }, votes: extras.voteCount)
        Motion.perform(Motion.move) {
            for (i, t) in rows.enumerated() {
                var c = overrides[t.id] ?? t
                c.order = Double(i)
                overrides[t.id] = c
            }
        }
        Task {
            do { try await extras.reorder(rows.map(\.id)); await load(quietly: true) } catch { fail(String(localized: "Couldn't sort the list"), error) }
        }
    }

    // MARK: lists and adding

    /// The list whose composer is open (N, a column's +), and its lane when Rows are on.
    var composerList: String?
    var composerLane: String?

    /// Adds a task at the end of a list; in a lane, with that lane's person, priority or label
    /// (written in quick-add syntax, which the store parses).
    func add(_ title: String, list: String, lane: String? = nil) {
        var text = title
        if let lane, lane != laneNone {
            switch effectiveLaneBy {
            case .assignee: if let p = people.first(where: { $0.id == lane }) { text += " @\(p.firstName)" }
            case .priority: if lane != "none" { text += " !\(lane)" }
            case .label: if let l = labels.first(where: { $0.id == lane }), !l.name.contains(" ") { text += " #\(l.name)" }
            default: break
            }
        }
        store.addTask(text, list: list)
    }

    func moveList(_ id: String, by delta: Int) {
        var ids = lists.map(\.id)
        guard let i = ids.firstIndex(of: id), ids.indices.contains(i + delta) else { return }
        ids.swapAt(i, i + delta)
        Task {
            do { try await extras.reorderLists(ids); await load(quietly: true) } catch { fail(String(localized: "Couldn't move the list"), error) }
        }
    }

    func archiveList(_ list: BoardDetail.List, undoable: Bool = true) {
        let token = undoable ? MacUndo.register(String(localized: "Archive List"), undo: { [weak self] in
            guard let self, let l = extras.archivedLists.first(where: { $0.id == list.id }) else { return }
            Task { try? await self.extras.restoreList(l); await self.load(quietly: true) }
        }, redo: { [weak self] in
            self?.archiveList(list, undoable: false)
        }) : nil
        Task {
            do {
                try await extras.archiveList(list.id, name: list.name)
                await load(quietly: true)
                state.toast = ToastMessage(text: String(localized: "\(list.name) archived"), icon: "archive",
                                           undoTitle: token == nil ? nil : String(localized: "Undo"), undo: Self.undoAction(token))
            } catch { fail(String(localized: "Couldn't archive the list"), error) }
        }
    }

    // MARK: copy

    func copyLink(_ ids: [String]) {
        let urls = ids.compactMap(current).map { store.taskURL($0).absoluteString }
        guard !urls.isEmpty else { return }
        Clipboard.copy(urls.joined(separator: "\n"))
        state.toast = ToastMessage(text: String(localized: "Link copied"), icon: "link")
    }

    func copyKey(_ ids: [String]) {
        let keys = ids.compactMap(current).map(\.key).filter { !$0.isEmpty }
        guard !keys.isEmpty else { return }
        Clipboard.copy(keys.joined(separator: ", "))
        state.toast = ToastMessage(text: String(localized: "Copied \(keys.joined(separator: ", "))"), icon: "copy")
    }

    /// A short brief for chat or email: key, title, list, people, due and the link.
    func copyBrief(_ id: String) {
        guard let t = current(id) else { return }
        var lines = ["\(t.key) \(t.title)"]
        var meta = [store.listName(t.listId)]
        let names = store.people(t.assigneeIds).map(\.name)
        if !names.isEmpty { meta.append(names.joined(separator: ", ")) }
        if let d = t.dueDate { meta.append(String(localized: "due \(DueText.label(d, today: store.today))")) }
        if t.priority != "none" { meta.append(Palette.priority(t.priority).label) }
        lines.append(meta.joined(separator: " · "))
        if let desc = extras.tasks[t.id]?.description, !desc.isEmpty { lines.append(String(desc.prefix(400))) }
        lines.append(store.taskURL(t).absoluteString)
        Clipboard.copy(lines.joined(separator: "\n"))
        state.toast = ToastMessage(text: String(localized: "Brief copied"), icon: "copy")
    }

    // MARK: export and import

    /// The shown tasks as CSV, in the Table's order, with every column.
    func csv() -> String {
        var header = ["Key", "Title", "List", "Done", "Priority", "Due date", "Due time", "Start date", "Assignees", "Labels", "Checklist", "Created"]
        header += extras.fields.map(\.name)
        if extras.votesOn { header.append("Votes") }
        var lines = [BoardViewCSV.line(header)]
        for t in sortedRows {
            var row = [t.key, t.title, store.listName(t.listId), t.done ? "yes" : "no", t.priority == "none" ? "" : t.priority,
                       t.dueDate ?? "", t.dueTime ?? "", t.startDate ?? "",
                       store.people(t.assigneeIds).map(\.name).joined(separator: "; "), store.labels(t.labelIds).map(\.name).joined(separator: "; "),
                       t.checklistTotal > 0 ? "\(t.checklistDone)/\(t.checklistTotal)" : "",
                       t.createdAt > 0 ? DueText.local(Date(timeIntervalSince1970: t.createdAt / 1000)) : ""]
            row += extras.fields.map { $0.text(extras.tasks[t.id]?.custom[$0.id]) }
            if extras.votesOn { row.append(String(extras.voteCount(t.id))) }
            lines.append(BoardViewCSV.line(row))
        }
        return lines.joined(separator: "\r\n") + "\r\n"
    }

    /// Adds a task per CSV row, matching lists, people and labels by name. Returns how many.
    func importCSV(_ text: String) async -> Int {
        let rows = BoardViewCSV.importRows(text)
        guard !rows.isEmpty else {
            state.toast = ToastMessage(text: String(localized: "No tasks found. The file needs a Title column."), isError: true)
            return 0
        }
        guard let api, let firstList = lists.first?.id else { return 0 }
        let listByName = Dictionary(lists.map { ($0.name.lowercased(), $0.id) }, uniquingKeysWith: { a, _ in a })
        func person(_ name: String) -> String? {
            let n = name.lowercased()
            return people.first { $0.name.lowercased() == n || $0.firstName.lowercased() == n || $0.email?.lowercased() == n }?.id
        }
        var added = 0
        for r in rows {
            let list = r.list.flatMap { listByName[$0.lowercased()] } ?? (r.done ? completionListId ?? firstList : firstList)
            let labelNames = r.labels.filter { name in labels.contains { $0.name.lowercased() == name.lowercased() } }
            let assignees = r.assignees.compactMap(person)
            do {
                let created = try await api.createTask(NewTask(board: boardId, list: list, title: r.title, description: r.description, assignees: assignees.isEmpty ? nil : assignees,
                                                               dueDate: r.dueDate, priority: r.priority, labels: labelNames.isEmpty ? nil : labelNames))
                if r.done, list != completionListId { _ = try? await api.setDone(created.key.isEmpty ? created.id : created.key, true) }
                added += 1
            } catch {
                fail(String(localized: "Imported \(added) of \(rows.count)"), error)
                break
            }
        }
        if added > 0 { state.toast = ToastMessage(text: String(localized: "Imported \(added) tasks"), icon: "upload") }
        await state.refreshHome()
        await load(quietly: true)
        return added
    }
}
