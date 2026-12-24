import Foundation
import TaskeniKit

/// Applies the changes someone accepted in Keni AI (features/assistant/apply.js), in three steps:
///
/// 1. Everything Undo can take back (tasks, lists, boards, labels, schedules, comments) is one edit:
///    one batch to the server and one Undo.
/// 2. Invitations, role changes and settings are a second edit, which Undo doesn't cover.
/// 3. Board rules and share links call their own server functions once step 1 is saved.
///
/// Things created in the batch carry temporary ids ("new:t1"), mapped to real ids as they're made.
/// What no longer fits, or needs a change that wasn't applied, is skipped with a reason.
@MainActor
enum KeniApply {
    static let settings: Set<String> = ["invite", "set_role", "workspace_settings", "notification_setting"]
    static let server: Set<String> = ["automation", "share_link"]

    static func coversUndo(_ c: Doc) -> Bool { c["undoable"]?.bool != false && !settings.contains(c.string("type")) && !server.contains(c.string("type")) }

    enum Outcome: Equatable { case applied, skipped(String), failed(String), dismissed }

    /// Temporary ids of the batch, and the real ones they became.
    struct Ids {
        private(set) var map: [String: String] = [:]
        mutating func bind(_ temporary: String?, _ real: String?) { if let temporary, let real { map[temporary] = real } }
        func real(_ id: String?) -> String? { id.flatMap { $0.hasPrefix("new:") ? map[$0] : $0 } }
    }

    static let misfit = "It no longer fits."
    private static let gone = "It no longer exists."

    /// Why a change can't go ahead because one it needs wasn't applied.
    static func blocked(_ c: Doc, _ changes: [Doc], _ results: [Outcome?]) -> String? {
        let missing = (c["deps"]?.array ?? []).compactMap(\.int).first { !results.indices.contains($0) || results[$0] != .applied }
        guard let missing else { return nil }
        let line = changes.indices.contains(missing) ? changes[missing].str("line") ?? "" : ""
        return "Needs “\(line.isEmpty ? "an earlier change" : line)”, which wasn’t applied."
    }

    /// Steps 1 or 2 on the store: the changes `which` picks, in order.
    static func run(_ changes: [Doc], _ picked: Set<Int>, _ results: inout [Outcome?], _ ids: inout Ids, _ s: inout AppState, which: (Doc) -> Bool) {
        for i in changes.indices where picked.contains(i) && which(changes[i]) {
            if let why = blocked(changes[i], changes, results) { results[i] = .skipped(why); continue }
            var next = s, bound = ids
            let why = settings.contains(changes[i].string("type")) ? setting(changes[i], bound, &next) : store(changes[i], &bound, &next)
            if let why { results[i] = .skipped(why) } else { s = next; ids = bound; results[i] = .applied }
        }
    }

    // MARK: 1. the store

    /// One undoable change. Returns nil when applied, or why it was skipped.
    static func store(_ c: Doc, _ ids: inout Ids, _ s: inout AppState) -> String? {
        let type = c.string("type")
        if type == "create_board" { return createBoard(c, &ids, &s) }
        if type == "create" { return createTask(c, &ids, &s) }
        guard let rawTask = c.str("taskId") else {
            guard let bid = ids.real(c.str("boardId")), let b = s.boards[bid], !b.bool("archived") else { return "That board no longer exists." }
            return board(type, c, b, &ids, &s)
        }
        guard let id = ids.real(rawTask), let t = s.tasks[id], !t.bool("archived") else { return "That task no longer exists." }
        return task(type, c, id, t, &ids, &s)
    }

