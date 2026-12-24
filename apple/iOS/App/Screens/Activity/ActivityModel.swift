import Foundation
import TaskeniKit

/// The Activities page's filters (the web's `act…` UI state).
struct ActivityFilter: Equatable {
    var range = "month"
    var from: String?
    var to: String?
    var person = "all"
    var board = "all"
    var scope = "all"
    var kinds: [String] = []
    var q = ""
    var limit = 60

    /// Everything but the date range.
    mutating func clear() { person = "all"; board = "all"; scope = "all"; kinds = []; q = ""; limit = 60 }
}

/// The range picked: this month (default), this year, or custom days (both included), in ms.
struct ActivityRange: Equatable {
    let kind: String
    let fromISO: String
    let toISO: String
    let from: Double
    let to: Double

    init(_ f: ActivityFilter, today: String = T.todayISO()) {
        kind = ["year", "custom"].contains(f.range) ? f.range : "month"
        var lo = kind == "year" ? today.prefix(4) + "-01-01" : today.prefix(8) + "01", hi = today
        if kind == "custom" {
            let a = f.from ?? T.addDays(today, -29), b = f.to ?? today
            (lo, hi) = a <= b ? (a, b) : (b, a)
        }
        fromISO = lo; toISO = hi
        from = T.fromISO(lo).timeIntervalSince1970 * 1000
        to = T.fromISO(T.addDays(hi, 1)).timeIntervalSince1970 * 1000
    }

    var label: String {
        switch kind {
        case "year": "this year"
        case "custom": "from " + T.fmtShort(fromISO) + " to " + T.fmtShort(toISO)
        default: "this month"
        }
    }
}

/// Activities (features/activity/ActivityPage.jsx): what each history line means, the updates in a
/// range, and their days. Several changes by one person on one task within an hour are one row.
enum ActivityModel {
    struct Kind: Identifiable { let id: String; let label: String; let icon: String }
    static let kinds = [
        Kind(id: "done", label: "Finished", icon: "circle-check"), Kind(id: "moved", label: "Moved", icon: "arrow-right"),
        Kind(id: "comment", label: "Comments", icon: "message-square"), Kind(id: "assigned", label: "Assigned", icon: "user"),
        Kind(id: "due", label: "Due dates", icon: "calendar"), Kind(id: "created", label: "Created", icon: "plus"),
        Kind(id: "other", label: "Other", icon: "pencil"),
    ]
    /// The day header's summary, in this order.
    private static let summaryWords = [("done", "finished", "finished"), ("moved", "moved", "moved"), ("comment", "comment", "comments"),
                                       ("created", "new", "new"), ("assigned", "reassigned", "reassigned"), ("due", "due date", "due dates")]

    struct Change: Equatable {
        var kind: String
        var label: String?
        var from: String?
        var to: String?
        var due: String?
    }

    struct Entry: Identifiable {
        let id: String
        let at: Double
        let userId: String
        let task: Doc
        let change: Change
        var body = ""
        var kind: String { change.kind }

        /// Where in the task the update is.
        var focus: String {
            switch kind { case "comment": "c-" + id; case "due": "tf-due"; case "assigned": "tf-assignees"; default: "a-" + id }
        }

        /// The change in words, for search and for Keni AI.
        var text: String {
            let c = change
            switch kind {
            case "comment": return "commented: " + body
            case "moved": return (c.label.map { $0 + " " } ?? "Moved ") + (c.from.map { $0 + " → " } ?? "") + (c.to.map { (c.label == nil ? "" : "to ") + $0 } ?? "")
            case "done": return "Finished" + (c.to.map { " (moved to " + $0 + ")" } ?? "")
            case "due": return c.label ?? "Due " + (c.due ?? "")
            default: return c.label ?? ""
            }
        }
    }

    struct Row: Identifiable { let id: String; var items: [Entry] }
    struct Day: Identifiable {
        let id: String
        var rows: [Row] = []
        var counts: [String: Int] = [:]

        /// "2 finished · 1 comment".
        var summary: String {
            let parts = summaryWords.compactMap { k, one, many in counts[k].map { "\($0) " + ($0 == 1 ? one : many) } }
            return parts.isEmpty ? "\(counts.values.reduce(0, +)) updates" : parts.joined(separator: " · ")
        }
    }

    /// `parse`: a history line's kind and the parts worth showing.
    static func parse(_ s: String) -> Change {
        if let m = s.wholeMatch(of: /moved this from (.+) to (.+)/) { return Change(kind: "moved", from: String(m.1), to: String(m.2)) }
        if let m = s.wholeMatch(of: /completed this task by moving it to (.+)/) { return Change(kind: "done", to: String(m.1)) }
        if s.hasPrefix("marked this complete") { return Change(kind: "done") }
        if let m = s.wholeMatch(of: /reopened this task(?: by moving it to (.+))?/) { return Change(kind: "moved", label: "Reopened", to: m.1.map(String.init)) }
        if let m = s.wholeMatch(of: /moved this to (.+)/) { return Change(kind: "moved", to: String(m.1)) }
        if let m = s.wholeMatch(of: /moved the due date to (.+)/) {
            let d = String(m.1)
            return Change(kind: "due", due: d.wholeMatch(of: /\d{4}-\d\d-\d\d/) == nil ? d : T.fmtShort(d))
        }
        if s.hasPrefix("cleared the due date") { return Change(kind: "due", label: "Cleared the due date") }
        if s.contains("assignee") || s.contains("assigned") { return Change(kind: "assigned", label: "Changed who has it") }
        if s.hasPrefix("created this task") { return Change(kind: "created", label: "Created") }
        let rest = String(s.dropFirst()).replacing(/ this task\b/, with: " the task", maxReplacements: 1).replacing(/ this\b/, with: "", maxReplacements: 1)
        return Change(kind: "other", label: s.prefix(1).uppercased() + rest)
    }

