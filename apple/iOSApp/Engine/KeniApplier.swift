import Foundation
import TaskeniKit

/*
 * Applies the changes someone accepted in Keni AI, the way the web app does
 * (src/app-view/features/assistant/apply.js), in three steps:
 *
 *   1. Everything Undo can take back (tasks, lists, boards, labels, schedules, comments) is
 *      worked out against a fresh copy of the workspace and written as ONE sync.apply batch
 *      (where every permission is checked again), with its inverse kept for one Undo.
 *   2. Invitations, role changes and settings go in a second write. Undo doesn't cover them.
 *   3. Board rules and share links call their own functions, after step 1 has saved, so a rule
 *      can use a list created in the same batch.
 *
 * Each change was resolved by the server (convex/lib/assistant.ts) to ids. Things created in the
 * batch carry temporary ids ("new:t1"), mapped here to the real ids as they are created.
 */
@MainActor
final class KeniApplier {
    nonisolated static let settingsTypes: Set<String> = ["invite", "set_role", "workspace_settings", "notification_setting"]
    nonisolated static let serverTypes: Set<String> = ["automation", "share_link"]
    nonisolated static let labelTones = ["blue", "teal", "lavender", "amber", "orange", "danger", "gray"]

    typealias Doc = [String: JSONValue]

    struct Result {
        var states: [Int: (state: String, note: String?)] = [:]
        /// The inverse of step 1, for Undo (nil when nothing in step 1 was applied).
        var undoOps: [JSONValue]?
        var undoIndexes: [Int] = []
        var links: [(index: Int, url: URL)] = []
        var boards: Set<String> = []
    }

    private let client: ConvexClient
    private let wsId: String
    private let me: String
    private var tasks: [String: Doc] = [:]
    private var lists: [String: Doc] = [:]
    private var boards: [String: Doc] = [:]
    private var series: [String: Doc] = [:]
    private var invitations: [JSONValue] = []

    private var ops: [JSONValue] = []
    /// Original values of every field step 1 changes on things that already existed, for Undo.
    private var originals: [String: Doc] = [:]
    private var originalOrder: [String] = []
    private var created: [(c: String, id: String)] = []
    private var tmp: [String: String] = [:]
    private var touchedBoards: Set<String> = []

    init(client: ConvexClient, wsId: String, me: String) {
        self.client = client
        self.wsId = wsId
        self.me = me
    }

    /// A fresh copy of what the person can see in the workspace.
    private func loadSnapshot() async throws {
        let args: [String: JSONValue] = ["wsId": .string(wsId)]
        async let coreQ = client.query("app:workspaceCore", args)
        async let tasksQ = client.query("app:workspaceTasks", args)
        let core = try await coreQ
        let all = try await tasksQ
        func index(_ v: JSONValue) -> [String: Doc] {
            Dictionary(v.array.compactMap { d in d["id"].string.map { ($0, d.object) } }, uniquingKeysWith: { a, _ in a })
        }
        boards = index(core["boards"])
        lists = index(core["lists"])
        series = index(core["series"])
        tasks = index(all)
        invitations = core["invitations"].array
    }

    // MARK: - applying