    private static func createBoard(_ c: Doc, _ ids: inout Ids, _ s: inout AppState) -> String? {
        guard let ws = s.currentWorkspaceId else { return "The workspace isn’t loaded." }
        let tpl = BoardTemplate.all.first { $0.id == c.str("template") }
        let auto = Engine.autoBoardLook(s)
        let id = UID.make("b")
        let lists = (tpl?.lists ?? ["To do", "In progress", "Done"]).enumerated().map { i, name -> String in
            let l = UID.make("l")
            s.lists[l] = ["id": .string(l), "boardId": .string(id), "name": .string(name), "order": .num(i), "archived": false]
            return l
        }
        let labels = (tpl?.labels ?? []).map { l -> Doc in ["id": .string(UID.make("lb")), "name": .string(l.0), "tone": .string(l.1)] }
        let description = c.string("description")
        s.boards[id] = [
            "id": .string(id), "wsId": .string(ws), "name": c["name"] ?? "New board", "description": .string(description.isEmpty ? tpl?.description ?? "" : description),
            "visibility": c.str("visibility") == "private" ? "private" : "workspace", "creatorId": .string(s.userId), "memberIds": .strings([s.userId]),
            "archived": false, "icon": .string(c.str("icon") ?? tpl?.icon ?? auto.icon), "color": .string(auto.color), "labels": .docs(labels),
            "completionListId": .from(lists.last), "listOrder": .strings(lists), "createdAt": .nowMs,
        ]
        for (li, title) in tpl?.tasks ?? [] { Engine.addTask(&s, board: id, list: lists[min(li, lists.count - 1)], title: title) }
        ids.bind(c.str("newId"), id)
        for (i, tmp) in c.strings("listIds").enumerated() where lists.indices.contains(i) { ids.bind(tmp, lists[i]) }
        for (i, tmp) in c.strings("labelIds").enumerated() where labels.indices.contains(i) { ids.bind(tmp, labels[i].id) }
        return nil
    }

    private static func createTask(_ c: Doc, _ ids: inout Ids, _ s: inout AppState) -> String? {
        let me = s.userId, title = c.string("title")
        guard let bid = ids.real(c.str("boardId")), let b = s.boards[bid], let lid = ids.real(c.str("listId")), let l = s.lists[lid],
              l.str("boardId") == bid, !l.bool("archived"), !title.isEmpty else { return "Its board or list no longer exists." }
        var parent: String?
        if let p = c.str("parentId") {
            guard let real = ids.real(p), s.tasks[real] != nil else { return "The parent task no longer exists." }
            parent = real
        }
        let known = Set(b.docs("labels").map(\.id))
        let labels = c.strings("labelIds").map { ids.real($0) }
        guard labels.allSatisfy({ $0.map(known.contains) ?? false }) else { return "One of its labels no longer exists." }
        let assignees = unique(c["userIds"]?.array != nil && c["userIds"] != .null ? c.strings("userIds") : c.str("userId").map { [$0] } ?? [])
        let id = Engine.addTask(&s, board: bid, list: lid, title: title, extra: [
            "dueDate": c["date"] ?? .null, "dueTime": c.str("date") == nil ? .null : c["time"] ?? .null, "startDate": c["startDate"] ?? .null,
            "assigneeIds": .strings(assignees), "labelIds": .strings(labels.compactMap { $0 }), "priority": .string(c.str("priority") ?? "none"),
            "description": .string(c.string("description")), "parentId": .from(parent), "followers": .strings(unique([me] + assignees)),
        ])
        if b.str("completionListId") == lid { s.tasks[id]?["done"] = true; s.tasks[id]?["completedAt"] = .nowMs }
        TaskOps.log(&s, id, "created this with Keni AI")
        if let parent { TaskOps.log(&s, parent, "added subtask \"\(title)\"") }
        if let t = s.tasks[id] { for u in assignees where u != me { Engine.notify(&s, u, "assigned", t, "assigned you to") } }
        ids.bind(c.str("newId"), id)
        return nil
    }

    private static func unique(_ a: [String]) -> [String] { var seen: Set<String> = []; return a.filter { seen.insert($0).inserted } }

