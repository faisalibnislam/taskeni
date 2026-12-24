import Foundation
import TaskeniKit

struct BoardImportError: LocalizedError, Equatable {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

/// "1 list", "3 lists".
func boardPlural(_ n: Int, _ one: String, _ many: String? = nil) -> String { "\(n) " + (n == 1 ? one : many ?? one + "s") }

/// What an import adds to the store: new boards with their lists, tasks, comments and schedules.
struct BoardImportPlan {
    var boards: [Doc] = []
    var lists: [Doc] = []
    var tasks: [Doc] = []
    var series: [Doc] = []
    var placements: [Doc] = []
    var comments: [String: [Doc]] = [:]
    var activityText = ""
    var summary = ""

    /// Adds it all. New boards without a look of their own get one (`autoBoardLook`).
    @MainActor func add(to s: inout AppState) {
        for b in boards {
            var b = b
            let auto = Engine.autoBoardLook(s)
            if (b.str("icon") ?? "").isEmpty { b["icon"] = .string(auto.icon) }
            if !TKBoardColor.palette.contains(where: { $0.0 == b.str("color") }) { b["color"] = .string(auto.color) }
            s.boards[b.id] = b
        }
        for l in lists { s.lists[l.id] = l }
        var next = (s.taskOrder.values.max() ?? 0) + 1
        for t in tasks {
            var t = t
            t["key"] = .string(Engine.nextKey(&s))
            s.tasks[t.id] = t
            s.taskOrder[t.id] = next
            next += 1
            Engine.logAct(&s, t.id, activityText)
        }
        for (id, c) in comments { s.comments[id] = c }
        for x in series { s.series[x.id] = x }
        for p in placements { s.placements[p.id] = p }
    }
}

/// Trello board exports (src/app-view/importers/trello.js): one board, its open lists, one task per card.
enum BoardTrello {
    private static let tones = ["green": "teal", "lime": "teal", "yellow": "amber", "orange": "orange", "red": "danger",
                                "purple": "lavender", "pink": "lavender", "blue": "blue", "sky": "blue", "black": "gray"]

    static func isExport(_ json: JSONValue) -> Bool {
        if case .object(let o) = json, case .array? = o["lists"], case .array? = o["cards"] { return true }
        return false
    }

    static func tone(_ color: String?) -> String {
        guard let color else { return "gray" }
        return tones[color.lowercased().replacingOccurrences(of: "_light", with: "").replacingOccurrences(of: "_dark", with: "")] ?? "gray"
    }

    private static func colorName(_ color: String?) -> String {
        let s = (color ?? "").lowercased().split(separator: "_").joined(separator: " ")
        return s.isEmpty ? "Label" : s.prefix(1).uppercased() + s.dropFirst()
    }

    static func parseDate(_ v: String?) -> Date? {
        guard let v, !v.isEmpty else { return nil }
        return (try? Date(v, strategy: .iso8601.year().month().day().time(includingFractionalSeconds: true).timeZone(separator: .omitted)))
            ?? (try? Date(v, strategy: .iso8601)) ?? ISO8601DateFormatter().date(from: v)
    }

    private static func byPos(_ a: [Doc]) -> [Doc] {
        a.enumerated().sorted { let x = $0.element.num("pos") ?? 0, y = $1.element.num("pos") ?? 0; return x == y ? $0.offset < $1.offset : x < y }.map(\.element)
    }

    static func hhmm(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return T.pad(c.hour ?? 0) + ":" + T.pad(c.minute ?? 0)
    }

