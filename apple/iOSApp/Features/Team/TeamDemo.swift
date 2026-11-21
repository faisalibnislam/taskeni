#if DEBUG
import Foundation
import TaskeniKit

/// The sample workspace's team (`--demo-data`, Debug only): people and roles for every workspace
/// page, the Team screen, a briefing and 1:1 notes. Used only when `AppState.shared.isDemo`.
@MainActor
enum TeamDemo {
    /// (id, name, colour, title, role)
    static let people: [(id: String, name: String, color: String, title: String, role: String)] = [
        ("u_priya", "Priya Shah", "teal", "Product lead", "owner"),
        ("u_marco", "Marco Ruiz", "blue", "Designer", "admin"),
        ("u_dana", "Dana Fisk", "orange", "Marketing manager", "member"),
        ("u_jun", "Jun Wei", "amber", "Engineer", "member"),
        ("u_amara", "Amara Cole", "lavender", "Content writer", "member"),
        ("u_lee", "Lee Park", "green", "Engineer", "member"),
        ("u_sofia", "Sofia Marin", "pink", "Customer support", "member"),
    ]

    static let boards: [(id: String, name: String, icon: String, color: String)] = [
        ("b_marketing", "Marketing", "megaphone", "#FFCBAF"), ("b_website", "Website", "code", "#C1D9FF"), ("b_operations", "Operations", "briefcase", "#A8EABD"),
    ]

    /// People and roles in AccountStore (names, photos, the owner role), once.
    static func seedPeople() {
        let profiles = people.map { AccountStore.Profile(id: $0.id, name: $0.name, email: String($0.id.dropFirst(2)) + "@example.com", title: $0.title, color: $0.color) }
        let ws = AccountStore.Workspace(id: "ws_demo", name: "Taskeni Team", timezone: TimeZone.current.identifier, ownerId: "u_priya", plan: "business",
                                        roles: Dictionary(uniqueKeysWithValues: people.map { ($0.id, $0.role) }), memberIds: people.map(\.id))
        AccountStore.shared.demoSeedPeople(me: profiles[0], people: Array(profiles.dropFirst()), workspace: ws)
    }

    /// Fills the Team store with the sample screen (once).
    static func prepare() {
        seedPeople()
        guard TeamStore.shared.screen == nil else { return }
        if let s = screen() { TeamStore.shared.demoLoad(s) }
    }

    static func brief() async {
        TeamStore.shared.demoBriefing(nil, busy: true)
        try? await Task.sleep(for: .seconds(1.2))
        TeamStore.shared.demoBriefing(TeamBriefing.demo)
        Haptics.success()
    }

    // MARK: notes

    private static var notesByPerson: [String: [TeamNote]] = [:]

    static func notes(_ userId: String) -> [TeamNote] {
        if let n = notesByPerson[userId] { return n }
        let now = Date().timeIntervalSince1970 * 1000
        let seed: [TeamNote] = userId == "u_dana" ? [
            note("n1", "Launch work is piling up. Agreed to move the webinar deck to Amara and push the partner brief a week.", now - 2 * 86_400_000, edited: now - 86_400_000),
            note("n2", "Wants to take the lead on the October newsletter. Pair with Marco on the visuals.", now - 12 * 86_400_000),
        ] : [note("n3", "Check in on the launch brief and what's in the way.", now - 5 * 86_400_000)]
        notesByPerson[userId] = seed
        return seed
    }

    static func setNotes(_ userId: String, _ notes: [TeamNote]) { notesByPerson[userId] = notes }

    private static func note(_ id: String, _ body: String, _ at: Double, edited: Double? = nil) -> TeamNote {
        decode(["id": id, "body": body, "createdAt": at, "updatedAt": edited ?? at])!
    }

    static func makeNote(_ body: String) -> TeamNote {
        let now = Date().timeIntervalSince1970 * 1000
        return note("n" + UUID().uuidString.prefix(8), body, now)
    }

    static func edited(_ n: TeamNote, body: String) -> TeamNote {
        decode(["id": n.id, "body": body, "createdAt": n.createdAt, "updatedAt": Date().timeIntervalSince1970 * 1000])!
    }

    // MARK: the Team screen