    private static func task(_ type: String, _ c: Doc, _ id: String, _ t: Doc, _ ids: inout Ids, _ s: inout AppState) -> String? {
        let me = s.userId
        let b = s.boards[t.string("boardId")]
        let date = c.str("date").flatMap { $0.isEmpty ? nil : $0 }
        func patch(_ f: Doc, _ log: String?) { TaskOps.patch(&s, id, f, log: log) }
        func followers(_ add: String?) -> JSONValue { .strings(unique(t.strings("followers") + (add.map { [$0] } ?? []))) }

        switch type {
        case "move":
            let toBoardId = c.str("boardId") == nil ? t.string("boardId") : ids.real(c.str("boardId")) ?? ""
            guard let toBoard = s.boards[toBoardId], let lid = ids.real(c.str("listId")), let to = s.lists[lid],
                  to.str("boardId") == toBoardId, !to.bool("archived") else { return gone }
            if toBoardId != t.str("boardId") {
                let members = Set(toBoard.strings("memberIds"))
                var f: Doc = ["labelIds": .strings(Engine.workMapLabels(from: b, to: toBoard, t.strings("labelIds"))), "boardId": .string(toBoardId),
                              "listId": .string(lid), "order": .num(TaskOps.listCount(s, lid)), "parentId": .null]
                if toBoard.str("visibility") == "private" { f["assigneeIds"] = .strings(t.strings("assigneeIds").filter(members.contains)) }
                patch(f, "moved this from \(b?.str("name") ?? "another board") to \(toBoard.string("name"))")
                return nil
            }
            if t.str("listId") == lid { return "It’s already there." }
            var f: Doc = ["order": .num(TaskOps.listCount(s, lid)), "listId": .string(lid)]
            if let done = b?.str("completionListId") {
                if done == lid && !t.bool("done") { f["done"] = true; f["completedAt"] = .nowMs }
                else if done == t.str("listId") && t.bool("done") { f["done"] = false; f["completedAt"] = .null }
            }
            patch(f, "moved this to " + to.string("name"))
        case "rename": patch(["title": c["title"] ?? ""], "renamed this to “\(c.string("title"))”")
        case "describe":
            let append = c.str("mode") == "append"
            var cur = t.string("description")
            while cur.last?.isWhitespace == true { cur.removeLast() }
            patch(["description": .string(append && !cur.isEmpty ? cur + "\n\n" + c.string("description") : c.string("description"))],
                  append ? "added to the description" : "edited the description")
        case "due": patch(["dueDate": .from(date), "dueTime": date == nil ? .null : c["time"] ?? .null], date.map { "set the due date to " + T.fmtLong($0) } ?? "removed the due date")
        case "start": patch(["startDate": .from(date)], date.map { "set the start date to " + T.fmtLong($0) } ?? "removed the start date")
        case "reminder":
            let r = c.string("reminder")
            if r != "none" && t.str("dueDate") == nil { return "It needs a due date first." }
            patch(["reminder": .string(r), "remindedFor": .null], r == "none" ? "removed the reminder" : "set a reminder")
        case "snooze": patch(["snoozedUntil": .from(date)], date.map { "snoozed this until " + T.fmtLong($0) } ?? "unsnoozed this")
        case "repeat":
            let sid = t.str("seriesId").flatMap { s.series[$0] == nil ? nil : $0 }
            if c.bool("stop") {
                guard let sid else { return "It doesn’t repeat." }
                s.series[sid]?["ended"] = true
                TaskOps.log(&s, id, "ended the recurring schedule")
                return nil
            }
            guard TaskRecurrence.isDate(c.doc("rule").string("startDate")) else { return misfit }
            TaskRecurrence.save(&s, id, rule: c.doc("rule"))
        case "assign":
            guard let u = c.str("userId") else { return misfit }
            if t.strings("assigneeIds").contains(u) { return "They’re already on it." }
            patch(["assigneeIds": .strings(t.strings("assigneeIds") + [u]), "followers": followers(u)], nil)
            if u != me, let now = s.tasks[id] { Engine.notify(&s, u, "assigned", now, "assigned you to") }
            TaskOps.log(&s, id, "changed the assignees")
        case "unassign":
            guard let u = c.str("userId"), t.strings("assigneeIds").contains(u) else { return "They aren’t on it any more." }
            patch(["assigneeIds": .strings(t.strings("assigneeIds").filter { $0 != u })], "changed the assignees")
        case "follow": patch(["followers": followers(c.str("userId"))], nil)
        case "unfollow": patch(["followers": .strings(t.strings("followers").filter { $0 != c.str("userId") })], nil)
        case "label", "unlabel":
            guard let lid = ids.real(c.str("labelId")), let label = b?.docs("labels").first(where: { $0.id == lid }) else { return "That label no longer exists." }
            let cur = t.strings("labelIds")
            patch(["labelIds": .strings(type == "label" ? unique(cur + [lid]) : cur.filter { $0 != lid })],
                  (type == "label" ? "added the label " : "removed the label ") + label.string("name"))
        case "priority": patch(["priority": c["priority"] ?? "none"], "set priority to " + c.string("priority", "none"))
        case "complete", "reopen":
            let done = type == "complete"
            if t.bool("done") == done { return done ? "It’s already done." : "It’s already open." }
            var f: Doc = ["done": .bool(done), "completedAt": done ? .nowMs : .null]
            if done, let to = b?.str("completionListId"), s.lists[to] != nil, t.str("listId") != to {
                f["order"] = .num(TaskOps.listCount(s, to)); f["listId"] = .string(to)
            }
            patch(f, done ? "marked this complete" : "reopened this task")
        case "comment":
            guard !c.string("body").isEmpty else { return misfit }
            s.comments[id, default: []].append(["id": .string(UID.make("c")), "authorId": .string(me), "body": c["body"] ?? "", "createdAt": .nowMs,
                                                "editedAt": .null, "reactions": .object([:]), "pin": .null])
            patch(["followers": followers(me)], nil)
            if let now = s.tasks[id] { for u in now.strings("followers") where u != me { Engine.notify(&s, u, "comment", now, "commented on") } }
        case "checklist":
            let temporary = c.strings("itemIds")
            var items: [Doc] = []
            for (i, text) in c.strings("items").enumerated() {
                let item = UID.make("ci")
                ids.bind(temporary.indices.contains(i) ? temporary[i] : nil, item)
                items.append(["id": .string(item), "text": .string(text), "done": false])
            }
            var lists = t.docs("checklists")
            if c.bool("newChecklist") {
                let cl = UID.make("cl")
                ids.bind(c.str("checklistId"), cl)
                let title = c.string("checklistTitle")
                lists.append(["id": .string(cl), "title": .string(title.isEmpty ? "Checklist \(lists.count + 1)" : title), "items": .docs(items)])
                patch(["checklists": .docs(lists)], "added a checklist")
            } else {
                guard let i = lists.firstIndex(where: { $0.id == ids.real(c.str("checklistId")) }) else { return "That checklist no longer exists." }
                lists[i]["items"] = .docs(lists[i].docs("items") + items)
                patch(["checklists": .docs(lists)], "added \(items.count)" + (items.count == 1 ? " checklist item" : " checklist items"))
            }
        case "check", "uncheck":
            var lists = t.docs("checklists")
            guard let i = lists.firstIndex(where: { $0.id == ids.real(c.str("checklistId")) }) else { return "That checklist item no longer exists." }
            var items = lists[i].docs("items")
            guard let j = items.firstIndex(where: { $0.id == ids.real(c.str("itemId")) }) else { return "That checklist item no longer exists." }
            items[j]["done"] = .bool(c.bool("done"))
            lists[i]["items"] = .docs(items)
            patch(["checklists": .docs(lists)], (c.bool("done") ? "checked " : "unchecked ") + "“\(items[j].string("text"))”")
        case "block", "unblock":
            guard let oid = ids.real(c.str("blockerId")), let other = s.tasks[oid] else { return "The other task no longer exists." }
            let name = other.string("key").isEmpty ? other.string("title") : other.string("key"), cur = t.strings("blockedBy")
            patch(["blockedBy": .strings(type == "block" ? unique(cur + [oid]) : cur.filter { $0 != oid })],
                  (type == "block" ? "marked this blocked by " : "removed blocker ") + name)
        case "estimate":
            let m = c.num("minutes") ?? 0
            patch(["estimate": m > 0 ? .number(m) : .null], m > 0 ? "estimated " + TaskNumbers.fmtMins(m) : "cleared the estimate")
        case "log_time":
            let m = c.num("minutes") ?? 0
            guard m > 0 else { return misfit }
            TaskOps.logTime(&s, id, minutes: Int(m.rounded()))
        case "field":
            guard let fd = b?.docs("fields").first(where: { $0.id == c.str("fieldId") }) else { return "That field no longer exists." }
            if fd.str("type") == "formula" { return fd.string("name") + " is a formula: it works itself out from other fields." }
            var custom = t.doc("custom")
            custom[fd.id] = c["value"] ?? .null
            let empty = (c["value"] ?? .null) == .null || c["value"] == ""
            patch(["custom": .object(custom)], "set " + fd.string("name") + (empty ? " to empty" : ""))
        case "archive_task": patch(["archived": true], "archived this task")
        default: return misfit
        }
        return nil
    }

