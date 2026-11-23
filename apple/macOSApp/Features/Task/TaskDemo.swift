#if DEBUG
import AppKit
import Foundation
import TaskeniKit

/// Sample boards, tasks, comments and placements for `--demo-data` (screenshots and UI tests): the
/// same workspace as AppState's demo, with "Write the launch brief" (TSK-12) filled in. Never
/// touches a server.
@MainActor
enum TaskDemo {
    struct Snapshot {
        let core: JSONValue
        let tasks: JSONValue
        let comments: JSONValue
        let placements: JSONValue
    }

    static let people: [AccountStore.Profile] = [
        .init(id: "u_priya", name: "Priya Shah", email: "priya@example.com", title: "Marketing lead", color: "teal"),
        .init(id: "u_marco", name: "Marco Ruiz", email: "marco@example.com", title: "Designer", color: "blue"),
        .init(id: "u_dana", name: "Dana Fisk", email: "dana@example.com", title: "Product", color: "orange"),
        .init(id: "u_jun", name: "Jun Wei", email: "jun@example.com", title: "Engineer", color: "amber"),
        .init(id: "u_amara", name: "Amara Cole", email: "amara@example.com", title: "Writer", color: "lavender"),
    ]

    static func seedPeople() {
        let ws = AccountStore.Workspace(id: "ws_demo", name: "Taskeni Team", plan: "pro",
                                        roles: ["u_priya": "owner", "u_marco": "member", "u_dana": "admin", "u_jun": "member", "u_amara": "member"],
                                        memberIds: people.map(\.id))
        AccountStore.shared.demoSeedPeople(me: people[0], people: Array(people.dropFirst()), workspace: ws)
    }

