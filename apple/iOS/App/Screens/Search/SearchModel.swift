import Foundation
import TaskeniKit

/// Search's matching (controller.jsx `findVM`, features/Palette.jsx, features/searchMatch.js,
/// features/people/ServerSearch.jsx): boards and tasks by their words, people for owners and admins,
/// commands, and the server's matches in descriptions, comments and by meaning.
enum SearchModel {
    /// What a result does when picked.
    enum Target: Equatable {
        case board(String), task(String, focus: String?), person(String), path(String), newTask, keni(String), workspace(String), recent(String), clearRecent
    }

    struct Item: Identifiable {
        let id: String
        let title: String
        var context = ""
        var snippet: String?
        var icon = "arrow-right"
        var board: Doc?
        var person: Doc?
        let target: Target
    }

    struct Group: Identifiable {
        let title: String
        var icon: String?
        /// The number beside the title (not on commands and recents).
        var counted = true
        let items: [Item]
        var id: String { title }
    }

    // MARK: matching

    /// True when `text` starts a word of `hay` (both lower case): "ask" matches "keni ai ask", "sk" doesn't.
    static func atWordStart(_ hay: String, _ text: String) -> Bool {
        guard !text.isEmpty else { return true }
        var from = hay.startIndex
        while let r = hay.range(of: text, range: from..<hay.endIndex) {
            if r.lowerBound == hay.startIndex || " -_/\t\n".contains(hay[hay.index(before: r.lowerBound)]) { return true }
            from = hay.index(after: r.lowerBound)
        }
        return false
    }

    static let recentMax = 6

    /// The recent searches with `query` at the front: no repeats (ignoring case), at most six.
    static func pushRecent(_ list: [String], _ query: String) -> [String] {
        Array(([query] + list.filter { $0.lowercased() != query.lowercased() }).prefix(recentMax))
    }

    // MARK: groups

    /// Commands whose name has the words, or whose hidden keywords start with them.
    static func actions(_ s: AppState, _ q: String) -> [Item] {
        var all: [(id: String, label: String, icon: String, keywords: String, target: Target)] = [
            ("new", "Create task…", "plus", "", .newTask),
            ("my", "Open My tasks", "circle-check", "", .path("/my")),
            ("home", "Go to Home", "house", "", .path("/home")),
            ("inbox", "Open notifications", "bell", "", .path("/inbox")),
            ("boards", "Go to board…", "columns-3", "boards", .path("/boards")),
            ("settings", "Open settings", "settings", "", .path("/settings")),
            ("ask", "Keni AI", "keni-ai", "keni ai assistant ask", .keni("")),
            ("reports", "Open Reports", "chart-column", "cycle time throughput overdue", .path("/reports")),
        ]
        for w in s.workspaces.values.filter({ !$0.bool("invitedOnly") && $0.id != s.currentWorkspaceId }).sorted(by: { $0.string("name") < $1.string("name") }) {
            all.append(("ws:" + w.id, "Switch to " + w.string("name"), "arrow-right", "workspace switch", .workspace(w.id)))
        }
        let text = q.lowercased()
        return all.filter { text.isEmpty || $0.label.lowercased().contains(text) || (!$0.keywords.isEmpty && atWordStart($0.keywords, text)) }
            .map { Item(id: "a:" + $0.id, title: $0.label, icon: $0.icon, target: $0.target) }
    }

    /// Before typing: what I searched for and opened lately.
    static func lately(_ s: AppState, recents: [String]) -> [Group] {
        var out: [Group] = []
        if !recents.isEmpty {
            let rows = recents.map { Item(id: "rq:" + $0, title: $0, icon: "search", target: .recent($0)) }
            out.append(Group(title: "Recent searches", counted: false, items: rows + [Item(id: "rq-clear", title: "Clear", icon: "x", target: .clearRecent)]))
        }
        let opened = s.prefs.docs("recent").compactMap { r -> Item? in
            if r.str("kind") == "task" {
                return s.tasks[r.id].map { Item(id: "rt:" + r.id, title: $0.string("title"), context: WorkText.keyOrParent(s, $0), icon: "clock", target: .task(r.id, focus: nil)) }
            }
            return s.boards[r.id].map { Item(id: "rb:" + r.id, title: $0.string("name"), context: "Board", icon: "clock", target: .board($0.id)) }
        }
        if !opened.isEmpty { out.append(Group(title: "Recent", counted: false, items: Array(opened.prefix(6)))) }
        return out
    }