    /// Applies the chosen changes of one answer. `changes` are all of the answer's changes
    /// (deps refer to their indexes); `selected` the ones the person ticked.
    func apply(_ changes: [KeniChange], selected: Set<Int>) async -> Result {
        var result = Result()
        var states: [Int: (state: String, note: String?)] = [:]
        for i in changes.indices where !selected.contains(i) { states[i] = ("dismissed", nil) }
        do {
            try await loadSnapshot()
        } catch {
            for i in selected { states[i] = ("failed", errorText(error)) }
            result.states = states
            return result
        }
        func blocked(_ c: KeniChange) -> String? {
            guard let missing = c.deps.first(where: { states[$0]?.state != "applied" }) else { return nil }
            let line = changes.indices.contains(missing) ? changes[missing].line : "an earlier change"
            return "Needs “\(line)”, which wasn’t applied."
        }
        func run(_ i: Int, _ fn: (JSONValue) -> String?) {
            if let why = blocked(changes[i]) { states[i] = ("skipped", why); return }
            if let why = fn(changes[i].raw) { states[i] = ("skipped", why) } else { states[i] = ("applied", nil) }
        }
        let order = changes.indices.filter { selected.contains($0) }

        // 1. The undoable batch: one write, one Undo.
        let stepA = order.filter { changes[$0].coversUndo }
        for i in stepA { run(i) { applyStore($0) } }
        let doneA = stepA.filter { states[$0]?.state == "applied" }
        if !doneA.isEmpty {
            do {
                try await client.apply(ops)
                result.undoOps = inverseOps()
                result.undoIndexes = doneA
            } catch {
                for i in doneA { states[i] = ("failed", errorText(error)) }
            }
        }

        // 2. Invitations, roles, settings: saved, but not part of the Undo.
        ops = []
        var prefs: [(String, Bool)] = []
        let stepB = order.filter { Self.settingsTypes.contains(changes[$0].type) }
        for i in stepB {
            run(i) { c in
                if c["type"].string == "notification_setting" {
                    guard let key = c["setting"].string else { return "It no longer fits." }
                    prefs.append((key, c["on"].bool ?? false))
                    return nil
                }
                return applySettings(c)
            }
        }
        let doneB = stepB.filter { states[$0]?.state == "applied" }
        if !doneB.isEmpty {
            do {
                if !ops.isEmpty { try await client.apply(ops) }
                for (key, on) in prefs { try await AccountStore.shared.setNotify(key, on) }
            } catch {
                for i in doneB { states[i] = ("failed", errorText(error)) }
            }
        }

        // 3. Rules and share links, once the batch above is on the server.
        for i in order where Self.serverTypes.contains(changes[i].type) {
            if let why = blocked(changes[i]) { states[i] = ("skipped", why); continue }
            switch await applyServer(changes[i].raw) {
            case .applied: states[i] = ("applied", nil)
            case .link(let url):
                states[i] = ("applied", "Link created. Copy it now: it’s shown only once.")
                result.links.append((i, url))
            case .skipped(let why): states[i] = ("skipped", why)
            case .failed(let why): states[i] = ("failed", why)
            }
        }

        result.states = states
        result.boards = touchedBoards
        return result
    }

    /// The temporary id of something created in this batch → its real id.
    private func R(_ v: JSONValue) -> String? {
        guard let s = v.string else { return nil }
        return s.hasPrefix("new:") ? tmp[s] : s
    }

    private func bind(_ temp: JSONValue, _ real: String?) {
        if let t = temp.string, let real { tmp[t] = real }
    }

    // MARK: - writes and their inverse

    private func put(_ c: String, _ id: String, _ fields: Doc) {
        let key = c + "|" + id
        if !created.contains(where: { $0.c == c && $0.id == id }) {
            let current: Doc? = {
                switch c {
                case "tasks": return tasks[id]
                case "lists": return lists[id]
                case "boards": return boards[id]
                case "series": return series[id]
                default: return nil
                }
            }()
            if let current {
                var o = originals[key] ?? [:]
                if originals[key] == nil { originalOrder.append(key) }
                for k in fields.keys where o[k] == nil { o[k] = current[k] ?? .null }
                originals[key] = o
            }
        }
        switch c {
        case "tasks": tasks[id, default: [:]].merge(fields) { $1 }
        case "lists": lists[id, default: [:]].merge(fields) { $1 }
        case "boards": boards[id, default: [:]].merge(fields) { $1 }
        case "series": series[id, default: [:]].merge(fields) { $1 }
        default: break
        }
        ops.append(ConvexClient.op(c, id, fields))
    }

    private func create(_ c: String, _ id: String, _ fields: Doc) {
        created.append((c, id))
        var doc = fields
        doc["id"] = .string(id)
        switch c {
        case "tasks": tasks[id] = doc
        case "lists": lists[id] = doc
        case "boards": boards[id] = doc
        case "series": series[id] = doc
        default: break
        }
        ops.append(ConvexClient.op(c, id, fields))
    }

    private func logAct(_ taskId: String, _ text: String) {
        ops.append(ConvexClient.op("activity", AccountStore.uid("a"), ["taskId": .string(taskId), "text": .string(text)]))
    }

    private func notify(_ userId: String, _ kind: String, _ taskId: String, _ text: String) {
        guard userId != me else { return }
        ops.append(ConvexClient.op("notifications", AccountStore.uid("n"), ["userId": .string(userId), "kind": .string(kind), "taskId": .string(taskId), "text": .string(text)]))
    }

