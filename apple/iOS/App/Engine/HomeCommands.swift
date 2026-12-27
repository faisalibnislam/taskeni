import Foundation
import TaskeniKit
import UIKit

/// How a task is named and found in the "my work" screens (Home, My tasks, Inbox, Search,
/// Activities): subtasks by their parent (features/subtasks.js), tasks in the store's own order.
enum WorkText {
    static func parent(_ s: AppState, _ t: Doc) -> Doc? { t.str("parentId").flatMap { s.tasks[$0] } }

    /// "in Launch plan" for a subtask, nil for a top-level task.
    static func parentLabel(_ s: AppState, _ t: Doc) -> String? {
        parent(s, t).map { "in " + $0.string("title", "Untitled task") }
    }

    /// The key, or the parent for a subtask (`keyOrParent`).
    static func keyOrParent(_ s: AppState, _ t: Doc) -> String { parentLabel(s, t) ?? t.string("key") }

    /// Times come with a narrow space before AM and PM that Geist draws too tight.
    static func plain(_ time: String) -> String { time.replacingOccurrences(of: "\u{202F}", with: " ") }

    static func first(_ name: String) -> String { String(name.split(separator: " ").first ?? "") }

    /// "Overdue · 2 days" and friends never break "·" joins on empty parts.
    static func join(_ parts: [String?]) -> String { parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ") }

    /// `T.visibleTasks` in the web store's order (a dictionary has none), for stable sorts.
    static func visibleTasks(_ s: AppState) -> [Doc] {
        T.visibleTasks(s, s.userId).sorted { (s.taskOrder[$0.id] ?? .max, $0.id) < (s.taskOrder[$1.id] ?? .max, $1.id) }
    }

    /// `errorText` (features/ui.jsx): the server's own words, or a plain line.
    static func error(_ error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? "Something went wrong. Check your connection and try again."
    }
}

extension Sequence {
    /// JavaScript's `sort`: equal items keep their order (Swift's `sorted` doesn't promise that).
    func stableSorted(_ before: (Element, Element) -> Bool) -> [Element] {
        enumerated().sorted { a, b in before(a.element, b.element) || (!before(b.element, a.element) && a.offset < b.offset) }.map(\.element)
    }
}

/// Task changes from the long-press menu and the selection bar (features/ops.js): one edit for any
/// number of tasks, with a toast that undoes it.
extension Engine {
    static let demoNote = "This is a live demo with sample data. Sign up free to use this in your own workspace."

    /// Whether Keni AI is on for the workspace (`ai:status`), followed live. The demo says yes.
    func workKeniOn() -> AsyncStream<Bool> {
        if isDemo { return AsyncStream { $0.yield(true); $0.finish() } }
        guard let ws = state.currentWorkspaceId else { return AsyncStream { $0.finish() } }
        let hour = (Clock.nowMs / 3_600_000).rounded(.down) * 3_600_000
        let source = watch("ai:status", ["wsId": .string(ws), "now": .number(hour)])
        return AsyncStream { c in
            let task = Task { @MainActor in
                for await v in source { c.yield(v["configured"].bool == true && v["enabled"].bool == true) }
                c.finish()
            }
            c.onTermination = { _ in task.cancel() }
        }
    }

    /// Runs `change`, then shows `label` with Undo. Undo puts the touched tasks (and their placements)
    /// back as they were, as a new change.
    func workEdit(_ label: String, ids: [String], toasts: Toasts, description: String? = nil, change: (inout AppState) -> Void) {
        let before = state
        edit(change)
        guard state != before else { return }
        let after = state
        toasts.push(Toast(tone: .success, title: label, description: description, actionLabel: "Undo") { [weak self] in
            self?.edit { s in
                for id in ids {
                    Engine.revert(&s.tasks[id], before.tasks[id], after.tasks[id])
                    if after.tasks[id] == nil { s.activity[id] = before.activity[id]; s.comments[id] = before.comments[id] }
                    let touched = { (p: Doc) in p.str("taskId") == id }
                    for pid in Set(before.placements.filter { touched($0.value) }.keys).union(after.placements.filter { touched($0.value) }.keys) {
                        Engine.revert(&s.placements[pid], before.placements[pid], after.placements[pid])
                    }
                }
                for (id, x) in before.series where after.series[id] != x { Engine.revert(&s.series[id], x, after.series[id]) }
            }
            toasts.push(Toast(title: "Undone: " + label))
        })
    }