    static func snapshot(today t: String) -> Snapshot {
        let now = Date().ms
        let day = { (n: Int) in DueText.add(n, to: t) }
        func list(_ id: String, _ board: String, _ name: String, _ order: Int) -> JSONValue {
            ["id": .string(id), "boardId": .string(board), "name": .string(name), "order": .number(Double(order))]
        }
        let core: JSONValue = [
            "boards": [
                ["id": "b_marketing", "name": "Marketing", "icon": "megaphone", "color": "#FFCBAF", "visibility": "workspace", "memberIds": [],
                 "listOrder": ["l1", "l2", "l3"], "completionListId": "l3",
                 "labels": [["id": "lb1", "name": "Launch", "tone": "melon"], ["id": "lb2", "name": "Design", "tone": "lavender"], ["id": "lb3", "name": "Copy", "tone": "blue"]],
                 "fields": [["id": "f_budget", "name": "Budget", "type": "number"], ["id": "f_channel", "name": "Channel", "type": "select", "options": ["Email", "Blog", "Social", "Events"]],
                            ["id": "f_approved", "name": "Approved", "type": "checkbox"], ["id": "f_brief", "name": "Brief doc", "type": "url"],
                            ["id": "f_cost", "name": "Cost per channel", "type": "formula", "expr": "{Budget} / 4"]],
                 "templates": []],
                ["id": "b_website", "name": "Website", "icon": "code", "color": "#C1D9FF", "visibility": "workspace", "memberIds": [],
                 "listOrder": ["w1", "w2", "w3"], "completionListId": "w3", "labels": [["id": "wl1", "name": "Design", "tone": "lavender"], ["id": "wl2", "name": "Copy", "tone": "blue"]]],
                ["id": "b_operations", "name": "Operations", "icon": "briefcase", "color": "#A8EABD", "visibility": "private", "memberIds": ["u_priya", "u_dana"],
                 "listOrder": ["o1", "o2", "o3"], "completionListId": "o3", "labels": [["id": "ol1", "name": "Finance", "tone": "green"]]],
            ],
            "lists": [list("l1", "b_marketing", "To do", 0), list("l2", "b_marketing", "In progress", 1), list("l3", "b_marketing", "Done", 2),
                      list("w1", "b_website", "Backlog", 0), list("w2", "b_website", "Doing", 1), list("w3", "b_website", "Shipped", 2),
                      list("o1", "b_operations", "Inbox", 0), list("o2", "b_operations", "This week", 1), list("o3", "b_operations", "Done", 2)],
            "series": [["id": "s_brief", "boardId": "b_marketing", "listId": "l2", "paused": false, "ended": false, "skipped": [], "generated": [:],
                        "rule": ["freq": "monthly", "interval": 1, "unit": "month", "weekdays": [], "monthDay": .number(Double(RecurrenceRule.dayOfMonth(t))),
                                 "startDate": .string(t), "time": "09:00", "end": ["type": "never"]]]],
        ]
        func task(_ id: String, _ key: String, _ title: String, board: String, list: String, due: String? = nil, p: String = "none",
                  who: [String] = ["u_priya"], labels: [String] = [], done: Bool = false, parent: String? = nil, extra: Doc = [:]) -> JSONValue {
            var d: Doc = [
                "id": .string(id), "key": .string(key), "title": .string(title), "boardId": .string(board), "listId": .string(list), "order": 0,
                "description": "", "assigneeIds": .array(who.map(JSONValue.string)), "priority": .string(p), "labelIds": .array(labels.map(JSONValue.string)),
                "startDate": .null, "dueDate": .from(due), "dueTime": .null, "done": .bool(done), "checklists": [], "attachments": [],
                "followers": .array(who.map(JSONValue.string)), "archived": false, "createdAt": .number(now - 6 * 86_400_000), "createdBy": "u_dana",
                "updatedAt": .number(now - 3_600_000), "parentId": .from(parent),
            ]
            for (k, v) in extra { d[k] = v }
            return .object(d)
        }
        let image = demoImage()
        let brief = task("t3", "TSK-12", "Write the launch brief", board: "b_marketing", list: "l2", due: t, p: "urgent", who: ["u_priya", "u_marco"], labels: ["lb1", "lb3"], extra: [
            "dueTime": "15:00", "startDate": .string(day(-3)), "estimate": 180, "reminder": "1",
            "description": "One page for the October launch: **who it's for**, the three messages, and the dates.\n\n- Audience and problem\n- Key messages\n- Channels and dates\n\nSee the [last launch's notes](https://taskeni.app) for the tone.",
            "checklists": [["id": "cl1", "title": "Brief", "items": [["id": "c1", "text": "Audience and problem", "done": true], ["id": "c2", "text": "Three key messages", "done": true],
                                                                    ["id": "c3", "text": "Channels and dates", "done": false], ["id": "c4", "text": "Sign-off from Dana", "done": false]]]],
            "attachments": [["id": "f1", "name": "hero-mockup.png", "mime": "image/png", "size": 412_000, "uploaderId": "u_marco", "uploadedAt": .number(now - 7_200_000),
                             "url": .from(image?.absoluteString)],
                            ["id": "f2", "name": "launch-notes.pdf", "mime": "application/pdf", "size": 182_000, "uploaderId": "u_priya", "uploadedAt": .number(now - 86_400_000)]],
            "coverAttachmentId": "f1", "followers": ["u_priya", "u_marco", "u_dana"], "blockedBy": ["t12"], "seriesId": "s_brief", "occurrenceDate": .string(t),
            "custom": ["f_budget": 4800, "f_channel": "Email", "f_approved": false, "f_brief": "https://docs.example.com/launch"],
            "timeLogs": [["id": "tl1", "userId": "u_priya", "minutes": 45, "at": .number(now - 5_400_000), "billable": true],
                         ["id": "tl2", "userId": "u_marco", "minutes": 30, "at": .number(now - 90_000_000)]],
            "prs": [["repo": "taskeni/site", "number": 482, "title": "Launch page: hero and pricing copy", "url": "https://github.com/taskeni/site/pull/482", "state": "open"]],
            "updatedAt": .number(now - 1_200_000),
        ])
        let tasks: JSONValue = [
            brief,
            task("t13", "TSK-13", "Pull last launch's numbers", board: "b_marketing", list: "l3", done: true, parent: "t3"),
            task("t14", "TSK-14", "Draft the email announcement", board: "b_marketing", list: "l2", due: day(2), who: ["u_amara"], parent: "t3"),
            task("t12", "TSK-8", "Final pricing decision", board: "b_marketing", list: "l1", due: day(-3), p: "high", who: ["u_dana"]),
            task("t6", "TSK-20", "Record the product tour", board: "b_marketing", list: "l2", due: day(1), p: "high", who: ["u_priya", "u_amara"]),
            task("t7", "TSK-21", "Draft September product notes", board: "b_marketing", list: "l1", due: day(3), p: "medium"),
            task("t10", "TSK-30", "Customer story: Northlight", board: "b_marketing", list: "l1"),
            task("t15", "TSK-33", "Collect quotes for the launch page", board: "b_marketing", list: "l1", who: []),
            task("t4", "TSK-15", "Review pricing page copy", board: "b_website", list: "w2", due: t, p: "medium", labels: ["wl2"]),
            task("t5", "TSK-17", "Approve homepage hero, round two", board: "b_website", list: "w2", due: t, who: ["u_priya", "u_jun"], labels: ["wl1"]),
            task("t9", "TSK-26", "Press kit screenshots", board: "b_website", list: "w1", due: day(6), p: "low", labels: ["wl1"]),
            task("t11", "TSK-31", "Audit color contrast", board: "b_website", list: "w1", due: day(14)),
            task("t1", "TSK-9", "Send October invoices", board: "b_operations", list: "o2", due: day(-2), p: "high", labels: ["ol1"]),
            task("t2", "TSK-11", "Reply to the venue about catering", board: "b_operations", list: "o2", due: day(-1)),
            task("t8", "TSK-24", "Book venue for team offsite", board: "b_operations", list: "o1", due: day(4)),
        ]
        let comments: JSONValue = [
            ["id": "cm1", "taskId": "t3", "authorId": "u_marco", "body": "I added the channel list. @Priya can you check the dates?", "createdAt": .number(now - 3_600_000),
             "reactions": ["like": ["u_priya", "u_dana"], "seen": ["u_amara"]]],
            ["id": "cm3", "taskId": "t3", "authorId": "u_dana", "body": "The headline sits a little low on the hero. Can we lift it?", "createdAt": .number(now - 2_400_000),
             "reactions": [:], "pin": ["attachmentId": "f1", "x": 0.32, "y": 0.38, "n": 1, "resolved": false]],
            ["id": "cm2", "taskId": "t3", "authorId": "u_priya", "body": "Looks right. I'll finish the messages this afternoon.", "createdAt": .number(now - 1_200_000),
             "editedAt": .number(now - 1_100_000), "reactions": ["agree": ["u_marco"]]],
        ]
        let placements: JSONValue = [["id": "pl1", "taskId": "t3", "boardId": "b_website", "listId": "w2", "order": 3]]
        return Snapshot(core: core, tasks: tasks, comments: comments, placements: placements)
    }

