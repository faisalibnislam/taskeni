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

    /// Labels follow a task to another board by name (`mapLabelsByName`).
    static func mapByName(from: Doc?, to: Doc?, _ ids: [String]) -> [String] {
        let norm = { (l: Doc) in l.string("name").trimmingCharacters(in: .whitespaces).lowercased() }
        return ids.compactMap { id in
            guard let l = from?.docs("labels").first(where: { $0.id == id }) else { return nil }
            return to?.docs("labels").first { norm($0) == norm(l) }?.id
        }
    }
}

/// "Copy as brief" (src/shared/brief.ts): one task as clean Markdown.
enum BoardBrief {
    static func text(_ s: AppState, _ taskId: String, url: String, maxComments: Int = 10) -> String {
        guard let t = s.tasks[taskId] else { return "" }
        let board = s.boards[t.string("boardId")]
        let name = { (id: String) in s.users[id]?.str("name") ?? "Someone" }
        var out = ["# \(t.string("key")): \(t.string("title"))"]
        var meta: [String] = []
        if let board { meta.append("Board: " + board.string("name") + (s.lists[t.string("listId")].map { " → " + $0.string("name") } ?? "")) }
        meta.append("Status: " + (t.bool("done") ? "Done" : "Open"))
        let p = TKPriority(t.str("priority"))
        if p != .none { meta.append("Priority: " + p.label) }
        let people = t.strings("assigneeIds")
        if !people.isEmpty { meta.append("Assignees: " + people.map(name).joined(separator: ", ")) }
        let labels = t.strings("labelIds").compactMap { id in board?.docs("labels").first { $0.id == id }?.str("name") }
        if !labels.isEmpty { meta.append("Labels: " + labels.joined(separator: ", ")) }
        if let d = t.str("startDate"), !d.isEmpty { meta.append("Start: " + d) }
        if let d = t.str("dueDate"), !d.isEmpty { meta.append("Due: " + d + (t.str("dueTime").map { " " + $0 } ?? "")) }
        if !url.isEmpty { meta.append("Link: " + url) }
        out.append(meta.map { "- " + $0 }.joined(separator: "\n"))

        let custom = t.doc("custom")
        let fields = (board?.docs("fields") ?? []).compactMap { f -> String? in
            guard let v = custom[f.id], v != .null, v != .string("") else { return nil }
            return "- \(f.string("name")): " + (f.str("type") == "checkbox" ? (v.bool == true ? "Yes" : "No") : BoardNumbers.plain(v))
        }
        if !fields.isEmpty { out.append("## Fields\n" + fields.joined(separator: "\n")) }
        let desc = t.string("description").trimmingCharacters(in: .whitespacesAndNewlines)
        if !desc.isEmpty { out.append("## Description\n" + desc) }
        for c in t.docs("checklists") where !c.docs("items").isEmpty {
            let title = c.string("title")
            out.append("## \(title.isEmpty ? "Checklist" : title)\n" + c.docs("items").map { "- [\($0.bool("done") ? "x" : " ")] " + $0.string("text") }.joined(separator: "\n"))
        }
        let subs = s.tasks.values.filter { $0.str("parentId") == taskId }.sorted { ($0.num("createdAt") ?? 0) < ($1.num("createdAt") ?? 0) }
        if !subs.isEmpty { out.append("## Subtasks\n" + subs.map { "- [\($0.bool("done") ? "x" : " ")] \($0.string("key")) \($0.string("title"))" }.joined(separator: "\n")) }
        var related: [String] = []
        if let parent = t.str("parentId").flatMap({ s.tasks[$0] }) { related.append("- Parent: \(parent.string("key")) \(parent.string("title"))") }
        for b in t.strings("blockedBy").compactMap({ s.tasks[$0] }) { related.append("- Blocked by: \(b.string("key")) \(b.string("title"))" + (b.bool("done") ? " (done)" : "")) }
        for pr in t.docs("prs") { related.append("- Pull request: \(pr.string("repo"))#\(pr.int("number") ?? 0) (\(pr.string("state"))) \(pr.string("url"))") }
        if !related.isEmpty { out.append("## Related\n" + related.joined(separator: "\n")) }
        let files = t.docs("attachments")
        if !files.isEmpty { out.append("## Files\n" + files.map { "- " + $0.string("name") }.joined(separator: "\n")) }
        let comments = (s.comments[taskId] ?? []).sorted { ($0.num("createdAt") ?? 0) < ($1.num("createdAt") ?? 0) }.suffix(maxComments)
        if !comments.isEmpty {
            out.append("## Recent comments\n" + comments.map { c in
                let day = Date(timeIntervalSince1970: (c.num("createdAt") ?? 0) / 1000).formatted(.iso8601.year().month().day())
                return "**\(name(c.string("authorId")))** (\(day)):\n" + c.string("body").trimmingCharacters(in: .whitespacesAndNewlines)
            }.joined(separator: "\n\n"))
        }
        return out.joined(separator: "\n\n") + "\n"
    }
}