    /// Puts back only what one edit changed on a record, so newer changes by others stay.
    private static func revert(_ now: inout Doc?, _ before: Doc?, _ after: Doc?) {
        guard before != after else { return }
        guard let before, let after, now != nil else { now = before; return }
        for k in Set(before.keys).union(after.keys) where before[k] != after[k] { now?[k] = before[k] ?? .null }
    }

    private static func stamp(_ s: inout AppState, _ id: String, _ text: String?) {
        s.tasks[id]?["updatedAt"] = .nowMs
        if let text { logAct(&s, id, text) }
    }

    func workSetDone(_ ids: [String], _ done: Bool, toasts: Toasts) {
        let ids = ids.filter { state.tasks[$0] != nil }
        workEdit(done ? (ids.count > 1 ? "Marked done" : "Task completed") : "Reopened", ids: ids, toasts: toasts) { s in
            for id in ids where s.tasks[id]?.bool("done") != done {
                s.tasks[id]?["done"] = .bool(done)
                s.tasks[id]?["completedAt"] = done ? .nowMs : .null
                if done {
                    Engine.settlePlacements(&s, id)
                    if let to = s.boards[s.tasks[id]?.string("boardId") ?? ""]?.str("completionListId"), s.lists[to] != nil, s.tasks[id]?.str("listId") != to {
                        let end = s.tasks.values.count { $0.str("listId") == to }
                        s.tasks[id]?["order"] = .num(end)
                        s.tasks[id]?["listId"] = .string(to)
                    }
                }
                Engine.stamp(&s, id, done ? "marked this complete" : "reopened this task")
            }
        }
    }

    /// Completing a task moves its cards on other boards into those boards' completion lists too.
    private static func settlePlacements(_ s: inout AppState, _ taskId: String) {
        for (pid, p) in s.placements where p.str("taskId") == taskId {
            guard let to = s.boards[p.string("boardId")]?.str("completionListId"), s.lists[to] != nil, p.str("listId") != to else { continue }
            let end = workColumnCount(s, to)
            s.placements[pid]?["order"] = .num(end)
            s.placements[pid]?["listId"] = .string(to)
            s.placements[pid]?["listEnteredAt"] = .nowMs
        }
    }

    /// Cards in a column: the board's own tasks and those placed there.
    static func workColumnCount(_ s: AppState, _ list: String) -> Int {
        s.tasks.values.count { $0.str("listId") == list && !$0.bool("archived") }
            + s.placements.values.count { $0.str("listId") == list && s.tasks[$0.string("taskId")]?.bool("archived") == false }
    }

    func workAssignToMe(_ ids: [String], toasts: Toasts) {
        let me = state.userId, ids = ids.filter { state.tasks[$0] != nil }
        guard !ids.isEmpty else { return }
        let allMine = ids.allSatisfy { state.tasks[$0]?.strings("assigneeIds").contains(me) == true }
        workEdit(allMine ? "Unassigned you" : "Assigned to you", ids: ids, toasts: toasts) { s in
            for id in ids {
                var a = s.tasks[id]?.strings("assigneeIds") ?? []
                if allMine { a.removeAll { $0 == me } } else if !a.contains(me) {
                    a.append(me)
                    Engine.follow(&s, id, [me])
                }
                s.tasks[id]?["assigneeIds"] = .strings(a)
                Engine.stamp(&s, id, allMine ? "unassigned themselves" : "assigned this to themselves")
            }
        }
    }

    private static func follow(_ s: inout AppState, _ id: String, _ people: [String]) {
        var f = s.tasks[id]?.strings("followers") ?? []
        for p in people where !f.contains(p) { f.append(p) }
        s.tasks[id]?["followers"] = .strings(f)
    }

    /// Adds or removes one person on every task (`setAssignees` add / remove).
    func workAssign(_ ids: [String], _ person: String, on: Bool, toasts: Toasts) {
        workEdit("Assignees updated", ids: ids, toasts: toasts) { s in
            for id in ids {
                guard let t = s.tasks[id] else { continue }
                var a = t.strings("assigneeIds")
                if on, !a.contains(person) {
                    a.append(person)
                    Engine.follow(&s, id, [person])
                    if person != s.userId { Engine.notify(&s, person, "assigned", t, "assigned you to") }
                } else if !on { a.removeAll { $0 == person } }
                s.tasks[id]?["assigneeIds"] = .strings(a)
                Engine.stamp(&s, id, "changed the assignees")
            }
        }
    }

