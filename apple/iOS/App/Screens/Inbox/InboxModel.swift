import Foundation
import TaskeniKit

/// The Inbox's logic (features/inbox/InboxPage.jsx): which notifications show, grouped by task,
/// and how one reads.
enum InboxModel {
    static let tabs: [(String, String)] = [("activity", "Activity"), ("bookmarks", "Bookmarks"), ("mentions", "@Mentioned"),
                                           ("assigned", "Assigned to me"), ("archive", "Archive")]

    struct Kind { let value: String; let label: String; let icon: String; let match: [String] }
    static let kinds: [Kind] = [
        Kind(value: "comment", label: "Comments", icon: "message-square", match: ["comment"]),
        Kind(value: "mention", label: "Mentions", icon: "at-sign", match: ["mention"]),
        Kind(value: "assigned", label: "Assigned", icon: "user-plus", match: ["assigned"]),
        Kind(value: "deadline", label: "Due dates", icon: "clock", match: ["deadline"]),
        Kind(value: "nudge", label: "Nudges", icon: "bell", match: ["nudge"]),
        Kind(value: "reminder", label: "Reminders", icon: "alarm-clock", match: ["reminder", "snooze"]),
        Kind(value: "alert", label: "Alerts", icon: "triangle-alert", match: ["team", "system", "automation", "form"]),
    ]
    static func kind(of k: String) -> Kind? { kinds.first { $0.match.contains(k) } }

    static let verb: [String: String] = ["comment": "commented", "mention": "mentioned you", "assigned": "assigned you",
                                         "nudge": "nudged you about this"]

    static func inTab(_ tab: String, _ n: Doc) -> Bool {
        switch tab {
        case "bookmarks": n.bool("bookmarked")
        case "mentions": !n.bool("archived") && n.str("kind") == "mention"
        case "assigned": !n.bool("archived") && n.str("kind") == "assigned"
        case "archive": n.bool("archived")
        default: !n.bool("archived")
        }
    }

    /// `myNotifications`: kinds I haven't turned off, on tasks I can still see.
    static func mine(_ s: AppState) -> [Doc] {
        let prefs = s.prefs.doc("notify")
        let off: [String: Bool] = ["assigned": prefs["assigned"] == false, "mention": prefs["mentions"] == false,
                                   "comment": prefs["comments"] == false, "deadline": prefs["deadlines"] == false]
        return s.notifications.filter { n in
            guard n.str("userId") == s.userId, off[n.string("kind")] != true else { return false }
            guard let tid = n.str("taskId") else { return n.str("kind") == "system" || n.str("kind") == "team" }
            guard let t = s.tasks[tid], !t.bool("archived") else { return false }
            return T.canSeeBoard(s, s.boards[t.string("boardId")], s.userId)
        }
    }

    struct Group: Identifiable {
        let id: String
        let task: Doc?
        var items: [Doc]
        var unread: Bool { items.contains { !$0.bool("read") } }
        var bookmarked: Bool { items.contains { $0.bool("bookmarked") } }
        /// The newest unread update, else the newest.
        var latest: Doc { items.first { !$0.bool("read") } ?? items[0] }
        var at: Double { items[0].num("at") ?? 0 }
    }

    /// One card per task, each with its updates newest first; newest card first.
    static func cards(_ list: [Doc], in s: AppState) -> [Group] {
        var order: [String] = []
        var map: [String: Group] = [:]
        for n in list {
            let key = n.str("taskId") ?? n.id
            if map[key] == nil {
                order.append(key)
                map[key] = Group(id: key, task: n.str("taskId").flatMap { s.tasks[$0] }, items: [])
            }
            map[key]?.items.append(n)
        }
        return order.compactMap { key in
            guard var g = map[key] else { return nil }
            g.items = g.items.stableSorted { ($0.num("at") ?? 0) > ($1.num("at") ?? 0) }
            return g
        }
        .stableSorted { $0.at > $1.at }
    }

    /// Home's preview and the sidebar's count: the cards, unread first.
    static func groups(_ list: [Doc], in s: AppState) -> [Group] {
        cards(list, in: s).stableSorted { $0.unread && !$1.unread }
    }

    /// The comment a comment or mention is about (`commentFor`): the actor's comment closest in time,
    /// preferring one with an @ for a mention.
    static func comment(for n: Doc, in s: AppState) -> Doc? {
        guard let tid = n.str("taskId"), ["comment", "mention"].contains(n.string("kind")) else { return nil }
        let actor = n.str("actorId"), at = n.num("at") ?? 0, mention = n.str("kind") == "mention"
        let far = { (c: Doc) in abs((c.num("createdAt") ?? 0) - at) }, tags = { (c: Doc) in c.string("body").contains("@") }
        var best: Doc?
        for c in s.comments[tid] ?? [] where c.str("authorId") == actor {
            guard let b = best else { best = c; continue }
            if mention, tags(b), !tags(c) { continue }
            if far(c) < far(b) || (mention && tags(c) && !tags(b)) { best = c }
        }
        return best
    }

    /// The update's line ("Priya commented", "Reminder for you", …).
    static func line(_ n: Doc, task: Doc?, in s: AppState) -> String {
        let who = n.str("actorId").flatMap { s.users[$0] }
        let kind = n.string("kind"), text = n.string("text")
        guard task != nil else { return (who.map { $0.string("name") + " " } ?? "") + text }
        switch kind {
        case "reminder": return "Reminder for you"
        case "snooze": return "Back from snooze"
        case "deadline": return text.prefix(1).uppercased() + text.dropFirst()
        default: return (who?.string("name") ?? "Someone") + " " + (verb[kind] ?? text)
        }
    }