    /// Undo for step 1: created things are removed (tasks go to Trash), changed fields go back.
    private func inverseOps() -> [JSONValue] {
        var out: [JSONValue] = []
        for (c, id) in created.reversed() where ["tasks", "lists", "boards", "series", "comments"].contains(c) {
            out.append(ConvexClient.deleteOp(c, id))
        }
        for key in originalOrder.reversed() {
            let parts = key.split(separator: "|", maxSplits: 1).map(String.init)
            if parts.count == 2, let o = originals[key] { out.append(ConvexClient.op(parts[0], parts[1], o)) }
        }
        return out
    }

    // MARK: - step 1

    private func listCount(_ listId: String) -> Int {
        tasks.values.filter { $0["listId"]?.string == listId && $0["archived"]?.bool != true }.count
    }

    private func strings(_ v: JSONValue?) -> [String] { (v ?? .null).array.compactMap(\.string) }
    private func arr(_ xs: [String]) -> JSONValue { .array(xs.map { .string($0) }) }

    private func following(_ t: Doc, _ userId: String) -> JSONValue? {
        let f = strings(t["followers"])
        return f.contains(userId) ? nil : arr(f + [userId])
    }

    /// Store edits for one change. Returns nil when applied, or why it was skipped.
    private func applyStore(_ c: JSONValue) -> String? {
        let type = c["type"].string ?? ""
        let now = JSONValue.number(Date().timeIntervalSince1970 * 1000)
        let gone = "It no longer exists."

        if type == "create_board" { return createBoard(c) }
        if type == "create" { return createTask(c) }
        if c["taskId"].isNull {
            guard let bid = R(c["boardId"]), let b = boards[bid], b["archived"]?.bool != true else { return "That board no longer exists." }
            return applyBoard(bid, b, c)
        }

        guard let tid = R(c["taskId"]), let t = tasks[tid], t["archived"]?.bool != true else { return "That task no longer exists." }
        let boardId = t["boardId"]?.string ?? ""
        let board = boards[boardId]
        touchedBoards.insert(boardId)
        switch type {
        case "move":
            let toBoardId = R(c["boardId"]) ?? boardId
            guard let toBoard = boards[toBoardId], let toId = R(c["listId"]), let to = lists[toId],
                  to["boardId"]?.string == toBoardId, to["archived"]?.bool != true else { return gone }
            if toBoardId != boardId {
                // Labels follow by name; people who can't see a private board come off it.
                let fromLabels = (board?["labels"] ?? .null).array
                let toLabels = (toBoard["labels"] ?? .null).array
                let ids = strings(t["labelIds"]).compactMap { id -> String? in
                    guard let name = fromLabels.first(where: { $0["id"].string == id })?["name"].string else { return nil }
                    return toLabels.first { ($0["name"].string ?? "").trimmingCharacters(in: .whitespaces).lowercased() == name.trimmingCharacters(in: .whitespaces).lowercased() }?["id"].string
                }
                var f: Doc = ["labelIds": arr(ids), "boardId": .string(toBoardId), "listId": .string(toId), "order": .number(Double(listCount(toId))), "parentId": .null]
                if toBoard["visibility"]?.string == "private" {
                    let members = Set(strings(toBoard["memberIds"]))
                    f["assigneeIds"] = arr(strings(t["assigneeIds"]).filter { members.contains($0) })
                }
                put("tasks", tid, f)
                touchedBoards.insert(toBoardId)
                logAct(tid, "moved this from \(board?["name"]?.string ?? "another board") to \(toBoard["name"]?.string ?? "")")
                return nil
            }
            if t["listId"]?.string == toId { return "It’s already there." }
            let fromList = t["listId"]?.string
            var f: Doc = ["order": .number(Double(listCount(toId))), "listId": .string(toId)]
            let done = t["done"]?.bool == true
            if board?["completionListId"]?.string == toId && !done { f["done"] = true; f["completedAt"] = now }
            else if board?["completionListId"]?.string == fromList && done { f["done"] = false; f["completedAt"] = .null }
            put("tasks", tid, f)
            logAct(tid, "moved this to \(to["name"]?.string ?? "")")
            return nil
        case "rename":
            let title = c["title"].string ?? ""
            put("tasks", tid, ["title": .string(title)])
            logAct(tid, "renamed this to “\(title)”")
            return nil
        case "describe":
            let cur = (t["description"]?.string ?? "").replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression)
            let add = c["description"].string ?? ""
            let append = c["mode"].string == "append"
            put("tasks", tid, ["description": .string(append ? (cur.isEmpty ? add : cur + "\n\n" + add) : add)])
            logAct(tid, append ? "added to the description" : "edited the description")
            return nil
        case "due":
            let date = c["date"].string
            put("tasks", tid, ["dueDate": .from(date), "dueTime": date == nil ? .null : .from(c["time"].string)])
            logAct(tid, date.map { "set the due date to " + Self.longDate($0) } ?? "removed the due date")
            return nil
        case "start":
            let date = c["date"].string
            put("tasks", tid, ["startDate": .from(date)])
            logAct(tid, date.map { "set the start date to " + Self.longDate($0) } ?? "removed the start date")
            return nil
        case "reminder":
            let r = c["reminder"].string ?? "none"
            if r != "none" && (t["dueDate"]?.string ?? "").isEmpty { return "It needs a due date first." }
            put("tasks", tid, ["reminder": .string(r), "remindedFor": .null])
            logAct(tid, r == "none" ? "removed the reminder" : "set a reminder")
            return nil
        case "repeat":
            let sid = t["seriesId"]?.string
            let s = sid.flatMap { series[$0] }
            if c["stop"].bool == true {
                guard let sid, s != nil else { return "It doesn’t repeat." }
                put("series", sid, ["ended": true])
                logAct(tid, "ended the recurring schedule")
                return nil
            }
            if let sid, s != nil {
                put("series", sid, ["rule": c["rule"], "ended": false])
                logAct(tid, "changed the recurring schedule for this and future occurrences")
                return nil
            }
            let id = AccountStore.uid("s")
            let occurrence = t["dueDate"]?.string ?? c["rule"]["startDate"].string ?? ""
            let checklists: [JSONValue] = (t["checklists"] ?? .null).array.map { cl in
                ["title": cl["title"], "items": .array(cl["items"].array.map { ["text": $0["text"]] })]
            }
            create("series", id, [
                "boardId": .string(boardId), "listId": t["listId"] ?? .null, "rule": c["rule"],
                "template": ["title": t["title"] ?? "", "description": t["description"] ?? "", "assigneeIds": t["assigneeIds"] ?? [],
                             "labelIds": t["labelIds"] ?? [], "priority": t["priority"] ?? "none", "checklists": .array(checklists)],
                "paused": false, "ended": false, "skipped": [], "generated": .object([occurrence: .string(tid)]),
            ])
            var f: Doc = ["seriesId": .string(id), "occurrenceDate": .string(occurrence)]
            if (t["dueDate"]?.string ?? "").isEmpty { f["dueDate"] = c["rule"]["startDate"] }
            put("tasks", tid, f)
            logAct(tid, "made this task recurring")
            return nil
        case "assign":
            guard let u = c["userId"].string else { return "It no longer fits." }
            let cur = strings(t["assigneeIds"])
            if cur.contains(u) { return "They’re already on it." }
            var f: Doc = ["assigneeIds": arr(cur + [u])]
            if let fl = following(t, u) { f["followers"] = fl }
            put("tasks", tid, f)
            notify(u, "assigned", tid, "assigned you to")
            logAct(tid, "changed the assignees")
            return nil
        case "unassign":
            guard let u = c["userId"].string else { return "It no longer fits." }
            let cur = strings(t["assigneeIds"])
            if !cur.contains(u) { return "They aren’t on it any more." }
            put("tasks", tid, ["assigneeIds": arr(cur.filter { $0 != u })])
            logAct(tid, "changed the assignees")
            return nil
        case "follow":
            guard let u = c["userId"].string else { return "It no longer fits." }
            if let fl = following(t, u) { put("tasks", tid, ["followers": fl]) }
            return nil
        case "unfollow":
            guard let u = c["userId"].string else { return "It no longer fits." }
            put("tasks", tid, ["followers": arr(strings(t["followers"]).filter { $0 != u })])
            return nil
        case "label", "unlabel":
            guard let lid = R(c["labelId"]), let label = (board?["labels"] ?? .null).array.first(where: { $0["id"].string == lid }) else { return "That label no longer exists." }
            let cur = strings(t["labelIds"])
            let next = type == "label" ? (cur.contains(lid) ? cur : cur + [lid]) : cur.filter { $0 != lid }
            put("tasks", tid, ["labelIds": arr(next)])
            logAct(tid, (type == "label" ? "added the label " : "removed the label ") + (label["name"].string ?? ""))
            return nil
        case "priority":
            let p = c["priority"].string ?? "none"
            put("tasks", tid, ["priority": .string(p)])
            logAct(tid, "set priority to " + p)
            return nil
        case "complete", "reopen":
            let target = type == "complete"
            if (t["done"]?.bool == true) == target { return target ? "It’s already done." : "It’s already open." }
            var f: Doc = ["done": .bool(target), "completedAt": target ? now : .null]
            if target, let cl = board?["completionListId"]?.string, lists[cl] != nil, t["listId"]?.string != cl {
                f["order"] = .number(Double(listCount(cl)))
                f["listId"] = .string(cl)
            }
            put("tasks", tid, f)
            logAct(tid, target ? "marked this complete" : "reopened this task")
            return nil
        case "comment":
            guard let body = c["body"].string, !body.isEmpty else { return "It no longer fits." }
            let cid = AccountStore.uid("c")
            created.append(("comments", cid))
            ops.append(ConvexClient.op("comments", cid, ["taskId": .string(tid), "body": .string(body)]))
            var t2 = t
            if let fl = following(t, me) { put("tasks", tid, ["followers": fl]); t2["followers"] = fl }
            for id in strings(t2["followers"]) where id != me { notify(id, "comment", tid, "commented on") }
            return nil
        case "checklist":
            let texts = c["items"].array.compactMap(\.string)
            let itemIds = c["itemIds"].array
            var items: [JSONValue] = []
            for (i, text) in texts.enumerated() {
                let id = AccountStore.uid("ci")
                if itemIds.indices.contains(i) { bind(itemIds[i], id) }
                items.append(["id": .string(id), "text": .string(text), "done": false])
            }
            var lists = (t["checklists"] ?? .null).array
            if c["newChecklist"].bool == true {
                let id = AccountStore.uid("cl")
                bind(c["checklistId"], id)
                let title = c["checklistTitle"].string ?? "Checklist \(lists.count + 1)"
                lists.append(["id": .string(id), "title": .string(title), "items": .array(items)])
                put("tasks", tid, ["checklists": .array(lists)])
                logAct(tid, "added a checklist")
            } else {
                guard let clId = R(c["checklistId"]), let i = lists.firstIndex(where: { $0["id"].string == clId }) else { return "That checklist no longer exists." }
                var cl = lists[i].object
                cl["items"] = .array((cl["items"] ?? .null).array + items)
                lists[i] = .object(cl)
                put("tasks", tid, ["checklists": .array(lists)])
                logAct(tid, "added \(items.count) " + (items.count == 1 ? "checklist item" : "checklist items"))
            }
            return nil
        case "check", "uncheck":
            var lists = (t["checklists"] ?? .null).array
            guard let clId = R(c["checklistId"]), let ci = lists.firstIndex(where: { $0["id"].string == clId }),
                  let itemId = R(c["itemId"]) else { return "That checklist item no longer exists." }
            var cl = lists[ci].object
            var items = (cl["items"] ?? .null).array
            guard let ii = items.firstIndex(where: { $0["id"].string == itemId }) else { return "That checklist item no longer exists." }
            let done = c["done"].bool ?? (type == "check")
            var item = items[ii].object
            item["done"] = .bool(done)
            items[ii] = .object(item)
            cl["items"] = .array(items)
            lists[ci] = .object(cl)
            put("tasks", tid, ["checklists": .array(lists)])
            logAct(tid, (done ? "checked “" : "unchecked “") + (item["text"]?.string ?? "") + "”")
            return nil
        case "block", "unblock":
            guard let oid = R(c["blockerId"]), let other = tasks[oid] else { return "The other task no longer exists." }
            let cur = strings(t["blockedBy"])
            let next = type == "block" ? (cur.contains(oid) ? cur : cur + [oid]) : cur.filter { $0 != oid }
            put("tasks", tid, ["blockedBy": arr(next)])
            let name = other["key"]?.string ?? other["title"]?.string ?? ""
            logAct(tid, type == "block" ? "marked this blocked by " + name : "removed blocker " + name)
            return nil
        case "estimate":
            let m = c["minutes"].double
            put("tasks", tid, ["estimate": m.flatMap { $0 > 0 ? .number($0) : nil } ?? .null])
            logAct(tid, (m ?? 0) > 0 ? "estimated " + Self.mins(m ?? 0) : "cleared the estimate")
            return nil
        case "log_time":
            let m = c["minutes"].double ?? 0
            let log: JSONValue = ["id": .string(AccountStore.uid("tl")), "userId": .string(me), "minutes": .number(m), "at": now]
            put("tasks", tid, ["timeLogs": .array((t["timeLogs"] ?? .null).array + [log])])
            logAct(tid, "logged " + Self.mins(m))
            return nil
        case "field":
            guard let fid = c["fieldId"].string, let fd = (board?["fields"] ?? .null).array.first(where: { $0["id"].string == fid }) else { return "That field no longer exists." }
            var custom = (t["custom"] ?? .null).object
            custom[fid] = c["value"]
            put("tasks", tid, ["custom": .object(custom)])
            let empty = c["value"].isNull || c["value"].string == ""
            logAct(tid, "set " + (fd["name"].string ?? "a field") + (empty ? " to empty" : ""))
            return nil
        case "archive_task":
            put("tasks", tid, ["archived": true])
            logAct(tid, "archived this task")
            return nil
        default:
            return "It no longer fits."
        }
    }

    private func createTask(_ c: JSONValue) -> String? {
        guard let bid = R(c["boardId"]), let board = boards[bid], let lid = R(c["listId"]), let list = lists[lid],
              list["boardId"]?.string == bid, list["archived"]?.bool != true, let title = c["title"].string, !title.isEmpty
        else { return "Its board or list no longer exists." }
        var parentId: String?
        if !c["parentId"].isNull {
            parentId = R(c["parentId"])
            if parentId.flatMap({ tasks[$0] }) == nil { return "The parent task no longer exists." }
        }
        let boardLabels = Set((board["labels"] ?? .null).array.compactMap { $0["id"].string })
        let labelIds = c["labelIds"].array.map { R($0) }
        if labelIds.contains(where: { $0 == nil || !boardLabels.contains($0!) }) { return "One of its labels no longer exists." }
        var assignees = c["userIds"].array.compactMap(\.string)
        if assignees.isEmpty, let u = c["userId"].string { assignees = [u] }
        var seen = Set<String>()
        assignees = assignees.filter { seen.insert($0).inserted }
        let date = c["date"].string
        let done = board["completionListId"]?.string == lid
        let id = AccountStore.uid("t")
        create("tasks", id, [
            "boardId": .string(bid), "listId": .string(lid), "order": .number(Double(listCount(lid))), "title": .string(title),
            "description": .string(c["description"].string ?? ""), "assigneeIds": arr(assignees), "priority": .string(c["priority"].string ?? "none"),
            "labelIds": arr(labelIds.compactMap { $0 }), "startDate": .from(c["startDate"].string), "dueDate": .from(date),
            "dueTime": date == nil ? .null : .from(c["time"].string), "done": .bool(done),
            "completedAt": done ? .number(Date().timeIntervalSince1970 * 1000) : .null,
            "checklists": [], "followers": arr([me] + assignees.filter { $0 != me }), "parentId": .from(parentId), "archived": false,
        ])
        touchedBoards.insert(bid)
        logAct(id, "created this with Keni AI")
        if let parentId { logAct(parentId, "added subtask \"\(title)\"") }
        for u in assignees { notify(u, "assigned", id, "assigned you to") }
        bind(c["newId"], id)
        return nil
    }

    private func createBoard(_ c: JSONValue) -> String? {
        guard let name = c["name"].string, !name.isEmpty else { return "It no longer fits." }
        let tpl = BoardAdmin.templates.first { $0.id == c["template"].string }
        let listNames = tpl?.lists ?? ["To do", "In progress", "Done"]
        let id = AccountStore.uid("b")
        let listIds = listNames.map { _ in AccountStore.uid("l") }
        let labels: [JSONValue] = (tpl?.labels ?? []).map { ["id": .string(AccountStore.uid("lb")), "name": .string($0.0), "tone": .string($0.1)] }
        // The colour is picked by the server (no repeats in the workspace until all are used).
        create("boards", id, [
            "wsId": .string(wsId), "name": .string(name), "description": .string(c["description"].string ?? ""),
            "visibility": .string(c["visibility"].string == "private" ? "private" : "workspace"), "memberIds": arr([me]),
            "icon": .string(c["icon"].string ?? tpl?.icon ?? "columns-3"), "labels": .array(labels), "listOrder": arr(listIds),
            "completionListId": .from(listIds.last),
        ])
        for (i, lid) in listIds.enumerated() {
            create("lists", lid, ["boardId": .string(id), "name": .string(listNames[i]), "order": .number(Double(i))])
        }
        for (li, title) in tpl?.tasks ?? [] {
            let lid = listIds[min(li, listIds.count - 1)]
            let tid = AccountStore.uid("t")
            create("tasks", tid, [
                "boardId": .string(id), "listId": .string(lid), "order": .number(Double(listCount(lid))), "title": .string(title),
                "description": "", "assigneeIds": [], "priority": "none", "labelIds": [], "done": false, "checklists": [],
                "followers": arr([me]), "archived": false,
            ])
            logAct(tid, "created this task")
        }
        bind(c["newId"], id)
        for (i, t) in c["listIds"].array.enumerated() where listIds.indices.contains(i) { bind(t, listIds[i]) }
        for (i, t) in c["labelIds"].array.enumerated() where labels.indices.contains(i) { bind(t, labels[i]["id"].string) }
        touchedBoards.insert(id)
        return nil
    }

    private func applyBoard(_ bid: String, _ b: Doc, _ c: JSONValue) -> String? {
        var lid: String?
        if !c["listId"].isNull {
            lid = R(c["listId"])
            let list = lid.flatMap { lists[$0] }
            if list == nil || list?["boardId"]?.string != bid || list?["archived"]?.bool == true { return "That list no longer exists." }
        }
        touchedBoards.insert(bid)
        let order = strings(b["listOrder"])
        switch c["type"].string ?? "" {
        case "rename_board": put("boards", bid, ["name": c["name"]])
        case "describe_board": put("boards", bid, ["description": .string(c["description"].string ?? "")])
        case "board_icon": put("boards", bid, ["icon": c["icon"]])
        case "board_visibility":
            var f: Doc = ["visibility": .string(c["visibility"].string == "private" ? "private" : "workspace")]
            let members = strings(b["memberIds"])
            if c["addMe"].bool == true && !members.contains(me) { f["memberIds"] = arr(members + [me]) }
            put("boards", bid, f)
        case "archive_board": put("boards", bid, ["archived": true])
        case "create_list":
            let id = AccountStore.uid("l")
            create("lists", id, ["boardId": .string(bid), "name": c["name"], "order": .number(Double(order.count))])
            var next = order
            let pos = c["position"].int.map { max(0, min(next.count, $0 - 1)) } ?? next.count
            next.insert(id, at: pos)
            put("boards", bid, ["listOrder": arr(next)])
            bind(c["newId"], id)
        case "rename_list":
            guard let lid else { return "That list no longer exists." }
            put("lists", lid, ["name": c["name"]])
        case "reorder_list":
            guard let lid else { return "That list no longer exists." }
            var next = order.filter { $0 != lid }
            next.insert(lid, at: max(0, min(next.count, (c["position"].int ?? 1) - 1)))
            put("boards", bid, ["listOrder": arr(next)])
            for (i, id) in next.enumerated() where lists[id]?["order"]?.double != Double(i) { put("lists", id, ["order": .number(Double(i))]) }
        case "wip_limit":
            guard let lid else { return "That list no longer exists." }
            let limit = c["limit"].double ?? 0
            put("lists", lid, ["wipLimit": limit > 0 ? .number(limit) : .null])
        case "archive_list":
            guard let lid else { return "That list no longer exists." }
            if order.count <= 1 { return "A board needs at least one list." }
            put("lists", lid, ["archived": true])
            put("boards", bid, ["listOrder": arr(order.filter { $0 != lid })])
            for (tid, t) in tasks where t["listId"]?.string == lid && t["archived"]?.bool != true {
                put("tasks", tid, ["archived": true, "archivedWithList": .string(lid)])
            }
        case "create_label":
            let labels = (b["labels"] ?? .null).array
            let id = AccountStore.uid("lb")
            let tone = c["tone"].string ?? Self.labelTones[labels.count % Self.labelTones.count]
            put("boards", bid, ["labels": .array(labels + [["id": .string(id), "name": c["name"], "tone": .string(tone)]])])
            bind(c["newId"], id)
        case "rename_label":
            var labels = (b["labels"] ?? .null).array
            guard let target = R(c["labelId"]), let i = labels.firstIndex(where: { $0["id"].string == target }) else { return "That label no longer exists." }
            var l = labels[i].object
            l["name"] = c["name"]
            labels[i] = .object(l)
            put("boards", bid, ["labels": .array(labels)])
        default:
            return "It no longer fits."
        }
        return nil
    }

    // MARK: - step 2

    private func applySettings(_ c: JSONValue) -> String? {
        let account = AccountStore.shared
        guard let ws = account.workspace else { return "The workspace isn’t loaded." }
        switch c["type"].string ?? "" {
        case "invite":
            guard let email = c["email"].string else { return "It no longer fits." }
            var boardId: String?
            if !c["boardId"].isNull {
                boardId = R(c["boardId"])
                if boardId.flatMap({ boards[$0] }) == nil { return "That board no longer exists." }
            }
            if invitations.contains(where: { $0["email"].string == email && $0["status"].string == "pending" && $0["boardId"].string == boardId }) {
                return "They’re already invited."
            }
            ops.append(ConvexClient.op("invitations", AccountStore.uid("inv"), [
                "wsId": .string(ws.id), "email": .string(email), "role": c["role"], "boardId": .from(boardId),
            ]))
            return nil
        case "set_role":
            guard let u = c["userId"].string, (ws.memberIds ?? []).contains(u) else { return "They’re no longer in the workspace." }
            if ws.roles?[u] == "owner" { return "The owner’s role can’t change." }
            ops.append(ConvexClient.op("members", "\(ws.id):\(u)", ["role": c["role"]]))
            return nil
        case "workspace_settings":
            var f: Doc = [:]
            for k in ["name", "timezone", "defaultVisibility"] {
                if let v = c["settings"][k].string, !v.isEmpty { f[k] = .string(v) }
            }
            if f.isEmpty { return "It no longer fits." }
            ops.append(ConvexClient.op("workspaces", ws.id, f))
            return nil
        default:
            return "It no longer fits."
        }
    }

    // MARK: - step 3

    private enum ServerResult {
        case applied, link(URL), skipped(String), failed(String)
    }

    private func applyServer(_ c: JSONValue) async -> ServerResult {
        guard let bid = R(c["boardId"]), boards[bid] != nil else { return .skipped("That board no longer exists.") }
        do {
            if c["type"].string == "share_link" {
                let days: JSONValue = c["expiresInDays"].int.map { .number(Double($0)) } ?? .null
                let r = try await client.mutation("share:create", ["boardId": .string(bid), "expiresInDays": days, "showPeople": .bool(c["showPeople"].bool ?? false)])
                guard let token = r["token"].string else { return .failed("The server said no.") }
                return .link(AppState.shared.server.appURL(path: "/s/" + token))
            }
            if c["toggleOnly"].bool == true {
                guard let rule = c["ruleId"].string else { return .skipped("That rule no longer exists.") }
                try await client.mutation("automations:setEnabled", ["id": .string(rule), "enabled": .bool(c["enabled"].bool ?? false)])
                return .applied
            }
            // Lists and labels the rule uses may have been created a moment ago.
            func ids(_ v: JSONValue) -> JSONValue? {
                var o = v.object
                for k in ["listId", "labelId"] where o[k] != nil && o[k] != .null {
                    guard let real = R(o[k]!) else { return nil }
                    o[k] = .string(real)
                }
                return .object(o)
            }
            guard let trigger = ids(c["trigger"].isNull ? [:] : c["trigger"]) else { return .skipped("A list or label it uses wasn’t applied.") }
            var actions: [JSONValue] = []
            for a in c["actions"].array {
                guard let m = ids(a) else { return .skipped("A list or label it uses wasn’t applied.") }
                actions.append(m)
            }
            var args: [String: JSONValue] = [
                "boardId": .string(bid), "name": .string(c["name"].string ?? ""), "enabled": .bool(c["enabled"].bool != false),
                "trigger": trigger, "actions": .array(actions),
            ]
            if let rule = c["ruleId"].string { args["id"] = .string(rule) }
            try await client.mutation("automations:save", args)
            return .applied
        } catch {
            return .failed(errorText(error))
        }
    }

    // MARK: - text

    static func mins(_ m: Double) -> String {
        let m = m.rounded().safeInt ?? 0
        if m == 0 { return "0m" }
        let h = m / 60, r = m % 60
        return (h > 0 ? "\(h)h" : "") + (h > 0 && r > 0 ? " " : "") + (r > 0 ? "\(r)m" : "")
    }

    /// "2026-10-23" → "Friday, October 23" (like the web app's fmtLong).
    static func longDate(_ iso: String) -> String {
        guard let d = isoDay.date(from: iso) else { return iso }
        return longDay.string(from: d)
    }

    // Built once: a DateFormatter is costly to make, and is safe to share for reading.
    private static let isoDay: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let longDay: DateFormatter = {
        let f = DateFormatter()
        f.timeZone = TimeZone(identifier: "UTC")
        f.locale = Locale(identifier: "en_US")
        f.dateFormat = "EEEE, MMMM d"
        return f
    }()
}