    func workSetDue(_ ids: [String], _ iso: String?, toasts: Toasts) {
        workEdit(iso.map { "Due " + T.fmtShort($0) } ?? "Due date removed", ids: ids, toasts: toasts) { s in
            for id in ids where s.tasks[id] != nil {
                s.tasks[id]?.put("dueDate", iso.map(JSONValue.string))
                if iso == nil { s.tasks[id]?["dueTime"] = .null }
                Engine.stamp(&s, id, iso.map { "set the due date to " + T.fmtLong($0) } ?? "removed the due date")
            }
        }
    }

    func workSnooze(_ ids: [String], _ iso: String?, toasts: Toasts) {
        let what = ids.count > 1 ? "\(ids.count) tasks" : "Task"
        workEdit(iso.map { what + " snoozed until " + T.fmtShort($0) } ?? what + " unsnoozed", ids: ids, toasts: toasts) { s in
            for id in ids where s.tasks[id] != nil {
                s.tasks[id]?.put("snoozedUntil", iso.map(JSONValue.string))
                s.tasks[id]?.put("snoozedBy", iso == nil ? nil : .string(s.userId))
                Engine.stamp(&s, id, iso.map { "snoozed this until " + T.fmtLong($0) } ?? "unsnoozed this")
            }
        }
    }

    func workSetPriority(_ ids: [String], _ p: String, toasts: Toasts) {
        workEdit("Priority set to " + p, ids: ids, toasts: toasts) { s in
            for id in ids where s.tasks[id] != nil {
                s.tasks[id]?["priority"] = .string(p)
                Engine.stamp(&s, id, "set priority to " + p)
            }
        }
    }

    func workToggleLabel(_ ids: [String], _ label: String, on: Bool, toasts: Toasts) {
        workEdit(on ? "Label added" : "Label removed", ids: ids, toasts: toasts) { s in
            for id in ids {
                guard var l = s.tasks[id]?.strings("labelIds") else { continue }
                if on { if !l.contains(label) { l.append(label) } } else { l.removeAll { $0 == label } }
                s.tasks[id]?["labelIds"] = .strings(l)
                Engine.stamp(&s, id, nil)
            }
        }
    }

    /// Moves tasks to a list of their board. On a board a task is only placed on, its card there moves.
    func workMoveToList(_ ids: [String], _ list: String, toasts: Toasts) {
        guard let to = state.lists[list], let board = state.boards[to.string("boardId")] else { return }
        let completion = board.str("completionListId")
        workEdit("Moved to " + to.string("name"), ids: ids, toasts: toasts) { s in
            var order = Engine.workColumnCount(s, list)
            for id in ids {
                guard let t = s.tasks[id] else { continue }
                if t.str("boardId") != board.id {
                    guard let pid = s.placements.first(where: { $0.value.str("taskId") == id && $0.value.str("boardId") == board.id })?.key,
                          let from = s.placements[pid]?.str("listId"), from != list else { continue }
                    s.placements[pid]?["listId"] = .string(list)
                    s.placements[pid]?["order"] = .num(order)
                    s.placements[pid]?["listEnteredAt"] = .nowMs
                    if completion == list, !t.bool("done") {
                        s.tasks[id]?["done"] = true; s.tasks[id]?["completedAt"] = .nowMs
                        Engine.stamp(&s, id, "completed this task on another board")
                    } else if completion == from, t.bool("done") {
                        s.tasks[id]?["done"] = false; s.tasks[id]?["completedAt"] = .null
                        Engine.stamp(&s, id, "reopened this task on another board")
                    }
                } else {
                    let from = t.str("listId")
                    guard from != list else { continue }
                    s.tasks[id]?["listId"] = .string(list)
                    s.tasks[id]?["order"] = .num(order)
                    if completion == list, !t.bool("done") { s.tasks[id]?["done"] = true; s.tasks[id]?["completedAt"] = .nowMs }
                    else if completion == from, t.bool("done") { s.tasks[id]?["done"] = false; s.tasks[id]?["completedAt"] = .null }
                    Engine.stamp(&s, id, "moved this to " + to.string("name"))
                }
                order += 1
            }
        }
    }

