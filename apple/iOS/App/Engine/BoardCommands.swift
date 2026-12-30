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

/// The icons a board can have, with their names (src/shared/core.ts BOARD_ICONS). The web's list also
/// names a few that aren't in the app's icon set yet; those are left out rather than drawn blank.
enum BoardIcons {
    static let named: [(icon: String, label: String)] = [
        ("columns-3", "Columns"), ("layout-grid", "Grid"), ("list", "List"), ("table-2", "Table"), ("calendar", "Calendar"),
        ("calendar-days", "Schedule"), ("clock", "Clock"), ("repeat", "Recurring"), ("star", "Star"), ("flag", "Flag"),
        ("folder", "Folder"), ("inbox", "Inbox"), ("tag", "Tag"), ("users", "Team"), ("user", "Person"),
        ("house", "Home"), ("settings", "Settings"), ("sliders-horizontal", "Controls"), ("message-square", "Messages"), ("paperclip", "Files"),
        ("link", "Link"), ("lock", "Lock"), ("eye", "Review"), ("bell", "Alerts"), ("search", "Research"),
        ("pencil", "Writing"), ("copy", "Copies"), ("upload", "Upload"), ("download", "Download"), ("circle-check", "Checklist"),
        ("palette", "Design"), ("calculator", "Accounting"), ("megaphone", "Marketing"), ("briefcase", "Business"), ("code", "Engineering"),
        ("rocket", "Launch"), ("shopping-cart", "Sales"), ("headphones", "Support"), ("graduation-cap", "Hiring"), ("chart-column", "Analytics"),
    ].filter { LucideIcons.markup[$0.0] != nil }.map { (icon: $0.0, label: $0.1) }
    static let all = named.map(\.icon)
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

    /// `nextKey`: the task's key until the server gives it its own.
    static func nextKey(_ s: inout AppState) -> String {
        guard let ws = s.currentWorkspaceId, s.workspaces[ws] != nil else { return "" }
        let n = (s.workspaces[ws]?.int("taskSeq") ?? 100) + 1
        s.workspaces[ws]?["taskSeq"] = .num(n)
        return "TSK-\(n)"
    }

