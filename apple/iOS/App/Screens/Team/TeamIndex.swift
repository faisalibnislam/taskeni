import Foundation
import TaskeniKit

/// A task as the team analytics read it: the fields they count on, parsed once.
struct TeamTask: Identifiable, Sendable {
    let id: String, key: String, title: String, boardId: String, listId: String
    let assigneeIds: [String], blockedBy: [String]
    let due: String?
    let done: Bool
    let completedAt: Double, createdAt: Double, updatedAt: Double
    let priority: String
    let parentId: String?

    init(_ t: Doc) {
        id = t.id; key = t.string("key"); title = t.string("title")
        boardId = t.string("boardId"); listId = t.string("listId")
        assigneeIds = t.strings("assigneeIds"); blockedBy = t.strings("blockedBy")
        let d = t.string("dueDate")
        due = d.isEmpty ? nil : d
        done = t.bool("done")
        completedAt = t.num("completedAt") ?? 0; createdAt = t.num("createdAt") ?? 0; updatedAt = t.num("updatedAt") ?? 0
        let p = t.string("priority")
        priority = p.isEmpty ? "none" : p
        parentId = t.str("parentId")
    }

    var isUrgentOrHigh: Bool { priority == "urgent" || priority == "high" }

    /// What needs attention first: open, then by date, then by priority (`TaskListDialog`).
    static func attention(_ a: TeamTask, _ b: TeamTask) -> Double {
        if a.done != b.done { return a.done ? 1 : -1 }
        let x = a.due ?? "9999", y = b.due ?? "9999"
        if x != y { return x < y ? -1 : 1 }
        return Double(rank(a.priority) - rank(b.priority))
    }

    static func rank(_ p: String) -> Int { ["urgent": 0, "high": 1, "medium": 2, "low": 3][p] ?? 4 }
}

struct TeamPerson: Identifiable, Sendable {
    let id: String, name: String, title: String
    let avatar: String?, color: String?

    init(id: String, _ u: Doc) {
        self.id = id
        name = u.string("name"); title = u.string("title")
        avatar = u.str("avatar"); color = u.str("color")
    }

    var first: String { name.split(separator: " ").first.map(String.init) ?? name }
}

enum TeamBoardStatus: Sendable {
    case risk, attention, good
    var rank: Int { switch self { case .risk: 0; case .attention: 1; case .good: 2 } }
    var label: String { switch self { case .risk: "At risk"; case .attention: "Needs attention"; case .good: "On track" } }

    /// `boardStatus` (src/shared/team.ts).
    static func of(open: Int, overdue: Int, doneRecent: Int, unassigned: Int) -> TeamBoardStatus {
        let share = open > 0 ? Double(overdue) / Double(open) : 0
        if (overdue >= 2 && share >= 0.4) || (overdue >= 3 && doneRecent == 0) { return .risk }
        if overdue > 0 || (open > 0 && doneRecent == 0) || (open >= 3 && Double(unassigned) / Double(open) > 0.5) { return .attention }
        return .good
    }
}

/// The team's numbers, worked out from the store once per data change: the controller's `homeIdx`
/// with everything features/team/teamData.js and HomeExtras.jsx compute on it. Tasks are scoped to
/// the boards picked in the filter.
@MainActor
final class TeamIndex {
    nonisolated static let day: Double = 86_400_000

    let state: AppState
    let scope: [String]
    let today: String
    let now: Double
    let boards: [Doc]
    let all: [TeamTask]
    let byBoard: [String: [TeamTask]]
    let byPerson: [String: [TeamTask]]
    /// The last moment of today, in ms.
    let end: Double

    init(_ s: AppState, scope: [String] = [], today: String = T.todayISO(), now: Double = Clock.nowMs) {
        state = s
        self.today = today
        self.now = now
        self.scope = scope.filter { s.boards[$0] != nil }
        let only = Set(self.scope)
        boards = T.visibleBoards(s, s.userId).filter { !$0.bool("archived") && (only.isEmpty || only.contains($0.id)) }
        let ids = Set(boards.map(\.id))
        let order = s.taskOrder
        let rows = s.tasks.values.filter { !$0.bool("archived") && ids.contains($0.string("boardId")) }
        // The web keeps tasks in the server's order; ones made here come last.
        all = rows.map { TeamTask($0) }.sorted {
            let a = order[$0.id] ?? .max, b = order[$1.id] ?? .max
            return a == b ? ($0.createdAt, $0.id) < ($1.createdAt, $1.id) : a < b
        }
        var boardMap: [String: [TeamTask]] = [:], personMap: [String: [TeamTask]] = [:]
        for t in all {
            boardMap[t.boardId, default: []].append(t)
            for id in t.assigneeIds { personMap[id, default: []].append(t) }
        }
        byBoard = boardMap; byPerson = personMap
        end = TeamIndex.start(of: T.addDays(today, 1)) - 1000
    }

