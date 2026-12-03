import Foundation
import TaskeniKit

/// Board templates (src/shared/core.ts BOARD_TEMPLATES).
struct BoardTemplate {
    let id: String, name: String, description: String, icon: String
    let lists: [String]
    let labels: [(String, String)]
    let tasks: [(Int, String)]

    static let all: [BoardTemplate] = [
        BoardTemplate(id: "blank", name: "Blank board", description: "Start with three empty lists.", icon: "columns-3",
                      lists: ["To do", "In progress", "Done"], labels: [("Follow-up", "gray")], tasks: []),
        BoardTemplate(id: "sprint", name: "Development sprint", description: "Backlog through release, with a review step.", icon: "columns-3",
                      lists: ["Backlog", "To do", "In progress", "In review", "Done"],
                      labels: [("Frontend", "blue"), ("Backend", "teal"), ("Bug", "danger"), ("Chore", "gray")],
                      tasks: [(1, "Set the sprint goal"), (1, "Break down the top backlog item"), (0, "Collect bugs from last release")]),
        BoardTemplate(id: "design", name: "Design workflow", description: "Ideas through handoff, with a review gate.", icon: "layout-grid",
                      lists: ["Ideas", "In design", "Review", "Shipped"],
                      labels: [("UX", "lavender"), ("Visual", "orange"), ("Research", "teal"), ("Handoff", "blue")],
                      tasks: [(0, "Collect reference screens"), (1, "Draft the first flow"), (2, "Book a critique")]),
        BoardTemplate(id: "campaign", name: "Marketing campaign", description: "Planning through published, with an approval step.", icon: "folder",
                      lists: ["Planning", "In progress", "Needs review", "Published"],
                      labels: [("Email", "amber"), ("Social", "blue"), ("Content", "teal"), ("Launch", "orange")],
                      tasks: [(0, "Write the campaign brief"), (0, "Pick the launch date"), (1, "Draft the announcement email")]),
        BoardTemplate(id: "general", name: "General team project", description: "A simple three-stage board for any team.", icon: "list",
                      lists: ["To do", "Doing", "Done"], labels: [("Urgent", "danger"), ("Waiting", "amber"), ("Nice to have", "gray")],
                      tasks: [(0, "Agree on the goal"), (0, "List the first three steps"), (1, "Pick an owner")]),
    ]
}

/// The icons a board can have (src/shared/core.ts BOARD_ICONS, those in the icon set).
enum BoardIcons {
    static let all = ["columns-3", "layout-grid", "list", "table-2", "calendar", "calendar-days", "clock", "repeat", "star", "flag",
                      "folder", "inbox", "tag", "users", "user", "house", "settings", "sliders-horizontal", "message-square", "paperclip",
                      "link", "lock", "eye", "bell", "search", "pencil", "copy", "upload", "download", "circle-check"]
        .filter { LucideIcons.markup[$0] != nil }
}

extension Engine {
    /// `autoBoardLook`: the least used colour and icon in the workspace (ties at random).
    static func autoBoardLook(_ s: AppState) -> (color: String, icon: String) {
        let boards = s.boards.values.filter { $0.str("wsId") == s.currentWorkspaceId }
        func least(_ options: [String], _ used: [String]) -> String {
            let counts = Dictionary(used.map { ($0, 1) }, uniquingKeysWith: +)
            let m = options.map { counts[$0] ?? 0 }.min() ?? 0
            return options.filter { (counts[$0] ?? 0) == m }.randomElement() ?? options[0]
        }
        return (least(TKBoardColor.palette.map(\.0), boards.compactMap { $0.str("color") }),
                least(BoardIcons.all, boards.compactMap { $0.str("icon") }))
    }