    private static func board(_ type: String, _ c: Doc, _ b: Doc, _ ids: inout Ids, _ s: inout AppState) -> String? {
        let bid = b.id
        var lid = ""
        if let raw = c.str("listId") {
            guard let real = ids.real(raw), let l = s.lists[real], l.str("boardId") == bid, !l.bool("archived") else { return "That list no longer exists." }
            lid = real
        }
        let needsList: Set<String> = ["rename_list", "reorder_list", "wip_limit", "archive_list"]
        if needsList.contains(type) && lid.isEmpty { return "That list no longer exists." }
        let order = b.strings("listOrder")
        switch type {
        case "rename_board": s.boards[bid]?["name"] = c["name"]
        case "describe_board": s.boards[bid]?["description"] = .string(c.string("description"))
        case "board_icon": s.boards[bid]?["icon"] = c["icon"]
        case "board_visibility":
            s.boards[bid]?["visibility"] = c.str("visibility") == "private" ? "private" : "workspace"
            if c.bool("addMe"), !b.strings("memberIds").contains(s.userId) { s.boards[bid]?["memberIds"] = .strings(b.strings("memberIds") + [s.userId]) }
        case "archive_board": s.boards[bid]?["archived"] = true
        case "create_list":
            let id = UID.make("l")
            s.lists[id] = ["id": .string(id), "boardId": .string(bid), "name": c["name"] ?? "New list", "order": .num(order.count), "archived": false]
            var next = order
            let position = c.int("position") ?? 0
            next.insert(id, at: position > 0 ? min(order.count, position - 1) : order.count)
            s.boards[bid]?["listOrder"] = .strings(next)
            ids.bind(c.str("newId"), id)
        case "rename_list": s.lists[lid]?["name"] = c["name"]
        case "reorder_list":
            var next = order.filter { $0 != lid }
            next.insert(lid, at: max(0, min(next.count, (c.int("position") ?? 1) - 1)))
            s.boards[bid]?["listOrder"] = .strings(next)
        case "wip_limit": s.lists[lid]?["wipLimit"] = (c.num("limit") ?? 0) > 0 ? c["limit"] : .null
        case "archive_list":
            if order.count <= 1 { return "A board needs at least one list." }
            s.lists[lid]?["archived"] = true
            s.boards[bid]?["listOrder"] = .strings(order.filter { $0 != lid })
            for (id, t) in s.tasks where t.str("listId") == lid && !t.bool("archived") {
                s.tasks[id]?["archived"] = true
                s.tasks[id]?["archivedWithList"] = .string(lid)
            }
        case "create_label":
            let labels = b.docs("labels")
            if let bad = TaskOps.labelProblem(c.string("name"), labels) { return bad + "." }
            let id = UID.make("lb")
            s.boards[bid]?["labels"] = .docs(labels + [["id": .string(id), "name": c["name"] ?? "Label", "tone": .string(c.str("tone") ?? TaskOps.nextLabelTone(labels))]])
            ids.bind(c.str("newId"), id)
        case "rename_label":
            var labels = b.docs("labels")
            guard let i = labels.firstIndex(where: { $0.id == ids.real(c.str("labelId")) }) else { return "That label no longer exists." }
            if let bad = TaskOps.labelProblem(c.string("name"), labels, selfId: labels[i].id) { return bad + "." }
            labels[i]["name"] = c["name"]
            s.boards[bid]?["labels"] = .docs(labels)
        default: return misfit
        }
        return nil
    }