    /// Every update in range on the tasks in scope, newest first: from the app's own tasks, or, for a
    /// range past the 60 days the app holds, from the server (`app:activityRange`).
    static func entries(_ s: AppState, _ f: ActivityFilter, _ range: ActivityRange, remote: JSONValue? = nil, now: Double = Clock.nowMs) -> [Entry] {
        let end = min(range.to, now + 10 * 60_000) // a device's clock ahead: ignore what's dated later
        let keep = { (t: Doc) in
            (f.board == "all" || t.str("boardId") == f.board)
                && (f.scope != "mine" || t.strings("assigneeIds").contains(s.userId)) && (f.scope != "following" || t.strings("followers").contains(s.userId))
        }
        var out: [Entry] = []
        let add = { (t: Doc, a: Doc) in
            let at = a.num("at") ?? 0, who = a.string("userId"), text = a.string("text")
            guard at >= range.from, at < end, !text.hasPrefix("commented on"), f.person == "all" || who == f.person else { return }
            out.append(Entry(id: a.id, at: at, userId: who, task: t, change: parse(text)))
        }
        let addComment = { (t: Doc, c: Doc) in
            let at = c.num("createdAt") ?? 0, who = c.string("authorId")
            guard at >= range.from, at < end, f.person == "all" || who == f.person else { return }
            out.append(Entry(id: c.id, at: at, userId: who, task: t, change: Change(kind: "comment"), body: c.string("body")))
        }
        if let remote {
            // The live task when the app has it, else the few fields the server sent.
            let stubs = Sync.byId(remote["tasks"].array.map(\.object))
            let task = { (id: String) -> Doc? in
                let live = s.tasks[id].flatMap { $0.bool("archived") ? nil : $0 }
                guard let t = live ?? stubs[id], !t.bool("archived"), keep(t) else { return nil }
                return t
            }
            for a in remote["activity"].array.map(\.object) { if let t = task(a.string("taskId")) { add(t, a) } }
            for c in remote["comments"].array.map(\.object) { if let t = task(c.string("taskId")) { addComment(t, c) } }
        } else {
            for t in WorkText.visibleTasks(s) where keep(t) {
                for a in s.activity[t.id] ?? [] { add(t, a) }
                for c in s.comments[t.id] ?? [] { addComment(t, c) }
            }
        }
        return out.stableSorted { $0.at > $1.at }
    }

    static func search(_ list: [Entry], _ q: String, _ s: AppState) -> [Entry] {
        let words = q.lowercased().split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return list }
        return list.filter { e in
            let hay = [e.task.string("title"), e.task.string("key"), s.boards[e.task.string("boardId")]?.string("name") ?? "",
                       s.users[e.userId]?.string("name") ?? "", e.text].joined(separator: " ").lowercased()
            return words.allSatisfy { hay.contains($0) }
        }
    }

    static func counts(_ list: [Entry]) -> [String: Int] { list.reduce(into: [:]) { $0[$1.kind, default: 0] += 1 } }

    /// Days of rows; a row is one update, or a burst.
    static func days(_ list: [Entry]) -> [Day] {
        var days: [Day] = []
        var open: [String: Int] = [:]
        for e in list {
            let iso = T.toISO(Date(timeIntervalSince1970: e.at / 1000))
            if days.last?.id != iso { days.append(Day(id: iso)); open = [:] }
            let d = days.count - 1, key = e.userId + "|" + e.task.id
            days[d].counts[e.kind, default: 0] += 1
            if e.kind != "comment", let r = open[key], days[d].rows[r].items[0].at - e.at <= 3_600_000 {
                days[d].rows[r].items.append(e)
                continue
            }
            if e.kind != "comment" { open[key] = days[d].rows.count }
            days[d].rows.append(Row(id: e.id, items: [e]))
        }
        return days
    }

    /// Rows up to the limit; the last day may be cut, its summary stays whole.
    static func shown(_ days: [Day], limit: Int) -> [Day] {
        var left = limit, out: [Day] = []
        for var d in days where left > 0 {
            let n = d.rows.count
            d.rows = Array(d.rows.prefix(left))
            out.append(d)
            left -= n
        }
        return out
    }

    static func dayLabel(_ iso: String, today: String = T.todayISO()) -> String {
        iso == today ? "Today" : iso == T.addDays(today, -1) ? "Yesterday" : T.fmtWeekdayLong(iso)
    }

    static func time(_ ms: Double) -> String { Date(timeIntervalSince1970: ms / 1000).formatted(date: .omitted, time: .shortened) }
}
