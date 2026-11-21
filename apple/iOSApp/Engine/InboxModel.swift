import Foundation
import TaskeniKit

/// One Inbox card: a task (or a lone update without one) and its updates, newest first.
struct InboxGroup: Identifiable, Equatable {
    let id: String
    let task: NotificationItem.TaskRef?
    var items: [NotificationItem]
    var unread: Bool { items.contains { !$0.read } }
    var bookmarked: Bool { items.contains { $0.isBookmarked } }
    var newest: NotificationItem { items[0] }
}

/// The Inbox's tabs, kinds, filters and grouping (the web's Inbox rules). No views.
enum InboxModel {
    struct Tab: Identifiable, Hashable { let value: String; let label: String; let icon: String; var id: String { value } }
    static let tabs: [Tab] = [
        Tab(value: "activity", label: String(localized: "All"), icon: "inbox"),
        Tab(value: "bookmarks", label: String(localized: "Bookmarks"), icon: "bookmark"),
        Tab(value: "mentions", label: String(localized: "Mentioned"), icon: "at-sign"),
        Tab(value: "assigned", label: String(localized: "Assigned to me"), icon: "user-plus"),
        Tab(value: "archive", label: String(localized: "Archive"), icon: "archive"),
    ]

    struct Kind: Identifiable, Hashable { let value: String; let label: String; let icon: String; let match: [String]; var id: String { value } }
    static let kinds: [Kind] = [
        Kind(value: "comment", label: String(localized: "Comments"), icon: "message-square", match: ["comment"]),
        Kind(value: "mention", label: String(localized: "Mentions"), icon: "at-sign", match: ["mention"]),
        Kind(value: "assigned", label: String(localized: "Assigned"), icon: "user-plus", match: ["assigned"]),
        Kind(value: "deadline", label: String(localized: "Due dates"), icon: "clock", match: ["deadline"]),
        Kind(value: "nudge", label: String(localized: "Nudges"), icon: "bell", match: ["nudge"]),
        Kind(value: "reminder", label: String(localized: "Reminders"), icon: "alarm-clock", match: ["reminder"]),
        Kind(value: "alert", label: String(localized: "Alerts"), icon: "triangle-alert", match: ["team", "system", "automation", "form"]),
    ]
    static func kind(of raw: String) -> Kind? { kinds.first { $0.match.contains(raw) } }
    private static let kindValue: [String: String] = Dictionary(kinds.flatMap { k in k.match.map { ($0, k.value) } }, uniquingKeysWith: { a, _ in a })

    static func inTab(_ tab: String, _ n: NotificationItem) -> Bool {
        switch tab {
        case "bookmarks": return n.isBookmarked
        case "mentions": return !n.isArchived && n.kind == "mention"
        case "assigned": return !n.isArchived && n.kind == "assigned"
        case "archive": return n.isArchived
        default: return !n.isArchived
        }
    }

    /// The tab, filters and (debounced) search words, with the Inbox revision.
    struct Key: Hashable {
        var revision: Int
        var tab = "activity"
        var unreadOnly = false
        var kinds: Set<String> = []
        var person = "all"
        var board = "all"
        var words: [String] = []
        var isFiltered: Bool { unreadOnly || !kinds.isEmpty || person != "all" || board != "all" || !words.isEmpty }
        /// The same without the revision (what paging restarts its count on).
        var filters: Key { var k = self; k.revision = 0; return k }
    }

    static func words(_ query: String) -> [String] { query.lowercased().split(separator: " ").map(String.init) }

    @MainActor
    static func pass(_ n: NotificationItem, _ key: Key, state: AppState) -> Bool {
        guard inTab(key.tab, n) else { return false }
        if !key.kinds.isEmpty, !key.kinds.contains(kindValue[n.kind] ?? "") { return false }
        if key.person != "all", n.actor?.id != key.person { return false }
        if key.board != "all", (n.task?.boardId ?? n.boardId) != key.board { return false }
        if !key.words.isEmpty {
            let hay = state.inboxSearchText(n)
            if !key.words.allSatisfy({ hay.contains($0) }) { return false }
        }
        return true
    }

    struct List: Equatable {
        var groups: [InboxGroup] = []
        var loadedUnread = 0
    }

