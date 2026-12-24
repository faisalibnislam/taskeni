import Foundation
import TaskeniKit

/// The board guide (src/shared/guide.ts): one Markdown page per board, shown once to each person
/// after it changes, with a legend worked out from the board.
enum BoardGuideText {
    static let max = 20000
    static let starter = "## What this board is for\n\n\n## What each list means\n\n- **To do**: \n\n## When a task is done\n\n\n## Who to ask\n\n"

    /// A short fingerprint of the text (FNV-1a over UTF-16), to tell whether someone has seen this version.
    static func hash(_ text: String?) -> String {
        let s = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return "" }
        return String(TKBoardColor.fnv1a(s), radix: 36) + "." + String(s.utf16.count, radix: 36)
    }

    static func shouldShow(_ guide: String?, seen: Doc, board: String) -> Bool {
        let h = hash(guide)
        return !h.isEmpty && seen.str(board) != h
    }

    struct Column: Equatable, Identifiable { let id: String; let name: String; let notes: [String] }

    /// Lists in order with their limits, and named labels (`guideLegend`).
    static func legend(_ board: Doc, _ lists: [String: Doc]) -> (columns: [Column], labels: [Doc]) {
        let columns = board.strings("listOrder").compactMap { lists[$0] }.filter { !$0.bool("archived") }.map { l -> Column in
            var notes: [String] = []
            if l.id == board.str("completionListId") { notes.append("tasks moved here are done") }
            if let n = l.int("wipLimit"), n > 0 { notes.append("limit \(n) \(n == 1 ? "task" : "tasks")") }
            if let n = l.int("staleDays"), n > 0 { notes.append("flags tasks idle for more than \(n) \(n == 1 ? "day" : "days")") }
            return Column(id: l.id, name: l.string("name"), notes: notes)
        }
        return (columns, board.docs("labels").filter { !$0.string("name").trimmingCharacters(in: .whitespaces).isEmpty })
    }
}

/// Names a label can't have on a board (src/shared/core.ts `labelNameProblem`), and the next free colour.
enum BoardLabels {
    static let tones = ["blue", "teal", "lavender", "amber", "orange", "danger", "gray"]
    static let reserved: Set = ["priority", "due", "due date", "start", "start date", "assignee", "assignees", "list", "status", "done"]

    static func problem(_ name: String, among labels: [(id: String, name: String)], selfId: String? = nil) -> String? {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines), key = n.lowercased()
        if n.isEmpty { return nil }
        if reserved.contains(key) { return "“\(n)” is already a task field" }
        return labels.contains { $0.id != selfId && $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == key } ? "This board has that label" : nil
    }

    static func nextTone(_ labels: [Doc]) -> String {
        let used = Set(labels.compactMap { $0.str("tone") })
        return tones.first { !used.contains($0) } ?? tones[labels.count % tones.count]
    }
}
