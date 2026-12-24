import Foundation
import TaskeniKit

// MARK: one task on several boards (src/shared/placements.ts)

extension Engine {
    static let maxPlacements = 10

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
    static func settlePlacements(_ s: inout AppState, _ task: String) {
        for p in placements(s, of: task) {
            guard let done = s.boards[p.string("boardId")]?.str("completionListId"), s.lists[done] != nil, p.str("listId") != done else { continue }
            s.placements[p.id]?["order"] = .num(boardColumn(s, done).count)
            s.placements[p.id]?["listId"] = .string(done)
            s.placements[p.id]?["listEnteredAt"] = .nowMs
        }
    }

    /// The board a link to the task opens on: its home, or (home private to me) one it's placed on.
    static func linkBoard(_ s: AppState, _ t: Doc) -> String {
        if let home = s.boards[t.string("boardId")], !home.bool("stub") { return home.id }
        return placements(s, of: t.id).first?.str("boardId") ?? t.string("boardId")
    }

    /// "Also show on…" is part of Pro, and not for guests.
    static func canPlace(_ s: AppState) -> Bool { BoardPlan(s.workspace).isPaid && !isGuest(s) }

    /// `unplaceTask`.
    func unplace(_ placementId: String, toasts: Toasts) {
        guard let p = state.placements[placementId] else { return }
        let undo = undoable { $0.placements[placementId] = nil }
        toasts.push(Toast(title: "No longer shows on " + (state.boards[p.string("boardId")]?.str("name") ?? "that board"), actionLabel: "Undo") { undo(toasts) })
    }
}

// MARK: undo

extension Engine {
    /// Makes an edit and returns what puts it back: the inverse of exactly what it changed, applied to
    /// the store as it is then (the web's Undo).
    func undoable(_ label: String? = nil, _ change: (inout AppState) -> Void) -> (Toasts?) -> Void {
        let before = state
        edit(change)
        let kept: Set = ["tasks", "lists", "boards", "series", "comments", "categories", "stars", "placements"]
        let inverse = Sync.diff(state, before).filter { kept.contains($0.c) }
        return { [weak self] toasts in
            guard let self else { return }
            self.edit { s in
                // A deleted task comes back whole, with the fields only the server writes.
                for o in inverse where o.op == "put" && o.c == "tasks" && s.tasks[o.id] == nil {
                    s.tasks[o.id] = before.tasks[o.id]
                    s.taskOrder[o.id] = before.taskOrder[o.id]
                }
                Sync.apply(inverse, to: &s)
            }
            toasts?.push(Toast(title: label.map { "Undone: " + $0 } ?? "Undone"))
        }
    }