    /// Where in the task a notification points (`focusFor`).
    static func focus(_ n: Doc, in s: AppState) -> String? {
        if let c = comment(for: n, in: s) { return "c-" + c.id }
        return ["assigned": "tf-assignees", "deadline": "tf-due"][n.string("kind")]
    }

    /// Opening a card: everything on it read, then what the update is about: its task, or the Team
    /// page, a person, a board or Members for the others (`openNotification`).
    @MainActor static func open(_ g: Group, at n: Doc, engine: Engine, router: Router) {
        engine.inboxMarkRead(g, true)
        if let t = g.task {
            WorkUI.shared.setFocus(t.id, focus(n, in: engine.state))
            router.openTask(t.id, engine)
        } else if n.str("kind") == "team" {
            if let who = n.str("actorId") { router.go(.person(who)) }
            else if let b = n.str("boardId"), engine.state.boards[b] != nil { router.go(.board(b, view: nil)) }
            else { router.go(.team(nil)) }
        } else { router.go(.members) }
    }

    // MARK: times

    /// `remindTimes`: later today (3 hours on, on the quarter hour), tomorrow 9:00, next Monday 9:00.
    static func remindTimes(now: Date = Date()) -> [(label: String, at: Double)] {
        let cal = Calendar.current
        let nine = { (days: Int) -> Double in
            let day = cal.date(byAdding: .day, value: days, to: now) ?? now
            return (cal.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day).timeIntervalSince1970 * 1000
        }
        let later = ((now.timeIntervalSince1970 * 1000 + 3 * 3_600_000) / 900_000).rounded(.up) * 900_000
        let ahead = (8 - (cal.component(.weekday, from: now) - 1)) % 7
        var out: [(label: String, at: Double)] = []
        if cal.isDate(Date(timeIntervalSince1970: later / 1000), inSameDayAs: now) { out.append(("Later today", later)) }
        return out + [("Tomorrow", nine(1)), ("Next Monday", nine(ahead == 0 ? 7 : ahead))]
    }

    static func fmtTime(_ ms: Double) -> String { WorkText.plain(Date(timeIntervalSince1970: ms / 1000).formatted(date: .omitted, time: .shortened)) }

    /// "Fri, Dec 25, 9:00 AM".
    static func fmtWhen(_ ms: Double) -> String {
        WorkText.plain(Date(timeIntervalSince1970: ms / 1000).formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()))
    }
}

/// The Inbox page for a tab and its filters.
struct InboxPageModel {
    let groups: [InboxModel.Group]
    let counts: [String: Int]
    let unread: Int
    let filtered: Bool
    let people: [FilterOption]
    let boards: [FilterOption]

    init(_ s: AppState, _ ui: WorkUI.Inbox) {
        let mine = InboxModel.mine(s)
        let words = ui.q.lowercased().split(whereSeparator: \.isWhitespace)
        let task = { (n: Doc) in n.str("taskId").flatMap { s.tasks[$0] } }
        let pass = { (n: Doc) -> Bool in
            guard InboxModel.inTab(ui.tab, n) else { return false }
            if !ui.kinds.isEmpty, !ui.kinds.contains(InboxModel.kind(of: n.string("kind"))?.value ?? "") { return false }
            if ui.person != "all", n.str("actorId") != ui.person { return false }
            if ui.board != "all", (n.str("taskId") != nil ? task(n)?.str("boardId") : n.str("boardId")) != ui.board { return false }
            if words.isEmpty { return true }
            let t = task(n)
            let hay = [t?.str("title"), t?.str("key"), t.flatMap { s.boards[$0.string("boardId")]?.str("name") },
                       n.str("actorId").flatMap { s.users[$0]?.str("name") }, n.str("text"), InboxModel.comment(for: n, in: s)?.str("body")]
                .compactMap { $0 }.joined(separator: " ").lowercased()
            return words.allSatisfy { hay.contains($0) }
        }
        let all = InboxModel.cards(mine.filter(pass), in: s)
        groups = ui.unread ? all.filter(\.unread) : all
        unread = groups.reduce(0) { $0 + $1.items.count { !$0.bool("read") } }
        filtered = ui.unread || !ui.kinds.isEmpty || ui.person != "all" || ui.board != "all" || !words.isEmpty
        counts = Dictionary(uniqueKeysWithValues: InboxModel.tabs.map { k, _ in
            (k, Set(mine.filter { InboxModel.inTab(k, $0) && (k == "archive" || k == "bookmarks" || !$0.bool("read")) }.map { $0.str("taskId") ?? $0.id }).count)
        })
        let byLabel = { (a: FilterOption, b: FilterOption) in a.label.localizedStandardCompare(b.label) == .orderedAscending }
        people = [FilterOption(value: "all", label: "From anyone")]
            + Set(mine.compactMap { $0.str("actorId") }).compactMap { id in s.users[id].map { FilterOption(value: id, label: $0.string("name")) } }.sorted(by: byLabel)
        boards = [FilterOption(value: "all", label: "All boards")]
            + FilterOption.boards(Set(mine.compactMap { task($0)?.str("boardId") }).compactMap { s.boards[$0] }).sorted(by: byLabel)
    }

    static func empty(_ tab: String) -> (title: String, text: String) {
        switch tab {
        case "bookmarks": ("No bookmarks yet", "Bookmark a card to keep it here, whatever else you archive.")
        case "mentions": ("No mentions", "When someone tags you with @, it shows here.")
        case "assigned": ("Nothing newly assigned", "Tasks people assign to you show here.")
        case "archive": ("Nothing archived", "Archive cards you’ve dealt with (E on a card). New updates bring them back.")
        default: ("You’re all caught up", "Assignments, mentions, comments on tasks you follow, and reminders land here.")
        }
    }
}
