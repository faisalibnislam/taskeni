import Foundation
import TaskeniKit

/// What an import will add: new boards, each with its lists and tasks, written through the same
/// sync ops the web app uses (`sync.apply`). Task keys are given by the server.
struct ImportPlan {
    struct Board {
        var id: String
        var name: String
        var description: String
        var icon: String?
        var color: String?
        var labels: [JSONValue]
        var lists: [(id: String, name: String, wipLimit: Double?)]
        var completionListId: String?
        var tasks: [[String: JSONValue]]
        /// "imported this from Trello", when it came from Trello.
        var activityText: String?
    }

    var source: String
    var boards: [Board]
    /// One line, shown before importing (the web app's summary for Trello).
    var summary: String
    var taskCount: Int { boards.reduce(0) { $0 + $1.tasks.count } }
    var listCount: Int { boards.reduce(0) { $0 + $1.lists.count } }

    enum Failure: Error, LocalizedError {
        case message(String)
        var errorDescription: String? { if case .message(let m) = self { return m }; return nil }
    }
}

// MARK: - Trello (a port of src/app-view/importers/trello.js)

enum TrelloImport {
    private static let completion = try! NSRegularExpression(pattern: "done|complete|finished|shipped|published|closed", options: .caseInsensitive)
    private static let toneByColor = ["green": "teal", "lime": "teal", "yellow": "amber", "orange": "orange", "red": "danger",
                                      "purple": "lavender", "pink": "lavender", "blue": "blue", "sky": "blue", "black": "gray"]
    private static let help = "In Trello, open the board menu, choose \"Print, export and share\", then \"Export as JSON\", and import that file."

    struct Member { let id: String; let email: String; let name: String }

    private static func isArray(_ v: JSONValue) -> Bool { if case .array = v { return true }; return false }

    static func tone(_ color: String?) -> String {
        guard let color, !color.isEmpty else { return "gray" }
        let base = color.lowercased().replacingOccurrences(of: "_(light|dark)$", with: "", options: .regularExpression)
        return toneByColor[base] ?? "gray"
    }