    /// The cards for the tab and filters, newest first, and their unread rows.
    @MainActor
    static func list(_ all: [NotificationItem], _ key: Key, state: AppState) -> List {
        var order: [String] = []
        var by: [String: InboxGroup] = [:]
        for n in all where pass(n, key, state: state) {
            let id = n.task?.id ?? n.id
            if by[id] == nil { order.append(id); by[id] = InboxGroup(id: id, task: n.task, items: []) }
            by[id]!.items.append(n)
        }
        var out = order.compactMap { by[$0] }
        for i in out.indices { out[i].items.sort { $0.at > $1.at } }
        if key.unreadOnly { out = out.filter(\.unread) }
        out.sort { $0.items[0].at > $1.items[0].at }
        return List(groups: out, loadedUnread: out.reduce(0) { $0 + $1.items.count(where: { !$0.read }) })
    }

    struct Base {
        var counts: [String: Int] = [:]
        var reminders: [String: InboxReminder] = [:]
        var people: [Person] = []
        var boards: [(id: String, name: String)] = []
    }

    /// Every tab's count in one pass, each task's reminder, and the filters' people and boards.
    static func base(_ box: NotificationsResponse?) -> Base {
        let all = box?.items ?? []
        var sets: [String: Set<String>] = [:]
        var seenPeople = Set<String>(), seenBoards = Set<String>()
        var people: [Person] = [], boards: [(id: String, name: String)] = []
        let tabValues = tabs.map(\.value)
        for n in all {
            for t in tabValues where inTab(t, n) && (t == "archive" || t == "bookmarks" || !n.read) {
                sets[t, default: []].insert(n.task?.id ?? n.id)
            }
            if let a = n.actor, seenPeople.insert(a.id).inserted { people.append(a) }
            if let t = n.task, seenBoards.insert(t.boardId).inserted { boards.append((t.boardId, t.board)) }
        }
        people.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return Base(counts: sets.mapValues(\.count),
                    reminders: Dictionary((box?.reminders ?? []).map { ($0.taskId, $0) }, uniquingKeysWith: { a, _ in a }),
                    people: people, boards: boards)
    }

    /// Where in the task an update points: its comment, Assignees, or Due date.
    static func focus(_ n: NotificationItem) -> String? {
        if let c = n.comment { return "c-" + c.id }
        if n.kind == "assigned" { return "tf-assignees" }
        if n.kind == "deadline" { return "tf-due" }
        return nil
    }

    /// Quick reminder times: later today (3 hours on, to the quarter hour, same day only),
    /// tomorrow at 9:00 and next Monday at 9:00.
    static func quickReminders(_ now: Date = .now) -> [(id: String, label: String, at: Date)] {
        let cal = Calendar.current
        let later = Date(timeIntervalSince1970: (ceil((now.timeIntervalSince1970 + 3 * 3600) / 900) * 900))
        let at9 = { (d: Date) in cal.date(bySettingHour: 9, minute: 0, second: 0, of: d)! }
        let tomorrow = at9(cal.date(byAdding: .day, value: 1, to: now)!)
        let wd = cal.component(.weekday, from: now) // 1 = Sunday
        let ahead = ((9 - wd) % 7 == 0) ? 7 : (9 - wd) % 7
        let monday = at9(cal.date(byAdding: .day, value: ahead, to: now)!)
        var out: [(String, String, Date)] = []
        if cal.isDate(later, inSameDayAs: now) { out.append(("later", String(localized: "Later today"), later)) }
        out.append(("tomorrow", String(localized: "Tomorrow"), tomorrow))
        out.append(("monday", String(localized: "Next Monday"), monday))
        return out
    }
}

/// Remembers the Inbox's last derived values per key, so a keystroke or a sheet doesn't regroup
/// every loaded row. Not observed: reading it in `body` is safe.
@MainActor
final class InboxDerived {
    private var listKey: InboxModel.Key?
    private var listValue = InboxModel.List()
    private var baseRevision: Int?
    private var baseValue = InboxModel.Base()

    func list(_ key: InboxModel.Key, make: () -> InboxModel.List) -> InboxModel.List {
        if key != listKey { listValue = make(); listKey = key }
        return listValue
    }

    func base(_ revision: Int, make: () -> InboxModel.Base) -> InboxModel.Base {
        if revision != baseRevision { baseValue = make(); baseRevision = revision }
        return baseValue
    }
}