    /// Labels follow a task to another board by name (`mapLabelsByName`).
    static func workMapLabels(from: Doc?, to: Doc?, _ ids: [String]) -> [String] {
        let clean = { (d: Doc) in d.string("name").trimmingCharacters(in: .whitespaces).lowercased() }
        return ids.compactMap { id in
            guard let l = from?.docs("labels").first(where: { $0.id == id }) else { return nil }
            return to?.docs("labels").first { clean($0) == clean(l) }?.id
        }
    }

    /// Moves tasks to another board's list. Comments, files, history and the key stay.
    func workMoveToBoard(_ ids: [String], _ boardId: String, _ list: String, toasts: Toasts) {
        guard let to = state.boards[boardId], state.lists[list] != nil else { return }
        workEdit("Moved to " + to.string("name"), ids: ids, toasts: toasts) { s in
            var order = s.tasks.values.count { $0.str("listId") == list }
            for id in ids {
                guard let t = s.tasks[id] else { continue }
                let from = s.boards[t.string("boardId")]
                s.tasks[id]?["boardId"] = .string(boardId)
                s.tasks[id]?["listId"] = .string(list)
                s.tasks[id]?["order"] = .num(order)
                s.tasks[id]?["labelIds"] = .strings(Engine.workMapLabels(from: from, to: to, t.strings("labelIds")))
                s.tasks[id]?["parentId"] = .null
                if to.str("visibility") == "private" {
                    s.tasks[id]?["assigneeIds"] = .strings(t.strings("assigneeIds").filter(to.strings("memberIds").contains))
                }
                s.placements = s.placements.filter { !($0.value.str("taskId") == id && $0.value.str("boardId") == boardId) }
                Engine.stamp(&s, id, "moved this from " + (from?.string("name") ?? "another board") + " to " + to.string("name"))
                order += 1
            }
        }
    }

    /// Copies tasks to a board's list as new tasks; comments and history don't come along.
    func workCopyToBoard(_ ids: [String], _ boardId: String, _ list: String, toasts: Toasts) {
        guard let to = state.boards[boardId], state.lists[list] != nil else { return }
        var made: [String] = []
        edit { s in
            for id in ids {
                guard let t = s.tasks[id] else { continue }
                let people = t.strings("assigneeIds")
                let lists = t.docs("checklists").map { c -> Doc in
                    var c = c
                    c["id"] = .string(UID.make("cl"))
                    c["items"] = .docs(c.docs("items").map { var i = $0; i["id"] = .string(UID.make("ci")); return i })
                    return c
                }
                let new = Engine.addTask(&s, board: boardId, list: list, title: t.string("title"), extra: [
                    "description": .string(t.string("description")), "priority": .string(t.string("priority", "none")),
                    "labelIds": .strings(Engine.workMapLabels(from: s.boards[t.string("boardId")], to: to, t.strings("labelIds"))),
                    "assigneeIds": .strings(to.str("visibility") == "private" ? people.filter(to.strings("memberIds").contains) : people),
                    "startDate": t["startDate"] ?? .null, "dueDate": t["dueDate"] ?? .null, "dueTime": t["dueTime"] ?? .null,
                    "checklists": .docs(lists), "attachments": .docs(t.docs("attachments").filter { $0.str("storageId") != nil }),
                    "estimate": t["estimate"] ?? .null,
                ])
                Engine.logAct(&s, new, "copied this from " + t.string("key"))
                made.append(new)
            }
        }
        guard !made.isEmpty else { return }
        let new = made
        toasts.push(Toast(tone: .success, title: new.count > 1 ? "\(new.count) tasks copied to " + to.string("name") : "Copied to " + to.string("name"), actionLabel: "Undo") { [weak self] in
            self?.edit { s in for id in new { s.tasks[id] = nil } }
        })
    }

    // MARK: "Also show on…" (src/shared/placements.ts)

    static let workMaxPlacements = 10

    /// Showing one task on several boards is part of Pro, and not for guests (`canPlace`).
    var workCanPlace: Bool { workPlanPlaces && T.roleOf(state, state.userId) != "guest" }
    var workPlanPlaces: Bool { ["pro", "business"].contains(state.workspace?.string("plan") ?? "") }

