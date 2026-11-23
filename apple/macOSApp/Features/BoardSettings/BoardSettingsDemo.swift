#if DEBUG
import Foundation
import Observation
import TaskeniKit

/// `--demo-data`: the sample boards' full records (custom fields, templates, guide, votes),
/// categories, invitations, tasks, rules, share links, request form and email address, which a
/// real workspace keeps in Convex. Changes made while trying the pages stay here. (Copied from the
/// iPhone/iPad app's BoardSettingsDemo and widened for the Mac's pages.)
@MainActor
@Observable
final class BoardSettingsDemo {
    static let shared = BoardSettingsDemo()

    private(set) var core: JSONValue = .null
    private(set) var tasks: [JSONValue] = []
    let members: [AccountStore.Profile] = [
        .init(id: "u_priya", name: "Priya Shah", email: "priya@example.com", title: "Marketing lead", color: "teal"),
        .init(id: "u_marco", name: "Marco Ruiz", email: "marco@example.com", title: "Designer", color: "blue"),
        .init(id: "u_dana", name: "Dana Fisk", email: "dana@example.com", color: "orange"),
        .init(id: "u_jun", name: "Jun Wei", email: "jun@example.com", title: "Writer", color: "amber"),
        .init(id: "u_amara", name: "Amara Cole", email: "amara@client.example", color: "lavender"),
    ]
    let roles: [String: String] = ["u_priya": "owner", "u_marco": "admin", "u_dana": "member", "u_jun": "member", "u_amara": "guest"]
    private var rules: [JSONValue]
    private var links: [JSONValue]
    private var form: JSONValue
    private var inbound: String? = "b-k7q2mx9f@in.taskeni.app"