    private static func colorName(_ color: String?) -> String {
        let words = (color ?? "").lowercased().split(separator: "_").map(String.init)
        guard !words.isEmpty else { return "Label" }
        let s = words.joined(separator: " ")
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    /// Trello's `pos` (a number, sometimes a string).
    private static func pos(_ v: JSONValue) -> Double { v["pos"].double ?? Double(v["pos"].string ?? "") ?? 0 }
    private static func norm(_ s: String?) -> String { (s ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
    private static func text(_ v: JSONValue) -> String? { v.string.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 } }

    private static func parseDate(_ v: JSONValue) -> Date? {
        guard let s = v.string, !s.isEmpty else { return nil }
        let a = ISO8601DateFormatter()
        a.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = a.date(from: s) { return d }
        a.formatOptions = [.withInternetDateTime]
        return a.date(from: s)
    }

    /// Local calendar date and time, like the web app (`new Date(...)` in the person's zone).
    private static func localDate(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    private static func localTime(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    private static func plural(_ n: Int, _ one: String, _ many: String? = nil) -> String { "\(n) " + (n == 1 ? one : (many ?? one + "s")) }

    /// Trello member id → workspace member: email first, then an exact, unambiguous full name.
    private static func memberMap(_ trello: [JSONValue], _ members: [Member]) -> [String: String] {
        var byEmail: [String: String] = [:]
        var byName: [String: String?] = [:]
        for m in members {
            let e = norm(m.email)
            if !e.isEmpty && byEmail[e] == nil { byEmail[e] = m.id }
            let n = norm(m.name)
            if !n.isEmpty {
                if let existing = byName[n] { if existing != m.id { byName[n] = .some(nil) } } else { byName[n] = m.id }
            }
        }
        var map: [String: String] = [:]
        for tm in trello {
            guard let tid = tm["id"].string else { continue }
            var id: String? = norm(tm["email"].string).isEmpty ? nil : byEmail[norm(tm["email"].string)]
            if id == nil, let hit = byName[norm(tm["fullName"].string)], let hitId = hit { id = hitId }
            if let id { map[tid] = id }
        }
        return map
    }

    static func plan(_ json: JSONValue, meId: String, members: [Member], today: String, uid: (String) -> String) throws -> ImportPlan {
        guard case .object = json, isArray(json["lists"]), isArray(json["cards"]) else {
            if !json["boards"].isNull && !json["tasks"].isNull {
                throw ImportPlan.Failure.message("This looks like a Taskeni export, not a Trello one. Use Import JSON for Taskeni files.")
            }
            if case .array = json { throw ImportPlan.Failure.message("This file isn't a Trello board export (it's a list, not a board). " + help) }
            throw ImportPlan.Failure.message("This file isn't a Trello board export: it needs \"lists\" and \"cards\" arrays. " + help)
        }
        var attachments = 0, comments = 0, closedListsCount = 0, cardsInClosed = 0, unmatched = 0

        let boardId = uid("b")
        var labelMap: [String: String] = [:]
        var labels: [JSONValue] = []
        for l in json["labels"].array where l["id"].string != nil {
            let id = uid("lb")
            labelMap[l["id"].string!] = id
            labels.append(["id": .string(id), "name": .string(text(l["name"])?.trimmingCharacters(in: .whitespacesAndNewlines) ?? colorName(l["color"].string)), "tone": .string(tone(l["color"].string))])
        }

        let allLists = json["lists"].array.filter { $0["id"].string != nil }.sorted { pos($0) < pos($1) }
        let openLists = allLists.filter { $0["closed"].bool != true }
        closedListsCount = allLists.count - openLists.count
        guard !openLists.isEmpty else { throw ImportPlan.Failure.message("This Trello board has no open lists, so there is nothing to import.") }
        var listMap: [String: String] = [:]
        var lists: [(id: String, name: String, wipLimit: Double?)] = []
        for l in openLists {
            let id = uid("l")
            listMap[l["id"].string!] = id
            lists.append((id, text(l["name"]) ?? "Untitled list", nil))
        }
        var completionIdx = -1
        for (i, l) in openLists.enumerated() {
            let name = l["name"].string ?? ""
            if completion.firstMatch(in: name, range: NSRange(name.startIndex..., in: name)) != nil { completionIdx = i }
        }
        let completionListId = lists[completionIdx >= 0 ? completionIdx : lists.count - 1].id

        let map = memberMap(json["members"].array, members)
        var checklistsByCard: [String: [JSONValue]] = [:]
        for c in json["checklists"].array { if let card = c["idCard"].string { checklistsByCard[card, default: []].append(c) } }
        var commentActions: [String: Int] = [:]
        for a in json["actions"].array where a["type"].string == "commentCard" {
            if let cid = a["data"]["card"]["id"].string { commentActions[cid, default: 0] += 1 }
        }
        let customFields = json["customFields"].array.count
        var plugins = Set<String>()
        for k in ["powerUps", "boardPlugins", "pluginData"] {
            for (i, p) in json[k].array.enumerated() {
                if case .object = p { plugins.insert(p["idPlugin"].string ?? p["id"].string ?? "\(k):\(i)") }
                else if let s = p.string { plugins.insert(s) }
            }
        }

        var cardsByList: [String: [JSONValue]] = [:]
        for c in json["cards"].array where c["id"].string != nil {
            guard let lid = c["idList"].string, listMap[lid] != nil else { cardsInClosed += 1; continue }
            cardsByList[lid, default: []].append(c)
        }

        var tasks: [[String: JSONValue]] = []
        var archivedCount = 0, doneCount = 0, overdueCount = 0
        let now = Date().timeIntervalSince1970 * 1000
        for tl in openLists {
            let cards = (cardsByList[tl["id"].string!] ?? []).sorted { pos($0) < pos($1) }
            let listId = listMap[tl["id"].string!]!
            for (order, card) in cards.enumerated() {
                var assignees: [String] = []
                for mid in card["idMembers"].array.compactMap(\.string) {
                    guard let u = map[mid] else { unmatched += 1; continue }
                    if !assignees.contains(u) { assignees.append(u) }
                }
                var labelIds: [String] = []
                for lid in card["idLabels"].array.compactMap(\.string) { if let m = labelMap[lid], !labelIds.contains(m) { labelIds.append(m) } }
                let start = parseDate(card["start"])
                let due = parseDate(card["due"])
                let dueDate = due.map(localDate)
                let done = card["dueComplete"].bool == true || listId == completionListId
                let completedAt: Double? = done ? (parseDate(card["dateLastActivity"]).map { $0.timeIntervalSince1970 * 1000 } ?? now) : nil
                let checklists: [JSONValue] = (checklistsByCard[card["id"].string!] ?? []).sorted { pos($0) < pos($1) }.map { c in
                    ["id": .string(uid("cl")), "title": .string(text(c["name"]) ?? "Checklist"),
                     "items": .array(c["checkItems"].array.sorted { pos($0) < pos($1) }.map { it in
                         ["id": .string(uid("ci")), "text": .string(it["name"].string ?? ""), "done": .bool(it["state"].string == "complete")]
                     })]
                }
                var description = card["desc"].string ?? ""
                var links: [String] = []
                for a in card["attachments"].array {
                    if a["isUpload"].bool == false, let url = a["url"].string, !url.isEmpty {
                        let name = (a["name"].string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        if !name.isEmpty && name != url {
                            let escaped = name.replacingOccurrences(of: "[", with: "\\[").replacingOccurrences(of: "]", with: "\\]")
                            links.append("- [\(escaped)](\(url))")
                        } else {
                            links.append("- <\(url)>")
                        }
                    } else if case .object = a {
                        attachments += 1
                    }
                }
                if !links.isEmpty {
                    let trimmed = description.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression)
                    description = (description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : trimmed + "\n\n") + "**Links**\n\n" + links.joined(separator: "\n")
                }
                let badge = max(0, card["badges"]["comments"].int ?? 0)
                comments += max(commentActions[card["id"].string!] ?? 0, badge)
                let archived = card["closed"].bool == true
                tasks.append([
                    "boardId": .string(boardId), "listId": .string(listId), "order": .number(Double(order)),
                    "title": .string(text(card["name"]) ?? "Untitled card"), "description": .string(description),
                    "assigneeIds": .array(assignees.map { .string($0) }), "priority": "none", "labelIds": .array(labelIds.map { .string($0) }),
                    "startDate": .from(start.map(localDate)), "dueDate": .from(dueDate), "dueTime": .from(due.map(localTime)),
                    "done": .bool(done), "completedAt": completedAt.map { .number($0) } ?? .null,
                    "checklists": .array(checklists), "followers": [.string(meId)], "archived": .bool(archived),
                ])
                if archived { archivedCount += 1 }
                if done { doneCount += 1 }
                if !archived && !done, let d = dueDate, d < today { overdueCount += 1 }
            }
        }

        let name = text(json["name"])?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Trello board"
        var s = "Imported \"\(name)\": \(plural(lists.count, "list")) and \(plural(tasks.count, "task"))"
        let extra = [archivedCount > 0 ? "\(archivedCount) archived" : nil, doneCount > 0 ? "\(doneCount) done" : nil, overdueCount > 0 ? "\(overdueCount) overdue" : nil].compactMap { $0 }
        if !extra.isEmpty { s += " (" + extra.joined(separator: ", ") + ")" }
        s += "."
        let left = [
            attachments > 0 ? plural(attachments, "file attachment") : nil,
            comments > 0 ? plural(comments, "comment") : nil,
            customFields > 0 ? plural(customFields, "custom field") : nil,
            !plugins.isEmpty ? plural(plugins.count, "Power-Up") : nil,
            closedListsCount > 0 ? plural(closedListsCount, "archived list") : nil,
            cardsInClosed > 0 ? plural(cardsInClosed, "card") + " in archived lists" : nil,
            unmatched > 0 ? plural(unmatched, "assignee") + " with no matching workspace member" : nil,
        ].compactMap { $0 }
        if !left.isEmpty { s += " Not imported: " + left.joined(separator: ", ") + "." }

        let board = ImportPlan.Board(id: boardId, name: name, description: json["desc"].string ?? "", icon: nil, color: nil,
                                     labels: labels, lists: lists, completionListId: completionListId, tasks: tasks,
                                     activityText: "imported this from Trello")
        return ImportPlan(source: "Trello", boards: [board], summary: s)
    }
}

// MARK: - Taskeni JSON (the web app's Export JSON, or this app's Export workspace)

enum TaskeniImport {
    /// Boards (not archived) with their lists and tasks (not archived). Comments, history and files
    /// aren't part of an export.
    static func plan(_ json: JSONValue, fileName: String, meId: String, uid: (String) -> String) throws -> ImportPlan {
        // The web app's export is its store: boards, lists and tasks keyed by id. This app's export
        // has them as arrays under core / tasks.
        let boardsIn: [JSONValue]
        let listsById: [String: JSONValue]
        let tasksIn: [JSONValue]
        if case .object(let b) = json["boards"], case .object(let l) = json["lists"], case .object(let t) = json["tasks"] {
            boardsIn = Array(b.values)
            listsById = l
            tasksIn = Array(t.values)
        } else if case .array(let b) = json["core"]["boards"] {
            boardsIn = b
            listsById = Dictionary(json["core"]["lists"].array.compactMap { l in l["id"].string.map { ($0, l) } }, uniquingKeysWith: { a, _ in a })
            tasksIn = json["tasks"].array
        } else {
            throw ImportPlan.Failure.message("It isn't a Taskeni export. Use a file made with Export JSON.")
        }
        let palette = Set(BoardStyle.palette.map(\.key))
        var boards: [ImportPlan.Board] = []
        let sources = boardsIn.filter { $0["archived"].bool != true }
            .sorted { ($0["name"].string ?? "").localizedCaseInsensitiveCompare($1["name"].string ?? "") == .orderedAscending }
        for src in sources {
            guard let srcId = src["id"].string else { continue }
            let nid = uid("b")
            var listMap: [String: String] = [:]
            var order = src["listOrder"].array.compactMap(\.string).filter { listsById[$0] != nil }
            if order.isEmpty {
                // This app's export: the board's lists by their order.
                order = listsById.values.filter { $0["boardId"].string == srcId && $0["archived"].bool != true }
                    .sorted { ($0["order"].double ?? 0) < ($1["order"].double ?? 0) }.compactMap { $0["id"].string }
            }
            var lists: [(id: String, name: String, wipLimit: Double?)] = []
            for lid in order {
                let nl = uid("l")
                listMap[lid] = nl
                lists.append((nl, listsById[lid]?["name"].string ?? "List", listsById[lid]?["wipLimit"].double))
            }
            guard !lists.isEmpty else { continue }
            var labelMap: [String: String] = [:]
            let labels: [JSONValue] = src["labels"].array.map { l in
                let id = uid("lb")
                if let old = l["id"].string { labelMap[old] = id }
                return ["id": .string(id), "name": l["name"], "tone": .string(l["tone"].string ?? "gray")]
            }
            let tasks: [[String: JSONValue]] = tasksIn
                .filter { $0["boardId"].string == srcId && $0["archived"].bool != true && $0["listId"].string.flatMap { listMap[$0] } != nil }
                .sorted { ($0["order"].double ?? 0) < ($1["order"].double ?? 0) }
                .compactMap { t in
                    guard let listId = t["listId"].string.flatMap({ listMap[$0] }) else { return nil }
                    let done = t["done"].bool ?? false
                    return [
                        "boardId": .string(nid), "listId": .string(listId), "order": .number(t["order"].double ?? 0),
                        "title": .string(t["title"].string ?? "Untitled task"), "description": .string(t["description"].string ?? ""),
                        "assigneeIds": [], "priority": .string(t["priority"].string ?? "none"),
                        "labelIds": .array(t["labelIds"].array.compactMap { $0.string.flatMap { labelMap[$0] } }.map { .string($0) }),
                        "startDate": t["startDate"].string.map { .string($0) } ?? .null,
                        "dueDate": t["dueDate"].string.map { .string($0) } ?? .null,
                        "dueTime": t["dueTime"].string.map { .string($0) } ?? .null,
                        "done": .bool(done), "completedAt": done ? .number(t["completedAt"].double ?? Date().timeIntervalSince1970 * 1000) : .null,
                        "checklists": .array(t["checklists"].array.map { c in
                            ["id": .string(uid("cl")), "title": c["title"], "items": .array(c["items"].array.map { i in
                                ["id": .string(uid("ci")), "text": i["text"], "done": .bool(i["done"].bool ?? false)]
                            })]
                        }),
                        "estimate": t["estimate"].double.map { .number($0) } ?? .null,
                        "followers": [.string(meId)], "archived": false,
                    ]
                }
            let completion = src["completionListId"].string.flatMap { listMap[$0] } ?? lists.last?.id
            let color = src["color"].string.flatMap { palette.contains($0) ? $0 : nil }
            boards.append(ImportPlan.Board(id: nid, name: src["name"].string ?? "Imported board", description: src["description"].string ?? "",
                                           icon: src["icon"].string, color: color, labels: labels, lists: lists,
                                           completionListId: completion, tasks: tasks, activityText: nil))
        }
        guard !boards.isEmpty else { throw ImportPlan.Failure.message("There are no boards to import in \(fileName).") }
        let n = boards.reduce(0) { $0 + $1.tasks.count }
        let summary = "\(fileName) has \(boards.count) \(boards.count == 1 ? "board" : "boards") and \(n) \(n == 1 ? "task" : "tasks"). They are added to this workspace as new boards. Comments, history, and files are not part of an export."
        return ImportPlan(source: "Taskeni", boards: boards, summary: summary)
    }
}

// MARK: - writing

extension ImportPlan {
    /// The sync ops, in batches: each board with its lists first, then its tasks a hundred at a time.
    func batches(wsId: String, meId: String, uid: (String) -> String) -> [[JSONValue]] {
        var out: [[JSONValue]] = []
        for b in boards {
            var head: [JSONValue] = []
            var f: [String: JSONValue] = [
                "wsId": .string(wsId), "name": .string(b.name), "description": .string(b.description), "visibility": "workspace",
                "memberIds": [.string(meId)], "labels": .array(b.labels), "listOrder": .array(b.lists.map { .string($0.id) }),
                "completionListId": .from(b.completionListId),
            ]
            // Without a colour or icon, the server picks ones the workspace isn't using yet.
            if let icon = b.icon { f["icon"] = .string(icon) }
            if let color = b.color { f["color"] = .string(color) }
            head.append(ConvexClient.op("boards", b.id, f))
            for (i, l) in b.lists.enumerated() {
                head.append(ConvexClient.op("lists", l.id, ["boardId": .string(b.id), "name": .string(l.name), "order": .number(Double(i)), "wipLimit": l.wipLimit.map { .number($0) } ?? .null]))
            }
            out.append(head)
            var chunk: [JSONValue] = []
            for t in b.tasks {
                let id = uid("t")
                chunk.append(ConvexClient.op("tasks", id, t))
                if let text = b.activityText { chunk.append(ConvexClient.op("activity", uid("a"), ["taskId": .string(id), "text": .string(text)])) }
                if chunk.count >= 200 { out.append(chunk); chunk = [] }
            }
            if !chunk.isEmpty { out.append(chunk) }
        }
        return out
    }
}
