import Foundation
import TaskeniKit

/// New boards read from a file, ready to add to the store. Nothing existing is touched.
struct BoardImport: Sendable {
    struct Problem: LocalizedError { let errorDescription: String?; init(_ m: String) { errorDescription = m } }

    /// Who's importing, where, and how ids are made (tests pass predictable ones).
    struct Options {
        var workspace: String
        var me: String
        var members: [Doc]
        var today = T.todayISO()
        var now = Clock.nowMs
        var only: Set<String>?
        var keepFiles = false
        var paid = false
        var nameSuffix = ""
        var uid: (String) -> String = { UID.make($0) }
    }

    var boards: [Doc] = []
    var lists: [Doc] = []
    var tasks: [Doc] = []
    var comments: [String: [Doc]] = [:]
    var series: [Doc] = []
    var placements: [Doc] = []
    var historyLine = ""
    var summary = ""

    static func plural(_ n: Int, _ one: String, _ many: String? = nil) -> String { "\(n) " + (n == 1 ? one : many ?? one + "s") }

    /// Reads either kind of file: a Taskeni export, or a Trello board.
    static func json(_ data: Data) -> JSONValue? { try? JSONDecoder().decode(JSONValue.self, from: data) }

    static func isTaskeni(_ j: JSONValue) -> Bool { isExport(j) || isStoreDump(j) }
    static func isExport(_ j: JSONValue) -> Bool { j["format"].string == "taskeni-export" && j["version"].double != nil }
    private static func isStoreDump(_ j: JSONValue) -> Bool {
        let has = { (k: String) in if case .object = j[k] { true } else { false } }
        return has("boards") && has("tasks") && has("lists")
    }