    private init() {
        let now = Date().timeIntervalSince1970 * 1000
        let labels: JSONValue = [["id": "lb1", "name": "Launch", "tone": "amber"], ["id": "lb2", "name": "Design", "tone": "lavender"],
                                 ["id": "lb3", "name": "Copy", "tone": "blue"], ["id": "lb4", "name": "Bug", "tone": "danger"]]
        let fields: JSONValue = [
            ["id": "f_email", "name": "Requester email", "type": "text", "options": []],
            ["id": "f_budget", "name": "Budget", "type": "number", "options": []],
            ["id": "f_hours", "name": "Hours", "type": "number", "options": []],
            ["id": "f_cost", "name": "Cost", "type": "formula", "options": [], "expr": "{Hours} * 85"],
            ["id": "f_channel", "name": "Channel", "type": "select", "options": ["Email", "Social", "Web"]],
            ["id": "f_deadline", "name": "Deadline", "type": "date", "options": []],
        ]
        let templates: JSONValue = [
            ["id": "tt1", "name": "Campaign brief", "title": "Brief: ", "description": "## Goal\n\n## Audience\n\n## Channels",
             "priority": "medium", "labelIds": ["lb1"], "estimate": 90, "custom": [:],
             "checklists": [["title": "Before launch", "items": ["Copy approved", "Assets exported", "Links checked"]]], "subtasks": ["Draft copy", "Design assets"]],
            ["id": "tt2", "name": "Bug report", "title": "Bug: ", "description": "Steps to reproduce:\n\nExpected:\n\nActual:",
             "priority": "high", "labelIds": ["lb4"], "estimate": .null, "custom": [:], "checklists": [], "subtasks": []],
        ]
        let guide = "## What this board is for\n\nLaunches, campaigns and the **content calendar**.\n\n## What each list means\n\n- **To do**: agreed and ready to start.\n- **In progress**: someone is on it; keep it under four.\n- **Done**: shipped and checked.\n\n## Who to ask\n\nPriya for priorities, Marco for design."
        func board(_ id: String, _ name: String, _ icon: String, _ color: String, _ visibility: String, _ about: String, category: String?) -> JSONValue {
            [
                "id": .string(id), "wsId": "ws_demo", "name": .string(name), "description": .string(about), "visibility": .string(visibility),
                "memberIds": ["u_priya", "u_marco", "u_jun", "u_amara"], "archived": false, "icon": .string(icon), "color": .string(color),
                "labels": labels, "completionListId": "l3", "listOrder": ["l1", "l2", "l3"], "creatorId": "u_priya",
                "categoryId": category.map { .string($0) } ?? .null, "fields": fields, "listTotals": ["source": "field:f_budget", "op": "sum"],
                "templates": templates, "guide": .string(id == "b_marketing" ? guide : ""), "votes": .bool(id == "b_marketing"), "publicVotes": false,
            ]
        }
        let boards: [JSONValue] = [
            board("b_marketing", "Marketing", "megaphone", "peach", "workspace", "Launches, campaigns and the content calendar.", category: "c_growth"),
            board("b_website", "Website", "code", "periwinkle", "workspace", "The marketing site and the docs.", category: "c_growth"),
            board("b_operations", "Operations", "briefcase", "mint", "private", "Invoices, venues and the office.", category: nil),
        ]
        var lists: [JSONValue] = []
        for b in ["b_marketing", "b_website", "b_operations"] {
            lists += [
                ["id": "l1", "boardId": .string(b), "name": "To do", "order": 0, "archived": false, "wipLimit": .null, "staleDays": .null],
                ["id": "l2", "boardId": .string(b), "name": "In progress", "order": 1, "archived": false, "wipLimit": 4, "staleDays": 5],
                ["id": "l3", "boardId": .string(b), "name": "Done", "order": 2, "archived": false, "wipLimit": .null, "staleDays": .null],
                ["id": "l4", "boardId": .string(b), "name": "Someday", "order": 3, "archived": true, "wipLimit": .null, "staleDays": .null],
            ]
        }
        core = [
            "boards": .array(boards), "lists": .array(lists),
            "categories": [["id": "c_growth", "name": "Growth", "order": 1], ["id": "c_ops", "name": "Back office", "order": 2]],
            "invitations": [["id": "inv1", "wsId": "ws_demo", "email": "sam@client.example", "role": "guest", "status": "pending",
                             "boardId": "b_marketing", "token": "demo-invite", "expiresAt": .number(now + 86_400_000 * 5)]],
        ]
        func task(_ id: String, _ key: String, _ title: String, _ list: String, archived: Bool = false, withList: String? = nil, done: Bool = false,
                  due: String? = nil, labels: [String] = [], people: [String] = [], priority: String = "none", budget: Double? = nil) -> JSONValue {
            [
                "id": .string(id), "key": .string(key), "title": .string(title), "boardId": "b_marketing", "listId": .string(list),
                "archived": .bool(archived), "archivedWithList": withList.map { .string($0) } ?? .null, "done": .bool(done),
                "dueDate": due.map { .string($0) } ?? .null, "labelIds": .array(labels.map { .string($0) }), "assigneeIds": .array(people.map { .string($0) }),
                "priority": .string(priority), "description": "", "updatedAt": .number(now - 86_400_000),
                "custom": budget.map { ["f_budget": .number($0)] } ?? [:],
            ]
        }
        tasks = [
            task("t1", "TSK-12", "Write the launch brief", "l1", due: "2026-11-27", labels: ["lb1"], people: ["u_priya"], priority: "high", budget: 1200),
            task("t2", "TSK-14", "Design the hero banner", "l2", labels: ["lb2"], people: ["u_marco"], budget: 800),
            task("t3", "TSK-15", "Newsletter: November", "l3", done: true, labels: ["lb3"], people: ["u_jun"]),
            task("t4", "TSK-9", "Old landing page test", "l1", archived: true),
            task("t5", "TSK-7", "Q3 retro notes", "l3", archived: true, done: true),
            task("t6", "TSK-4", "Podcast idea list", "l4", archived: true, withList: "l4"),
        ]
        rules = [
            ["id": "r1", "name": "Review handoff", "enabled": true, "trigger": ["type": "moved_to_list", "listId": "l2"],
             "actions": [["type": "assign", "userId": "u_marco"], ["type": "set_due", "days": 2]], "runs": 14, "lastRunAt": .number(now - 3_600_000 * 5)],
            ["id": "r2", "name": "Nudge stalled reviews", "enabled": true, "trigger": ["type": "idle_in_list", "listId": "l2", "days": 3],
             "actions": [["type": "notify", "who": "assignees", "text": "has waited in review for 3 days"]], "runs": 6, "lastRunAt": .number(now - 86_400_000)],
            ["id": "r3", "name": "Escalate overdue work", "enabled": false, "trigger": ["type": "due_passed"],
             "actions": [["type": "set_priority", "priority": "urgent"], ["type": "notify", "who": "assignees", "text": "is overdue"]], "runs": 3,
             "lastRunAt": .number(now - 86_400_000 * 2), "lastError": "The list it moves to was archived."],
        ]
        links = [["id": "s1", "prefix": "k3Fq", "createdAt": .number(now - 86_400_000 * 6), "expiresAt": .number(now + 86_400_000 * 24),
                  "showPeople": true, "showGuide": false, "views": 18]]
        form = ["token": "f_demo7Kq2", "enabled": true, "title": "Request for Marketing", "intro": "Tell us what you need and when. We reply within two working days.",
                "listId": "l1", "fieldIds": ["f_budget"]]
    }

    // MARK: records

