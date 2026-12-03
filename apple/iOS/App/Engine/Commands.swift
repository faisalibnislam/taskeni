import Foundation
import Observation
import TaskeniKit

/// A toast (controller.jsx `pushToast`, src/ds/overlays/Toast.jsx).
struct Toast: Identifiable, Equatable {
    enum Tone { case info, success, warning, error }
    let id = UUID()
    var tone: Tone = .info
    var title: String
    var description: String?
    var actionLabel: String?
    var action: (() -> Void)?

    static func == (a: Toast, b: Toast) -> Bool { a.id == b.id }
}

@MainActor
@Observable
final class Toasts {
    private(set) var items: [Toast] = []

    func push(_ t: Toast) {
        items.append(t)
        let id = t.id
        Task { try? await Task.sleep(for: .seconds(t.action == nil ? 4 : 7)); self.dismiss(id) }
    }

    func dismiss(_ id: UUID) { items.removeAll { $0.id == id } }
}

/// The web controller's task commands, ported (controller.jsx). Each changes the store like the
/// web does and goes through `Engine.edit`, so ops, history lines and toasts match.
extension Engine {
    /// `logAct`: a history line on the task, by me, now.
    static func logAct(_ s: inout AppState, _ taskId: String, _ text: String) {
        s.activity[taskId, default: []].append(["id": .string(UID.make("a")), "userId": .string(s.userId), "text": .string(text), "at": .nowMs])
    }

    /// Cards in a column, in order (`columnCards`).
    static func columnCards(_ s: AppState, _ listId: String) -> [Doc] {
        s.tasks.values.filter { $0.str("listId") == listId && !$0.bool("archived") }
            .sorted { ($0.num("order") ?? 0) < ($1.num("order") ?? 0) }
    }

    func toggleDone(_ id: String, toasts: Toasts? = nil) {
        var moved: String?
        edit { s in
            guard var t = s.tasks[id] else { return }
            let board = s.boards[t.string("boardId")] ?? [:]
            if !t.bool("done") {
                t["done"] = true
                t["completedAt"] = .nowMs
                s.tasks[id] = t
                Engine.logAct(&s, id, "marked this complete")
                if let to = board.str("completionListId"), let list = s.lists[to], t.str("listId") != to {
                    t["listId"] = .string(to)
                    t["order"] = .num(Engine.columnCards(s, to).count)
                    s.tasks[id] = t
                    Engine.logAct(&s, id, "moved this to " + list.string("name"))
                    moved = list.string("name")
                }
            } else {
                t["done"] = false
                t["completedAt"] = .null
                s.tasks[id] = t
                Engine.logAct(&s, id, "reopened this task")
            }
        }
        if let moved {
            toasts?.push(Toast(tone: .success, title: "Completed and moved to " + moved,
                               description: moved + " is this board’s completion list."))
        }
    }
}

extension Engine {
    /// `notify`: a notification for someone, from me, on a task (newest first).
    static func notify(_ s: inout AppState, _ userId: String, _ kind: String, _ t: Doc, _ text: String) {
        s.notifications.insert(["id": .string(UID.make("n")), "userId": .string(userId), "kind": .string(kind), "taskId": .string(t.id),
                                "boardId": t["boardId"] ?? .null, "actorId": .string(s.userId), "text": .string(text), "at": .nowMs, "read": false], at: 0)
    }

    /// `mentionsIn`: people whose first name follows an @.
    static func mentions(in body: String, _ s: AppState) -> [String] {
        s.users.values.compactMap { u in
            let first = String(u.string("name").split(separator: " ").first ?? "")
            guard !first.isEmpty, let re = try? Regex("@" + NSRegularExpression.escapedPattern(for: first) + "\\b").ignoresCase() else { return nil }
            return body.contains(re) ? u.id : nil
        }
    }

    /// `addComment`: posts as me, follows the task, notifies mentions and followers.
    func addComment(_ taskId: String, _ body: String, toasts: Toasts? = nil) {
        edit { s in
            guard var t = s.tasks[taskId] else { return }
            let me = s.userId
            s.comments[taskId, default: []].append(["id": .string(UID.make("c")), "authorId": .string(me), "body": .string(body),
                                                    "createdAt": .nowMs, "editedAt": .null, "reactions": .object([:]), "pin": .null])
            var followers = t.strings("followers")
            if !followers.contains(me) { followers.append(me) }
            t["followers"] = .strings(followers)
            t["updatedAt"] = .nowMs
            s.tasks[taskId] = t
            let mentioned = Engine.mentions(in: body, s)
            for id in mentioned where id != me { Engine.notify(&s, id, "mention", t, "mentioned you on") }
            for id in followers where id != me && !mentioned.contains(id) { Engine.notify(&s, id, "comment", t, "commented on") }
        }
        toasts?.push(Toast(tone: .success, title: "Comment posted"))
    }

    /// `setAssignees`.
    func setAssignees(_ taskId: String, _ ids: [String]) {
        edit { s in
            guard var t = s.tasks[taskId] else { return }
            let added = ids.filter { !t.strings("assigneeIds").contains($0) }
            t["assigneeIds"] = .strings(ids)
            var f = t.strings("followers")
            for id in ids where !f.contains(id) { f.append(id) }
            t["followers"] = .strings(f)
            s.tasks[taskId] = t
            for id in added where id != s.userId { Engine.notify(&s, id, "assigned", t, "assigned you to") }
            Engine.logAct(&s, taskId, "changed the assignees")
        }
    }

    /// `setDue`.
    func setDue(_ taskId: String, _ iso: String?) {
        edit { s in
            guard s.tasks[taskId] != nil else { return }
            s.tasks[taskId]?["dueDate"] = iso.map(JSONValue.string) ?? .null
            Engine.logAct(&s, taskId, iso.map { "moved the due date to " + T.fmtShort($0) } ?? "cleared the due date")
        }
    }

    /// Marks notifications read or not, archived, bookmarked (Inbox).
    func setNotifications(_ ids: Set<String>, _ change: @escaping (inout Doc) -> Void) {
        edit { s in
            for i in s.notifications.indices where ids.contains(s.notifications[i].id) { change(&s.notifications[i]) }
        }
    }
}

/// `dueInfo` (HomeExtras.jsx): "2 days late", "Today", "Tomorrow", "In 3 days", or the date.
func dueInfo(_ t: Doc, today: String = T.todayISO()) -> (status: String, label: String)? {
    guard let due = t.str("dueDate"), !due.isEmpty else { return nil }
    if t.bool("done") { return ("done", T.fmtShort(due)) }
    let days = Calendar.current.dateComponents([.day], from: T.fromISO(today), to: T.fromISO(due)).day ?? 0
    if days < 0 { return ("overdue", -days == 1 ? "1 day late" : "\(-days) days late") }
    if days == 0 { return ("today", "Today") }
    if days == 1 { return ("soon", "Tomorrow") }
    if days <= 7 { return ("soon", "In \(days) days") }
    return ("later", T.fmtShort(due))
}