    /// The same numbers still hold (nothing they read has changed).
    func fits(_ s: AppState, scope: [String], today: String) -> Bool {
        today == self.today && scope.filter({ s.boards[$0] != nil }) == self.scope && s.userId == state.userId
            && s.currentWorkspaceId == state.currentWorkspaceId && s.tasks == state.tasks && s.activity == state.activity
            && s.comments == state.comments && s.boards == state.boards && s.lists == state.lists && s.users == state.users
            && s.workspaces == state.workspaces
    }

    nonisolated static func start(of iso: String) -> Double { T.fromISO(iso).timeIntervalSince1970 * 1000 }
    /// 23:59:59 on a date.
    nonisolated static func endOf(_ iso: String) -> Double { start(of: T.addDays(iso, 1)) - 1000 }
    nonisolated static func iso(_ ms: Double) -> String { T.toISO(Date(timeIntervalSince1970: ms / 1000)) }

    // MARK: names

    func boardName(_ id: String) -> String { state.boards[id]?.string("name") ?? "Board" }
    func listName(_ id: String) -> String { state.lists[id]?.string("name") ?? "" }
    func person(_ id: String) -> TeamPerson? { state.users[id].map { TeamPerson(id: id, $0) } }
    func isSubtask(_ t: TeamTask) -> Bool { t.parentId.map { state.tasks[$0] != nil } ?? false }

    /// What names a task in a meta line: its key, or its parent for a subtask (`keyOrParent`).
    func keyOrParent(_ t: TeamTask) -> String {
        if let p = t.parentId, let parent = state.tasks[p] {
            let title = parent.string("title")
            return "in " + (title.isEmpty ? "Untitled task" : title)
        }
        return t.key
    }

    nonisolated func isOverdue(_ t: TeamTask) -> Bool { !t.done && t.due.map { $0 < today } ?? false }

    lazy var live: [TeamTask] = all.filter { !$0.done }
    lazy var firstLists: Set<String> = Set(state.boards.values.compactMap { $0.strings("listOrder").first })
    lazy var unassigned: [TeamTask] = live.filter { $0.assigneeIds.isEmpty }

    /// Everyone on the workspace who isn't removed, by name (`teamPeople`).
    lazy var people: [TeamPerson] = (state.workspace?.strings("memberIds") ?? [])
        .compactMap { id in state.users[id].flatMap { $0.bool("deleted") ? nil : TeamPerson(id: id, $0) } }
        .teamSorted { $0.name.teamCompare($1.name) }

    /// Members in workspace order.
    lazy var members: [TeamPerson] = (state.workspace?.strings("memberIds") ?? []).compactMap { person($0) }

    // MARK: Today

    struct Blocked { let task: TeamTask; let on: [TeamTask]; let since: Double }
    struct Review { let task: TeamTask; let since: Double; let days: Int }

