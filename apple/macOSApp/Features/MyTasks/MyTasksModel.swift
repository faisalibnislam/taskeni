import SwiftUI
import TaskeniKit

/// My Tasks' grouping, filters and sorting (no views): Overdue, Today, Next 7 Days, Later (with a
/// date) and No Due Date, each filtered by board and priority and sorted by due date (the
/// server's order), priority or board.
enum MyTasksModel {
    struct Group: Identifiable, Equatable {
        let id: String
        let title: String
        var tasks: [TaskSummary]

        var color: Color {
            switch id {
            case "overdue": Palette.danger
            case "today": Palette.highlight
            case "soon": Palette.info
            case "later": Palette.tertiary
            default: Palette.track
            }
        }
    }

    enum Sort: String, CaseIterable, Identifiable {
        case due, priority, board
        var id: String { rawValue }
        var title: String {
            switch self {
            case .due: String(localized: "Due Date")
            case .priority: String(localized: "Priority")
            case .board: String(localized: "Board")
            }
        }
    }

    static func rank(_ p: String) -> Int { ["urgent": 0, "high": 1, "medium": 2, "low": 3][p] ?? 9 }

    /// Stable sorts: equal keys keep the server's order.
    static func sorted(_ list: [TaskSummary], by sort: String) -> [TaskSummary] {
        switch sort {
        case "priority":
            return list.enumerated().sorted { a, b in
                let (x, y) = (rank(a.element.priority), rank(b.element.priority))
                return x != y ? x < y : a.offset < b.offset
            }.map(\.element)
        case "board":
            return list.enumerated().sorted { a, b in
                let c = a.element.board.localizedCaseInsensitiveCompare(b.element.board)
                return c != .orderedSame ? c == .orderedAscending : a.offset < b.offset
            }.map(\.element)
        default:
            return list
        }
    }

    /// The non-empty groups, filtered (`board` / `priority` empty = any) and sorted.
    static func groups(_ h: HomeData, board: String, priority: String, sort: String) -> [Group] {
        func keep(_ t: TaskSummary) -> Bool { (board.isEmpty || t.boardId == board) && (priority.isEmpty || t.priority == priority) }
        let raw: [Group] = [
            Group(id: "overdue", title: String(localized: "Overdue"), tasks: h.overdue),
            Group(id: "today", title: String(localized: "Today"), tasks: h.dueToday),
            Group(id: "soon", title: String(localized: "Next 7 Days"), tasks: h.upcoming),
            Group(id: "later", title: String(localized: "Later"), tasks: h.later.filter { $0.dueDate != nil }),
            Group(id: "none", title: String(localized: "No Due Date"), tasks: h.later.filter { $0.dueDate == nil }),
        ]
        return raw.compactMap { g in
            var g = g
            g.tasks = sorted(g.tasks.filter(keep), by: sort)
            return g.tasks.isEmpty ? nil : g
        }
    }

    /// Every task My Tasks can list, in Home's order.
    static func all(_ h: HomeData?) -> [TaskSummary] {
        guard let h else { return [] }
        return h.overdue + h.dueToday + h.upcoming + h.later
    }

    /// The groups for the last inputs, so selecting rows and other body updates don't regroup
    /// and re-sort every task. Comparing the task arrays is cheap while Home is unchanged (the
    /// arrays share their storage).
    @MainActor
    final class Cache {
        private struct Key: Equatable {
            var tasks: [[TaskSummary]]
            var board: String
            var priority: String
            var sort: String
        }
        private var key: Key?
        private var value: [Group] = []

        func groups(_ h: HomeData, board: String, priority: String, sort: String) -> [Group] {
            let k = Key(tasks: [h.overdue, h.dueToday, h.upcoming, h.later], board: board, priority: priority, sort: sort)
            if k != key {
                key = k
                value = MyTasksModel.groups(h, board: board, priority: priority, sort: sort)
            }
            return value
        }
    }

    /// "11 open · 2 completed · 3 boards".
    static func summary(_ h: HomeData, groups: [Group]) -> String {
        let boards = Set(groups.flatMap(\.tasks).map(\.boardId)).count
        let c = h.counts
        let open = c.overdue + c.today + c.upcoming + c.later
        let done = c.assignedDone ?? c.doneToday
        let across = boards == 1 ? String(localized: "1 board") : String(localized: "\(boards) boards")
        return String(localized: "\(open) open · \(done) completed") + " · \(across)"
    }
}
