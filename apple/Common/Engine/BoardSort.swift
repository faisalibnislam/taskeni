import Foundation
import TaskeniKit

/// The orders a board's Table (and List) can sort by.
enum BoardSort: String, CaseIterable, Identifiable {
    case list = "List", due = "Due date", priority = "Priority", title = "Title", recent = "Newest"
    var id: String { rawValue }

    private static let rank = ["urgent": 0, "high": 1, "medium": 2, "low": 3, "none": 4]

    /// `tasks` in this order (`listOrder`: the board's list ids, left to right).
    func sorted(_ tasks: [BoardTask], listOrder: [String]) -> [BoardTask] {
        switch self {
        case .list:
            let listIndex = Dictionary(listOrder.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
            return tasks.sorted { (listIndex[$0.listId] ?? 0, $0.order) < (listIndex[$1.listId] ?? 0, $1.order) }
        case .due: return tasks.sorted { ($0.dueDate ?? "9999", $0.dueTime ?? "99") < ($1.dueDate ?? "9999", $1.dueTime ?? "99") }
        case .priority: return tasks.sorted { (Self.rank[$0.priority] ?? 4, $0.order) < (Self.rank[$1.priority] ?? 4, $1.order) }
        case .title: return tasks.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .recent: return tasks.sorted { $0.createdAt > $1.createdAt }
        }
    }
}
