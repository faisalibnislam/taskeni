import Foundation
import TaskeniKit

// The Mac Inbox's actions, filters, times and demo fixtures. Ported from the iPhone/iPad Inbox
// (`iOSApp/Features/Inbox/InboxActions.swift`, `InboxDemo.swift`) and reshaped for the Mac: actions
// take several cards at once (the list's multiple selection) and open pages through the window's
// own `Router`. Prefixed `MacInbox…` so other areas' copies of the iOS helpers can't clash.

/// What the Inbox's keys, toolbar, context menu and reading pane do. Each edit shows at once
/// (`AppState`) and is saved to the server; the toasts offer Undo where it's an edit.
@MainActor
enum MacInboxActions {
    private static var state: AppState { AppState.shared }

    /// The task's key (its id when the key isn't known).
    static func key(_ t: NotificationItem.TaskRef) -> String { t.key.isEmpty ? t.id : t.key }

    /// Marks a card's unread updates read (selecting it, opening it).
    static func markRead(_ g: InboxGroup) {
        let unread = g.items.filter { !$0.read }.map(\.id)
        if !unread.isEmpty { state.setInboxFlag(.read, ids: unread, value: true) }
    }

    /// Opens what a card is about as a page: the task (at the update), a teammate, or the team.
    static func openPage(_ g: InboxGroup, at n: NotificationItem? = nil, router: Router) {
        markRead(g)
        let item = n ?? g.items.first { !$0.read } ?? g.newest
        if let t = g.task {
            router.openTaskPage(key(t), focus: InboxModel.focus(item))
        } else if item.kind == "team", let actor = item.actor {
            router.openPerson(actor.id)
        } else {
            router.go(.team)
        }
    }

    /// Shows a card's task in the window's trailing panel.
    static func showInPanel(_ g: InboxGroup, router: Router) {
        guard let t = g.task else { openPage(g, router: router); return }
        router.openTask(key(t), focus: InboxModel.focus(g.items.first { !$0.read } ?? g.newest))
    }

    /// Any unread → all read; all read → each card's newest update unread again.
    /// One step on the window's undo stack (no toast, so registered here).
    static func toggleRead(_ groups: [InboxGroup]) {
        guard !groups.isEmpty else { return }
        let read = groups.contains(where: \.unread)
        let ids = read ? groups.flatMap { $0.items.filter { !$0.read }.map(\.id) } : groups.map(\.newest.id)
        state.setInboxFlag(.read, ids: ids, value: read)
        MacUndo.register(read ? String(localized: "Mark as Read") : String(localized: "Mark as Unread"),
                         undo: { AppState.shared.setInboxFlag(.read, ids: ids, value: !read) },
                         redo: { AppState.shared.setInboxFlag(.read, ids: ids, value: read) })
    }

    /// Archive (or, on the Archive tab, move back to the Inbox), with Undo.
    static func archive(_ groups: [InboxGroup], back: Bool) {
        guard !groups.isEmpty else { return }
        let rows = groups.flatMap(\.items)
        state.setInboxFlag(.archived, ids: rows.map(\.id), value: !back)
        let text = back ? String(localized: "Moved back to your Inbox")
            : groups.count == 1 ? String(localized: "Archived") : String(localized: "\(groups.count) archived")
        state.toast = ToastMessage(text: text, icon: back ? "inbox" : "archive", undoTitle: String(localized: "Undo"),
                                   undoName: back ? String(localized: "Move to Inbox") : String(localized: "Archive"),
                                   undo: { AppState.shared.restoreInbox(rows) })
    }

    /// Bookmarks every card given, or removes the bookmark when they all have one. One step on
    /// the window's undo stack (no toast, so registered here).
    static func bookmark(_ groups: [InboxGroup]) {
        guard !groups.isEmpty else { return }
        let on = !groups.allSatisfy(\.bookmarked)
        state.setInboxFlag(.bookmarked, ids: groups.flatMap { $0.items.map(\.id) }, value: on)
        // Undo turns back only the updates this changed.
        let changed = groups.flatMap { $0.items.filter { $0.isBookmarked != on }.map(\.id) }
        MacUndo.register(on ? String(localized: "Bookmark") : String(localized: "Remove Bookmark"),
                         undo: { AppState.shared.setInboxFlag(.bookmarked, ids: changed, value: !on) },
                         redo: { AppState.shared.setInboxFlag(.bookmarked, ids: changed, value: on) })
    }