    /// A hero mockup drawn once into a temporary file (the demo's image attachment).
    private static func demoImage() -> URL? {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("TaskeniDemo", isDirectory: true)
        let url = dir.appendingPathComponent("hero-mockup.png")
        if FileManager.default.fileExists(atPath: url.path) { return url }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let size = NSSize(width: 1200, height: 750)
        let image = NSImage(size: size, flipped: true) { r in
            NSColor(calibratedRed: 1, green: 0.95, blue: 0.91, alpha: 1).setFill()
            r.fill()
            NSColor(calibratedRed: 0.12, green: 0.13, blue: 0.13, alpha: 1).setFill()
            NSBezierPath(roundedRect: NSRect(x: 120, y: 230, width: 620, height: 64), xRadius: 12, yRadius: 12).fill()
            NSColor(calibratedRed: 0.12, green: 0.13, blue: 0.13, alpha: 0.35).setFill()
            NSBezierPath(roundedRect: NSRect(x: 120, y: 320, width: 520, height: 28), xRadius: 8, yRadius: 8).fill()
            NSBezierPath(roundedRect: NSRect(x: 120, y: 364, width: 440, height: 28), xRadius: 8, yRadius: 8).fill()
            NSColor(calibratedRed: 0.81, green: 0.46, blue: 0.34, alpha: 1).setFill()
            NSBezierPath(roundedRect: NSRect(x: 120, y: 440, width: 200, height: 56), xRadius: 28, yRadius: 28).fill()
            NSColor(calibratedRed: 0.76, green: 0.85, blue: 1, alpha: 1).setFill()
            NSBezierPath(roundedRect: NSRect(x: 800, y: 160, width: 300, height: 420), xRadius: 28, yRadius: 28).fill()
            return true
        }
        guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) else { return nil }
        try? png.write(to: url)
        return url
    }
}
#endif