    static func workFits(_ s: AppState, _ board: Doc, _ t: Doc) -> Bool {
        let mine = s.placements.values.filter { $0.str("taskId") == t.id }
        return t.str("boardId") != board.id && !mine.contains { $0.str("boardId") == board.id } && mine.count < workMaxPlacements
    }

    func workPlace(_ ids: [String], _ boardId: String, _ list: String, toasts: Toasts) {
        guard let b = state.boards[boardId], let l = state.lists[list] else { return }
        let ids = ids.filter { state.tasks[$0].map { Engine.workFits(state, b, $0) } ?? false }
        guard !ids.isEmpty else { return }
        workEdit((ids.count > 1 ? "\(ids.count) tasks also show" : "Also shows") + " on " + b.string("name"), ids: ids, toasts: toasts,
                 description: "In " + l.string("name") + ". It’s the same task, so changes show on both boards.") { s in
            for id in ids {
                let pid = UID.make("pl")
                s.placements[pid] = ["id": .string(pid), "taskId": .string(id), "boardId": .string(boardId), "listId": .string(list),
                                     "order": .num(Engine.workColumnCount(s, list)), "createdBy": .string(s.userId), "createdAt": .nowMs, "listEnteredAt": .nowMs]
            }
        }
    }

    // MARK: one task

    func workArchive(_ ids: [String], toasts: Toasts) {
        workEdit(ids.count > 1 ? "Archived" : "Task archived", ids: ids, toasts: toasts) { s in
            for id in ids where s.tasks[id] != nil {
                s.tasks[id]?["archived"] = true
                Engine.stamp(&s, id, "archived this task")
            }
        }
    }

    /// Deleting moves tasks to Trash for 30 days; Undo puts them straight back.
    func workTrash(_ ids: [String], toasts: Toasts) {
        let n = ids.count { state.tasks[$0] != nil }
        workEdit(n > 1 ? "\(n) tasks moved to Trash" : "Moved to Trash", ids: ids, toasts: toasts) { s in
            for id in ids {
                if let sid = s.tasks[id]?.str("seriesId"), let day = s.tasks[id]?.str("occurrenceDate"), s.series[sid] != nil {
                    var made = s.series[sid]?.doc("generated") ?? [:]
                    made[day] = nil
                    s.series[sid]?["generated"] = .object(made)
                    let skipped = s.series[sid]?.strings("skipped") ?? []
                    s.series[sid]?["skipped"] = .strings(skipped + [day])
                }
                s.tasks[id] = nil
            }
        }
    }

    func workDuplicate(_ id: String, toasts: Toasts) {
        edit { s in
            guard let t = s.tasks[id] else { return }
            let new = UID.make("t")
            var c = t
            c["id"] = .string(new)
            c["key"] = ""
            c["title"] = .string(t.string("title") + " (copy)")
            c["checklists"] = .docs(t.docs("checklists").map { l in
                ["id": .string(UID.make("cl")), "title": l["title"] ?? "",
                 "items": .docs(l.docs("items").map { ["id": .string(UID.make("ci")), "text": $0["text"] ?? "", "done": false] })]
            })
            c["attachments"] = .docs(t.docs("attachments").map { var a = $0; a["id"] = .string(UID.make("f")); return a })
            c["coverAttachmentId"] = .null
            c["done"] = false; c["completedAt"] = .null
            c["seriesId"] = .null; c["occurrenceDate"] = .null
            // Logged time, a running timer and a client's approval stay on the original.
            c["timeLogs"] = .array([]); c["timer"] = .null; c["clientApproval"] = .null
            c["order"] = .num(s.tasks.values.count { $0.str("listId") == t.str("listId") })
            c["createdAt"] = .nowMs; c["updatedAt"] = .nowMs
            s.tasks[new] = c
            s.taskOrder[new] = (s.taskOrder.values.max() ?? 0) + 1
            s.activity[new] = [["id": .string(UID.make("a")), "userId": .string(s.userId), "text": .string("duplicated this from " + t.string("key")), "at": .nowMs]]
        }
        toasts.push(Toast(tone: .success, title: "Task duplicated"))
    }

