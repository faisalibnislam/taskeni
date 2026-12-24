import Foundation
import TaskeniKit

/// Taskeni's own export format (src/shared/exportFormat.ts, src/app-view/importers/taskeni.js):
/// reading a file back as new boards, and writing one from this device's copy (the demo).
enum BoardTaskeniFile {
    static let format = "taskeni-export"

    static func isExport(_ json: JSONValue) -> Bool { json["format"].string == format && json["version"].double != nil }

    /// The older "Download a copy": a whole store dump keyed by id.
    private static func isStoreDump(_ json: JSONValue) -> Bool {
        guard !isExport(json) else { return false }
        return ["boards", "tasks", "lists"].allSatisfy { if case .object = json[$0] { true } else { false } }
    }

    static func isFile(_ json: JSONValue) -> Bool { isExport(json) || isStoreDump(json) }

    /// Replaces old ids (values and keys) with new ones, deeply.
    static func remap(_ v: JSONValue, _ ids: [String: String]) -> JSONValue {
        switch v {
        case .string(let s): .string(ids[s] ?? s)
        case .array(let a): .array(a.map { remap($0, ids) })
        case .object(let o): .object(Dictionary(o.map { (ids[$0.key] ?? $0.key, remap($0.value, ids)) }, uniquingKeysWith: { _, b in b }))
        default: v
        }
    }