    // MARK: 2. invitations, roles, settings

    static func setting(_ c: Doc, _ ids: Ids, _ s: inout AppState) -> String? {
        guard let wsId = s.currentWorkspaceId, let ws = s.workspaces[wsId] else { return "The workspace isn’t loaded." }
        switch c.string("type") {
        case "invite":
            var board: String?
            if let raw = c.str("boardId") {
                guard let real = ids.real(raw), s.boards[real] != nil else { return "That board no longer exists." }
                board = real
            }
            if s.invitations.contains(where: { $0.str("email") == c.str("email") && $0.str("status") == "pending" && $0.str("boardId") == board }) { return "They’re already invited." }
            s.invitations.append(["id": .string(UID.make("inv")), "status": "pending", "invitedBy": .string(s.userId), "sentAt": .nowMs,
                                  "expiresAt": .number(Clock.nowMs + 7 * 86_400_000), "wsId": .string(wsId), "email": c["email"] ?? "", "role": c["role"] ?? "member", "boardId": .from(board)])
        case "set_role":
            guard let u = c.str("userId"), ws.strings("memberIds").contains(u) else { return "They’re no longer in the workspace." }
            var roles = ws.doc("roles")
            if roles.str(u) == "owner" { return "The owner’s role can’t change." }
            roles[u] = c["role"]
            s.workspaces[wsId]?["roles"] = .object(roles)
        case "workspace_settings":
            for k in ["name", "timezone", "defaultVisibility"] { if let v = c.doc("settings").str(k), !v.isEmpty { s.workspaces[wsId]?[k] = .string(v) } }
        case "notification_setting":
            var notify = s.prefs.doc("notify")
            notify[c.string("setting")] = .bool(c.bool("on"))
            s.prefs["notify"] = .object(notify)
        default: return misfit
        }
        return nil
    }

