#if DEBUG
import Foundation
import Observation
import TaskeniKit

/// `--demo-data`: the sample boards' settings records, rules, share links and request form,
/// which a real workspace keeps in Convex. Changes made while trying the screens stay here.
@MainActor
@Observable
final class BoardSettingsDemo {
    static let shared = BoardSettingsDemo()

    var boards: [BoardAdmin.Board]
    var lists: [BoardAdmin.List]
    let members: [AccountStore.Profile] = [
        .init(id: "u_priya", name: "Priya Shah", email: "priya@example.com", color: "teal"),
        .init(id: "u_marco", name: "Marco Ruiz", email: "marco@example.com", color: "blue"),
        .init(id: "u_dana", name: "Dana Fisk", email: "dana@example.com", color: "orange"),
        .init(id: "u_jun", name: "Jun Wei", email: "jun@example.com", color: "amber"),
        .init(id: "u_amara", name: "Amara Cole", email: "amara@example.com", color: "lavender"),
    ]
    let fields: [BoardFacts.Item] = [.init(id: "f_email", name: "Requester email"), .init(id: "f_budget", name: "Budget"), .init(id: "f_deadline", name: "Deadline")]
    private var rules: [JSONValue]
    private var links: [JSONValue]
    private var form: JSONValue

    private init() {
        let labels = [BoardAdmin.Label(id: "lb1", name: "Launch", tone: "amber"), BoardAdmin.Label(id: "lb2", name: "design", tone: "lavender"),
                      BoardAdmin.Label(id: "lb3", name: "Copy", tone: "blue")]
        func board(_ id: String, _ name: String, _ icon: String, _ color: String, _ visibility: String, _ about: String) -> BoardAdmin.Board {
            BoardAdmin.Board(id: id, wsId: "ws_demo", name: name, description: about, visibility: visibility, memberIds: ["u_priya", "u_marco", "u_jun"],
                             archived: false, icon: icon, color: color, labels: labels, completionListId: "l3", listOrder: ["l1", "l2", "l3", "l4"], creatorId: "u_priya")
        }
        boards = [board("b_marketing", "Marketing", "megaphone", "peach", "workspace", "Launches, campaigns and the content calendar."),
                  board("b_website", "Website", "code", "periwinkle", "workspace", "The marketing site and the docs."),
                  board("b_operations", "Operations", "briefcase", "mint", "private", "Invoices, venues and the office.")]
        lists = ["b_marketing", "b_website", "b_operations"].flatMap { b in
            [BoardAdmin.List(id: "l1", boardId: b, name: "To do", order: 0, wipLimit: nil),
             BoardAdmin.List(id: "l2", boardId: b, name: "In progress", order: 1, wipLimit: 4),
             BoardAdmin.List(id: "l3", boardId: b, name: "Done", order: 2, wipLimit: nil),
             BoardAdmin.List(id: "l4", boardId: b, name: "Someday", order: 3, archived: true, wipLimit: nil)]
        }
        let now = Date().timeIntervalSince1970 * 1000
        rules = [
            ["id": "r1", "name": "Review handoff", "enabled": true, "trigger": ["type": "moved_to_list", "listId": "l2"],
             "actions": [["type": "assign", "userId": "u_marco"], ["type": "set_due", "days": 2]], "runs": 14, "lastRunAt": .number(now - 3_600_000 * 5)],
            ["id": "r2", "name": "Escalate overdue work", "enabled": false, "trigger": ["type": "due_passed"],
             "actions": [["type": "set_priority", "priority": "urgent"], ["type": "notify", "who": "assignees", "text": "is overdue"]], "runs": 3,
             "lastRunAt": .number(now - 86_400_000 * 2), "lastError": "The list it moves to was archived."],
        ]
        links = [["id": "s1", "prefix": "k3Fq", "createdAt": .number(now - 86_400_000 * 6), "expiresAt": .number(now + 86_400_000 * 24), "showPeople": true, "views": 18]]
        form = ["token": "f_demo7Kq2", "enabled": true, "title": "Request for Marketing", "intro": "Tell us what you need and when. We reply within two working days.",
                "listId": "l1", "fieldIds": ["f_budget"]]
    }

    // MARK: records

    func update(_ boardId: String, _ fields: [String: JSONValue]) {
        guard let i = boards.firstIndex(where: { $0.id == boardId }) else { return }
        var b = boards[i]
        for (key, v) in fields {
            switch key {
            case "name": b.name = v.string ?? b.name
            case "description": b.description = v.string
            case "color": b.color = v.string
            case "icon": b.icon = v.string
            case "visibility": b.visibility = v.string
            case "archived": b.archived = v.bool
            case "completionListId": b.completionListId = v.string
            case "memberIds": b.memberIds = v.array.compactMap(\.string)
            case "labels": b.labels = (try? v.decode([BoardAdmin.Label].self)) ?? b.labels
            default: break
            }
        }
        boards[i] = b
    }

    func addList(_ boardId: String, name: String) {
        let order = (lists.filter { $0.boardId == boardId }.map(\.order).max() ?? -1) + 1
        lists.append(BoardAdmin.List(id: AccountStore.uid("l"), boardId: boardId, name: name, order: order, wipLimit: nil))
    }

    func updateList(_ id: String, _ fields: [String: JSONValue]) {
        for i in lists.indices where lists[i].id == id {
            if let n = fields["name"]?.string { lists[i].name = n }
            if let a = fields["archived"]?.bool { lists[i].archived = a }
            if let w = fields["wipLimit"] { lists[i].wipLimit = w.double }
        }
    }

    func reorder(_ ids: [String]) {
        for i in lists.indices { if let n = ids.firstIndex(of: lists[i].id) { lists[i].order = Double(n) } }
    }

    // MARK: Convex functions

    func query(_ name: String, _ args: [String: JSONValue]) -> JSONValue {
        switch name {
        case "automations:list": return .array(rules)
        case "share:list":
            let isPrivate = boards.first { $0.id == args["boardId"]?.string }?.visibility == "private"
            return ["allowed": true, "privateBoard": .bool(isPrivate), "links": .array(links)]
        case "forms:forBoard": return form
        default: return .null
        }
    }

    func mutation(_ name: String, _ args: [String: JSONValue]) -> JSONValue {
        let now = Date().timeIntervalSince1970 * 1000
        switch name {
        case "automations:save":
            var rule = JSONValue.object(args).object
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
                          "expiresAt": days.map { .number(now + $0 * 86_400_000) } ?? .null, "showPeople": args["showPeople"] ?? false, "views": 0], at: 0)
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
        default: break
        }
        return .null
    }
}
#endif
