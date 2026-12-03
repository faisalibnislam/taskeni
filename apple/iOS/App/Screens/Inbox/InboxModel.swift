import SwiftUI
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
        var latest: Doc { items.first { !$0.bool("read") } ?? items[0] }
    }

    /// One card per task, newest first, unread first.
    static func groups(_ list: [Doc], in s: AppState) -> [Group] {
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
        var out = order.compactMap { map[$0] }
        for i in out.indices { out[i].items.sort { ($0.num("at") ?? 0) > ($1.num("at") ?? 0) } }
        out.sort { a, b in
            if a.unread != b.unread { return a.unread }
            return (a.items[0].num("at") ?? 0) > (b.items[0].num("at") ?? 0)
        }
        return out
    }

    /// The comment a comment or mention is about (`commentFor`).
    static func comment(for n: Doc, in s: AppState) -> Doc? {
        guard let tid = n.str("taskId"), ["comment", "mention"].contains(n.string("kind")) else { return nil }
        let actor = n.str("actorId"), at = n.num("at") ?? 0, mention = n.str("kind") == "mention"
        var best: Doc?
        for c in s.comments[tid] ?? [] where c.str("authorId") == actor {
            let body = c.string("body")
            if mention, let b = best, b.string("body").contains("@"), !body.contains("@") { continue }
            if best == nil || abs((c.num("createdAt") ?? 0) - at) < abs((best!.num("createdAt") ?? 0) - at)
                || (mention && body.contains("@") && !(best!.string("body").contains("@"))) { best = c }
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

    /// Opening a card: everything on it read, then its task (or the Team page / Members).
    @MainActor static func open(_ g: Group, engine: Engine, router: Router) {
        let ids = Set(g.items.map(\.id))
        engine.edit { s in
            for i in s.notifications.indices where ids.contains(s.notifications[i].id) { s.notifications[i]["read"] = true }
        }
        let n = g.latest
        if let t = g.task { router.open(path: "/b/\(t.string("boardId"))/t/\(t.id)") }
        else if n.str("kind") == "team" { router.go(.team(nil)) }
        else { router.go(.members) }
    }
}

/// One update on an inbox card (`Update`): who, what, when, unread dot, the comment under it.
struct InboxUpdate: View {
    let n: Doc
    let task: Doc?
    var compact = true
    @Environment(Engine.self) private var engine

    var body: some View {
        let s = engine.state
        let who = n.str("actorId").flatMap { s.users[$0] }
        let c = InboxModel.comment(for: n, in: s)
        HStack(alignment: .top, spacing: 12) {
            if let who {
                TKAvatar(name: who.string("name"), src: who.str("avatar"), color: who.str("color"), size: .sm)
            } else {
                TKIcon(InboxModel.kind(of: n.string("kind"))?.icon ?? "bell", size: 14)
                    .foregroundStyle(TK.textSecondary)
                    .frame(width: 28, height: 28).background(TK.surfaceMuted, in: .circle)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(InboxModel.line(n, task: task, in: s))
                        .font(.custom(n.bool("read") ? "Geist-Regular" : "Geist-Medium", size: 13, relativeTo: .subheadline))
                        .foregroundStyle(TK.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(T.relTime(n.num("at") ?? Clock.nowMs)).tkFont(.meta).foregroundStyle(TK.textTertiary).lineLimit(1)
                    if !n.bool("read") { Circle().fill(TK.textDanger).frame(width: 8, height: 8).accessibilityLabel(Text("Unread")) }
                }
                if let c {
                    Text(c.string("body"))
                        .tkFont(compact ? .meta : .bodySm)
                        .foregroundStyle(compact ? TK.textSecondary : TK.textPrimary)
                        .lineLimit(compact ? 2 : 4)
                        .padding(.vertical, compact ? 4 : 8).padding(.horizontal, compact ? 8 : 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(TK.surfacePage, in: .rect(cornerRadius: compact ? 4 : 5))
                }
            }
        }
    }
}