    // MARK: 3. rules and share links

    /// The server call for a rule or a share link, or why it can't be made.
    static func serverCall(_ c: Doc, _ ids: Ids, _ s: AppState) -> Result<(name: String, args: Doc), KeniRefusal> {
        guard let bid = ids.real(c.str("boardId")), s.boards[bid] != nil else { return .failure(KeniRefusal("That board no longer exists.")) }
        if c.str("type") == "share_link" {
            return .success(("share:create", ["boardId": .string(bid), "expiresInDays": c["expiresInDays"] ?? .null, "showPeople": .bool(c.bool("showPeople"))]))
        }
        if c.bool("toggleOnly") { return .success(("automations:setEnabled", ["id": c["ruleId"] ?? .null, "enabled": .bool(c.bool("enabled"))])) }
        func mapped(_ o: Doc) -> Doc? {
            var out = o
            for k in ["listId", "labelId"] {
                guard let v = o.str(k), !v.isEmpty else { continue }
                guard let real = ids.real(v) else { return nil }
                out[k] = .string(real)
            }
            return out
        }
        let actions = c.docs("actions").map(mapped)
        guard let trigger = mapped(c.doc("trigger")), actions.allSatisfy({ $0 != nil }) else { return .failure(KeniRefusal("A list or label it uses wasn’t applied.")) }
        var args: Doc = ["boardId": .string(bid), "name": c["name"] ?? "", "enabled": .bool(c["enabled"]?.bool != false),
                         "trigger": .object(trigger), "actions": .docs(actions.compactMap { $0 })]
        if let rule = c.str("ruleId"), !rule.isEmpty { args["id"] = .string(rule) }
        return .success(("automations:save", args))
    }
}

struct KeniRefusal: Error, Equatable {
    let why: String
    init(_ why: String) { self.why = why }
}

/// What came of applying one Keni AI answer.
struct KeniResult {
    var results: [KeniApply.Outcome?]
    var links: [(index: Int, url: String)] = []
    var undo: TaskUndo?
    /// The changes `undo` takes back.
    var covered: [Int] = []

    var applied: Int { results.count { $0 == .applied } }
    var skipped: Int { results.count { if case .skipped = $0 { true } else if case .failed = $0 { true } else { false } } }
}