    static func screen() -> TeamScreen? {
        let today = QuickAdd.today()
        let day = { (n: Int) in DueText.add(n, to: today) }
        let now = Date().timeIntervalSince1970 * 1000
        func task(_ id: String, _ key: String, _ title: String, _ board: String, _ list: String, _ due: Int?, _ who: [String], _ p: String = "none", done: Bool = false) -> [String: Any] {
            ["id": id, "key": key, "title": title, "boardId": board, "list": list, "priority": p, "dueDate": due.map { day($0) as Any } ?? NSNull(),
             "assigneeIds": who, "done": done, "completedAt": done ? (now - 86_400_000) as Any : NSNull()]
        }
        let tasks: [[String: Any]] = [
            task("t1", "TSK-9", "Send October invoices", "b_operations", "To do", -2, ["u_priya"], "high"),
            task("t3", "TSK-12", "Write the launch brief", "b_marketing", "In progress", 0, ["u_priya", "u_marco"], "urgent"),
            task("t4", "TSK-15", "Review pricing page copy", "b_website", "Review", 0, ["u_amara"], "medium"),
            task("t6", "TSK-20", "Record the product tour", "b_marketing", "In progress", 1, ["u_dana"], "high"),
            task("t7", "TSK-21", "Draft September product notes", "b_marketing", "To do", 3, ["u_amara"], "medium"),
            task("t8", "TSK-24", "Book venue for team offsite", "b_operations", "To do", 4, []),
            task("t9", "TSK-26", "Press kit screenshots", "b_website", "To do", 6, ["u_marco"], "low"),
            task("t12", "TSK-34", "Webinar deck for partners", "b_marketing", "To do", -4, ["u_dana"], "high"),
            task("t13", "TSK-35", "Partner brief", "b_marketing", "To do", -1, ["u_dana"]),
            task("t14", "TSK-36", "Social calendar for October", "b_marketing", "In progress", -3, ["u_dana"], "medium"),
            task("t15", "TSK-40", "Fix signup form validation", "b_website", "In progress", 2, ["u_jun"], "urgent"),
            task("t16", "TSK-41", "Migrate the blog to the new CMS", "b_website", "Review", 8, ["u_jun", "u_lee"]),
            task("t17", "TSK-42", "Refund policy page", "b_website", "To do", nil, ["u_sofia"]),
            task("t18", "TSK-43", "Support macros for launch week", "b_operations", "To do", nil, ["u_sofia"]),
            task("t19", "TSK-44", "Laptop for the new hire", "b_operations", "To do", 9, []),
            task("t20", "TSK-45", "Customer story: Northlight", "b_marketing", "To do", nil, ["u_amara"]),
            task("t21", "TSK-8", "Final pricing decision", "b_website", "Done", -3, ["u_priya"], "high", done: true),
            task("t22", "TSK-13", "Pull last launch's numbers", "b_marketing", "Done", -1, ["u_marco"], done: true),
            task("t23", "TSK-38", "Homepage hero, round one", "b_website", "Done", -2, ["u_jun"], done: true),
        ]
        func record(_ id: String, _ band: String, _ reason: String, rate: Double?, due: Int, onTime: Int, late: Int, missed: Int, overdue: Int, open: Int, done: Int, est: Double, logged: Double) -> [String: Any] {
            ["userId": id, "band": band, "reason": reason, "rate": rate.map { $0 as Any } ?? NSNull(), "due": due, "onTime": onTime, "late": late, "missed": missed,
             "overdueNow": overdue, "open": open, "done": done, "estimated": est, "logged": logged]
        }
        let records: [[String: Any]] = [
            record("u_priya", "great", "95% on time · nothing overdue", rate: 0.95, due: 20, onTime: 19, late: 1, missed: 0, overdue: 0, open: 3, done: 22, est: 960, logged: 900),
            record("u_jun", "great", "92% on time · nothing overdue", rate: 0.92, due: 13, onTime: 12, late: 1, missed: 0, overdue: 0, open: 2, done: 15, est: 1200, logged: 1620),
            record("u_marco", "track", "78% on time · 1 overdue now", rate: 0.78, due: 9, onTime: 7, late: 1, missed: 1, overdue: 1, open: 2, done: 11, est: 600, logged: 540),
            record("u_amara", "track", "83% on time · nothing overdue", rate: 0.83, due: 12, onTime: 10, late: 2, missed: 0, overdue: 0, open: 3, done: 12, est: 480, logged: 380),
            record("u_dana", "support", "55% on time · 3 overdue now", rate: 0.55, due: 11, onTime: 6, late: 2, missed: 3, overdue: 3, open: 4, done: 8, est: 720, logged: 990),
            record("u_lee", "new", "2 tasks due", rate: 1, due: 2, onTime: 2, late: 0, missed: 0, overdue: 0, open: 1, done: 2, est: 0, logged: 0),
            record("u_sofia", "new", "No tasks due yet", rate: nil, due: 0, onTime: 0, late: 0, missed: 0, overdue: 0, open: 2, done: 0, est: 0, logged: 0),
        ]
        let days: [[String: Any]] = (0..<14).map { i in
            let iso = day(i)
            let d = DueText.date(iso) ?? .now
            var utc = Calendar(identifier: .gregorian)
            utc.timeZone = TimeZone(identifier: "UTC")!
            let wd = utc.component(.weekday, from: d)
            let ids = tasks.filter { ($0["dueDate"] as? String) == iso && ($0["done"] as? Bool) != true }.compactMap { $0["id"] as? String }
            return ["iso": iso, "dow": utc.weekdaySymbols[wd - 1], "day": utc.component(.day, from: d), "weekend": wd == 1 || wd == 7, "tasks": ids]
        }
        let json: [String: Any] = [
            "manager": true, "truncated": false, "days": TeamStore.shared.days, "today": today, "me": "u_priya", "aiOn": true,
            "people": people.map { ["id": $0.id, "name": $0.name, "color": $0.color, "title": $0.title, "role": $0.role] },
            "records": records,
            "tasks": tasks,
            "boards": [
                ["id": "b_marketing", "name": "Marketing", "icon": "megaphone", "colorHex": "#FFCBAF", "status": "risk", "why": ["4 overdue", "Dana has 3 of them"], "open": 9, "overdue": 4, "doneRecent": 6, "unassigned": 0, "blocked": 1, "review": 0],
                ["id": "b_website", "name": "Website", "icon": "code", "colorHex": "#C1D9FF", "status": "good", "why": [], "open": 6, "overdue": 0, "doneRecent": 9, "unassigned": 0, "blocked": 1, "review": 2],
                ["id": "b_operations", "name": "Operations", "icon": "briefcase", "colorHex": "#A8EABD", "status": "attention", "why": ["1 overdue", "2 with no one"], "open": 4, "overdue": 1, "doneRecent": 1, "unassigned": 2, "blocked": 0, "review": 0],
            ],
            "standup": ["sinceLabel": "Yesterday", "rows": [
                ["userId": "u_priya", "done": ["t21"], "dueToday": ["t3"], "overdue": ["t1"], "blocked": [], "open": ["t1", "t3"]],
                ["userId": "u_dana", "done": [], "dueToday": [], "overdue": ["t12", "t13", "t14"], "blocked": ["t6"], "open": ["t6", "t12", "t13", "t14"]],
                ["userId": "u_jun", "done": ["t23"], "dueToday": [], "overdue": [], "blocked": ["t15"], "open": ["t15", "t16"]],
                ["userId": "u_marco", "done": ["t22"], "dueToday": ["t3"], "overdue": [], "blocked": [], "open": ["t3", "t9"]],
                ["userId": "u_amara", "done": [], "dueToday": ["t4"], "overdue": [], "blocked": [], "open": ["t4", "t7", "t20"]],
                ["userId": "u_lee", "done": [], "dueToday": [], "overdue": [], "blocked": [], "open": ["t16"]],
                ["userId": "u_sofia", "done": [], "dueToday": [], "overdue": [], "blocked": [], "open": ["t17", "t18"]],
            ]],
            "deadlines": ["days": days, "overdue": ["t1", "t12", "t13", "t14"]],
            "blocked": [
                ["task": "t6", "on": [["key": "TSK-12", "title": "Write the launch brief"]], "since": now - 2 * 86_400_000],
                ["task": "t15", "on": [["key": "TSK-8", "title": "Final pricing decision"]], "since": now - 5 * 3_600_000],
            ],
            "review": [["task": "t4", "list": "Review", "days": 1], ["task": "t16", "list": "Review", "days": 6]],
            "missing": ["unassigned": ["t8", "t19"], "noDue": ["t17", "t18", "t20"]],
        ]
        return decode(json)
    }

    static func decode<T: Decodable>(_ object: Any) -> T? {
        guard let data = try? JSONSerialization.data(withJSONObject: object) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}

extension TeamBriefing {
    @MainActor static var demo: TeamBriefing {
        TeamDemo.decode(["points": [
            ["text": "Dana has 3 overdue tasks on Marketing, and the product tour is waiting on the launch brief. A quick check-in could unblock both.", "refs": ["u_dana", "b_marketing"]],
            ["text": "Jun is finishing on time but logging about a third more than estimated. The signup form fix is blocked on the pricing decision.", "refs": ["u_jun"]],
            ["text": "Operations has two tasks with no one on them, including the new hire's laptop.", "refs": ["b_operations"]],
        ]])!
    }
}
#endif