    /// `addTask`: a new task at the end of a list.
    @discardableResult
    static func addTask(_ s: inout AppState, board: String, list: String, title: String, extra: Doc = [:]) -> String {
        let id = UID.make("t")
        let me = s.userId
        // After every task there, archived ones included.
        var order = 0.0
        for t in s.tasks.values where t.str("listId") == list { order = max(order, (t.num("order") ?? 0) + 1) }
        var t: Doc = [
            "id": .string(id), "key": .string(nextKey(&s)), "boardId": .string(board), "listId": .string(list), "order": .num(order), "title": .string(title),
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

    /// `boardCounts`: tasks and done per board (not archived, not subtasks; placed tasks count too).
    static func boardCounts(_ s: AppState) -> [String: (n: Int, d: Int)] {
        var map: [String: (n: Int, d: Int)] = [:]
        func add(_ b: String, _ t: Doc) { var c = map[b] ?? (0, 0); c.n += 1; if t.bool("done") { c.d += 1 }; map[b] = c }
        for t in s.tasks.values where !t.bool("archived") && !isSubtask(s, t) { add(t.string("boardId"), t) }
        for p in livePlacements(s, { _ in true }) {
            if let t = s.tasks[p.string("taskId")], !t.bool("archived"), !isSubtask(s, t) { add(p.string("boardId"), t) }
        }
        return map
    }

    func patchBoard(_ id: String, _ fields: Doc) { edit { s in for (k, v) in fields { s.boards[id]?[k] = v } } }

    func setBoardArchived(_ boardId: String, _ archived: Bool) {
        edit { s in s.boards[boardId]?["archived"] = .bool(archived) }
    }

    /// Archives a board with its toast and Undo (`archiveBoard`).
    func archiveBoard(_ id: String, toasts: Toasts) {
        setBoardArchived(id, true)
        toasts.push(Toast(title: "Board archived", actionLabel: "Undo") { [weak self] in
            self?.setBoardArchived(id, false)
            toasts.push(Toast(tone: .success, title: "Board restored"))
        })
    }

    /// `duplicateBoard`: its lists, labels, fields and settings, with or without the tasks.
    @discardableResult
    func duplicateBoard(_ id: String, withTasks: Bool) -> String {
        let nid = UID.make("b")
        edit { s in
            guard let src = s.boards[id] else { return }
            var listMap: [String: String] = [:], labelMap: [String: String] = [:]
            let listIds = src.strings("listOrder").enumerated().map { i, lid -> String in
                let nl = UID.make("l")
                listMap[lid] = nl
                s.lists[nl] = ["id": .string(nl), "boardId": .string(nid), "name": .string(s.lists[lid]?.string("name") ?? "List"), "order": .num(i), "archived": false]
                return nl
            }
            let labels = src.docs("labels").map { l -> Doc in
                let n = UID.make("lb")
                labelMap[l.id] = n
                return ["id": .string(n), "name": l["name"] ?? "", "tone": l["tone"] ?? "gray"]
            }
            // The copy keeps the icon and gets a colour of its own, so the two tell apart.
            let auto = Engine.autoBoardLook(s)
            var b = src
            b["id"] = .string(nid); b["name"] = .string(src.string("name") + " (copy)"); b["archived"] = false; b["sidebarOrder"] = .null
            b["color"] = .string(auto.color); b["icon"] = .string(src.str("icon") ?? auto.icon); b["creatorId"] = .string(s.userId)
            b["labels"] = .docs(labels); b["listOrder"] = .strings(listIds); b["createdAt"] = .nowMs
            b["completionListId"] = .string(src.str("completionListId").flatMap { listMap[$0] } ?? listIds.last ?? "")
            s.boards[nid] = b
            guard withTasks else { return }
            let tasks = s.tasks.values.filter { $0.str("boardId") == id && !$0.bool("archived") }.sorted { (s.taskOrder[$0.id] ?? 0) < (s.taskOrder[$1.id] ?? 0) }
            var next = (s.taskOrder.values.max() ?? 0) + 1
            for t in tasks {
                guard let list = listMap[t.string("listId")] else { continue }
                var c = t
                let cid = UID.make("t")
                c["id"] = .string(cid); c["key"] = .string(Engine.nextKey(&s)); c["boardId"] = .string(nid); c["listId"] = .string(list)
                c["labelIds"] = .strings(t.strings("labelIds").compactMap { labelMap[$0] })
                c["checklists"] = Engine.freshChecklists(t, keepDone: true)
                c["attachments"] = Engine.freshAttachments(t)
                c["coverAttachmentId"] = .null; c["seriesId"] = .null; c["occurrenceDate"] = .null
                // Logged time, a running timer and a client's approval stay on the original.
                c["timeLogs"] = .array([]); c["timer"] = .null; c["clientApproval"] = .null
                s.tasks[cid] = c
                s.taskOrder[cid] = next
                next += 1
                Engine.logAct(&s, cid, "copied this from " + src.string("name"))
            }
        }
        return nid
    }

    static func freshChecklists(_ t: Doc, keepDone: Bool) -> JSONValue {
        .docs(t.docs("checklists").map { c in
            ["id": .string(UID.make("cl")), "title": c["title"] ?? "Checklist",
             "items": .docs(c.docs("items").map { ["id": .string(UID.make("ci")), "text": $0["text"] ?? "", "done": .bool(keepDone && $0.bool("done"))] })]
        })
    }

    static func freshAttachments(_ t: Doc) -> JSONValue {
        .docs(t.docs("attachments").map { var a = $0; a["id"] = .string(UID.make("f")); return a })
    }

    /// `setBoardVotes`.
    func setBoardVotes(_ id: String, _ on: Bool, toasts: Toasts) {
        edit { s in
            s.boards[id]?["votes"] = .bool(on)
            if !on { s.boards[id]?["publicVotes"] = false }
        }
        toasts.push(Toast(tone: .success, title: on ? "Votes are on" : "Votes are off",
                          description: on ? "Everyone who can see this board can vote on its tasks. Sort any view by votes." : nil))
    }

    /// `toggleVote`: my vote on a task of a board with votes on.
    func toggleVote(_ taskId: String) {
        edit { s in
            guard let t = s.tasks[taskId], s.boards[t.string("boardId")]?.bool("votes") == true else { return }
            var e = s.votes[taskId] ?? ["id": .string(taskId), "ids": .array([]), "pub": 0]
            var ids = e.strings("ids")
            if let i = ids.firstIndex(of: s.userId) { ids.remove(at: i) } else { ids.append(s.userId) }
            e["ids"] = .strings(ids)
            s.votes[taskId] = e
        }
    }
}

/// What the workspace's plan includes (src/shared/plans.ts `planOf`).
struct BoardPlan {
    let id: String
    init(_ ws: Doc?) { id = ["pro", "business"].contains(ws?.string("plan") ?? "") ? ws?.string("plan") ?? "free" : "free" }
    /// Pro and Business: share links, visitor votes, formula fields and "Also show on…".
    var isPaid: Bool { id != "free" }
}

extension Engine {
    static func isGuest(_ s: AppState) -> Bool { T.roleOf(s, s.userId) == "guest" }

    /// `toggleStar`: a newly starred board goes to the end of Starred.
    func toggleStar(_ boardId: String) {
        if state.stars[boardId] == nil { star(boardId, before: nil) } else { edit { $0.stars[boardId] = nil } }
    }

    /// `moveBoardToast`: into a category (nil = Boards), at the end.
    func placeBoard(_ boardId: String, category: String?, toasts: Toasts) {
        guard canOrganise else { toasts.push(Toast(title: "Guests can't organise boards")); return }
        placeBoard(boardId, category: category, before: nil)
        let name = category.flatMap { state.categories[$0]?.str("name") } ?? "Boards"
        toasts.push(Toast(tone: .success, title: "\(state.boards[boardId]?.string("name") ?? "Board") moved to \(name)"))
    }
}