extension Engine {
    /// `applyChanges`: the picked changes of one answer.
    func applyKeni(_ changes: [Doc], picked: Set<Int>) async -> KeniResult {
        var r = KeniResult(results: changes.indices.map { picked.contains($0) ? nil : .dismissed })
        var ids = KeniApply.Ids()

        let before = state
        edit { KeniApply.run(changes, picked, &r.results, &ids, &$0, which: KeniApply.coversUndo) }
        r.covered = r.results.indices.filter { r.results[$0] == .applied }
        if !r.covered.isEmpty {
            r.undo = TaskUndo(r.covered.count == 1 ? "Keni AI change" : "\(r.covered.count) Keni AI changes", before: before, after: state)
            if let refused = await settled() {
                for i in r.covered { r.results[i] = .failed(refused) }
                r.covered = []
                r.undo = nil
            }
        }

        let isSetting = { (c: Doc) in KeniApply.settings.contains(c.string("type")) }
        if changes.indices.contains(where: { picked.contains($0) && isSetting(changes[$0]) }) {
            edit { KeniApply.run(changes, picked, &r.results, &ids, &$0, which: isSetting) }
            let done = r.results.indices.filter { r.results[$0] == .applied && isSetting(changes[$0]) }
            if !done.isEmpty, let refused = await settled() { for i in done { r.results[i] = .failed(refused) } }
        }

        for i in changes.indices where picked.contains(i) && KeniApply.server.contains(changes[i].string("type")) {
            if let why = KeniApply.blocked(changes[i], changes, r.results) { r.results[i] = .skipped(why); continue }
            switch KeniApply.serverCall(changes[i], ids, state) {
            case .failure(let refusal): r.results[i] = .skipped(refusal.why)
            case .success(let call):
                do {
                    if isDemo { throw TaskDemoNote() }
                    let res = try await mutation(call.name, call.args)
                    r.results[i] = .applied
                    if let token = res["token"].string { r.links.append((i, AppModel.shared.server.appURL(path: "/s/" + token).absoluteString)) }
                } catch {
                    let why = Self.message(error)
                    r.results[i] = .failed(why.isEmpty ? "The server didn’t accept this change." : why)
                }
            }
        }
        return r
    }

    /// `ai:status` for the open workspace (DemoApp.jsx's sample answer in the sample workspace).
    func keniStatus() async throws -> KeniStatus {
        if isDemo { return .demo }
        guard let ws = state.currentWorkspaceId else { return KeniStatus() }
        return KeniStatus(try await query("ai:status", ["wsId": .string(ws), "now": .number(Clock.nowMs)]))
    }
}

struct KeniStatus: Equatable, Sendable {
    var configured = false, enabled = false, exhausted = false, canManage = false
    var ready: Bool { configured && enabled && !exhausted }

    static let demo: KeniStatus = { var s = KeniStatus(); s.configured = true; s.enabled = true; s.canManage = true; return s }()

    init() {}
    init(_ v: JSONValue) {
        configured = v["configured"].bool ?? false
        enabled = v["enabled"].bool ?? false
        exhausted = v["exhausted"].bool ?? false
        canManage = v["canManage"].bool ?? false
    }
}

/// Times in the chat, in the viewer's own clock (features/assistant/chatTime.js).
enum KeniTime {
    private static func daysAgo(_ ms: Double, _ now: Double) -> Int {
        let day = { (m: Double) in Calendar.current.startOfDay(for: Date(timeIntervalSince1970: m / 1000)) }
        return Calendar.current.dateComponents([.day], from: day(ms), to: day(now)).day ?? 0
    }

    private static func iso(_ ms: Double) -> String { T.toISO(Date(timeIntervalSince1970: ms / 1000)) }

    static func sameDay(_ a: Double, _ b: Double) -> Bool { daysAgo(a, b) == 0 }

    static func message(_ ms: Double) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: ms / 1000))
        return T.fmtTime("\(T.pad(c.hour ?? 0)):\(T.pad(c.minute ?? 0))")
    }

    private static func date(_ ms: Double, _ now: Double, weekday: Bool) -> String {
        let d = iso(ms), p = d.split(separator: "-").compactMap { Int($0) }
        let year = d.prefix(4) != iso(now).prefix(4) ? " " + d.prefix(4) : ""
        return (weekday ? T.dow[T.weekday(d)] + " " : "") + "\(p[2]) \(T.mon[p[1] - 1])" + year
    }

    /// Between messages from different days: Today, Yesterday, Monday, Mon 28 Oct.
    static func divider(_ ms: Double, now: Double = Clock.nowMs) -> String {
        let n = daysAgo(ms, now)
        return n <= 0 ? "Today" : n == 1 ? "Yesterday" : n < 7 ? T.dowLong[T.weekday(iso(ms))] : date(ms, now, weekday: true)
    }

    /// A chat's last update in Recent chats: 9:13 AM, Yesterday, Mon, 28 Oct.
    static func stamp(_ ms: Double, now: Double = Clock.nowMs) -> String {
        let n = daysAgo(ms, now)
        return n <= 0 ? message(ms) : n == 1 ? "Yesterday" : n < 7 ? T.dow[T.weekday(iso(ms))] : date(ms, now, weekday: false)
    }
}