    /// `addTask`: a new task at the end of a list.
    @discardableResult
    static func addTask(_ s: inout AppState, board: String, list: String, title: String, extra: Doc = [:]) -> String {
        let id = UID.make("t")
        let me = s.userId
        let order = s.tasks.values.filter { $0.str("listId") == list }.count
        var t: Doc = [
            "id": .string(id), "key": "", "boardId": .string(board), "listId": .string(list), "order": .num(order), "title": .string(title),
            "description": "", "assigneeIds": .array([]), "priority": "none", "labelIds": .array([]),
            "startDate": .null, "dueDate": .null, "dueTime": .null, "done": false, "completedAt": .null,
            "checklists": .array([]), "attachments": .array([]), "coverAttachmentId": .null, "seriesId": .null, "occurrenceDate": .null,
            "followers": .strings([me]), "archived": false, "createdAt": .nowMs, "createdBy": .string(me), "updatedAt": .nowMs,
        ]
        for (k, v) in extra { t[k] = v }
        s.tasks[id] = t
        s.taskOrder[id] = (s.taskOrder.values.max() ?? 0) + 1
        s.activity[id] = [["id": .string(UID.make("a")), "userId": .string(me), "text": "created this task", "at": .nowMs]]
        return id
    }

    /// `buildBoard`: a board from a template, with its lists, labels and starter tasks.
    @discardableResult
    func buildBoard(name: String, template: BoardTemplate, icon: String, color: String, visibility: String) -> String {
        let id = UID.make("b")
        edit { s in
            guard let ws = s.currentWorkspaceId else { return }
            let listIds = template.lists.enumerated().map { i, n -> String in
                let lid = UID.make("l")
                s.lists[lid] = ["id": .string(lid), "boardId": .string(id), "name": .string(n), "order": .num(i), "archived": false]
                return lid
            }
            s.boards[id] = [
                "id": .string(id), "wsId": .string(ws), "name": .string(name), "description": .string(template.description),
                "visibility": .string(visibility), "creatorId": .string(s.userId), "memberIds": .strings([s.userId]), "archived": false,
                "icon": .string(icon), "color": .string(color),
                "labels": .docs(template.labels.map { ["id": .string(UID.make("lb")), "name": .string($0.0), "tone": .string($0.1)] }),
                "completionListId": .string(listIds.last ?? ""), "listOrder": .strings(listIds), "createdAt": .nowMs,
            ]
            for (li, title) in template.tasks {
                Engine.addTask(&s, board: id, list: listIds[min(li, listIds.count - 1)], title: title)
            }
        }
        return id
    }

    /// `toggleStar`: starred boards go to the end of Starred.
    func toggleStar(_ boardId: String) {
        edit { s in
            if s.stars[boardId] != nil { s.stars[boardId] = nil }
            else { s.stars[boardId] = (s.stars.values.max() ?? 0) + 1 }
        }
    }

    func setBoardArchived(_ boardId: String, _ archived: Bool) {
        edit { s in s.boards[boardId]?["archived"] = .bool(archived) }
    }

    /// `boardCounts`: tasks and done per board (not archived, not subtasks; placed tasks count too).
    static func boardCounts(_ s: AppState) -> [String: (n: Int, d: Int)] {
        var map: [String: (n: Int, d: Int)] = [:]
        func add(_ b: String, _ t: Doc) { var c = map[b] ?? (0, 0); c.n += 1; if t.bool("done") { c.d += 1 }; map[b] = c }
        for t in s.tasks.values where !t.bool("archived") && t.str("parentId") == nil { add(t.string("boardId"), t) }
        for p in s.placements.values {
            if let t = s.tasks[p.string("taskId")], !t.bool("archived"), t.str("parentId") == nil { add(p.string("boardId"), t) }
        }
        return map
    }
}