    func workSaveTemplate(_ id: String, toasts: Toasts) {
        edit { s in
            guard let t = s.tasks[id], let b = s.boards[t.string("boardId")] else { return }
            let subtasks = s.tasks.values.filter { $0.str("parentId") == id && !$0.bool("archived") }
                .sorted { (s.taskOrder[$0.id] ?? 0) < (s.taskOrder[$1.id] ?? 0) }.map { $0.string("title") }
            let tpl: Doc = [
                "id": .string(UID.make("tt")), "name": .string(t.string("title")), "title": .string(t.string("title")),
                "description": .string(t.string("description")), "priority": .string(t.string("priority", "none")),
                "labelIds": .strings(t.strings("labelIds")), "estimate": t["estimate"] ?? .null, "custom": .object(t.doc("custom")),
                "checklists": .docs(t.docs("checklists").map { ["title": $0["title"] ?? "", "items": .strings($0.docs("items").map { $0.string("text", $0.string("title")) })] }),
                "subtasks": .strings(subtasks),
            ]
            s.boards[b.id]?["templates"] = .docs(b.docs("templates") + [tpl])
        }
        toasts.push(Toast(tone: .success, title: "Template saved"))
    }

    /// The board a link to the task opens on: its home, or a board it's placed on when home is private.
    static func workLink(_ s: AppState, _ t: Doc) -> String {
        var board = t.string("boardId")
        if s.boards[board]?.bool("stub") != false, let p = s.placements.values.first(where: { $0.str("taskId") == t.id }) { board = p.string("boardId") }
        return ServerConfig.production.taskURL(boardId: board, taskId: t.id).absoluteString
    }

    func workCopyLink(_ id: String, toasts: Toasts) {
        guard let t = state.tasks[id] else { return }
        UIPasteboard.general.string = Engine.workLink(state, t)
        toasts.push(Toast(title: "Link copied"))
    }

    func workCopyBrief(_ id: String, toasts: Toasts) {
        UIPasteboard.general.string = Engine.workBrief(state, id)
        toasts.push(Toast(tone: .success, title: "Brief copied"))
    }

    /// `taskBrief` (src/shared/brief.ts): a task as Markdown, for pasting elsewhere.
    static func workBrief(_ s: AppState, _ id: String) -> String {
        guard let t = s.tasks[id] else { return "" }
        let board = s.boards[t.string("boardId")]
        let name = { (u: String) in s.users[u]?.string("name") ?? "Someone" }
        let bullet = { (x: [String]) in x.map { "- " + $0 }.joined(separator: "\n") }
        var out = ["# \(t.string("key")): \(t.string("title"))"]
        var meta: [String] = []
        if let board { meta.append("Board: " + board.string("name") + (s.lists[t.string("listId")].map { " → " + $0.string("name") } ?? "")) }
        meta.append("Status: " + (t.bool("done") ? "Done" : "Open"))
        let p = TKPriority(t.str("priority"))
        if p != .none { meta.append("Priority: " + p.label) }
        let people = t.strings("assigneeIds")
        if !people.isEmpty { meta.append("Assignees: " + people.map(name).joined(separator: ", ")) }
        let labels = t.strings("labelIds").compactMap { l in board?.docs("labels").first { $0.id == l }?.string("name") }
        if !labels.isEmpty { meta.append("Labels: " + labels.joined(separator: ", ")) }
        if let d = t.str("startDate"), !d.isEmpty { meta.append("Start: " + d) }
        if let d = t.str("dueDate"), !d.isEmpty { meta.append("Due: " + d + (t.str("dueTime").map { " " + $0 } ?? "")) }
        meta.append("Link: " + workLink(s, t))
        out.append(bullet(meta))
        let custom = t.doc("custom")
        let fields = (board?.docs("fields") ?? []).compactMap { f -> String? in
            guard let v = custom[f.id], !v.isNull, v.string != "" else { return nil }
            if f.str("type") == "checkbox" { return f.string("name") + ": " + (v.bool == true ? "Yes" : "No") }
            return f.string("name") + ": " + (v.string ?? v.double.map { $0 == $0.rounded() ? String(Int($0)) : String($0) } ?? "")
        }
        if !fields.isEmpty { out.append("## Fields\n" + bullet(fields)) }
        let desc = t.string("description").trimmingCharacters(in: .whitespacesAndNewlines)
        if !desc.isEmpty { out.append("## Description\n" + desc) }
        for c in t.docs("checklists") where !c.docs("items").isEmpty {
            out.append("## \(c.string("title", "Checklist"))\n" + c.docs("items").map { "- [\($0.bool("done") ? "x" : " ")] " + $0.string("text") }.joined(separator: "\n"))
        }
        let subs = s.tasks.values.filter { $0.str("parentId") == id }.sorted { (s.taskOrder[$0.id] ?? 0) < (s.taskOrder[$1.id] ?? 0) }
        if !subs.isEmpty { out.append("## Subtasks\n" + subs.map { "- [\($0.bool("done") ? "x" : " ")] \($0.string("key")) \($0.string("title"))" }.joined(separator: "\n")) }
        var related: [String] = []
        if let up = WorkText.parent(s, t) { related.append("Parent: \(up.string("key")) \(up.string("title"))") }
        for b in t.strings("blockedBy").compactMap({ s.tasks[$0] }) { related.append("Blocked by: \(b.string("key")) \(b.string("title"))" + (b.bool("done") ? " (done)" : "")) }
        for r in t.docs("prs") { related.append("Pull request: \(r.string("repo"))#\(r.int("number") ?? 0) (\(r.string("state"))) \(r.string("url"))") }
        if !related.isEmpty { out.append("## Related\n" + bullet(related)) }
        let files = t.docs("attachments").map { $0.string("name") }
        if !files.isEmpty { out.append("## Files\n" + bullet(files)) }
        let comments = (s.comments[id] ?? []).suffix(10)
        if !comments.isEmpty {
            out.append("## Recent comments\n" + comments.map { c in
                let day = Date(timeIntervalSince1970: (c.num("createdAt") ?? 0) / 1000).formatted(.iso8601.year().month().day())
                return "**\(name(c.string("authorId")))** (\(day)):\n" + c.string("body").trimmingCharacters(in: .whitespacesAndNewlines)
            }.joined(separator: "\n\n"))
        }
        return out.joined(separator: "\n\n") + "\n"
    }

