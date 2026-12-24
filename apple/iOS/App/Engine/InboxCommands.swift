import Foundation
import TaskeniKit

/// A pending "Remind me" on a task (convex/inbox.ts).
struct InboxReminder: Equatable { let id: String; let taskId: String; let at: Double }

/// The Inbox's changes (features/inbox/InboxPage.jsx, controller.jsx `toggleReaction`). Read,
/// archived and bookmarked are fields on the notifications and sync like everything else;
/// reminders are server functions.
extension Engine {
    /// Read marks every update on the card read; unread marks only the newest, as Asana does.
    func inboxMarkRead(_ g: InboxModel.Group, _ read: Bool) {
        let newest = g.items.first?.id
        setNotifications(Set(g.items.map(\.id))) { n in if read { n["read"] = true } else if n.id == newest { n["read"] = false } }
    }

    func inboxBookmark(_ g: InboxModel.Group) {
        let next = !g.bookmarked
        setNotifications(Set(g.items.map(\.id))) { $0["bookmarked"] = .bool(next) }
    }

    /// Archives cards (and marks them read), or moves them back, with Undo.
    func inboxArchive(_ gs: [InboxModel.Group], back: Bool, toasts: Toasts) {
        let rows = gs.flatMap(\.items)
        guard !rows.isEmpty else { return }
        let ids = Set(rows.map(\.id))
        let before = Dictionary(rows.map { ($0.id, ($0.bool("archived"), $0.bool("read"))) }, uniquingKeysWith: { a, _ in a })
        setNotifications(ids) { n in n["archived"] = .bool(!back); if !back { n["read"] = true } }
        let title = back ? (gs.count == 1 ? "Moved back to your inbox" : "\(gs.count) moved back to your inbox") : (gs.count == 1 ? "Archived" : "\(gs.count) archived")
        toasts.push(Toast(title: title, actionLabel: "Undo") { [weak self] in
            self?.setNotifications(ids) { n in if let b = before[n.id] { n["archived"] = .bool(b.0); n["read"] = .bool(b.1) } }
        })
    }

    func inboxMarkAllRead(_ gs: [InboxModel.Group], toasts: Toasts) {
        let ids = Set(gs.flatMap(\.items).filter { !$0.bool("read") }.map(\.id))
        setNotifications(ids) { $0["read"] = true }
        toasts.push(Toast(title: "\(ids.count) marked read", actionLabel: "Undo") { [weak self] in self?.setNotifications(ids) { $0["read"] = false } })
    }

    /// Adds or removes my reaction on a comment.
    func inboxToggleReaction(_ taskId: String, _ commentId: String, _ key: String = "like") {
        edit { s in
            guard let i = s.comments[taskId]?.firstIndex(where: { $0.id == commentId }) else { return }
            var r = s.comments[taskId]?[i].doc("reactions") ?? [:]
            var list = r.strings(key)
            if list.contains(s.userId) { list.removeAll { $0 == s.userId } } else { list.append(s.userId) }
            r[key] = .strings(list)
            s.comments[taskId]?[i]["reactions"] = .object(r)
        }
    }

    // MARK: reminders

    static func inboxReminders(_ v: JSONValue) -> [String: InboxReminder] {
        var out: [String: InboxReminder] = [:]
        for r in v.array {
            if let t = r["taskId"].string, let at = r["at"].double { out[t] = InboxReminder(id: r["id"].string ?? "", taskId: t, at: at) }
        }
        return out
    }

    func inboxSetReminder(_ taskId: String, at: Double, toasts: Toasts) async {
        do {
            // The sample workspace has no server; like the web demo, setting one quietly succeeds.
            if !isDemo { try await mutation("inbox:setReminder", ["taskId": .string(taskId), "at": .number(at)]) }
            toasts.push(Toast(tone: .success, title: "Reminder set for " + InboxModel.fmtWhen(at)))
        } catch { reminderFailed(error, toasts) }
    }

    func inboxClearReminder(_ r: InboxReminder, toasts: Toasts) async {
        do {
            if !isDemo { try await mutation("inbox:clearReminder", ["id": .string(r.id)]) }
            toasts.push(Toast(title: "Reminder cancelled"))
        } catch { reminderFailed(error, toasts) }
    }

    private func reminderFailed(_ error: Error, _ toasts: Toasts) {
        toasts.push(Toast(tone: .error, title: "Couldn’t set the reminder", description: WorkText.error(error)))
    }
}
