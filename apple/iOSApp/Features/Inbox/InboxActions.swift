import Foundation
import TaskeniKit

/// What an Inbox card's buttons, swipes and menus do (shared with Home's Inbox card). Each edit is
/// shown at once by `AppState` and saved to the server; the toasts offer Undo where it's an edit.
@MainActor
enum InboxActions {
    private static var state: AppState { AppState.shared }

    /// Opens what a card is about (its task, at the update; a teammate; or the Inbox), marking the
    /// card's unread updates read.
    static func open(_ g: InboxGroup, at n: NotificationItem? = nil) {
        let unread = g.items.filter { !$0.read }.map(\.id)
        if !unread.isEmpty { state.setInboxFlag(.read, ids: unread, value: true) }
        let item = n ?? g.items.first { !$0.read } ?? g.newest
        let router = state.router
        if let task = g.task {
            router.openTask(task.key.isEmpty ? task.id : task.key, focus: InboxModel.focus(item))
        } else if item.kind == "team" {
            if let actor = item.actor { router.openPerson(actor.id) } else { router.go(.team) }
        } else {
            router.go(.inbox)
        }
    }

    /// Unread → every update read; read → the newest one unread again.
    static func toggleRead(_ g: InboxGroup) {
        if g.unread {
            state.setInboxFlag(.read, ids: g.items.filter { !$0.read }.map(\.id), value: true)
        } else {
            state.setInboxFlag(.read, ids: [g.newest.id], value: false)
        }
        Haptics.select()
    }

    /// Archive (or, on the Archive tab, move back to the Inbox), with Undo.
    static func archive(_ g: InboxGroup, back: Bool = false) {
        let rows = g.items
        state.setInboxFlag(.archived, ids: rows.map(\.id), value: !back)
        Haptics.tap()
        state.toast = ToastMessage(text: back ? String(localized: "Moved back to your Inbox") : String(localized: "Archived"),
                                   icon: back ? "inbox" : "archive", undoTitle: String(localized: "Undo"),
                                   undoName: back ? String(localized: "Move to Inbox") : String(localized: "Archive"),
                                   undo: { AppState.shared.restoreInbox(rows) })
    }

    static func bookmark(_ g: InboxGroup) {
        state.setInboxFlag(.bookmarked, ids: g.items.map(\.id), value: !g.bookmarked)
        Haptics.select()
    }

    /// Several cards read at once (Mark All Read), with Undo. `everything` also reaches rows not
    /// loaded yet (the All tab with no filters); Undo then turns those back too (the server returns
    /// the ids it changed).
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

    /// Archive (or move back) every card shown, with Undo.
    static func archiveAll(_ groups: [InboxGroup], back: Bool) {
        let rows = groups.flatMap(\.items)
        state.setInboxFlag(.archived, ids: rows.map(\.id), value: !back)
        let text = back ? String(localized: "Moved back to your Inbox")
            : groups.count == 1 ? String(localized: "Archived") : String(localized: "\(groups.count) archived")
        state.toast = ToastMessage(text: text, icon: back ? "inbox" : "archive", undoTitle: String(localized: "Undo"),
                                   undoName: back ? String(localized: "Move to Inbox") : String(localized: "Archive"),
                                   undo: { AppState.shared.restoreInbox(rows) })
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
            // From the task's current due date, so a moved date or a passed day reads right
            // ("Due tomorrow", "Overdue, was due Mon 3"); the server's text if it has none now.
            if let t = n.task, let due = t.dueDate {
                return DueStatus(due: due, time: t.dueTime, done: t.done, today: state.today).spoken
            }
            let t = n.text
            return t.prefix(1).uppercased() + t.dropFirst()
        default: return actor.isEmpty ? n.text : "\(actor) \(n.text)"
        }
    }
}