    static func map(_ json: JSONValue, ws: String, me: String, members: [Doc], today: String, now: Double = Clock.nowMs) throws -> BoardImportPlan {
        guard isExport(json) else {
            throw BoardImportError("That file isn't a Trello board export. In Trello, open the board menu → Print, export and share → Export as JSON.")
        }
        let src = json.object
        var skipped = (attachments: 0, comments: 0, closedLists: 0, closedCards: 0, assignees: 0)
        let boardId = UID.make("b")
        var labelMap: [String: String] = [:]
        let labels = src.docs("labels").filter { !$0.id.isEmpty }.map { l -> Doc in
            let id = UID.make("lb"), name = l.string("name").trimmingCharacters(in: .whitespaces)
            labelMap[l.id] = id
            return ["id": .string(id), "name": .string(name.isEmpty ? colorName(l.str("color")) : name), "tone": .string(tone(l.str("color")))]
        }
        let all = byPos(src.docs("lists").filter { !$0.id.isEmpty }), open = all.filter { !$0.bool("closed") }
        skipped.closedLists = all.count - open.count
        if open.isEmpty { throw BoardImportError("This Trello board has no open lists, so there is nothing to import.") }
        var listMap: [String: String] = [:]
        let lists = open.enumerated().map { i, l -> Doc in
            let id = UID.make("l"), blank = l.string("name").trimmingCharacters(in: .whitespaces).isEmpty
            listMap[l.id] = id
            return ["id": .string(id), "boardId": .string(boardId), "name": .string(blank ? "Untitled list" : l.string("name")), "order": .num(i), "archived": false, "wipLimit": .null]
        }
        let order = lists.map(\.id)
        let doneIndex = open.lastIndex { $0.string("name").firstMatch(of: /(?i)done|complete|finished|shipped|published|closed/) != nil }
        let completion = order[doneIndex ?? order.count - 1]
        let name = src.string("name").trimmingCharacters(in: .whitespaces)
        let board: Doc = [
            "id": .string(boardId), "wsId": .string(ws), "name": .string(name.isEmpty ? "Trello board" : name), "description": .string(src.string("desc")),
            "visibility": "workspace", "creatorId": .string(me), "memberIds": .strings([me]), "archived": false, "labels": .docs(labels),
            "completionListId": .string(completion), "listOrder": .strings(order), "savedFilters": .array([]), "templates": .array([]), "fields": .array([]),
            "createdAt": .num(now),
        ]
        let people = memberMap(src.docs("members"), members)
        let checklists = Dictionary(grouping: src.docs("checklists").filter { $0.str("idCard") != nil }) { $0.string("idCard") }
        let commentCounts = Dictionary(src.docs("actions").filter { $0.str("type") == "commentCard" }.compactMap { a in a.doc("data").doc("card").str("id").map { ($0, 1) } }, uniquingKeysWith: +)
        var plugins = Set<String>()
        for k in ["powerUps", "boardPlugins", "pluginData"] {
            for (i, p) in (src[k]?.array ?? []).enumerated() { plugins.insert(p.string ?? p.object.str("idPlugin") ?? p.object.str("id") ?? "\(k):\(i)") }
        }
        let cards = src.docs("cards").filter { !$0.id.isEmpty }
        skipped.closedCards = cards.count { listMap[$0.string("idList")] == nil }
        let byList = Dictionary(grouping: cards) { $0.string("idList") }

        var out = BoardImportPlan(boards: [board], lists: lists, activityText: "imported this from Trello")
        var archived = 0, done = 0, overdue = 0
        for tl in open {
            guard let listId = listMap[tl.id] else { continue }
            for (i, card) in byPos(byList[tl.id] ?? []).enumerated() {
                var assignees: [String] = []
                for m in card.strings("idMembers") {
                    if let u = people[m] { if !assignees.contains(u) { assignees.append(u) } } else { skipped.assignees += 1 }
                }
                var labelIds: [String] = []
                for l in card.strings("idLabels") { if let m = labelMap[l], !labelIds.contains(m) { labelIds.append(m) } }
                let start = parseDate(card.str("start")), due = parseDate(card.str("due"))
                let isDone = card.bool("dueComplete") || listId == completion
                let lists: [Doc] = byPos(checklists[card.id] ?? []).map { c in
                    ["id": .string(UID.make("cl")), "title": .string(c.string("name").trimmingCharacters(in: .whitespaces).isEmpty ? "Checklist" : c.string("name")),
                     "items": .docs(byPos(c.docs("checkItems")).map { ["id": .string(UID.make("ci")), "text": .string($0.string("name")), "done": .bool($0.str("state") == "complete")] })]
                }
                // Files are left out; links go into the description.
                var desc = card.string("desc"), links: [String] = []
                for a in card.docs("attachments") {
                    if a["isUpload"]?.bool == false, let url = a.str("url"), !url.isEmpty {
                        let n = a.string("name").trimmingCharacters(in: .whitespaces)
                        links.append(!n.isEmpty && n != url ? "- [\(n.replacing(/[\[\]]/) { "\\" + $0.0 })](\(url))" : "- <\(url)>")
                    } else { skipped.attachments += 1 }
                }
                if !links.isEmpty {
                    let body = desc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : desc.replacing(/\s+$/, with: "") + "\n\n"
                    desc = body + "**Links**\n\n" + links.joined(separator: "\n")
                }
                skipped.comments += max(commentCounts[card.id] ?? 0, card.doc("badges").int("comments") ?? 0)
                let isArchived = card.bool("closed"), dueDate = due.map(T.toISO)
                let title = card.string("name").trimmingCharacters(in: .whitespaces).isEmpty ? "Untitled card" : card.string("name")
                out.tasks.append([
                    "id": .string(UID.make("t")), "boardId": .string(boardId), "listId": .string(listId), "order": .num(i), "title": .string(title),
                    "description": .string(desc), "assigneeIds": .strings(assignees), "priority": "none", "labelIds": .strings(labelIds),
                    "startDate": .from(start.map(T.toISO)), "dueDate": .from(dueDate), "dueTime": .from(due.map(hhmm)),
                    "done": .bool(isDone), "completedAt": isDone ? .num(parseDate(card.str("dateLastActivity")).map { $0.timeIntervalSince1970 * 1000 } ?? now) : .null,
                    "checklists": .docs(lists), "attachments": .array([]), "coverAttachmentId": .null, "seriesId": .null, "occurrenceDate": .null,
                    "followers": .strings([me]), "archived": .bool(isArchived), "createdAt": .num(now), "createdBy": .string(me), "updatedAt": .num(now),
                    "estimate": .null, "timeLogs": .array([]), "timer": .null, "parentId": .null, "custom": .object([:]), "blockedBy": .array([]), "reminder": .null,
                ])
                if isArchived { archived += 1 }
                if isDone { done += 1 }
                if !isArchived, !isDone, let dueDate, dueDate < today { overdue += 1 }
            }
        }
        var text = "Imported \"\(board.string("name"))\": " + boardPlural(lists.count, "list") + " and " + boardPlural(out.tasks.count, "task")
        let extra = [(archived, "archived"), (done, "done"), (overdue, "overdue")].filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }
        if !extra.isEmpty { text += " (" + extra.joined(separator: ", ") + ")" }
        text += "."
        var left: [String] = []
        if skipped.attachments > 0 { left.append(boardPlural(skipped.attachments, "file attachment")) }
        if skipped.comments > 0 { left.append(boardPlural(skipped.comments, "comment")) }
        let fields = src.docs("customFields").count
        if fields > 0 { left.append(boardPlural(fields, "custom field")) }
        if !plugins.isEmpty { left.append(boardPlural(plugins.count, "Power-Up")) }
        if skipped.closedLists > 0 { left.append(boardPlural(skipped.closedLists, "archived list")) }
        if skipped.closedCards > 0 { left.append(boardPlural(skipped.closedCards, "card") + " in archived lists") }
        if skipped.assignees > 0 { left.append(boardPlural(skipped.assignees, "assignee") + " with no matching workspace member") }
        if !left.isEmpty { text += " Not imported: " + left.joined(separator: ", ") + "." }
        out.summary = text
        return out
    }

    /// Trello people matched to workspace members: by email, then by exact, unique full name.
    static func memberMap(_ theirs: [Doc], _ ours: [Doc]) -> [String: String] {
        let norm = { (s: String?) in (s ?? "").trimmingCharacters(in: .whitespaces).lowercased() }
        let byEmail = Dictionary(ours.filter { !norm($0.str("email")).isEmpty }.map { (norm($0.str("email")), $0.id) }, uniquingKeysWith: { a, _ in a })
        let byName = Dictionary(grouping: ours.filter { !norm($0.str("name")).isEmpty }) { norm($0.str("name")) }
        var out: [String: String] = [:]
        for m in theirs {
            if let id = byEmail[norm(m.str("email"))] { out[m.id] = id }
            else if let hit = byName[norm(m.str("fullName"))], hit.count == 1 { out[m.id] = hit[0].id }
        }
        return out
    }
}