    // MARK: preferences

    /// `rememberRecent`: the last ten boards and tasks opened, for Search.
    func workRemember(_ kind: String, _ id: String) {
        let cur = state.prefs.docs("recent")
        if cur.first?.str("kind") == kind, cur.first?.id == id { return }
        edit { s in
            let rest = cur.filter { !($0.str("kind") == kind && $0.id == id) }
            s.prefs["recent"] = .docs(Array(([["kind": .string(kind), "id": .string(id)]] + rest).prefix(10)))
        }
    }

    /// When I last left Home: "Catch me up" starts from there.
    func workLeftHome() { edit { $0.prefs["lastHomeAt"] = .nowMs } }
}

extension Router {
    /// Opens a task and remembers it for Search.
    func openTask(_ id: String, _ engine: Engine) {
        guard engine.state.tasks[id] != nil else { return }
        engine.workRemember("task", id)
        go(.task(id))
    }
}

/// Snooze's quick picks (src/shared/snooze.ts).
enum WorkSnooze {
    static func nextMonday(_ today: String) -> String {
        let d = (8 - T.weekday(today)) % 7
        return T.addDays(today, d == 0 ? 7 : d)
    }

    /// The same day next month, clipped to the month's end (`addMonthsClamped`).
    static func nextMonth(_ today: String) -> String {
        T.toISO(Calendar(identifier: .gregorian).date(byAdding: .month, value: 1, to: T.fromISO(today)) ?? T.fromISO(today))
    }

    static func picks(_ today: String) -> [(label: String, date: String)] {
        [("Tomorrow", T.addDays(today, 1)), ("Next Monday", nextMonday(today)), ("Next month", nextMonth(today))]
    }

    static func isSnoozed(_ t: Doc, _ today: String) -> Bool { (t.str("snoozedUntil") ?? "") > today }

    /// "Friday", "in 2 weeks", "Dec 3" or a date: the day after today it means (`parseSnoozeDate`).
    static func parse(_ text: String, today: String) -> String? {
        let s = text.trimmingCharacters(in: .whitespaces)
        if s.isEmpty { return nil }
        if s.wholeMatch(of: /\d{4}-\d{2}-\d{2}/) != nil { return s > today && T.toISO(T.fromISO(s)) == s ? s : nil }
        guard let d = QuickAdd.parse(s, context: QuickAddContext(today: today)).dueDate, d > today else { return nil }
        return d
    }
}