    /// Boards, people and tasks in the open workspace that match.
    static func local(_ s: AppState, _ raw: String) -> [Group] {
        let q = raw.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return [] }
        let has = { (v: String?) in (v ?? "").lowercased().contains(q) }
        let ws = s.workspace?.string("name") ?? ""
        var out: [Group] = []
        let boards = T.visibleBoards(s, s.userId).filter { !$0.bool("archived") && (has($0.str("name")) || has($0.str("description"))) }
        if !boards.isEmpty {
            out.append(Group(title: "Boards", items: boards.map {
                Item(id: "b:" + $0.id, title: $0.string("name", "Untitled board"), context: ws + ($0.str("visibility") == "private" ? " · private board" : ""), board: $0, target: .board($0.id))
            }))
        }
        // A person opens their page, which only owners and admins have.
        if ["owner", "admin"].contains(T.roleOf(s, s.userId)) {
            let people = (s.workspace?.strings("memberIds") ?? []).compactMap { s.users[$0] }.filter { has($0.str("name")) || has($0.str("email")) }.prefix(6)
            if !people.isEmpty {
                out.append(Group(title: "People", items: people.map { u in
                    let job = u.string("title")
                    return Item(id: "p:" + u.id, title: u.string("name"), context: job.isEmpty ? u.string("email") : job, person: u, target: .person(u.id))
                }))
            }
        }
        let tasks = WorkText.visibleTasks(s).filter { s.boards[$0.string("boardId")] != nil && matches($0, q) }
        if !tasks.isEmpty {
            out.append(Group(title: "Tasks", items: tasks.map { t in
                let place = WorkText.join([ws, s.boards[t.string("boardId")]?.string("name"), WorkText.parentLabel(s, t) ?? s.lists[t.string("listId")]?.string("name")])
                return Item(id: "t:" + t.id, title: t.string("title", "Untitled task"), context: place + (t.str("dueDate").map { " · due " + T.fmtLong($0) } ?? ""),
                            icon: t.bool("done") ? "circle-check" : "list", target: .task(t.id, focus: nil))
            }))
        }
        return out
    }

    static func matches(_ t: Doc, _ q: String) -> Bool { ["title", "description", "key"].contains { t.string($0).lowercased().contains(q) } }

    /// The task a typed key names (TSK-214).
    static func keyed(_ s: AppState, _ raw: String) -> String? {
        let q = raw.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return nil }
        return T.visibleTasks(s, s.userId).first { $0.string("key").caseInsensitiveCompare(q) == .orderedSame }?.id
    }

    /// `platform:search`: matches in descriptions and comments that aren't already listed by title.
    static func deep(_ s: AppState, _ hits: JSONValue, _ raw: String) -> Group? {
        let q = raw.trimmingCharacters(in: .whitespaces).lowercased()
        let items = hits.array.map(\.object).compactMap { h -> Item? in
            let comment = h.str("match") == "comment"
            guard let t = s.tasks[h.id], comment || !matches(t, q) else { return nil }
            return Item(id: "d:" + h.id + h.string("commentId"), title: h.string("title"),
                        context: WorkText.join([WorkText.keyOrParent(s, t), h.str("board"), comment ? "comment" : "description"]),
                        snippet: h.str("snippet"), icon: comment ? "message-square" : "file-text", target: .task(h.id, focus: h.str("commentId").map { "c-" + $0 }))
        }
        return items.isEmpty ? nil : Group(title: "In descriptions and comments", items: items)
    }

    /// `smartSearch:search`: matches by meaning.
    static func smart(_ s: AppState, _ hits: JSONValue) -> Group? {
        let items = hits.array.map(\.object).compactMap { h -> Item? in
            guard let t = s.tasks[h.id] else { return nil }
            let comment = h.str("commentId"), snippet = h.string("snippet")
            return Item(id: "s:" + h.id, title: h.string("title"),
                        context: WorkText.join([WorkText.keyOrParent(s, t), h.str("board"), h.str("list"), comment == nil ? nil : "comment"]),
                        snippet: snippet.isEmpty ? nil : snippet, icon: comment == nil ? "keni-ai" : "message-square", target: .task(h.id, focus: comment.map { "c-" + $0 }))
        }
        return items.isEmpty ? nil : Group(title: "Keni AI search", icon: "keni-ai", items: items)
    }
}
