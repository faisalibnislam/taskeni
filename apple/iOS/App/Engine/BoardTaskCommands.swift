import Foundation
import TaskeniKit

// MARK: one task on several boards (src/shared/placements.ts)

extension Engine {
    /// A subtask lives inside its parent; one whose parent is gone counts as a task of its own again.
    static func isSubtask(_ s: AppState, _ t: Doc) -> Bool { t.str("parentId").map { s.tasks[$0] != nil } ?? false }

    static func placements(_ s: AppState, of task: String) -> [Doc] {
        s.placements.values.filter { $0.str("taskId") == task }.sorted { ($0.num("createdAt") ?? 0) < ($1.num("createdAt") ?? 0) }
    }

    static func placement(_ s: AppState, of task: String, on board: String) -> Doc? {
        s.placements.values.first { $0.str("taskId") == task && $0.str("boardId") == board }
    }

    /// Placements whose task is here and whose column still exists.
    static func livePlacements(_ s: AppState, _ keep: (Doc) -> Bool) -> [Doc] {
        s.placements.values.filter { p in
            guard keep(p), let t = s.tasks[p.string("taskId")] else { return false }
            return t.str("boardId") != p.str("boardId") && s.lists[p.string("listId")] != nil
        }
    }

    /// The task as it shows on a board it's placed on: its column, order and time in column are the placement's.
    static func placedView(_ t: Doc, _ p: Doc) -> Doc {
        var t = t
        t["listId"] = p["listId"]; t["order"] = p["order"]; t["listEnteredAt"] = p["listEnteredAt"] ?? .null
        t["_placement"] = p["id"]
        return t
    }

    /// Every task that shows on a board: its own, plus those placed on it (`boardTasks`).
    static func boardTasks(_ s: AppState, _ board: String) -> [Doc] {
        s.tasks.values.filter { $0.str("boardId") == board }
            + livePlacements(s) { $0.str("boardId") == board }.compactMap { p in s.tasks[p.string("taskId")].map { placedView($0, p) } }
    }

    static func byOrder(_ s: AppState, _ a: Doc, _ b: Doc) -> Bool {
        let x = a.num("order") ?? 0, y = b.num("order") ?? 0
        return x == y ? (s.taskOrder[a.id] ?? 0) < (s.taskOrder[b.id] ?? 0) : x < y
    }

    /// The cards in one column, in order: the board's own and those placed there share one order.
    static func boardColumn(_ s: AppState, _ listId: String) -> [Doc] {
        (s.tasks.values.filter { $0.str("listId") == listId && !$0.bool("archived") }
            + livePlacements(s) { $0.str("listId") == listId }.compactMap { p in
                s.tasks[p.string("taskId")].flatMap { $0.bool("archived") ? nil : placedView($0, p) }
            }).sorted { byOrder(s, $0, $1) }
    }

    /// Completing a task moves its cards on other boards into those boards' completion lists too.
    static func settleBoardPlacements(_ s: inout AppState, _ task: String) {
        for p in placements(s, of: task) {
            guard let done = s.boards[p.string("boardId")]?.str("completionListId"), s.lists[done] != nil, p.str("listId") != done else { continue }
            let count = boardColumn(s, done).count
            s.placements[p.id]?["order"] = .num(count)
            s.placements[p.id]?["listId"] = .string(done)
            s.placements[p.id]?["listEnteredAt"] = .nowMs
        }
    }

    /// `unplaceTask`.
    func unplace(_ placementId: String, toasts: Toasts) {
        guard let p = state.placements[placementId] else { return }
        let undo = boardUndoable { $0.placements[placementId] = nil }
        toasts.push(Toast(title: "No longer shows on " + (state.boards[p.string("boardId")]?.str("name") ?? "that board"), actionLabel: "Undo") { undo(toasts) })
    }
}

// MARK: undo

extension Engine {
    /// An edit whose undo also says what it undid (the web's `undoLast`).
    func boardUndoable(_ label: String? = nil, _ change: (inout AppState) -> Void) -> (Toasts?) -> Void {
        let undo = editWithUndo(change)
        return { toasts in
            undo()
            toasts?.push(Toast(title: label.map { "Undone: " + $0 } ?? "Undone"))
        }
    }

