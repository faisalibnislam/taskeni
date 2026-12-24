import Foundation
import TaskeniKit

/// The board's filters (controller.jsx `ui.filters` + `boardQ`).
struct BoardFilters: Equatable {
    var q = ""
    var assignees: [String] = []
    var labels: [String] = []
    var priority: [String] = []
    var due = "any"
    var done = "any"

    /// No filter is on (the search isn't one).
    var isEmpty: Bool { assignees.isEmpty && labels.isEmpty && priority.isEmpty && due == "any" && done == "any" }

    static let dueOptions: [(value: String, label: String)] = [("any", "Any due date"), ("overdue", "Overdue"), ("today", "Due today"), ("week", "Due in 7 days"), ("none", "No due date")]
    static let doneOptions: [(value: String, label: String)] = [("any", "All tasks"), ("open", "Open only"), ("done", "Completed only")]

    func pass(_ t: Doc, today: String) -> Bool {
        let q = q.trimmingCharacters(in: .whitespaces).lowercased()
        if !q.isEmpty && !(t.string("title").lowercased().contains(q) || t.string("description").lowercased().contains(q)
                            || t.string("key").lowercased().contains(q)) { return false }
        if !assignees.isEmpty && !assignees.contains(where: t.strings("assigneeIds").contains) { return false }
        if !labels.isEmpty && !labels.contains(where: t.strings("labelIds").contains) { return false }
        if !priority.isEmpty && !priority.contains(t.string("priority", "none")) { return false }
        if done == "open" && t.bool("done") { return false }
        if done == "done" && !t.bool("done") { return false }
        let d = t.str("dueDate").flatMap { $0.isEmpty ? nil : $0 }
        switch due {
        case "overdue": return d.map { $0 < today } ?? false && !t.bool("done")
        case "today": return d == today
        case "week": return d.map { $0 >= today && $0 <= T.addDays(today, 7) } ?? false
        case "none": return d == nil
        default: return true
        }
    }

    /// The chips under the toolbar: what's on, and the filters without it (`activeFilters`).
    func active(board: Doc, users: [String: Doc]) -> [(label: String, without: BoardFilters)] {
        var out: [(String, BoardFilters)] = []
        for a in assignees { var f = self; f.assignees.removeAll { $0 == a }; out.append((users[a]?.string("name") ?? a, f)) }
        for l in labels {
            guard let lb = board.docs("labels").first(where: { $0.id == l }) else { continue }
            var f = self; f.labels.removeAll { $0 == l }
            out.append((lb.string("name"), f))
        }
        for p in priority { var f = self; f.priority.removeAll { $0 == p }; out.append(("Priority: " + p, f)) }
        if due != "any" { var f = self; f.due = "any"; out.append(("Due: " + due, f)) }
        if done != "any" { var f = self; f.done = "any"; out.append((done == "done" ? "Completed" : "Open", f)) }
        return out
    }

    /// As the web saves them on the board (`savedFilters[].filters`).
    var json: JSONValue {
        var o: Doc = [:]
        if !assignees.isEmpty { o["assignees"] = .strings(assignees) }
        if !labels.isEmpty { o["labels"] = .strings(labels) }
        if !priority.isEmpty { o["priority"] = .strings(priority) }
        if due != "any" { o["due"] = .string(due) }
        if done != "any" { o["done"] = .string(done) }
        return .object(o)
    }

    init() {}
    init(q: String) { self.q = q }
    init(saved: Doc) {
        let f = saved.doc("filters")
        q = saved.string("q")
        assignees = f.strings("assignees"); labels = f.strings("labels"); priority = f.strings("priority")
        due = f.string("due", "any"); done = f.string("done", "any")
    }
}

/// `sortTasks` / `sortControl`: how List and Table order tasks. `manual` is the list's own order.
enum BoardSort: String, CaseIterable {
    case manual, due, priority, title, updated, votes

    var label: String {
        switch self {
        case .manual: "List order"
        case .due: "Due date"
        case .priority: "Priority"
        case .title: "Title"
        case .updated: "Recently updated"
        case .votes: "Most votes"
        }
    }

    static func options(view: String, votes: Bool) -> [BoardSort] {
        if view != "list" && view != "table" { return [.manual, .votes] }
        return [.manual, .due, .priority, .title, .updated] + (votes ? [.votes] : [])
    }

    static func voteCount(_ e: Doc?) -> Int { e.map { $0.strings("ids").count + ($0.int("pub") ?? 0) } ?? 0 }

    func sorted(_ tasks: [Doc], votes: [String: Doc]) -> [Doc] {
        let rank = { (t: Doc) in ["urgent": 0, "high": 1, "medium": 2, "low": 3][t.string("priority")] ?? 4 }
        let dueKey = { (t: Doc) -> (String, String) in
            let d = t.string("dueDate")
            return (d.isEmpty ? "9999" : d, t.string("dueTime"))
        }
        let byDue = { (a: Doc, b: Doc) -> Int in
            let x = dueKey(a), y = dueKey(b)
            return x == y ? 0 : x < y ? -1 : 1
        }
        let cmp: (Doc, Doc) -> Int = switch self {
        case .manual: { _, _ in 0 }
        case .due: byDue
        case .priority: { let r = rank($0) - rank($1); return r != 0 ? r : byDue($0, $1) }
        case .title: { $0.string("title").localizedCompare($1.string("title")).rawValue }
        case .updated: { let d = ($1.num("updatedAt") ?? 0) - ($0.num("updatedAt") ?? 0); return d == 0 ? 0 : d < 0 ? -1 : 1 }
        case .votes: { let d = BoardSort.voteCount(votes[$1.id]) - BoardSort.voteCount(votes[$0.id]); return d != 0 ? d : byDue($0, $1) }
        }
        // Stable, like Array.sort.
        return tasks.enumerated().sorted { let c = cmp($0.element, $1.element); return c == 0 ? $0.offset < $1.offset : c < 0 }.map(\.element)
    }

    /// `sortByVotes`: most votes first, the list's order between equals (board columns).
    static func byVotes(_ tasks: [Doc], _ votes: [String: Doc]) -> [Doc] {
        tasks.enumerated().sorted {
            let a = voteCount(votes[$0.element.id]), b = voteCount(votes[$1.element.id])
            return a == b ? $0.offset < $1.offset : a > b
        }.map(\.element)
    }
}