    /// Mark All Read, with Undo. `everything` also reaches rows not loaded yet (the All tab with
    /// no filters); Undo then turns those back too (the server returns the ids it changed).
    static func markAllRead(_ groups: [InboxGroup], everything: Bool) {
        let rows = groups.flatMap(\.items)
        let unread = rows.filter { !$0.read }
        let all = everything ? (state.inbox?.items ?? []) : rows
        let before = all.filter { !$0.read }
        let n = everything ? max(before.count, state.inbox?.unread ?? 0) : unread.count
        state.setInboxFlag(.read, ids: unread.map(\.id), all: everything, value: true)
        state.toast = ToastMessage(text: n == 1 ? String(localized: "1 marked read") : String(localized: "\(n) marked read"),
                                   icon: "check", undoTitle: String(localized: "Undo"), undoName: String(localized: "Mark All as Read"),
                                   undo: { AppState.shared.restoreInbox(before, unmarkAllRead: everything) })
    }

    /// The line an update reads as: "Marco mentioned you", "Reminder for you", or the server's text.
    static func line(_ n: NotificationItem) -> String {
        let actor = n.actor?.name ?? ""
        guard n.task != nil else { return actor.isEmpty ? n.text : "\(actor) \(n.text)" }
        switch n.kind {
        case "comment": return String(localized: "\(actor) commented")
        case "mention": return String(localized: "\(actor) mentioned you")
        case "assigned": return String(localized: "\(actor) assigned you")
        case "nudge": return String(localized: "\(actor) nudged you about this")
        case "reminder": return String(localized: "Reminder for you")
        case "deadline":
            let t = n.text
            return t.prefix(1).uppercased() + t.dropFirst()
        default: return actor.isEmpty ? n.text : "\(actor) \(n.text)"
        }
    }

    /// A list row's preview: the line, and the comment when there is one ("Marco commented: …").
    static func preview(_ n: NotificationItem) -> String {
        let line = line(n)
        guard let body = n.comment?.body, !body.isEmpty else { return line }
        let plain = String(MarkdownText.render(body).characters).replacingOccurrences(of: "\n", with: " ")
        return "\(line): \(plain)"
    }
}

/// The Inbox's filters besides the tab and search.
struct InboxFilters: Equatable {
    var unreadOnly = false
    var kinds: Set<String> = []
    var person = "all"
    var board = "all"
    /// What the Filter popover holds (Unread only, From, Board); kinds have their own chips.
    var popoverCount: Int { (unreadOnly ? 1 : 0) + (person == "all" ? 0 : 1) + (board == "all" ? 0 : 1) }
    var isEmpty: Bool { self == InboxFilters() }
}

/// Title-style names for the kind chips and the quick reminder times (the shared model's are
/// sentence case, as the web and iPhone show them).
enum InboxNames {
    static func kind(_ k: InboxModel.Kind) -> String {
        switch k.value {
        case "deadline": String(localized: "Due Dates")
        default: k.label
        }
    }

    static func reminder(_ id: String, fallback: String) -> String {
        switch id {
        case "later": String(localized: "Later Today")
        case "tomorrow": String(localized: "Tomorrow")
        case "monday": String(localized: "Next Monday")
        default: fallback
        }
    }
}

/// Mail's list times: the time today, "Yesterday", the weekday this week, else the date.
enum InboxTime {
    static func short(_ ms: Double, now: Date = .now) -> String {
        let d = Date(ms: ms)
        let cal = Calendar.current
        if cal.isDateInToday(d) { return d.formatted(date: .omitted, time: .shortened) }
        if cal.isDateInYesterday(d) { return String(localized: "Yesterday") }
        if let days = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: now)).day, days < 7, days > 0 {
            return d.formatted(.dateTime.weekday(.wide))
        }
        return d.formatted(.dateTime.day().month(.abbreviated).year(.twoDigits))
    }

    /// The reading pane's full time: "Tuesday, 14 Oct at 3:05 PM".
    static func long(_ ms: Double) -> String {
        Date(ms: ms).formatted(.dateTime.weekday(.wide).day().month(.abbreviated).hour().minute())
    }
}