    private static func stamp(_ s: inout AppState, _ id: String, _ text: String?) {
        s.tasks[id]?["updatedAt"] = .nowMs
        if let text { logAct(&s, id, text) }
    }
}

// MARK: moving and finishing a card

extension Engine {
    /// `moveTask`: a card to a list and position; moving into or out of the completion list completes
    /// or reopens it. On a board the task is only placed on, its placement moves and its home stays.
    /// `changeList` opens the completion-list picker for a board (the toast's action).
    func moveTask(_ id: String, to listId: String, index: Int?, toasts: Toasts? = nil, changeList: ((String) -> Void)? = nil) {
        guard let raw = state.tasks[id], let to = state.lists[listId] else { return }
        let boardId = to.string("boardId")
        let p = raw.str("boardId") == boardId ? nil : Engine.placement(state, of: id, on: boardId)
        guard raw.str("boardId") == boardId || p != nil else { return }
        let fromId = p?.string("listId") ?? raw.string("listId")
        if fromId != listId { warnOverLimit(listId, toasts) }
        let fromName = state.lists[fromId]?.string("name") ?? to.string("name"), toName = to.string("name")
        let completion = state.boards[boardId]?.str("completionListId")
        var why: String?
        edit { s in
            let view = p.map { Engine.placedView(raw, $0) } ?? raw
            var siblings = Engine.boardColumn(s, listId).filter { $0.id != id }
            siblings.insert(view, at: max(0, min(index ?? siblings.count, siblings.count)))
            if let p {
                if fromId != listId { s.placements[p.id]?["listEnteredAt"] = .nowMs }
                s.placements[p.id]?["listId"] = .string(listId)
            } else { s.tasks[id]?["listId"] = .string(listId) }
            for (i, x) in siblings.enumerated() {
                if let pid = x.str("_placement") { s.placements[pid]?["order"] = .num(i) } else { s.tasks[x.id]?["order"] = .num(i) }
            }
            if completion == listId && !raw.bool("done") {
                s.tasks[id]?["done"] = true; s.tasks[id]?["completedAt"] = .nowMs
                Engine.logAct(&s, id, p == nil ? "completed this task by moving it to " + toName : "completed this task on another board")
                why = "completed"
            } else if completion == fromId && completion != listId && raw.bool("done") {
                s.tasks[id]?["done"] = false; s.tasks[id]?["completedAt"] = .null
                Engine.logAct(&s, id, p == nil ? "reopened this task by moving it to " + toName : "reopened this task on another board")
                why = "reopened"
            } else if fromId != listId && p == nil { Engine.logAct(&s, id, "moved this from \(fromName) to \(toName)") }
            s.tasks[id]?["updatedAt"] = .nowMs
        }
        if let why {
            toasts?.push(Toast(tone: .success, title: why == "completed" ? "Task completed" : "Task reopened",
                               description: why == "completed" ? "\(toName) is this board’s completion list, so moving a task in completes it."
                                   : "\(fromName) is this board’s completion list, so moving a task out reopens it.",
                               actionLabel: changeList == nil ? nil : "Change list", action: changeList.map { open in { open(boardId) } }))
        } else if fromId != listId { toasts?.push(Toast(tone: .success, title: "Task moved to " + toName)) }
    }

    /// `wipWarn`: the list is at its limit and this makes one more.
    private func warnOverLimit(_ listId: String, _ toasts: Toasts?) {
        guard let l = state.lists[listId], let limit = l.int("wipLimit"), limit > 0 else { return }
        let n = state.tasks.values.count { $0.str("listId") == listId && !$0.bool("archived") && $0.str("parentId") == nil }
        if n >= limit { toasts?.push(Toast(tone: .error, title: l.string("name") + " is over its limit", description: "It now has \(n + 1) tasks. The limit is \(limit).")) }
    }