    /// Open tasks waiting on another open task, and tasks in a review list (`stuckWork`).
    lazy var stuck: (blocked: [Blocked], review: [Review]) = {
        let blocked = live.compactMap { t -> Blocked? in
            let on = t.blockedBy.compactMap { state.tasks[$0] }.filter { !$0.bool("done") && !$0.bool("archived") }.map(TeamTask.init)
            guard !on.isEmpty else { return nil }
            let mark = (state.activity[t.id] ?? []).last { $0.string("text").contains("blocked by") }?.num("at")
            return Blocked(task: t, on: on, since: mark ?? (t.updatedAt > 0 ? t.updatedAt : t.createdAt))
        }.teamSorted { $0.since - $1.since }
        let review = live.compactMap { t -> Review? in
            let name = listName(t.listId)
            guard name.range(of: #"review|verif|approv|\bqa\b|testing"#, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
            let since = enteredStage(t, name)
            return Review(task: t, since: since, days: max(0, Int((now - since) / Self.day)))
        }.teamSorted { $0.since - $1.since }
        return (blocked, review)
    }()

    /// When a task entered the list it sits in: its last move there, else when it was made.
    func enteredStage(_ t: TeamTask, _ list: String) -> Double {
        var at = t.createdAt
        for a in state.activity[t.id] ?? [] {
            let when = a.num("at") ?? 0
            guard when > at else { continue }
            let x = a.string("text")
            if x == "moved this to " + list || x.hasSuffix(" to " + list) { at = when }
        }
        return at
    }

    struct StandupRow: Identifiable {
        let person: TeamPerson
        let done, dueToday, overdue, blocked, open: [TeamTask]
        var id: String { person.id }
        var hasNews: Bool { !(done.isEmpty && dueToday.isEmpty && overdue.isEmpty && blocked.isEmpty) }
    }

    /// Since the last working day began: done, due today, overdue, blocked (`standups`).
    lazy var standups: (rows: [StandupRow], since: String) = {
        let dow = T.weekday(today)
        let back = dow == 1 ? 3 : dow == 0 ? 2 : 1
        let since = Self.start(of: T.addDays(today, -back))
        let blockedIds = Set(stuck.blocked.map(\.task.id))
        let rows = people.map { u in
            let mine = byPerson[u.id] ?? []
            let open = mine.filter { !$0.done }
            return StandupRow(person: u,
                              done: mine.filter { $0.done && $0.completedAt >= since }.teamSorted { $1.completedAt - $0.completedAt },
                              dueToday: open.filter { $0.due == today },
                              overdue: open.filter(isOverdue).teamSorted { ($0.due ?? "").teamCompare($1.due ?? "") },
                              blocked: open.filter { blockedIds.contains($0.id) }, open: open)
        }
        return (rows, back == 1 ? "Yesterday" : "Since Friday")
    }()

    struct DeadlineDay: Identifiable {
        let iso: String, dow: String, day: Int, weekend: Bool, tasks: [TeamTask]
        var id: String { iso }
    }

    /// Open work due each of the next 14 days, plus what's overdue (`deadlines`).
    lazy var deadlines: (days: [DeadlineDay], overdue: [TeamTask], max: Int) = {
        let days = (0..<14).map { i in
            let iso = T.addDays(today, i), d = T.weekday(iso)
            return DeadlineDay(iso: iso, dow: T.dow[d], day: Int(iso.suffix(2)) ?? 0, weekend: d == 0 || d == 6, tasks: live.filter { $0.due == iso })
        }
        return (days, live.filter(isOverdue), max(1, days.map(\.tasks.count).max() ?? 1))
    }()

    /// Open work with no owner or no date, most urgent first (`missingDetails`).
    lazy var missing: (unassigned: [TeamTask], noDue: [TeamTask]) = {
        let open = live.filter { $0.parentId == nil }
        let sort = { (a: TeamTask, b: TeamTask) -> Double in
            let d = TeamTask.rank(a.priority) - TeamTask.rank(b.priority)
            return d != 0 ? Double(d) : a.createdAt - b.createdAt
        }
        return (open.filter { $0.assigneeIds.isEmpty }.teamSorted(sort), open.filter { $0.due == nil && !$0.assigneeIds.isEmpty }.teamSorted(sort))
    }()

    // MARK: Boards

    struct GridRow: Identifiable {
        let person: TeamPerson
        let open: Int
        let cells: [String: (tasks: [TeamTask], overdue: Int)]
        var id: String { person.id }
    }

    /// Open tasks per person per board (`peopleBoards`).
    lazy var grid: (boards: [Doc], rows: [GridRow], max: Int) = {
        let cols = boards.filter { b in (byBoard[b.id] ?? []).contains { !$0.done } }
        let rows = people.compactMap { u -> GridRow? in
            let open = (byPerson[u.id] ?? []).filter { !$0.done }
            guard !open.isEmpty else { return nil }
            let cells = Dictionary(grouping: open, by: \.boardId).mapValues { ts in (tasks: ts, overdue: ts.count(where: isOverdue)) }
            return GridRow(person: u, open: open.count, cells: cells)
        }
        return (cols, rows, max(1, rows.flatMap { $0.cells.values.map(\.tasks.count) }.max() ?? 1))
    }()

    struct BoardHealth: Identifiable {
        let board: Doc
        let status: TeamBoardStatus
        let why: [String]
        let open: Int
        let overdue, doneRecent: [TeamTask]
        let score: Double
        var blocked = 0, review = 0, unassigned = 0
        var id: String { board.id }
        var name: String { board.string("name") }
    }

    /// Every board's health and counts (`boardHealth` and `boardsTable`).
    lazy var health: [BoardHealth] = {
        let since = Self.start(of: T.addDays(today, -13))
        let blocked = Dictionary(grouping: stuck.blocked, by: \.task.boardId).mapValues(\.count)
        let review = Dictionary(grouping: stuck.review, by: \.task.boardId).mapValues(\.count)
        return boards.map { b in
            let ts = byBoard[b.id] ?? []
            let open = ts.filter { !$0.done }, overdue = open.filter(isOverdue)
            let recent = ts.filter { $0.done && $0.completedAt >= since }
            let none = open.count { $0.assigneeIds.isEmpty }
            let pct = ts.isEmpty ? 0 : TeamMath.percent(ts.count - open.count, of: ts.count)
            var why: [String] = []
            if !overdue.isEmpty { why.append("\(overdue.count) of \(open.count) open \(overdue.count == 1 ? "is" : "are") overdue") }
            if !recent.isEmpty { why.append("\(recent.count) done in 14 days") } else if !open.isEmpty { why.append("nothing done in 14 days") }
            if none > 0 && open.count >= 3 && Double(none) / Double(open.count) > 0.5 { why.append("\(none) open with no one assigned") }
            if open.isEmpty { why.append(ts.isEmpty ? "no tasks yet" : "all \(ts.count) tasks done") } else if overdue.isEmpty { why.append("nothing overdue") }
            return BoardHealth(board: b, status: .of(open: open.count, overdue: overdue.count, doneRecent: recent.count, unassigned: none),
                               why: why, open: open.count, overdue: overdue, doneRecent: recent,
                               score: Double(recent.count * 2 - overdue.count * 3 - none) + Double(pct) / 25,
                               blocked: blocked[b.id] ?? 0, review: review[b.id] ?? 0, unassigned: none)
        }
    }()

    lazy var healthById: [String: BoardHealth] = Dictionary(health.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
}