#if DEBUG
/// `--demo-data` only: gives the sample Inbox a comment to like, a reminder, a bookmark, an
/// archived card and a teammate's update, so every part of a card shows in screenshots and tests.
@MainActor
enum MacInboxDemo {
    static func enrich() {
        let state = AppState.shared
        // Another screen may have enriched it already (the same fixtures).
        guard state.isDemo, var box = state.inbox, !box.items.contains(where: { $0.id == "n5" }) else { return }
        let now = Date().timeIntervalSince1970 * 1000
        let today = state.today
        for i in box.items.indices {
            switch box.items[i].task?.id {
            case "t6":
                box.items[i].task?.mine = true
                box.items[i].task?.list = "To do"
                box.items[i].task?.dueDate = DueText.add(1, to: today)
                box.items[i].task?.assignees = [Person(id: "u_priya", name: "Priya Shah", color: "teal"), Person(id: "u_amara", name: "Amara Cole", color: "lavender")]
            case "t3":
                box.items[i].task?.mine = true
                box.items[i].task?.list = "In progress"
                box.items[i].task?.dueDate = today
                box.items[i].task?.dueTime = "15:00"
                box.items[i].task?.assignees = [Person(id: "u_priya", name: "Priya Shah", color: "teal"), Person(id: "u_marco", name: "Marco Ruiz", color: "blue")]
            case "t5":
                box.items[i].task?.list = "Review"
            default: break
            }
            let boardId = box.items[i].task?.boardId ?? ""
            box.items[i].task?.boardIcon = ["b_marketing": "megaphone", "b_website": "code", "b_operations": "briefcase"][boardId]
            box.items[i].task?.boardColorHex = ["b_marketing": "#FFCBAF", "b_website": "#C1D9FF", "b_operations": "#A8EABD"][boardId]
            switch box.items[i].id {
            case "n1": box.items[i].comment = .init(id: "c1", body: "@Priya can you add the pricing tiers before Thursday's review?", likes: 0)
            case "n3":
                box.items[i].comment = .init(id: "c3", body: "Love the new hero. Could we try the **darker** headline next to the photo?", likes: 2)
                box.items[i].bookmarked = true
            default: break
            }
        }
        // A second update on the first card, so the reading pane shows a thread.
        if let first = box.items.first(where: { $0.task?.id == "t3" }) ?? box.items.first, let task = first.task {
            box.items.append(NotificationItem(id: "n6", kind: "comment", text: "commented on", at: first.at - 3 * 3_600_000, read: true,
                                              actor: Person(id: "u_amara", name: "Amara Cole", color: "lavender"), task: task,
                                              comment: .init(id: "c6", body: "Draft is in the doc. I left the **pricing** section for you.", likes: 1, liked: true)))
        }
        box.items.append(NotificationItem(id: "n5", kind: "comment", text: "commented on", at: now - 50 * 3_600_000, read: true,
                                          actor: Person(id: "u_amara", name: "Amara Cole", color: "lavender"),
                                          task: .init(id: "t8", key: "TSK-24", title: "Book venue for team offsite", boardId: "b_operations", board: "Operations", done: false,
                                                      boardIcon: "briefcase", boardColorHex: "#A8EABD"),
                                          archived: true, comment: .init(id: "c5", body: "Booked the loft for the 14th.")))
        box.items.append(NotificationItem(id: "n7", kind: "team", text: "joined the workspace", at: now - 30 * 3_600_000, read: true,
                                          actor: Person(id: "u_amara", name: "Amara Cole", color: "lavender"), task: nil))
        box.items.sort { $0.at > $1.at }
        box.reminders = [InboxReminder(id: "r1", taskId: "t6", at: now + 20 * 3_600_000)]
        state.inbox = box
    }
}
#endif