    /// `toggleDone`, with its cards on other boards and the "Change list" action.
    func toggleDone(_ id: String, toasts: Toasts, changeList: @escaping (String) -> Void) {
        guard let t = state.tasks[id] else { return }
        let board = t.string("boardId"), done = t.bool("done")
        let to = done ? nil : state.boards[board]?.str("completionListId").flatMap { state.lists[$0] }.flatMap { $0.id == t.str("listId") ? nil : $0 }
        edit { s in
            s.tasks[id]?["done"] = .bool(!done)
            s.tasks[id]?["completedAt"] = done ? .null : .nowMs
            Engine.stamp(&s, id, done ? "reopened this task" : "marked this complete")
            if !done { Engine.settleBoardPlacements(&s, id) }
            if let to {
                let count = Engine.boardColumn(s, to.id).count
                s.tasks[id]?["order"] = .num(count)
                s.tasks[id]?["listId"] = .string(to.id)
                Engine.logAct(&s, id, "moved this to " + to.string("name"))
            }
        }
        if let to {
            toasts.push(Toast(tone: .success, title: "Completed and moved to " + to.string("name"),
                              description: to.string("name") + " is this board’s completion list.", actionLabel: "Change list") { changeList(board) })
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

    func patchTask(_ id: String, _ fields: Doc, log: String? = nil) {
        edit { s in
            guard s.tasks[id] != nil else { return }
            for (k, v) in fields { s.tasks[id]?[k] = v }
            Engine.stamp(&s, id, log)
        }
    }

    // MARK: task templates

    /// `useTemplate`: a task in the board's first list; returns its id.
    func useTaskTemplate(_ tpl: Doc, board: String, toasts: Toasts) -> String? {
        guard let list = state.boards[board]?.strings("listOrder").first else { return nil }
        var id = ""
        edit { s in
            id = Engine.addTask(&s, board: board, list: list, title: tpl.string("title"), extra: [
                "description": .string(tpl.string("description")), "priority": .string(tpl.string("priority", "none")), "labelIds": .strings(tpl.strings("labelIds")),
                "estimate": tpl["estimate"] ?? .null, "custom": .object(tpl.doc("custom")),
                "checklists": .docs(tpl.docs("checklists").map { c in
                    ["id": .string(UID.make("cl")), "title": c["title"] ?? "", "items": .docs(c.strings("items").map { ["id": .string(UID.make("ci")), "text": .string($0), "done": false] })]
                }),
            ])
            for sub in tpl.strings("subtasks") { Engine.addTask(&s, board: board, list: list, title: sub, extra: ["parentId": .string(id)]) }
        }
        toasts.push(Toast(tone: .success, title: "Task created from " + tpl.string("name")))
        return id
    }
}

extension Engine {
    // MARK: dates

    /// `rescheduleTask`: a task with a start keeps its length. `series` moves the whole schedule too.
    func reschedule(_ id: String, to iso: String, series: Bool = false, toasts: Toasts) {
        guard let t = state.tasks[id] else { return }
        let start = t.string("startDate"), due = t.string("dueDate")
        let span = start.isEmpty || due.isEmpty ? nil : BoardCal.daysBetween(start, due)
        let newDue = span.map { T.addDays(iso, $0) } ?? iso
        edit { s in
            if series, let sid = t.str("seriesId"), var rule = s.series[sid]?.doc("rule") {
                rule["startDate"] = .string(iso)
                rule["monthDay"] = .num(Int(iso.suffix(2)) ?? 1)
                if !(rule["weekdays"]?.array.isEmpty ?? true) { rule["weekdays"] = .array([.num(T.weekday(iso))]) }
                s.series[sid]?["rule"] = .object(rule)
            }
            if span != nil { s.tasks[id]?["startDate"] = .string(iso) }
            s.tasks[id]?["dueDate"] = .string(newDue)
            Engine.stamp(&s, id, "moved the due date to " + T.fmtLong(newDue))
        }
        toasts.push(Toast(tone: .success, title: "Rescheduled to " + T.fmtLong(newDue)))
        if series { toasts.push(Toast(tone: .success, title: "Series moved")) }
    }
}