    private static func rows(_ j: JSONValue) -> [Doc] { j.array.map(\.object).filter { !$0.isEmpty } }
    private static func norm(_ s: String?) -> String { (s ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

    private struct Source {
        var people: [Doc] = [], boards: [Doc] = [], lists: [Doc] = [], tasks: [Doc] = [], comments: [Doc] = [], series: [Doc] = []
        var automations: [Doc] = [], forms: [Doc] = [], placements: [Doc] = []
    }

    private static func normalize(_ j: JSONValue) throws -> Source {
        if isExport(j) {
            if (j["version"].double ?? 1) > 1 {
                throw Problem("This file comes from a newer version of Taskeni. Update the app, then import it again.")
            }
            return Source(people: rows(j["people"]), boards: rows(j["boards"]), lists: rows(j["lists"]), tasks: rows(j["tasks"]), comments: rows(j["comments"]),
                          series: rows(j["series"]), automations: rows(j["automations"]), forms: rows(j["forms"]), placements: rows(j["placements"]))
        }
        guard isStoreDump(j) else {
            throw Problem("This file isn't a Taskeni export. Use a file made with Export workspace (JSON) or Export board (JSON).")
        }
        let values = { (k: String) in j[k].object.values.map(\.object).filter { !$0.isEmpty }.sorted { $0.id < $1.id } }
        let tasks = values("tasks")
        let comments = tasks.flatMap { t in
            t.docs("comments").map { c in
                var c = c
                c["taskId"] = .string(t.id)
                c["body"] = .string(c.str("body") ?? c.string("text"))
                return c
            }
        }
        return Source(people: values("users"), boards: values("boards"), lists: values("lists"), tasks: tasks, comments: comments,
                      series: values("series"), placements: values("placements"))
    }

    /// Export person id → member id: the same id, then email, then an exact name only one member has.
    private static func matchPeople(_ people: [Doc], _ members: [Doc], email: String = "email", name: String = "name") -> [String: String] {
        var byEmail: [String: String] = [:], byName: [String: String?] = [:], out: [String: String] = [:]
        for m in members {
            let e = norm(m.str("email")), n = norm(m.str("name"))
            if !e.isEmpty && byEmail[e] == nil { byEmail[e] = m.id }
            if !n.isEmpty { byName[n] = byName.keys.contains(n) && byName[n] != .some(m.id) ? .some(nil) : m.id }
            out[m.id] = m.id
        }
        for p in people where out[p.id] == nil {
            if let hit = byEmail[norm(p.str(email))] ?? (byName[norm(p.str(name))] ?? nil) { out[p.id] = hit }
        }
        return out
    }

    /// Old ids inside a value (and its keys) become the new ones, however deep.
    static func remap(_ v: JSONValue, _ ids: [String: String]) -> JSONValue {
        switch v {
        case .string(let s): ids[s].map(JSONValue.string) ?? v
        case .array(let a): .array(a.map { remap($0, ids) })
        case .object(let o): .object(Dictionary(o.map { (ids[$0.key] ?? $0.key, remap($0.value, ids)) }, uniquingKeysWith: { a, _ in a }))
        default: v
        }
    }

    // MARK: Taskeni (src/app-view/importers/taskeni.js `mapTaskeniExport`)

    static func taskeni(_ json: JSONValue, _ o: Options) throws -> BoardImport {
        let src = try normalize(json)
        let wanted = src.boards.filter { o.only?.contains($0.id) ?? true }
        guard !wanted.isEmpty else { throw Problem(o.only != nil ? "That board isn’t in this file." : "This file has no boards to import.") }
        let people = matchPeople(src.people, o.members)
        let names = Dictionary(src.people.map { ($0.id, $0.string("name")) }, uniquingKeysWith: { a, _ in a })
        let mapPeople = { (ids: [String]) -> [String] in var seen = Set<String>(); return ids.compactMap { people[$0] }.filter { seen.insert($0).inserted } }
        let boardIds = Set(wanted.map(\.id))
        var ids: [String: String] = [:]
        var unmatched = Set<String>()
        var files = 0, filesLeft = 0, votes = 0, formulas = 0, placementsLeft = 0, commentCount = 0
        var out = BoardImport()
        out.historyLine = "imported this from a Taskeni export"
        var sources: [(board: Doc, new: Doc)] = []

        for sb in wanted {
            let bid = o.uid("b")
            ids[sb.id] = bid
            let order = sb.strings("listOrder")
            let at = { (l: Doc) in order.firstIndex(of: l.id) ?? Int.max }
            let ls = src.lists.filter { $0.str("boardId") == sb.id }.sorted { at($0) != at($1) ? at($0) < at($1) : ($0.num("order") ?? 0) < ($1.num("order") ?? 0) }
            guard !ls.isEmpty else { continue }
            for l in ls { ids[l.id] = o.uid("l") }
            let labels: [Doc] = sb.docs("labels").filter { !$0.id.isEmpty }.map { l in
                let id = o.uid("lb")
                ids[l.id] = id
                return ["id": .string(id), "name": .string(l.string("name")), "tone": .string(l.string("tone", "gray"))]
            }
            var fields: [Doc] = []
            for var f in sb.docs("fields") where !f.id.isEmpty {
                if f.str("type") == "formula" && !o.paid { formulas += 1; continue }
                let id = o.uid("cf")
                ids[f.id] = id
                f["id"] = .string(id)
                fields.append(f)
            }
            var totals = sb.doc("listTotals")
            if let s = totals.str("source"), s.hasPrefix("field:") {
                if let n = ids[String(s.dropFirst(6))] { totals["source"] = .string("field:" + n) } else { totals = [:] }
            }
            for (i, l) in ls.enumerated() {
                out.lists.append(["id": .string(ids[l.id] ?? ""), "boardId": .string(bid), "name": .string(l.string("name", "Untitled list")), "order": .num(i),
                                  "archived": .bool(l.bool("archived")), "wipLimit": l.num("wipLimit").map(JSONValue.number) ?? .null,
                                  "staleDays": l.num("staleDays").map(JSONValue.number) ?? .null])
            }
            let listOrder = ls.compactMap { ids[$0.id] }
            for id in sb.strings("memberIds") where people[id] == nil { unmatched.insert(id) }
            var b: Doc = [
                "id": .string(bid), "wsId": .string(o.workspace), "name": .string(sb.string("name", "Imported board") + o.nameSuffix), "description": .string(sb.string("description")),
                "visibility": sb.str("visibility") == "private" ? "private" : "workspace", "creatorId": .string(o.me),
                "memberIds": .strings([o.me] + mapPeople(sb.strings("memberIds")).filter { $0 != o.me }), "archived": .bool(sb.bool("archived")), "labels": .docs(labels),
                "completionListId": .string(ids[sb.string("completionListId")] ?? listOrder.last ?? ""), "listOrder": .strings(listOrder), "fields": .docs(fields),
                "listTotals": totals.isEmpty ? .null : .object(totals), "createdAt": .number(o.now),
            ]
            for k in ["icon", "color", "guide"] { if let v = sb.str(k), !v.isEmpty { b[k] = .string(v) } }
            if sb.bool("votes") { b["votes"] = true }
            sources.append((sb, b))
        }
        guard !sources.isEmpty else { throw Problem("The boards in this file have no lists, so there is nothing to import.") }

        // Ids of tasks and schedules first, so references can point forward.
        let srcTasks = src.tasks.filter { boardIds.contains($0.string("boardId")) && ids[$0.string("boardId")] != nil && ids[$0.string("listId")] != nil }
        for t in srcTasks { ids[t.id] = o.uid("t") }
        for s in src.series where ids[s.string("boardId")] != nil && boardIds.contains(s.string("boardId")) { ids[s.id] = o.uid("sr") }
        out.boards = sources.map { sb, b in
            var b = b
            for (key, prefix) in [("savedFilters", "sf"), ("templates", "tp")] {
                b[key] = .docs(sb.docs(key).filter { !$0.isEmpty }.map { d in var d = remap(.object(d), ids).object; d["id"] = .string(o.uid(prefix)); return d })
            }
            return b
        }
        let fieldIds = Set(out.boards.flatMap { $0.docs("fields").map(\.id) })
        let commentsBy = Dictionary(grouping: src.comments) { $0.string("taskId") }

        for t in srcTasks {
            guard let id = ids[t.id] else { continue }
            var attachments: [Doc] = []
            let had = t.docs("attachments")
            if o.keepFiles {
                for a in had where !a.id.isEmpty {
                    let nid = o.uid("at")
                    ids[a.id] = nid
                    attachments.append(["id": .string(nid), "name": .string(a.string("name", "file")), "mime": a["mime"] ?? .null, "size": a["size"] ?? .null,
                                        "from": ["taskId": .string(t.id), "attachmentId": .string(a.id)], "uploaderId": .string(people[a.string("uploaderId")] ?? o.me),
                                        "uploadedAt": a["uploadedAt"] ?? .null, "url": a["url"] ?? .null])
                }
            }
            files += attachments.count
            filesLeft += had.count - attachments.count
            if (t.doc("votes").num("team") ?? 0) + (t.doc("votes").num("visitors") ?? 0) > 0 { votes += 1 }
            var custom: Doc = [:]
            for (k, v) in t.doc("custom") { if let n = ids[k], fieldIds.contains(n) { custom[n] = v } }
            let cs = (commentsBy[t.id] ?? []).sorted { ($0.num("createdAt") ?? 0) < ($1.num("createdAt") ?? 0) }
            if !cs.isEmpty {
                commentCount += cs.count
                out.comments[id] = cs.map { c in
                    // Added by the person importing; the original author and date lead the text.
                    let when = c.num("createdAt").map { " · " + utcDay($0) } ?? ""
                    var pin = c.doc("pin")
                    if let a = ids[pin.string("attachmentId")] { pin["attachmentId"] = .string(a) } else { pin = [:] }
                    let author = names[c.string("authorId")].flatMap { $0.isEmpty ? nil : $0 } ?? "Someone"
                    return ["id": .string(o.uid("c")), "authorId": .string(o.me), "body": .string("**\(author)**\(when)\n\n\(c.string("body"))"),
                            "createdAt": .number(o.now), "editedAt": .null, "reactions": .object([:]), "pin": pin.isEmpty ? .null : .object(pin)]
                }
            }
            for x in t.strings("assigneeIds") where people[x] == nil { unmatched.insert(x) }
            let snooze = t.str("snoozedUntil").flatMap { $0 > o.today && $0 <= T.addDays(o.today, 732) && $0.wholeMatch(of: /\d{4}-\d{2}-\d{2}/) != nil ? $0 : nil }
            let ref = { (k: String) -> JSONValue in t.str(k).flatMap { ids[$0] }.map(JSONValue.string) ?? .null }
            out.tasks.append([
                "id": .string(id), "key": "", "boardId": ref("boardId"), "listId": ref("listId"), "order": .number(t.num("order") ?? 0),
                "title": .string(t.string("title", "Untitled task")), "description": .string(t.string("description")), "assigneeIds": .strings(mapPeople(t.strings("assigneeIds"))),
                "priority": .string(t.string("priority", "none")), "labelIds": .strings(t.strings("labelIds").compactMap { ids[$0] }),
                "startDate": t["startDate"] ?? .null, "dueDate": t["dueDate"] ?? .null, "dueTime": t["dueTime"] ?? .null,
                "done": .bool(t.bool("done")), "completedAt": t.bool("done") ? .number(t.num("completedAt") ?? o.now) : .null,
                "checklists": .docs(t.docs("checklists").map { c in
                    ["id": .string(o.uid("cl")), "title": .string(c.string("title", "Checklist")),
                     "items": .docs(c.docs("items").map { ["id": .string(o.uid("ci")), "text": .string($0.string("text")), "done": .bool($0.bool("done"))] })]
                }),
                "attachments": .docs(attachments), "coverAttachmentId": ref("coverAttachmentId"), "seriesId": ref("seriesId"), "occurrenceDate": t["occurrenceDate"] ?? .null,
                "followers": .strings([o.me] + mapPeople(t.strings("followers")).filter { $0 != o.me }), "archived": .bool(t.bool("archived")), "archivedWithList": ref("archivedWithList"),
                "createdAt": .number(o.now), "createdBy": .string(o.me), "updatedAt": .number(o.now), "estimate": t.num("estimate").map(JSONValue.number) ?? .null,
                "timeLogs": .docs(t.docs("timeLogs").map { l in var l = l; if let p = people[l.string("userId")] { l["userId"] = .string(p) }; return l }),
                "timer": .null, "parentId": ref("parentId"), "custom": .object(custom), "blockedBy": .strings(t.strings("blockedBy").compactMap { ids[$0] }),
                "reminder": t["reminder"] ?? .null, "snoozedUntil": snooze.map(JSONValue.string) ?? .null,
            ])
        }

        for s in src.series {
            guard boardIds.contains(s.string("boardId")), let id = ids[s.id] else { continue }
            var generated: Doc = [:]
            for (d, t) in s.doc("generated") { if let n = t.string.flatMap({ ids[$0] }) { generated[d] = .string(n) } }
            out.series.append(["id": .string(id), "boardId": .string(ids[s.string("boardId")] ?? ""), "listId": s.str("listId").flatMap { ids[$0] }.map(JSONValue.string) ?? .null,
                               "rule": s["rule"] ?? .null, "template": remap(s["template"] ?? .null, ids), "paused": .bool(s.bool("paused")), "ended": .bool(s.bool("ended")),
                               "skipped": s["skipped"] ?? .array([]), "generated": .object(generated), "createdAt": .number(o.now), "createdBy": .string(o.me)])
        }

        // Tasks that also show on another board: only when both the task and that column come in.
        let homes = Dictionary(out.tasks.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var pairs = Set<String>()
        for p in src.placements where boardIds.contains(p.string("boardId")) {
            guard o.paid, let t = ids[p.string("taskId")], let b = ids[p.string("boardId")], let l = ids[p.string("listId")], let home = homes[t],
                  home.str("boardId") != b, home.str("parentId") == nil, pairs.insert(t + "|" + b).inserted else { placementsLeft += 1; continue }
            out.placements.append(["id": .string(o.uid("pl")), "taskId": .string(t), "boardId": .string(b), "listId": .string(l), "order": .number(p.num("order") ?? 0),
                                   "createdBy": .string(o.me), "createdAt": .number(o.now)])
        }

        let one = out.boards.count == 1
        var s = "Adds " + (one ? "“\(out.boards[0].string("name"))”" : plural(out.boards.count, "board")) + " as new: " + plural(out.lists.count, "list") + ", " + plural(out.tasks.count, "task")
        if commentCount > 0 { s += ", " + plural(commentCount, "comment") }
        if files > 0 { s += ", " + plural(files, "file") }
        s += ". Nothing already in the workspace changes."
        var left: [String] = []
        if filesLeft > 0 { left.append(plural(filesLeft, "file") + (o.keepFiles ? " no longer stored" : " (download them from the links in the file)")) }
        if votes > 0 { left.append("votes on " + plural(votes, "task")) }
        let autos = src.automations.count { boardIds.contains($0.string("boardId")) }, forms = src.forms.count { boardIds.contains($0.string("boardId")) }
        if autos > 0 { left.append(plural(autos, "automation")) }
        if forms > 0 { left.append(plural(forms, "request form")) }
        if placementsLeft > 0 { left.append(plural(placementsLeft, "task") + " shown on another board") }
        if formulas > 0 { left.append(plural(formulas, "formula field") + " (Pro)") }
        if !unmatched.isEmpty { left.append(plural(unmatched.count, "person", "people") + " who aren’t in this workspace") }
        if !left.isEmpty { s += " Not copied: " + left.joined(separator: ", ") + "." }
        if commentCount > 0 { s += " Comments are added by you, with the original author and date on top." }
        out.summary = s
        return out
    }

    private static func utcDay(_ ms: Double) -> String { String(Date(timeIntervalSince1970: ms / 1000).ISO8601Format().prefix(10)) }

    // MARK: Trello (src/app-view/importers/trello.js `mapTrelloExport`)

    static func isTrello(_ j: JSONValue) -> Bool {
        if case .array = j["lists"], case .array = j["cards"] { true } else { false }
    }

    static func trelloTone(_ color: String?) -> String {
        let base = (color ?? "").lowercased().replacing(/_(light|dark)$/, with: "")
        return ["green": "teal", "lime": "teal", "yellow": "amber", "orange": "orange", "red": "danger", "purple": "lavender", "pink": "lavender", "blue": "blue", "sky": "blue"][base] ?? "gray"
    }

    static func trello(_ json: JSONValue, _ o: Options) throws -> BoardImport {
        guard isTrello(json) else {
            throw Problem("That file isn't a Trello board export. In Trello, open the board menu → Print, export and share → Export as JSON.")
        }
        let byPos = { (a: Doc, b: Doc) in (a.num("pos") ?? 0) < (b.num("pos") ?? 0) }
        let filled = { (s: String?, or: String) -> String in s.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 } ?? or }
        let parse = { (v: JSONValue?) -> Date? in
            guard let s = v?.string, !s.isEmpty else { return nil }
            return (try? Date(s, strategy: .iso8601.year().month().day().time(includingFractionalSeconds: true))) ?? (try? Date(s, strategy: .iso8601))
        }
        var out = BoardImport()
        out.historyLine = "imported this from Trello"
        let bid = o.uid("b")
        var labelIds: [String: String] = [:]
        let labels: [Doc] = rows(json["labels"]).filter { !$0.id.isEmpty }.map { l in
            let id = o.uid("lb")
            labelIds[l.id] = id
            let words = (l.str("color") ?? "label").lowercased().split(separator: "_").joined(separator: " ")
            let name = filled(l.str("name"), words.prefix(1).uppercased() + words.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
            return ["id": .string(id), "name": .string(name), "tone": .string(trelloTone(l.str("color")))]
        }
        let all = rows(json["lists"]).filter { !$0.id.isEmpty }.sorted(by: byPos)
        let open = all.filter { !$0.bool("closed") }
        guard !open.isEmpty else { throw Problem("This Trello board has no open lists, so there is nothing to import.") }
        var listIds: [String: String] = [:]
        for (i, l) in open.enumerated() {
            let id = o.uid("l")
            listIds[l.id] = id
            out.lists.append(["id": .string(id), "boardId": .string(bid), "name": .string(filled(l.str("name"), "Untitled list")), "order": .num(i), "archived": false, "wipLimit": .null])
        }
        let order = open.compactMap { listIds[$0.id] }
        let doneList = open.last { $0.string("name").contains(/(?i)done|complete|finished|shipped|published|closed/) }.flatMap { listIds[$0.id] } ?? order.last ?? ""
        let name = filled(json["name"].string, "Trello board").trimmingCharacters(in: .whitespacesAndNewlines)
        out.boards = [["id": .string(bid), "wsId": .string(o.workspace), "name": .string(name), "description": .string(json["desc"].string ?? ""), "visibility": "workspace",
                       "creatorId": .string(o.me), "memberIds": .strings([o.me]), "archived": false, "labels": .docs(labels), "completionListId": .string(doneList), "listOrder": .strings(order),
                       "savedFilters": .array([]), "templates": .array([]), "fields": .array([]), "createdAt": .number(o.now)]]
        // Trello's own ids never match ours, so only emails and names count.
        let people = matchPeople(rows(json["members"]), o.members, name: "fullName")
        let checklists = Dictionary(grouping: rows(json["checklists"])) { $0.string("idCard") }
        let commented = Dictionary(grouping: rows(json["actions"]).filter { $0.str("type") == "commentCard" }) { $0.doc("data").doc("card").id }
        var attachmentsLeft = 0, commentsLeft = 0, unmatched = 0, archived = 0, done = 0, overdue = 0
        let cards = rows(json["cards"]).filter { !$0.id.isEmpty }
        for tl in open {
            for (i, card) in cards.filter({ $0.str("idList") == tl.id }).sorted(by: byPos).enumerated() {
                var who: [String] = []
                for m in card.strings("idMembers") { if let p = people[m] { if !who.contains(p) { who.append(p) } } else { unmatched += 1 } }
                let start = parse(card["start"]), due = parse(card["due"])
                let isDone = card.bool("dueComplete") || listIds[tl.id] == doneList
                var text = card.string("desc")
                var links: [String] = []
                for a in card.docs("attachments") {
                    if a["isUpload"]?.bool == false, let url = a.str("url"), !url.isEmpty {
                        let label = a.string("name").trimmingCharacters(in: .whitespacesAndNewlines)
                        links.append(label.isEmpty || label == url ? "- <\(url)>" : "- [\(label.replacing("[", with: "\\[").replacing("]", with: "\\]"))](\(url))")
                    } else { attachmentsLeft += 1 }
                }
                if !links.isEmpty {
                    text = (text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : text.replacing(/\s+$/, with: "") + "\n\n") + "**Links**\n\n" + links.joined(separator: "\n")
                }
                commentsLeft += max(commented[card.id]?.count ?? 0, card.doc("badges").int("comments") ?? 0)
                let time = due.map { d in let c = Calendar.current.dateComponents([.hour, .minute], from: d); return T.pad(c.hour ?? 0) + ":" + T.pad(c.minute ?? 0) }
                var seen = Set<String>()
                out.tasks.append([
                    "id": .string(o.uid("t")), "key": "", "boardId": .string(bid), "listId": .string(listIds[tl.id] ?? ""), "order": .num(i),
                    "title": .string(filled(card.str("name"), "Untitled card")), "description": .string(text), "assigneeIds": .strings(who), "priority": "none",
                    "labelIds": .strings(card.strings("idLabels").compactMap { labelIds[$0] }.filter { seen.insert($0).inserted }),
                    "startDate": start.map { .string(T.toISO($0)) } ?? .null, "dueDate": due.map { .string(T.toISO($0)) } ?? .null, "dueTime": time.map(JSONValue.string) ?? .null,
                    "done": .bool(isDone), "completedAt": isDone ? .number(parse(card["dateLastActivity"]).map { $0.timeIntervalSince1970 * 1000 } ?? o.now) : .null,
                    "checklists": .docs((checklists[card.id] ?? []).sorted(by: byPos).map { c in
                        ["id": .string(o.uid("cl")), "title": .string(filled(c.str("name"), "Checklist")),
                         "items": .docs(c.docs("checkItems").sorted(by: byPos).map { ["id": .string(o.uid("ci")), "text": .string($0.string("name")), "done": .bool($0.str("state") == "complete")] })]
                    }),
                    "attachments": .array([]), "coverAttachmentId": .null, "seriesId": .null, "occurrenceDate": .null, "followers": .strings([o.me]), "archived": .bool(card.bool("closed")),
                    "createdAt": .number(o.now), "createdBy": .string(o.me), "updatedAt": .number(o.now), "estimate": .null, "timeLogs": .array([]), "timer": .null, "parentId": .null,
                    "custom": .object([:]), "blockedBy": .array([]), "reminder": .null,
                ])
                if card.bool("closed") { archived += 1 }
                if isDone { done += 1 } else if !card.bool("closed"), let due, T.toISO(due) < o.today { overdue += 1 }
            }
        }
        var s = "Imported \"\(name)\": " + plural(out.lists.count, "list") + " and " + plural(out.tasks.count, "task")
        let extra = [archived > 0 ? "\(archived) archived" : nil, done > 0 ? "\(done) done" : nil, overdue > 0 ? "\(overdue) overdue" : nil].compactMap { $0 }
        if !extra.isEmpty { s += " (" + extra.joined(separator: ", ") + ")" }
        s += "."
        var plugins = Set<String>()
        for k in ["powerUps", "boardPlugins", "pluginData"] {
            for (i, p) in json[k].array.enumerated() { plugins.insert(p.string ?? p["idPlugin"].string ?? p["id"].string ?? "\(k):\(i)") }
        }
        let closedLists = all.count - open.count, closedCards = cards.count { listIds[$0.string("idList")] == nil }, fields = json["customFields"].array.count
        let left = [
            attachmentsLeft > 0 ? plural(attachmentsLeft, "file attachment") : nil, commentsLeft > 0 ? plural(commentsLeft, "comment") : nil,
            fields > 0 ? plural(fields, "custom field") : nil, plugins.isEmpty ? nil : plural(plugins.count, "Power-Up"),
            closedLists > 0 ? plural(closedLists, "archived list") : nil, closedCards > 0 ? plural(closedCards, "card") + " in archived lists" : nil,
            unmatched > 0 ? plural(unmatched, "assignee") + " with no matching workspace member" : nil,
        ].compactMap { $0 }
        if !left.isEmpty { s += " Not imported: " + left.joined(separator: ", ") + "." }
        out.summary = s
        return out
    }
}

extension Engine {
    /// What an import needs to know about the open workspace.
    func importOptions(_ json: JSONValue? = nil, only: Set<String>? = nil, suffix: String = "") -> BoardImport.Options? {
        guard let ws = state.workspace, !ws.id.isEmpty else { return nil }
        return BoardImport.Options(workspace: ws.id, me: state.userId, members: ws.strings("memberIds").compactMap { state.users[$0] }, only: only,
                                   // Files stay in Taskeni's storage, so only a copy from this workspace can point at them.
                                   keepFiles: json?["workspace"]["id"].string == ws.id, paid: ["pro", "business"].contains(ws.string("plan")), nameSuffix: suffix)
    }

    /// Adds imported boards to the workspace. Boards without a look get one, as new boards do.
    func add(_ x: BoardImport, freshLook: Bool = false) {
        edit { s in
            for var b in x.boards {
                let look = Self.autoBoardLook(s)
                if freshLook || b.str("icon") == nil { b["icon"] = .string(look.icon) }
                if freshLook || !TKBoardColor.palette.contains(where: { $0.0 == b.str("color") }) { b["color"] = .string(look.color) }
                s.boards[b.id] = b
            }
            for l in x.lists { s.lists[l.id] = l }
            var n = s.taskOrder.values.max() ?? 0
            for t in x.tasks {
                n += 1
                s.tasks[t.id] = t
                s.taskOrder[t.id] = n
                s.comments[t.id] = x.comments[t.id]
                Self.logAct(&s, t.id, x.historyLine)
            }
            for r in x.series { s.series[r.id] = r }
            for p in x.placements { s.placements[p.id] = p }
        }
    }
}