    /// `finish` (features/ops.js): one change, a toast that says what happened, and Undo.
    private func bulk(_ toasts: Toasts, _ title: String, description: String? = nil, _ change: (inout AppState) -> Void) {
        let undo = undoable(title, change)
        toasts.push(Toast(tone: .success, title: title, description: description, actionLabel: "Undo") { undo(toasts) })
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
            if !done { Engine.settlePlacements(&s, id) }
            if let to {
                s.tasks[id]?["order"] = .num(Engine.boardColumn(s, to.id).count)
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

    /// `duplicateTask`.
    func duplicateTask(_ id: String, toasts: Toasts) {
        edit { s in
            guard let t = s.tasks[id] else { return }
            var c = t
            let nid = UID.make("t")
            c["id"] = .string(nid); c["key"] = .string(Engine.nextKey(&s)); c["title"] = .string(t.string("title") + " (copy)")
            c["checklists"] = Engine.freshChecklists(t, keepDone: false)
            c["attachments"] = Engine.freshAttachments(t)
            c["coverAttachmentId"] = .null; c["done"] = false; c["completedAt"] = .null; c["seriesId"] = .null; c["occurrenceDate"] = .null
            c["createdAt"] = .nowMs; c["updatedAt"] = .nowMs
            c["order"] = .num(s.tasks.values.count { $0.str("listId") == t.str("listId") })
            s.tasks[nid] = c
            s.taskOrder[nid] = (s.taskOrder.values.max() ?? 0) + 1
            Engine.logAct(&s, nid, "duplicated this from " + t.string("key"))
        }
        toasts.push(Toast(tone: .success, title: "Task duplicated"))
    }

    /// `archiveTask`, with Undo.
    func archiveTask(_ id: String, toasts: Toasts) {
        patchTask(id, ["archived": true], log: "archived this task")
        toasts.push(Toast(title: "Task archived", actionLabel: "Undo") { [weak self] in
            self?.patchTask(id, ["archived": false], log: "restored this task")
            toasts.push(Toast(tone: .success, title: "Task restored"))
        })
    }

    /// Takes tasks off the store (to Trash). A repeating occurrence is skipped, so it isn't made again.
    private static func remove(_ s: inout AppState, _ ids: [String]) {
        for id in ids {
            guard let t = s.tasks[id] else { continue }
            if let sid = t.str("seriesId"), var series = s.series[sid], let day = t.str("occurrenceDate") {
                var made = series.doc("generated")
                made[day] = nil
                series["generated"] = .object(made)
                series["skipped"] = .strings(series.strings("skipped") + [day])
                s.series[sid] = series
            }
            s.tasks[id] = nil
        }
    }

    /// `deleteTask`: to Trash for 30 days, with Undo.
    func deleteTask(_ id: String, toasts: Toasts) {
        guard let t = state.tasks[id] else { return }
        let occurrence = t.str("seriesId").map { state.series[$0] != nil } ?? false && t.str("occurrenceDate") != nil
        let undo = undoable("Delete task") { s in
            Engine.remove(&s, [id])
            s.notifications.removeAll { $0.str("taskId") == id }
        }
        toasts.push(Toast(title: "Moved to Trash",
                          description: (occurrence ? "This one occurrence only; the schedule is unchanged. Restore it from" : "You can restore it from") + " Settings → Data & Trash for 30 days.",
                          actionLabel: "Undo") { undo(toasts) })
    }

    // MARK: task templates

    /// `saveTemplate`.
    func saveTaskTemplate(_ id: String, toasts: Toasts) {
        edit { s in
            guard let t = s.tasks[id], let b = s.boards[t.string("boardId")] else { return }
            let subs = s.tasks.values.filter { $0.str("parentId") == id && !$0.bool("archived") }.sorted { ($0.num("createdAt") ?? 0) < ($1.num("createdAt") ?? 0) }
            let tpl: Doc = [
                "id": .string(UID.make("tt")), "name": t["title"] ?? "", "title": t["title"] ?? "", "description": .string(t.string("description")),
                "priority": .string(t.string("priority", "none")), "labelIds": .strings(t.strings("labelIds")), "estimate": t["estimate"] ?? .null,
                "custom": .object(t.doc("custom")),
                "checklists": .docs(t.docs("checklists").map { ["title": $0["title"] ?? "", "items": .strings($0.docs("items").map { $0.string("text") })] }),
                "subtasks": .strings(subs.map { $0.string("title") }),
            ]
            s.boards[b.id]?["templates"] = .docs(b.docs("templates") + [tpl])
        }
        toasts.push(Toast(tone: .success, title: "Template saved"))
    }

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

// MARK: many tasks at once (features/ops.js)

extension Engine {
    func bulkAssignToMe(_ ids: [String], toasts: Toasts) {
        let me = state.userId, ids = ids.filter { state.tasks[$0] != nil }
        if ids.isEmpty { return }
        let allMine = ids.allSatisfy { state.tasks[$0]?.strings("assigneeIds").contains(me) ?? false }
        bulk(toasts, allMine ? "Unassigned you" : "Assigned to you") { s in
            for id in ids {
                let cur = s.tasks[id]?.strings("assigneeIds") ?? [], f = s.tasks[id]?.strings("followers") ?? []
                if allMine { s.tasks[id]?["assigneeIds"] = .strings(cur.filter { $0 != me }) }
                else if !cur.contains(me) {
                    s.tasks[id]?["assigneeIds"] = .strings(cur + [me])
                    if !f.contains(me) { s.tasks[id]?["followers"] = .strings(f + [me]) }
                }
                Engine.stamp(&s, id, allMine ? "unassigned themselves" : "assigned this to themselves")
            }
        }
    }

    /// Adds or removes one person on every task.
    func bulkAssign(_ ids: [String], person: String, on: Bool, toasts: Toasts) {
        bulk(toasts, "Assignees updated") { s in
            for id in ids {
                guard let t = s.tasks[id] else { continue }
                let cur = t.strings("assigneeIds"), f = t.strings("followers"), added = on && !cur.contains(person)
                s.tasks[id]?["assigneeIds"] = .strings(on ? (added ? cur + [person] : cur) : cur.filter { $0 != person })
                if added && !f.contains(person) { s.tasks[id]?["followers"] = .strings(f + [person]) }
                if added && person != s.userId { Engine.notify(&s, person, "assigned", t, "assigned you to") }
                Engine.stamp(&s, id, "changed the assignees")
            }
        }
    }

    func bulkSetDue(_ ids: [String], _ iso: String?, toasts: Toasts) {
        bulk(toasts, iso.map { "Due " + T.fmtShort($0) } ?? "Due date removed") { s in
            for id in ids where s.tasks[id] != nil {
                s.tasks[id]?["dueDate"] = .from(iso)
                if iso == nil { s.tasks[id]?["dueTime"] = .null }
                Engine.stamp(&s, id, iso.map { "set the due date to " + T.fmtLong($0) } ?? "removed the due date")
            }
        }
    }

    func bulkSnooze(_ ids: [String], until iso: String?, toasts: Toasts) {
        let ids = ids.filter { state.tasks[$0] != nil }
        if ids.isEmpty { return }
        let what = ids.count > 1 ? "\(ids.count) tasks" : "Task"
        bulk(toasts, iso.map { what + " snoozed until " + T.fmtShort($0) } ?? what + " unsnoozed") { s in
            for id in ids {
                s.tasks[id]?["snoozedUntil"] = .from(iso)
                s.tasks[id]?["snoozedBy"] = iso == nil ? .null : .string(s.userId)
                Engine.stamp(&s, id, iso.map { "snoozed this until " + T.fmtLong($0) } ?? "unsnoozed this")
            }
        }
    }

    func bulkSetPriority(_ ids: [String], _ p: String, toasts: Toasts) {
        bulk(toasts, "Priority set to " + p) { s in
            for id in ids where s.tasks[id] != nil { s.tasks[id]?["priority"] = .string(p); Engine.stamp(&s, id, "set priority to " + p) }
        }
    }

    func bulkLabel(_ ids: [String], _ label: String, on: Bool, toasts: Toasts) {
        bulk(toasts, on ? "Label added" : "Label removed") { s in
            for id in ids {
                guard let cur = s.tasks[id]?.strings("labelIds") else { continue }
                s.tasks[id]?["labelIds"] = .strings(on ? (cur.contains(label) ? cur : cur + [label]) : cur.filter { $0 != label })
                Engine.stamp(&s, id, nil)
            }
        }
    }

    /// To another list of the board shown (`moveToList`); placed tasks move only there.
    func bulkMove(_ ids: [String], to listId: String, toasts: Toasts) {
        guard let to = state.lists[listId] else { return }
        let boardId = to.string("boardId"), name = to.string("name")
        bulk(toasts, "Moved to " + name) { s in
            let completion = s.boards[boardId]?.str("completionListId")
            var order = Engine.boardColumn(s, listId).count
            for id in ids {
                guard let raw = s.tasks[id] else { continue }
                let p = raw.str("boardId") == boardId ? nil : Engine.placement(s, of: id, on: boardId)
                let from = p?.string("listId") ?? raw.string("listId")
                if (raw.str("boardId") != boardId && p == nil) || from == listId { continue }
                if let p {
                    s.placements[p.id]?["listId"] = .string(listId); s.placements[p.id]?["order"] = .num(order); s.placements[p.id]?["listEnteredAt"] = .nowMs
                } else { s.tasks[id]?["listId"] = .string(listId); s.tasks[id]?["order"] = .num(order) }
                order += 1
                let elsewhere = " this task on another board"
                if completion == listId && !raw.bool("done") {
                    s.tasks[id]?["done"] = true; s.tasks[id]?["completedAt"] = .nowMs
                    if p != nil { Engine.stamp(&s, id, "completed" + elsewhere) }
                } else if completion == from && raw.bool("done") {
                    s.tasks[id]?["done"] = false; s.tasks[id]?["completedAt"] = .null
                    if p != nil { Engine.stamp(&s, id, "reopened" + elsewhere) }
                }
                if p == nil { Engine.stamp(&s, id, "moved this to " + name) }
            }
        }
    }

    func bulkSetDone(_ ids: [String], _ done: Bool? = nil, toasts: Toasts) {
        let ids = ids.filter { state.tasks[$0] != nil }
        let target = done ?? !ids.allSatisfy { state.tasks[$0]?.bool("done") ?? false }
        bulk(toasts, target ? (ids.count > 1 ? "Marked done" : "Task completed") : "Reopened") { s in
            for id in ids {
                guard let t = s.tasks[id], t.bool("done") != target else { continue }
                s.tasks[id]?["done"] = .bool(target)
                s.tasks[id]?["completedAt"] = target ? .nowMs : .null
                if target { Engine.settlePlacements(&s, id) }
                if target, let to = s.boards[t.string("boardId")]?.str("completionListId"), s.lists[to] != nil, t.str("listId") != to {
                    s.tasks[id]?["listId"] = .string(to)
                    s.tasks[id]?["order"] = .num(s.tasks.values.count { $0.str("listId") == to })
                }
                Engine.stamp(&s, id, target ? "marked this complete" : "reopened this task")
            }
        }
    }

    func bulkArchive(_ ids: [String], toasts: Toasts) {
        bulk(toasts, ids.count > 1 ? "Archived" : "Task archived") { s in
            for id in ids where s.tasks[id] != nil { s.tasks[id]?["archived"] = true; Engine.stamp(&s, id, "archived this task") }
        }
    }

    func bulkTrash(_ ids: [String], toasts: Toasts) {
        let n = ids.count { state.tasks[$0] != nil }
        bulk(toasts, n > 1 ? "\(n) tasks moved to Trash" : "Moved to Trash") { Engine.remove(&$0, ids) }
    }

    /// To another board's list (`moveToBoard`). Comments, files, history and the key stay.
    func bulkMove(_ ids: [String], toBoard boardId: String, list listId: String, toasts: Toasts) {
        guard let to = state.boards[boardId], state.lists[listId] != nil else { return }
        bulk(toasts, "Moved to " + to.string("name")) { s in
            var order = s.tasks.values.count { $0.str("listId") == listId }
            for id in ids {
                guard let t = s.tasks[id] else { continue }
                let from = s.boards[t.string("boardId")]
                s.tasks[id]?["labelIds"] = .strings(BoardLabels.mapByName(from: from, to: to, t.strings("labelIds")))
                s.tasks[id]?["boardId"] = .string(boardId); s.tasks[id]?["listId"] = .string(listId); s.tasks[id]?["order"] = .num(order)
                s.tasks[id]?["parentId"] = .null // subtasks stay with their parent's board
                order += 1
                // Moving home onto a board it also showed on: it shows there once, as its own.
                if let p = Engine.placement(s, of: id, on: boardId) { s.placements[p.id] = nil }
                if to.str("visibility") == "private" {
                    let on = Set(to.strings("memberIds"))
                    s.tasks[id]?["assigneeIds"] = .strings(t.strings("assigneeIds").filter(on.contains))
                }
                Engine.stamp(&s, id, "moved this from \(from?.str("name") ?? "another board") to " + to.string("name"))
            }
        }
    }

    /// New tasks on another board's list (`copyToBoard`); comments and history don't come along.
    func bulkCopy(_ ids: [String], toBoard boardId: String, list listId: String, toasts: Toasts) {
        guard let to = state.boards[boardId], state.lists[listId] != nil else { return }
        let n = ids.count { state.tasks[$0] != nil }, on = Set(to.strings("memberIds"))
        bulk(toasts, n > 1 ? "\(n) tasks copied to " + to.string("name") : "Copied to " + to.string("name")) { s in
            for id in ids {
                guard let t = s.tasks[id] else { continue }
                let people = t.strings("assigneeIds")
                let nid = Engine.addTask(&s, board: boardId, list: listId, title: t.string("title"), extra: [
                    "description": .string(t.string("description")), "priority": .string(t.string("priority", "none")),
                    "labelIds": .strings(BoardLabels.mapByName(from: s.boards[t.string("boardId")], to: to, t.strings("labelIds"))),
                    "assigneeIds": .strings(to.str("visibility") == "private" ? people.filter(on.contains) : people),
                    "startDate": t["startDate"] ?? .null, "dueDate": t["dueDate"] ?? .null, "dueTime": t["dueTime"] ?? .null,
                    "checklists": Engine.freshChecklists(t, keepDone: true), "attachments": .docs(t.docs("attachments").filter { $0.str("storageId") != nil }),
                    "estimate": t["estimate"] ?? .null,
                ])
                Engine.logAct(&s, nid, "copied this from " + t.string("key"))
            }
        }
    }

    /// Whether a task can also show on a board: not its home, not there already, room left.
    static func canPlace(_ s: AppState, _ t: Doc, on board: String) -> Bool {
        t.str("boardId") != board && placement(s, of: t.id, on: board) == nil && placements(s, of: t.id).count < maxPlacements
    }

    /// "Also show on…": the same tasks in a column of another board (`place`).
    func bulkPlace(_ ids: [String], onBoard boardId: String, list listId: String, toasts: Toasts) {
        guard let b = state.boards[boardId], let l = state.lists[listId] else { return }
        let ok = ids.filter { id in state.tasks[id].map { Engine.canPlace(state, $0, on: boardId) } ?? false }
        if ok.isEmpty { return }
        let many = ok.count > 1, name = b.string("name")
        let undo = undoable(many ? "Show \(ok.count) tasks on \(name)" : "Show on " + name) { s in
            for id in ok {
                let pid = UID.make("pl")
                s.placements[pid] = ["id": .string(pid), "taskId": .string(id), "boardId": .string(boardId), "listId": .string(listId),
                                     "order": .num(Engine.boardColumn(s, listId).count), "createdBy": .string(s.userId), "createdAt": .nowMs, "listEnteredAt": .nowMs]
            }
        }
        toasts.push(Toast(tone: .success, title: (many ? "\(ok.count) tasks also show" : "Also shows") + " on " + name,
                          description: "In \(l.string("name")). It’s the same task, so changes show on both boards.", actionLabel: "Undo") { undo(toasts) })
    }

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