extension Engine {
    /// `moveTask`: a card to a list and position; moving into or out of the completion list
    /// completes or reopens it, as on the web.
    func moveTask(_ id: String, to listId: String, index: Int?, toasts: Toasts? = nil) {
        var why: String?, fromName = "", toName = ""
        edit { s in
            guard var t = s.tasks[id], let to = s.lists[listId], to.str("boardId") == t.str("boardId") else { return }
            let board = s.boards[to.string("boardId")] ?? [:]
            let from = s.lists[t.string("listId")] ?? to
            fromName = from.string("name"); toName = to.string("name")
            var siblings = Engine.columnCards(s, listId).filter { $0.id != id }
            let at = max(0, min(index ?? siblings.count, siblings.count))
            t["listId"] = .string(listId)
            siblings.insert(t, at: at)
            for (i, x) in siblings.enumerated() {
                if x.id == id { t["order"] = .num(i) } else { s.tasks[x.id]?["order"] = .num(i) }
            }
            let completion = board.str("completionListId")
            if completion == listId && !t.bool("done") {
                t["done"] = true; t["completedAt"] = .nowMs
                s.tasks[id] = t
                Engine.logAct(&s, id, "completed this task by moving it to " + toName)
                why = "completed"
            } else if completion == from.id && completion != listId && t.bool("done") {
                t["done"] = false; t["completedAt"] = .null
                s.tasks[id] = t
                Engine.logAct(&s, id, "reopened this task by moving it to " + toName)
                why = "reopened"
            } else {
                s.tasks[id] = t
                if from.id != listId { Engine.logAct(&s, id, "moved this from \(fromName) to \(toName)") }
            }
            s.tasks[id]?["updatedAt"] = .nowMs
        }
        if let why {
            toasts?.push(Toast(tone: .success, title: why == "completed" ? "Task completed" : "Task reopened",
                               description: why == "completed" ? "\(toName) is this board’s completion list, so moving a task in completes it."
                                   : "\(fromName) is this board’s completion list, so moving a task out reopens it."))
        } else if fromName != toName {
            toasts?.push(Toast(tone: .success, title: "Task moved to " + toName))
        }
    }

    /// Adds a task to a list (the column composer, Quick add).
    @discardableResult
    func addTask(board: String, list: String, title: String, extra: Doc = [:], toasts: Toasts? = nil) -> String {
        var id = ""
        edit { s in id = Engine.addTask(&s, board: board, list: list, title: title, extra: extra) }
        toasts?.push(Toast(tone: .success, title: "Task added to " + (state.lists[list]?.string("name") ?? "the list")))
        return id
    }

    func addList(board: String, name: String) {
        edit { s in
            guard var b = s.boards[board] else { return }
            let id = UID.make("l")
            var order = b.strings("listOrder")
            s.lists[id] = ["id": .string(id), "boardId": .string(board), "wsId": b["wsId"] ?? .null, "name": .string(name),
                           "order": .num(order.count), "archived": false]
            order.append(id)
            b["listOrder"] = .strings(order)
            s.boards[board] = b
        }
    }

    func renameList(_ id: String, _ name: String) { edit { s in s.lists[id]?["name"] = .string(name) } }

    func archiveList(_ id: String) {
        edit { s in
            guard let l = s.lists[id] else { return }
            s.lists[id]?["archived"] = true
            if var b = s.boards[l.string("boardId")] {
                b["listOrder"] = .strings(b.strings("listOrder").filter { $0 != id })
                s.boards[l.string("boardId")] = b
            }
            for (tid, t) in s.tasks where t.str("listId") == id && !t.bool("archived") {
                s.tasks[tid]?["archived"] = true
                s.tasks[tid]?["archivedWithList"] = .string(id)
            }
        }
    }

    func patchBoard(_ id: String, _ fields: Doc) { edit { s in for (k, v) in fields { s.boards[id]?[k] = v } } }

    func patchTask(_ id: String, _ fields: Doc, log: String? = nil) {
        edit { s in
            guard s.tasks[id] != nil else { return }
            for (k, v) in fields { s.tasks[id]?[k] = v }
            s.tasks[id]?["updatedAt"] = .nowMs
            if let log { Engine.logAct(&s, id, log) }
        }
    }
}
