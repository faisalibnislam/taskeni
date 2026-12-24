import SwiftUI
import TaskeniKit

/// What's on screen on one board and isn't saved: view, filters, sort, selection, open editors, the
/// drag (the web controller's `ui` and `drag`).
@MainActor
@Observable
final class BoardModel {
    let boardId: String
    var view: String
    var filters = BoardFilters()
    var sort = BoardSort.manual
    var showSnoozed = false
    /// Tasks picked for the bulk bar, in the order they were picked.
    var selection: [String] = []

    /// The open "Task title" composer: its list, and its lane with rows on.
    struct Composer: Equatable { var list: String; var lane: String? }
    var composer: Composer?
    var composerText = ""
    var editingList: String?
    var addingList = false

    var calMode: BoardCalendarModel.Mode?
    var calAnchor = T.todayISO()
    var calSelected: String?
    var calExpanded: String?
    var timelineStart = T.addDays(T.todayISO(), -7)

    var dialog: BoardDialog?
    var picker: TaskPickerRequest?
    var confirm: TKConfirm?

    var drag: BoardDrag?
    /// Where the lifted card is drawn (its top left, in the window). Only the lifted card reads it.
    var dragPoint = CGPoint.zero
    @ObservationIgnored let drops = BoardDrops()

    init(boardId: String, view: String?) {
        self.boardId = boardId
        self.view = Self.views.contains { $0.id == view } ? view ?? "board" : "board"
    }

    static let views: [(id: String, label: String)] = [("board", "Board"), ("list", "List"), ("table", "Table"), ("calendar", "Calendar"), ("timeline", "Timeline"), ("guide", "Guide")]

    func compose(_ list: String?, lane: String? = nil) {
        guard let list else { return }
        composerText = ""
        composer = Composer(list: list, lane: lane)
    }

    func stopComposing() { composer = nil; composerText = "" }

    func toggleSelect(_ id: String) {
        if let i = selection.firstIndex(of: id) { selection.remove(at: i) } else { selection.append(id) }
    }

    func openCompletion(_ board: String) { dialog = .completion(board) }
}

/// One board worked out for the screen (controller.jsx `boardVM`): its tasks with the filters
/// applied, column by column.
@MainActor
struct BoardData {
    struct Column: Identifiable {
        let list: Doc
        /// The cards shown, in order.
        let cards: [Doc]
        /// Every card in the list, filtered or not.
        let totalIn: Int
        let sum: BoardNumbers.ListTotal?
        let isCompletion: Bool
        var id: String { list.id }
        var name: String { list.string("name") }
        var limit: Int? { list.int("wipLimit").flatMap { $0 > 0 ? $0 : nil } }
        var count: String { limit.map { "\(totalIn) / \($0)" } ?? "\(totalIn)" }
        var overLimit: Bool { limit.map { totalIn > $0 } ?? false }
        var emptyText: String { totalIn == 0 ? "No tasks yet. Drag a card here or add one." : "No tasks match the current filters." }
        var countHint: String { limit.map { overLimit ? "\(totalIn) tasks, over the limit of \($0)" : "\(totalIn) tasks, limit \($0)" } ?? boardPlural(totalIn, "task") }
    }

    let board: Doc
    let state: AppState
    let today: String
    let now: Double
    let all: [Doc]
    let shown: [Doc]
    let columns: [Column]
    let laneBy: String
    let snoozed: Int

    init(_ board: Doc, _ s: AppState, _ m: BoardModel) {
        self.board = board; state = s
        let today = T.todayISO()
        self.today = today
        now = Clock.nowMs
        let live = Engine.boardTasks(s, board.id).filter { !$0.bool("archived") && !Engine.isSubtask(s, $0) }.sorted { (s.taskOrder[$0.id] ?? 0) < (s.taskOrder[$1.id] ?? 0) }
        snoozed = live.count { BoardSnooze.isSnoozed($0, today: today) }
        let all = m.showSnoozed ? live : live.filter { !BoardSnooze.isSnoozed($0, today: today) }
        self.all = all
        let shown = all.filter { m.filters.pass($0, today: today) }
        self.shown = shown
        let drag = m.drag, moving = drag?.isTask == true && drag?.date == nil
        let byList = Dictionary(grouping: shown) { $0.string("listId") }, total = Dictionary(grouping: all) { $0.string("listId") }.mapValues(\.count)
        let byVotes = board.bool("votes") && m.sort == .votes && drag == nil
        laneBy = Engine.laneBy(s, board)
        columns = board.strings("listOrder").compactMap { lid in
            guard let l = s.lists[lid] else { return nil }
            let mine = (byList[lid] ?? []).sorted { Engine.byOrder(s, $0, $1) }
            var cards = byVotes ? BoardSort.byVotes(mine, s.votes) : mine
            // While a card is lifted, the order it would land in: a gap where it would go.
            if moving, let drag {
                cards.removeAll { $0.id == drag.id }
                if drag.list == lid, let t = Self.task(drag.id, on: board.id, s) { cards.insert(t, at: max(0, min(drag.index ?? cards.count, cards.count))) }
            }
            return Column(list: l, cards: cards, totalIn: total[lid] ?? 0, sum: BoardNumbers.listTotal(board, mine), isCompletion: board.str("completionListId") == lid)
        }
    }

    /// A task as it shows on this board: itself at home, its placement's view elsewhere.
    static func task(_ id: String, on board: String, _ s: AppState) -> Doc? {
        guard let t = s.tasks[id] else { return nil }
        if t.str("boardId") == board { return t }
        return Engine.placement(s, of: id, on: board).map { Engine.placedView(t, $0) } ?? t
    }

    func sorted(_ tasks: [Doc], by sort: BoardSort) -> [Doc] { sort.sorted(tasks, votes: state.votes) }

    var isFiltered: Bool { shown.count != all.count }
    var countLabel: String { isFiltered ? "\(shown.count) of \(all.count) tasks" : "\(all.count) tasks" }
}
