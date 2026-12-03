import Foundation

/// src/shared/core.ts and src/app-view/store.js (the web's `T` namespace): dates as local
/// YYYY-MM-DD strings, labels, and who can see what. Ported function for function.
enum T {
    static let mon = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    static let monLong = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    static let dow = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    static let dowLong = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

    private static let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = .current; return c }()

    static func pad(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }

    static func toISO(_ d: Date) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: d)
        return "\(c.year!)-\(pad(c.month!))-\(pad(c.day!))"
    }

    static func fromISO(_ s: String) -> Date {
        let p = s.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return Date() }
        return cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2])) ?? Date()
    }

    static func todayISO() -> String { toISO(Date()) }

    static func addDays(_ s: String, _ n: Int) -> String {
        toISO(cal.date(byAdding: .day, value: n, to: fromISO(s)) ?? fromISO(s))
    }

    static func weekday(_ s: String) -> Int { cal.component(.weekday, from: fromISO(s)) - 1 }

    static func fmtShort(_ s: String?) -> String {
        guard let s, !s.isEmpty else { return "" }
        let c = cal.dateComponents([.month, .day], from: fromISO(s))
        return "\(mon[c.month! - 1]) \(c.day!)"
    }

    static func fmtLong(_ s: String?) -> String {
        guard let s, !s.isEmpty else { return "" }
        let c = cal.dateComponents([.year, .month, .day], from: fromISO(s))
        return "\(mon[c.month! - 1]) \(c.day!), \(c.year!)"
    }

    static func fmtWeekdayLong(_ s: String?) -> String {
        guard let s, !s.isEmpty else { return "" }
        let d = fromISO(s)
        let c = cal.dateComponents([.month, .day, .weekday], from: d)
        return "\(dow[c.weekday! - 1]), \(mon[c.month! - 1]) \(c.day!)"
    }

    static func fmtTime(_ hhmm: String?) -> String {
        guard let hhmm, !hhmm.isEmpty else { return "" }
        let p = hhmm.split(separator: ":").compactMap { Int($0) }
        guard p.count >= 2 else { return "" }
        let h12 = p[0] % 12 == 0 ? 12 : p[0] % 12
        return "\(h12):\(pad(p[1])) \(p[0] >= 12 ? "PM" : "AM")"
    }

    /// Today / Tomorrow / Yesterday / Sep 18.
    static func dueLabel(_ iso: String?, today: String) -> String {
        guard let iso, !iso.isEmpty else { return "" }
        if iso == today { return "Today" }
        if iso == addDays(today, 1) { return "Tomorrow" }
        if iso == addDays(today, -1) { return "Yesterday" }
        return fmtShort(iso)
    }

    /// overdue / today / soon (within 3 days) / later / done.
    static func dueStatus(_ iso: String?, today: String, done: Bool = false) -> String {
        guard let iso, !iso.isEmpty else { return "later" }
        if done { return "done" }
        if iso < today { return "overdue" }
        if iso == today { return "today" }
        if iso <= addDays(today, 3) { return "soon" }
        return "later"
    }

    static func relTime(_ at: Double, now: Double = Clock.nowMs) -> String {
        let s = max(1, Int(((now - at) / 1000).rounded()))
        if s < 60 { return "just now" }
        let m = Int((Double(s) / 60).rounded())
        if m < 60 { return m == 1 ? "1 minute ago" : "\(m) minutes ago" }
        let h = Int((Double(m) / 60).rounded())
        if h < 24 { return h == 1 ? "1 hour ago" : "\(h) hours ago" }
        let d = Int((Double(h) / 24).rounded())
        if d < 7 { return d == 1 ? "yesterday" : "\(d) days ago" }
        return fmtLong(toISO(Date(timeIntervalSince1970: at / 1000)))
    }

    /// 42 days starting on the Sunday on or before the 1st (`monthGrid`).
    static func monthGrid(year: Int, month: Int) -> [String] {
        let first = cal.date(from: DateComponents(year: year, month: month + 1, day: 1))!
        let start = addDays(toISO(first), -(cal.component(.weekday, from: first) - 1))
        return (0..<42).map { addDays(start, $0) }
    }

    // MARK: access (store.js)

    static func canSeeBoardWith(_ board: Doc, role: String?, userId: String) -> Bool {
        guard let role else { return false }
        if role == "guest" { return board.strings("memberIds").contains(userId) }
        if board.str("visibility") == "workspace" { return true }
        return board.strings("memberIds").contains(userId)
    }

    static func canSeeBoard(_ s: AppState, _ board: Doc?, _ userId: String) -> Bool {
        guard let board, !board.bool("stub") else { return false }
        let role = s.workspaces[board.string("wsId")]?.doc("roles").str(userId)
        return canSeeBoardWith(board, role: role, userId: userId)
    }

    /// Boards in the open workspace I can see, by name.
    static func visibleBoards(_ s: AppState, _ userId: String) -> [Doc] {
        s.boards.values
            .filter { $0.str("wsId") == s.currentWorkspaceId && canSeeBoard(s, $0, userId) }
            .sorted { $0.string("name").localizedCompare($1.string("name")) == .orderedAscending }
    }

    /// Tasks on boards I can see, plus those placed on them; each task once.
    static func visibleTasks(_ s: AppState, _ userId: String) -> [Doc] {
        let ok = Set(visibleBoards(s, userId).filter { !$0.bool("archived") }.map(\.id))
        let placed = Set(s.placements.values.filter { ok.contains($0.string("boardId")) }.map { $0.string("taskId") })
        return s.tasks.values.filter { !$0.bool("archived") && (ok.contains($0.string("boardId")) || placed.contains($0.id)) }
    }

    static func roleOf(_ s: AppState, _ userId: String) -> String {
        s.workspace?.doc("roles").str(userId) ?? "member"
    }
}
