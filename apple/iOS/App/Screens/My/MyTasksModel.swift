import Foundation

/// My tasks' lists (controller.jsx `myVM`, `sortTasks`, `tasksOnDate`): what's assigned to me and not
/// snoozed, filtered, then grouped by when it's due or laid out by day.
struct MyTasksModel {
    struct Section: Identifiable { let id: String; let title: String; let count: String; let rows: [Doc] }

    let boards: [Doc]
    let open: Int
    let completed: Int
    let filtered: Bool
    private let mine: [Doc]
    private let sort: String
    private let today: String

    static let sorts: [(key: String, label: String)] = [
        ("due", "Due date"), ("priority", "Priority"), ("title", "Title"), ("updated", "Recently updated"), ("created", "Newest first"),
    ]

    init(_ s: AppState, _ ui: WorkUI.My, today: String = T.todayISO()) {
        boards = T.visibleBoards(s, s.userId).filter { !$0.bool("archived") }
        let bf = Set(ui.boards), pf = Set(ui.priority)
        mine = WorkText.visibleTasks(s).filter { t in
            t.strings("assigneeIds").contains(s.userId) && !WorkSnooze.isSnoozed(t, today)
                && (bf.isEmpty || bf.contains(t.string("boardId"))) && (pf.isEmpty || pf.contains(t.string("priority", "none")))
        }
        completed = mine.count { $0.bool("done") }
        open = mine.count - completed
        filtered = !bf.isEmpty || !pf.isEmpty
        sort = ui.sort
        self.today = today
    }

    var eyebrow: String { "Assigned to you across \(boards.count) \(boards.count == 1 ? "board" : "boards")" }
    var countLabel: String { "\(open) open · \(completed) completed" }

    /// Overdue, Today, Upcoming, No due date, Completed: only the ones with tasks.
    var groups: [Section] {
        let left = mine.filter { !$0.bool("done") }
        let due = { (t: Doc) in t.str("dueDate") ?? "" }
        let srt = { (rows: [Doc]) in Self.sorted(rows, sort) }
        return [
            ("Overdue", srt(left.filter { !due($0).isEmpty && due($0) < today })),
            ("Today", srt(left.filter { due($0) == today })),
            ("Upcoming", srt(left.filter { due($0) > today })),
            ("No due date", srt(left.filter { due($0).isEmpty })),
            ("Completed", mine.filter { $0.bool("done") }.stableSorted { ($0.num("completedAt") ?? 0) > ($1.num("completedAt") ?? 0) }),
        ]
        .filter { !$0.1.isEmpty }.map { Section(id: $0.0, title: $0.0, count: "\($0.1.count)", rows: $0.1) }
    }

    /// The days from a week ago to four weeks ahead that have tasks on them.
    var agenda: [Section] {
        let dated = mine.filter { !($0.str("dueDate") ?? "").isEmpty }
        return (-7..<28).compactMap { i in
            let iso = T.addDays(today, i)
            let rows = Self.onDate(dated, iso)
            guard !rows.isEmpty else { return nil }
            return Section(id: iso, title: iso == today ? "Today · " + T.fmtLong(iso) : T.fmtWeekdayLong(iso),
                           count: "\(rows.count) \(rows.count == 1 ? "task" : "tasks")", rows: rows)
        }
    }

    /// A task with a start date is on every day from its start to its due date.
    static func onDate(_ tasks: [Doc], _ iso: String) -> [Doc] {
        tasks.filter { t in
            guard let due = t.str("dueDate"), !due.isEmpty else { return false }
            if let start = t.str("startDate"), !start.isEmpty { return iso >= start && iso <= due }
            return due == iso
        }
    }

    static func sorted(_ arr: [Doc], _ key: String) -> [Doc] {
        let rank = { (t: Doc) in ["urgent": 0, "high": 1, "medium": 2, "low": 3][t.string("priority")] ?? 4 }
        let due = { (t: Doc) -> (String, String) in (t.str("dueDate").flatMap { $0.isEmpty ? nil : $0 } ?? "9999", t.str("dueTime") ?? "") }
        switch key {
        case "due": return arr.stableSorted { due($0) < due($1) }
        case "priority": return arr.stableSorted { rank($0) != rank($1) ? rank($0) < rank($1) : due($0) < due($1) }
        case "title": return arr.stableSorted { $0.string("title").localizedStandardCompare($1.string("title")) == .orderedAscending }
        case "updated": return arr.stableSorted { ($0.num("updatedAt") ?? 0) > ($1.num("updatedAt") ?? 0) }
        case "created": return arr.stableSorted { ($0.num("createdAt") ?? 0) > ($1.num("createdAt") ?? 0) }
        default: return arr
        }
    }
}
