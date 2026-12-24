import Foundation
import TaskeniKit

/// Swimlanes on the board view (src/shared/lanes.ts): "Group rows by" assignee, priority, label or a
/// dropdown field. A card goes in the lane of its first assignee / first label, so it shows once.
enum BoardLanes {
    static let none = "__none"

    struct Lane: Equatable, Identifiable {
        var key: String, name: String
        var tone: String?, userId: String?
        var id: String { key }
    }

    static let priorities = [Lane(key: "urgent", name: "Urgent"), Lane(key: "high", name: "High"), Lane(key: "medium", name: "Medium"),
                             Lane(key: "low", name: "Low"), Lane(key: "none", name: "No priority")]

    static func selectFields(_ board: Doc) -> [Doc] { board.docs("fields").filter { $0.str("type") == "select" } }

    /// A saved choice that still makes sense on this board (a deleted field falls back to none).
    static func clean(_ by: String?, _ board: Doc) -> String {
        guard let by else { return "none" }
        if ["assignee", "priority", "label"].contains(by) { return by }
        return selectFields(board).contains { "field:" + $0.id == by } ? by : "none"
    }

    static func choices(_ board: Doc) -> [(value: String, label: String)] {
        [("none", "No rows"), ("assignee", "Assignee"), ("priority", "Priority")]
            + (board.docs("labels").isEmpty ? [] : [("label", "Label")])
            + selectFields(board).map { ("field:" + $0.id, $0.string("name")) }
    }

    static func key(of t: Doc, by: String, _ board: Doc) -> String {
        switch by {
        case "assignee": return t.strings("assigneeIds").first ?? none
        case "priority":
            let p = t.string("priority", "none")
            return priorities.contains { $0.key == p } ? p : "none"
        case "label":
            let ids = Set(board.docs("labels").map(\.id))
            return t.strings("labelIds").first(where: ids.contains) ?? none
        case let f where f.hasPrefix("field:"):
            let v = t.doc("custom").str(String(f.dropFirst(6))) ?? ""
            return v.isEmpty ? none : v
        default: return none
        }
    }

    /// The lanes, in order: every possible value, anything tasks use that isn't in that list, then "No …".
    static func lanes(by: String, _ board: Doc, tasks: [Doc], users: [String: Doc]) -> [Lane] {
        if by == "priority" { return priorities }
        func add(_ base: [Lane], _ extra: (String) -> Lane) -> [Lane] {
            var out = base, seen = Set(base.map(\.key))
            for t in tasks {
                let k = key(of: t, by: by, board)
                if k != none && seen.insert(k).inserted { out.append(extra(k)) }
            }
            return out
        }
        if by == "assignee" {
            let base = board.strings("memberIds").compactMap { id in users[id].map { Lane(key: id, name: $0.string("name"), userId: id) } }
            return add(base) { Lane(key: $0, name: users[$0]?.str("name") ?? "Former member", userId: $0) } + [Lane(key: none, name: "No assignee")]
        }
        if by == "label" {
            return board.docs("labels").map { Lane(key: $0.id, name: $0.string("name").isEmpty ? "Label" : $0.string("name"), tone: $0.str("tone")) }
                + [Lane(key: none, name: "No label")]
        }
        if by.hasPrefix("field:") {
            let f = selectFields(board).first { "field:" + $0.id == by }
            return add((f?.strings("options") ?? []).map { Lane(key: $0, name: $0) }) { Lane(key: $0, name: $0) }
                + [Lane(key: none, name: "No " + (f?.string("name") ?? "value"))]
        }
        return []
    }

    /// `laneChange`: what changes when a card is dropped in another lane; nil when nothing does.
    static func change(_ t: Doc, by: String, to: String, _ board: Doc) -> Doc? {
        let from = key(of: t, by: by, board)
        if from == to { return nil }
        switch by {
        case "assignee":
            if to == none { return ["assigneeIds": .array([])] }
            return ["assigneeIds": .strings([to] + t.strings("assigneeIds").dropFirst().filter { $0 != to })]
        case "priority": return ["priority": .string(to)]
        case "label":
            if to == none { return ["labelIds": .array([])] }
            return ["labelIds": .strings([to] + t.strings("labelIds").filter { $0 != from && $0 != to })]
        case let f where f.hasPrefix("field:"):
            var custom = t.doc("custom")
            custom[String(f.dropFirst(6))] = to == none ? nil : .string(to)
            return ["custom": .object(custom)]
        default: return nil
        }
    }

    static func group(_ tasks: [Doc], by: String, _ board: Doc) -> [String: [Doc]] {
        Dictionary(grouping: tasks) { key(of: $0, by: by, board) }
    }

    /// `moveTaskToLane`: a spot among a cell's cards as a spot in the whole column (`siblings`, the
    /// column's cards without the dragged one; `cell`, those of them in the lane).
    static func columnIndex(cell: [String], siblings: [String], at cellIndex: Int?) -> Int {
        let at = cellIndex.map { max(0, min($0, cell.count)) } ?? cell.count
        if cell.indices.contains(at) { return siblings.firstIndex(of: cell[at]) ?? siblings.count }
        if let last = cell.last { return siblings.firstIndex(of: last).map { $0 + 1 } ?? siblings.count }
        return siblings.count
    }
}