    /// Keeps a change made on a page (the model has already merged it into its own copy).
    func remember(_ changes: [BoardSettingsModel.Change]) {
        var o = core.object
        for c in changes {
            if c.collection == "tasks" {
                if let i = tasks.firstIndex(where: { $0["id"].string == c.id }) {
                    if let f = c.fields {
                        var t = tasks[i].object
                        for (k, v) in f { t[k] = v }
                        tasks[i] = .object(t)
                    } else { tasks.remove(at: i) }
                } else if var f = c.fields {
                    f["id"] = .string(c.id)
                    f["key"] = .string("TSK-\(40 + tasks.count)")
                    tasks.append(.object(f))
                }
                continue
            }
            guard ["boards", "lists", "categories", "invitations"].contains(c.collection) else { continue }
            var rows = o[c.collection]?.array ?? []
            if let i = rows.firstIndex(where: { $0["id"].string == c.id }) {
                if let f = c.fields {
                    var r = rows[i].object
                    for (k, v) in f { r[k] = v }
                    rows[i] = .object(r)
                } else { rows.remove(at: i) }
            } else if var f = c.fields {
                f["id"] = .string(c.id)
                if c.collection == "invitations" { f["token"] = .string("demo-" + c.id) }
                rows.append(.object(f))
            }
            o[c.collection] = .array(rows)
        }
        core = .object(o)
    }

    // MARK: Convex functions

    func query(_ name: String, _ args: [String: JSONValue]) -> JSONValue {
        switch name {
        case "automations:list": return .array(rules)
        case "share:list":
            let board = core["boards"].array.first { $0["id"].string == args["boardId"]?.string }
            return ["allowed": true, "privateBoard": .bool(board?["visibility"].string == "private"),
                    "hasGuide": .bool(!(board?["guide"].string ?? "").isEmpty), "links": .array(links)]
        case "forms:forBoard": return form
        case "inbound:address": return ["available": true, "address": inbound.map { .string($0) } ?? .null]
        default: return .null
        }
    }

    func mutation(_ name: String, _ args: [String: JSONValue]) -> JSONValue {
        let now = Date().timeIntervalSince1970 * 1000
        switch name {
        case "automations:save":
            var rule = args
            let id = args["id"]?.string ?? AccountStore.uid("r")
            rule["id"] = .string(id)
            let old = rules.first { $0["id"].string == id }
            rule["runs"] = old?["runs"] ?? 0
            rule["lastRunAt"] = old?["lastRunAt"] ?? .null
            if let i = rules.firstIndex(where: { $0["id"].string == id }) { rules[i] = .object(rule) } else { rules.append(.object(rule)) }
        case "automations:setEnabled":
            if let i = rules.firstIndex(where: { $0["id"].string == args["id"]?.string }) {
                var r = rules[i].object
                r["enabled"] = args["enabled"] ?? true
                rules[i] = .object(r)
            }
        case "automations:remove":
            rules.removeAll { $0["id"].string == args["id"]?.string }
        case "share:create":
            let id = AccountStore.uid("s")
            let token = "demo" + String(UUID().uuidString.prefix(8)).lowercased()
            let days = args["expiresInDays"]?.double
            links.insert(["id": .string(id), "prefix": .string(String(token.prefix(4))), "createdAt": .number(now),
                          "expiresAt": days.map { .number(now + $0 * 86_400_000) } ?? .null, "showPeople": args["showPeople"] ?? false,
                          "showGuide": args["showGuide"] ?? false, "views": 0], at: 0)
            return ["id": .string(id), "token": .string(token)]
        case "share:revoke":
            links.removeAll { $0["id"].string == args["id"]?.string }
        case "forms:save":
            var f = args
            f["token"] = form["token"].isNull ? .string("f_demo7Kq2") : form["token"]
            f.removeValue(forKey: "boardId")
            form = .object(f)
            return ["token": f["token"] ?? .null]
        case "forms:rotate":
            var f = form.object
            f["token"] = .string("f_" + String(UUID().uuidString.prefix(8)).lowercased())
            form = .object(f)
            return ["token": f["token"] ?? .null]
        case "inbound:setAddress":
            inbound = args["enabled"]?.bool == true ? "b-" + String(UUID().uuidString.prefix(8)).lowercased() + "@in.taskeni.app" : nil
        default: break
        }
        return .null
    }

    func action(_ name: String, _ args: [String: JSONValue]) -> JSONValue {
        guard name == "dataExport:exportBoard", let id = args["boardId"]?.string,
              let board = core["boards"].array.first(where: { $0["id"].string == id }) else { return .null }
        let doc: JSONValue = ["format": "taskeni", "version": 1, "boards": [board],
                              "lists": .array(core["lists"].array.filter { $0["boardId"].string == id }),
                              "tasks": .array(tasks.filter { $0["boardId"].string == id })]
        let json = String(data: doc.prettyData(), encoding: .utf8) ?? "{}"
        return ["name": .string("\(board["name"].string ?? "Board") demo.json"), "json": .string(json)]
    }
}
#endif