    static func map(_ json: JSONValue, ws: String, me: String, members: [Doc], today: String, keepFiles: Bool, pro: Bool,
                    boardIds: [String]? = nil, nameSuffix: String = "", now: Double = Clock.nowMs) throws -> BoardImportPlan {
        var src = json.object
        if isExport(json) {
            if (json["version"].double ?? 1) > 1 { throw BoardImportError("This file comes from a newer version of Taskeni. Update the app, then import it again.") }
        } else if isStoreDump(json) {
            let values = { (k: String) in JSONValue.docs(json[k].object.sorted { $0.key < $1.key }.map(\.value.object).filter { !$0.isEmpty }) }
            let tasks = values("tasks")
            src = ["boards": values("boards"), "lists": values("lists"), "tasks": tasks, "series": values("series"), "placements": values("placements"), "people": values("users"),
                   "comments": .docs(tasks.array.map(\.object).flatMap { t in t.docs("comments").map { var c = $0; c["taskId"] = t["id"]; if c.string("body").isEmpty { c["body"] = c["text"] ?? "" }; return c } })]
        } else { throw BoardImportError("This file isn't a Taskeni export. Use a file made with Export workspace (JSON) or Export board (JSON).") }

        let only = boardIds.map(Set.init)
        let srcBoards = src.docs("boards").filter { !$0.id.isEmpty && (only?.contains($0.id) ?? true) }
        if srcBoards.isEmpty { throw BoardImportError(only == nil ? "This file has no boards to import." : "That board isn’t in this file.") }

        // People: the same id, then email, then exact (unique) name.
        let norm = { (s: String?) in (s ?? "").trimmingCharacters(in: .whitespaces).lowercased() }
        let people = src.docs("people")
        var person = Dictionary(members.map { ($0.id, $0.id) }, uniquingKeysWith: { a, _ in a })
        for p in people where person[p.id] == nil {
            let named = members.filter { !norm(p.str("name")).isEmpty && norm($0.str("name")) == norm(p.str("name")) }
            if let hit = members.first(where: { !norm(p.str("email")).isEmpty && norm($0.str("email")) == norm(p.str("email")) }) ?? (named.count == 1 ? named[0] : nil) { person[p.id] = hit.id }
        }
        let personName = Dictionary(people.map { ($0.id, $0.string("name")) }, uniquingKeysWith: { a, _ in a })
        let mapPeople = { (ids: [String]) -> [String] in var out: [String] = []; for i in ids { if let p = person[i], !out.contains(p) { out.append(p) } }; return out }
        var unmatched = Set<String>()

        var ids: [String: String] = [:]
        var skipped = (votes: 0, files: 0, formulas: 0, placements: 0), stats = (comments: 0, files: 0)
        let inFile = Set(srcBoards.map(\.id))
        let listsByBoard = Dictionary(grouping: src.docs("lists")) { $0.string("boardId") }
        var out = BoardImportPlan(activityText: "imported this from a Taskeni export")
        var pairs: [(new: Doc, old: Doc)] = []
        for sb in srcBoards {
            let boardId = UID.make("b"), order = sb.strings("listOrder")
            let lists = (listsByBoard[sb.id] ?? []).sorted { a, b in
                let x = order.firstIndex(of: a.id) ?? Int.max, y = order.firstIndex(of: b.id) ?? Int.max
                return x == y ? (a.num("order") ?? 0) < (b.num("order") ?? 0) : x < y
            }
            ids[sb.id] = boardId
            if lists.isEmpty { continue }
            for l in lists { ids[l.id] = UID.make("l") }
            let labels = sb.docs("labels").filter { !$0.id.isEmpty }.map { l -> Doc in
                let id = UID.make("lb"); ids[l.id] = id
                return ["id": .string(id), "name": .string(l.string("name")), "tone": .string(l.string("tone", "gray"))]
            }
            let fields = sb.docs("fields").filter { !$0.id.isEmpty }.compactMap { f -> Doc? in
                if f.str("type") == "formula" && !pro { skipped.formulas += 1; return nil }
                var f = f; let id = UID.make("cf"); ids[f.id] = id; f["id"] = .string(id)
                return f
            }
            var totals: JSONValue = sb["listTotals"] ?? .null
            if let source = totals["source"].string, source.hasPrefix("field:") {
                if let nf = ids[String(source.dropFirst(6))] { var o = totals.object; o["source"] = .string("field:" + nf); totals = .object(o) } else { totals = .null }
            }
            for (i, l) in lists.enumerated() {
                out.lists.append(["id": .string(ids[l.id] ?? ""), "boardId": .string(boardId), "name": .string(l.string("name", "Untitled list")), "order": .num(i),
                                  "archived": .bool(l.bool("archived")), "wipLimit": l.num("wipLimit").map(JSONValue.num) ?? .null, "staleDays": l.num("staleDays").map(JSONValue.num) ?? .null])
            }
            let listOrder = lists.compactMap { ids[$0.id] }
            for id in sb.strings("memberIds") where person[id] == nil { unmatched.insert(id) }
            var b: Doc = [
                "id": .string(boardId), "wsId": .string(ws), "name": .string(sb.string("name", "Imported board") + nameSuffix), "description": .string(sb.string("description")),
                "visibility": sb.str("visibility") == "private" ? "private" : "workspace", "creatorId": .string(me),
                "memberIds": .strings([me] + mapPeople(sb.strings("memberIds")).filter { $0 != me }), "archived": .bool(sb.bool("archived")), "labels": .docs(labels),
                "completionListId": .string(sb.str("completionListId").flatMap { ids[$0] } ?? listOrder.last ?? ""), "listOrder": .strings(listOrder),
                "fields": .docs(fields), "listTotals": totals, "createdAt": .num(now),
            ]
            for k in ["icon", "color", "guide"] { if let v = sb.str(k), !v.isEmpty { b[k] = .string(v) } }
            if sb.bool("votes") { b["votes"] = true }
            pairs.append((b, sb))
        }
        if pairs.isEmpty { throw BoardImportError("The boards in this file have no lists, so there is nothing to import.") }

        // Ids first, so references can point forward.
        let srcTasks = src.docs("tasks").filter { !$0.id.isEmpty && ids[$0.string("boardId")] != nil && ids[$0.string("listId")] != nil }
        for t in srcTasks { ids[t.id] = UID.make("t") }
        for s in src.docs("series") where !s.id.isEmpty && ids[s.string("boardId")] != nil { ids[s.id] = UID.make("sr") }
        out.boards = pairs.map { b, sb in
            var b = b
            let fresh = { (k: String, prefix: String) -> JSONValue in
                .docs(remap(sb[k] ?? .array([]), ids).array.map { var o = $0.object; o["id"] = .string(UID.make(prefix)); return o })
            }
            b["savedFilters"] = fresh("savedFilters", "sf")
            b["templates"] = fresh("templates", "tp")
            return b
        }
        let fieldIds = Set(out.boards.flatMap { $0.docs("fields").map(\.id) })
        let commentsByTask = Dictionary(grouping: src.docs("comments")) { $0.string("taskId") }
        let day = { (ms: Double) in Date(timeIntervalSince1970: ms / 1000).formatted(.iso8601.year().month().day()) }
        for t in srcTasks {
            guard let id = ids[t.id] else { continue }
            let checklists: [Doc] = t.docs("checklists").map { c in
                ["id": .string(UID.make("cl")), "title": .string(c.string("title", "Checklist")),
                 "items": .docs(c.docs("items").map { ["id": .string(UID.make("ci")), "text": .string($0.string("text")), "done": .bool($0.bool("done"))] })]
            }
            var files: [Doc] = []
            if keepFiles {
                // The copy points at the original's attachment; the server finds the file there.
                files = t.docs("attachments").filter { !$0.id.isEmpty }.map { a in
                    let nid = UID.make("at"); ids[a.id] = nid
                    return ["id": .string(nid), "name": .string(a.string("name", "file")), "mime": a["mime"] ?? .null, "size": a["size"] ?? .null,
                            "from": ["taskId": .string(t.id), "attachmentId": .string(a.id)], "uploaderId": .string(a.str("uploaderId").flatMap { person[$0] } ?? me),
                            "uploadedAt": a["uploadedAt"] ?? .null, "url": a["url"] ?? .null]
                }
                stats.files += files.count
            }
            skipped.files += t.docs("attachments").count - files.count
            if (t.doc("votes").int("team") ?? 0) + (t.doc("votes").int("visitors") ?? 0) > 0 { skipped.votes += 1 }
            var custom: Doc = [:]
            for (k, v) in t.doc("custom") { if let nk = ids[k], fieldIds.contains(nk) { custom[nk] = v } }
            // Comments are added by whoever imports; the author and date lead the text.
            let comments: [Doc] = (commentsByTask[t.id] ?? []).sorted { ($0.num("createdAt") ?? 0) < ($1.num("createdAt") ?? 0) }.map { c in
                stats.comments += 1
                var pin = c["pin"] ?? .null
                if let a = pin["attachmentId"].string.flatMap({ ids[$0] }) { var o = pin.object; o["attachmentId"] = .string(a); pin = .object(o) } else { pin = .null }
                let who = personName[c.string("authorId")] ?? "Someone", when = c.num("createdAt").map { " · " + day($0) } ?? ""
                return ["id": .string(UID.make("c")), "authorId": .string(me), "body": .string("**\(who)**\(when)\n\n" + c.string("body")), "createdAt": .num(now),
                        "editedAt": .null, "reactions": .object([:]), "pin": pin]
            }
            if !comments.isEmpty { out.comments[id] = comments }
            for x in t.strings("assigneeIds") where person[x] == nil { unmatched.insert(x) }
            let ref = { (k: String) -> JSONValue in .from(t.str(k).flatMap { ids[$0] }) }
            let done = t.bool("done"), snooze = t.string("snoozedUntil")
            out.tasks.append([
                "id": .string(id), "boardId": .string(ids[t.string("boardId")] ?? ""), "listId": .string(ids[t.string("listId")] ?? ""), "order": .num(t.num("order") ?? 0),
                "title": .string(t.string("title", "Untitled task")), "description": .string(t.string("description")), "assigneeIds": .strings(mapPeople(t.strings("assigneeIds"))),
                "priority": .string(t.string("priority", "none")), "labelIds": .strings(t.strings("labelIds").compactMap { ids[$0] }),
                "startDate": t["startDate"] ?? .null, "dueDate": t["dueDate"] ?? .null, "dueTime": t["dueTime"] ?? .null,
                "done": .bool(done), "completedAt": done ? .num(t.num("completedAt") ?? now) : .null, "checklists": .docs(checklists), "attachments": .docs(files),
                "coverAttachmentId": ref("coverAttachmentId"), "seriesId": ref("seriesId"), "occurrenceDate": t["occurrenceDate"] ?? .null,
                "followers": .strings([me] + mapPeople(t.strings("followers")).filter { $0 != me }), "archived": .bool(t.bool("archived")), "archivedWithList": ref("archivedWithList"),
                "createdAt": .num(now), "createdBy": .string(me), "updatedAt": .num(now), "estimate": t.num("estimate").map(JSONValue.num) ?? .null,
                "timeLogs": .docs(t.docs("timeLogs").map { var l = $0; if let u = l.str("userId"), let p = person[u] { l["userId"] = .string(p) }; return l }), "timer": .null,
                "parentId": ref("parentId"), "custom": .object(custom), "blockedBy": .strings(t.strings("blockedBy").compactMap { ids[$0] }), "reminder": t["reminder"] ?? .null,
                "snoozedUntil": snooze > today && BoardCal.isISODate(snooze) && snooze <= T.addDays(today, 732) ? .string(snooze) : .null,
            ])
        }
        for s in src.docs("series") {
            guard let id = ids[s.id], let board = ids[s.string("boardId")] else { continue }
            var made: Doc = [:]
            for (d, tid) in s.doc("generated") { if let n = tid.string.flatMap({ ids[$0] }) { made[d] = .string(n) } }
            out.series.append(["id": .string(id), "boardId": .string(board), "listId": .from(s.str("listId").flatMap { ids[$0] }), "rule": s["rule"] ?? .null,
                               "template": remap(s["template"] ?? .null, ids), "paused": .bool(s.bool("paused")), "ended": .bool(s.bool("ended")),
                               "skipped": .strings(s.strings("skipped")), "generated": .object(made), "createdAt": .num(now), "createdBy": .string(me)])
        }
        // Tasks that also show on another board, when both come in (Pro).
        let home = Dictionary(out.tasks.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var placed = Set<String>()
        for p in src.docs("placements") where inFile.contains(p.string("boardId")) {
            guard pro, let tid = ids[p.string("taskId")], let bid = ids[p.string("boardId")], let lid = ids[p.string("listId")], let t = home[tid],
                  t.str("boardId") != bid, t.str("parentId") == nil, placed.insert(tid + "|" + bid).inserted else { skipped.placements += 1; continue }
            out.placements.append(["id": .string(UID.make("pl")), "taskId": .string(tid), "boardId": .string(bid), "listId": .string(lid), "order": .num(p.num("order") ?? 0),
                                   "createdBy": .string(me), "createdAt": .num(now), "listEnteredAt": .num(now)])
        }

        var text = "Adds " + (out.boards.count == 1 ? "“\(out.boards[0].string("name"))”" : boardPlural(out.boards.count, "board")) + " as new: "
            + boardPlural(out.lists.count, "list") + ", " + boardPlural(out.tasks.count, "task")
        if stats.comments > 0 { text += ", " + boardPlural(stats.comments, "comment") }
        if stats.files > 0 { text += ", " + boardPlural(stats.files, "file") }
        text += ". Nothing already in the workspace changes."
        let automations = src.docs("automations").count { inFile.contains($0.string("boardId")) }, forms = src.docs("forms").count { inFile.contains($0.string("boardId")) }
        var left: [String] = []
        if skipped.files > 0 { left.append(boardPlural(skipped.files, "file") + (keepFiles ? " no longer stored" : " (download them from the links in the file)")) }
        if skipped.votes > 0 { left.append("votes on " + boardPlural(skipped.votes, "task")) }
        if automations > 0 { left.append(boardPlural(automations, "automation")) }
        if forms > 0 { left.append(boardPlural(forms, "request form")) }
        if skipped.placements > 0 { left.append(boardPlural(skipped.placements, "task") + " shown on another board") }
        if skipped.formulas > 0 { left.append(boardPlural(skipped.formulas, "formula field") + " (Pro)") }
        if !unmatched.isEmpty { left.append(boardPlural(unmatched.count, "person", "people") + " who aren’t in this workspace") }
        if !left.isEmpty { text += " Not copied: " + left.joined(separator: ", ") + "." }
        if stats.comments > 0 { text += " Comments are added by you, with the original author and date on top." }
        out.summary = text
        return out
    }

    // MARK: writing one from this device's copy (the demo has no server to ask)

    private static func without(_ d: Doc, _ keys: [String]) -> Doc { d.filter { !keys.contains($0.key) } }
    private static func only(_ d: Doc, _ keys: [String]) -> Doc { d.filter { keys.contains($0.key) } }

    static func export(_ s: AppState, board id: String, now: Date = Date()) -> JSONValue {
        guard let b = s.boards[id], let ws = s.workspace else { return .null }
        let taskDrop = ["settledAt", "idleFiredFor", "overdueFiredFor", "remindedFor", "deletedAt", "deletedBy", "timer", "comments", "activity"]
        let fields = b.docs("fields"), hasFormula = fields.contains { $0.str("type") == "formula" }
        let tasks = s.tasks.values.filter { $0.str("boardId") == id }.sorted { (s.taskOrder[$0.id] ?? 0) < (s.taskOrder[$1.id] ?? 0) }.map { t -> Doc in
            var o = without(t, taskDrop)
            o["attachments"] = .docs(t.docs("attachments").map { only($0, ["id", "name", "mime", "size", "uploaderId", "uploadedAt", "url"]) })
            if hasFormula { o["formulas"] = .object(BoardFormula.compute(t.doc("custom"), fields).mapValues(JSONValue.num)) }
            if b.bool("votes") { o["votes"] = ["team": .num(s.votes[t.id]?.strings("ids").count ?? 0), "visitors": .num(s.votes[t.id]?.num("pub") ?? 0)] }
            return o
        }
        let ids = Set(tasks.map(\.id)), lists = s.lists.values.filter { $0.str("boardId") == id }.sorted { ($0.num("order") ?? 0) < ($1.num("order") ?? 0) }
        let comments = tasks.flatMap { t in (s.comments[t.id] ?? []).map { c -> Doc in var c = c; c["taskId"] = .string(t.id); c["boardId"] = .string(id); return c } }
        let roles = ws.doc("roles")
        return .object([
            "format": .string(format), "version": 1, "exportedAt": .string(now.formatted(.iso8601)), "scope": "board",
            "workspace": .object(only(ws, ["id", "name", "icon", "timezone", "defaultVisibility", "plan"])),
            "people": .docs(ws.strings("memberIds").compactMap { uid in s.users[uid].map { var p = only($0, ["id", "name", "email"]); p["role"] = roles[uid] ?? .null; return p } }),
            "boards": .docs([without(b, ["inboundToken", "starred"])]), "lists": .docs(lists), "tasks": .docs(tasks), "comments": .docs(comments),
            "series": .docs(s.series.values.filter { $0.str("boardId") == id }), "automations": .array([]), "forms": .array([]),
            "placements": .docs(s.placements.values.filter { $0.str("boardId") == id }.map { p in
                var o = only(p, ["id", "taskId", "boardId", "listId", "order", "createdAt"])
                if !ids.contains(p.string("taskId")), let t = s.tasks[p.string("taskId")] { o["task"] = .object(only(t, ["key", "title"])) }
                return o
            }),
            "counts": ["boards": 1, "lists": .num(lists.count), "tasks": .num(tasks.count), "comments": .num(comments.count), "attachments": .num(tasks.reduce(0) { $0 + $1.docs("attachments").count })],
        ])
    }

    /// "Website refresh 2026-11-05.json", safe on every file system.
    static func fileName(_ name: String, _ day: String, ext: String) -> String {
        let safe = name.replacing(/[\\\/:*?"<>|]+/, with: "-").trimmingCharacters(in: .whitespaces)
        return (safe.isEmpty ? "taskeni" : safe) + " " + day + "." + ext
    }
}
