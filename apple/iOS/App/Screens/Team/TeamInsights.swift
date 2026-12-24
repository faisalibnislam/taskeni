import Foundation
import TaskeniKit

/// What the Insights tab shows, worked out from the same index (features/home/HomeExtras.jsx and
/// the controller's `ov`/`bb`). Each struct is one card.

/// "Every board at a glance": the week so far (src/shared/weekly.ts `weeklyReview`) and each
/// board's last 14 days.
@MainActor
struct TeamGlance {
    struct Week { var done: [TeamTask] = [], slipped: [TeamTask] = [], next: [TeamTask] = [] }
    struct Row: Identifiable {
        let board: Doc
        let total: Int, percent: Int
        /// The counts at the end of each of the last 14 days.
        let done, open, overdue: [Int]
        let week: Week
        var id: String { board.id }
        var name: String { board.string("name") }
    }

    let from: String, to: String
    let done, slipped, started, created, next: [TeamTask]
    /// Boards with work this week, in the order the week's work names them.
    let weekOrder: [String]
    let weeks: [String: Week]
    let rows: [Row]
    /// One scale for every small chart.
    let peak: Int

    init(_ x: TeamIndex) {
        let today = x.today, dow = T.weekday(today)
        let monday = T.addDays(today, dow == 0 ? -6 : 1 - dow)
        let start = TeamIndex.start(of: monday), nextFrom = T.addDays(monday, 7), nextTo = T.addDays(monday, 13)
        from = monday; to = today
        let started = x.all.filter { t in
            !x.firstLists.contains(t.listId) && (x.state.activity[t.id] ?? []).contains {
                let text = $0.string("text")
                return ($0.num("at") ?? 0) >= start && (text.hasPrefix("moved this from") || text.hasPrefix("moved this to"))
            }
        }
        let done = x.all.filter { $0.done && $0.completedAt >= start }
        let slipped = x.live.filter { t in t.due.map { $0 >= monday && $0 < today } ?? false }
        let next = x.live.filter { t in t.due.map { $0 >= nextFrom && $0 <= nextTo } ?? false }
        self.done = done; self.slipped = slipped; self.started = started; self.next = next
        created = x.all.filter { $0.createdAt >= start }
        var weeks: [String: Week] = [:], order: [String] = []
        func add(_ t: TeamTask, _ key: WritableKeyPath<Week, [TeamTask]>) {
            if weeks[t.boardId] == nil { weeks[t.boardId] = Week(); order.append(t.boardId) }
            weeks[t.boardId]?[keyPath: key].append(t)
        }
        done.forEach { add($0, \.done) }; slipped.forEach { add($0, \.slipped) }; next.forEach { add($0, \.next) }
        self.weeks = weeks; weekOrder = order

        let days = (0..<14).map { T.addDays(today, $0 - 13) }
        let ends = days.map { TeamIndex.start(of: $0) + 86_399_999 }
        rows = x.boards.map { b in
            let ts = x.byBoard[b.id] ?? []
            var d = [Int](repeating: 0, count: 14), o = d, v = d
            for t in ts {
                let closedAt = t.done ? (t.completedAt > 0 ? t.completedAt : t.updatedAt) : Double.infinity
                for i in 0..<14 where t.createdAt <= ends[i] {
                    if closedAt <= ends[i] { d[i] += 1; continue }
                    o[i] += 1
                    if let due = t.due, due < days[i] { v[i] += 1 }
                }
            }
            return Row(board: b, total: ts.count, percent: TeamMath.percent(d[13], of: ts.count), done: d, open: o, overdue: v, week: weeks[b.id] ?? Week())
        }
        peak = max(1, rows.flatMap { $0.done + $0.open + $0.overdue }.max() ?? 1)
    }

    /// The facts Keni AI sums up, one line per board.
    func facts(_ x: TeamIndex) -> String {
        let titles = { (ts: [TeamTask]) in ts.prefix(5).map(\.title).joined(separator: "; ") }
        var lines = ["Week \(T.fmtShort(from))–\(T.fmtShort(to)). Done: \(done.count). Overdue: \(slipped.count). Started: \(started.count). Created: \(created.count). Due next week: \(next.count)."]
        for id in weekOrder {
            guard let w = weeks[id] else { continue }
            lines.append("\(x.boardName(id)): done \(w.done.count) (\(titles(w.done))), overdue \(w.slipped.count) (\(titles(w.slipped))), next week \(w.next.count).")
        }
        return lines.joined(separator: "\n")
    }
}

/// "Team overview": when open work is due, and how urgent it is.
@MainActor
struct TeamBreakdown {
    let total: Int, donePercent: Int
    let live, overdue, soon, later, undated: [TeamTask]
    let urgent, high, medium, low: [TeamTask]

    init(_ x: TeamIndex) {
        let live = x.live, week = T.addDays(x.today, 7), today = x.today
        total = x.all.count
        donePercent = TeamMath.percent(x.all.count - live.count, of: x.all.count)
        self.live = live
        overdue = live.filter(x.isOverdue)
        soon = live.filter { t in t.due.map { $0 >= today && $0 <= week } ?? false }
        later = live.filter { t in t.due.map { $0 > week } ?? false }
        undated = live.filter { $0.due == nil }
        urgent = live.filter { $0.priority == "urgent" }
        high = live.filter { $0.priority == "high" }
        medium = live.filter { $0.priority == "medium" }
        low = live.filter { $0.priority == "low" || $0.priority == "none" }
    }
}

struct TeamWeek: Identifiable, Sendable {
    let id: Int, lo: Double, hi: Double, label: String

    /// Eight rolling weeks ending today, oldest first (`weekWindows`).
    @MainActor static func last8(_ x: TeamIndex) -> [TeamWeek] {
        (0..<8).map { i in
            let hi = x.end - Double(7 - i) * 7 * TeamIndex.day
            return TeamWeek(id: i, lo: hi - 7 * TeamIndex.day, hi: hi, label: T.fmtShort(TeamIndex.iso(hi - 6 * TeamIndex.day)))
        }
    }

    func has(_ t: TeamTask) -> Bool { t.done && t.completedAt > lo && t.completedAt <= hi }
}

/// "Team insights": velocity, aging and stuck work, the on-time rate.
@MainActor
struct TeamPace {
    let weeks: [(week: TeamWeek, done: [TeamTask])]
    let peak: Int, thisWeek: Int, diff: Int
    let cycle: Double?
    let created14: Int, done14: Int
    let stuck, oldest: [TeamTask]
    let medianAge: Double?
    let rate, previousRate: Int?
    private let finished: [TeamTask]
    private let x: TeamIndex

    init(_ x: TeamIndex) {
        self.x = x
        let end = x.end, day = TeamIndex.day
        weeks = TeamWeek.last8(x).map { w in (w, x.all.filter(w.has)) }
        peak = max(1, weeks.map(\.done.count).max() ?? 1)
        thisWeek = weeks[7].done.count
        diff = TeamMath.round(Double(thisWeek) - Double(weeks.prefix(7).reduce(0) { $0 + $1.done.count }) / 7)
        cycle = TeamMath.median(x.all.filter { $0.done && $0.createdAt > 0 && $0.completedAt > end - 30 * day }.map { max(0, ($0.completedAt - $0.createdAt) / day) })
        created14 = x.all.count { $0.createdAt > end - 14 * day }
        done14 = x.all.count { $0.done && $0.completedAt > end - 14 * day }
        var idle: [String: Double] = [:]
        for t in x.live { idle[t.id] = Self.idle(t, x) }
        stuck = x.live.filter { idle[$0.id, default: 0] >= 7 }.teamSorted { idle[$1.id, default: 0] - idle[$0.id, default: 0] }
        oldest = x.live.teamSorted { Self.age($1, x) - Self.age($0, x) }
        medianAge = TeamMath.median(x.live.map { Self.age($0, x) })
        let finishedIn = { (lo: Double, hi: Double) in x.all.filter { $0.done && $0.due != nil && $0.completedAt > lo && $0.completedAt <= hi } }
        finished = finishedIn(end - 30 * day, end)
        rate = Self.rate(finished)
        previousRate = Self.rate(finishedIn(end - 60 * day, end - 30 * day))
    }

    var backlog: Int { created14 - done14 }

    static func age(_ t: TeamTask, _ x: TeamIndex) -> Double { max(0, (x.end - (t.createdAt > 0 ? t.createdAt : x.end)) / TeamIndex.day) }

    /// Days since the last update or comment (`lastTouched`).
    static func idle(_ t: TeamTask, _ x: TeamIndex) -> Double {
        var at = t.createdAt
        for a in x.state.activity[t.id] ?? [] { at = max(at, a.num("at") ?? 0) }
        for c in x.state.comments[t.id] ?? [] { at = max(at, c.num("createdAt") ?? 0) }
        return max(0, (x.end - at) / TeamIndex.day)
    }

    nonisolated static func onTime(_ t: TeamTask) -> Bool { t.due.map { t.completedAt <= TeamIndex.endOf($0) } ?? false }
    static func rate(_ ts: [TeamTask]) -> Int? { ts.isEmpty ? nil : TeamMath.percent(ts.count(where: onTime), of: ts.count) }

    struct Group: Identifiable {
        let id: String, name: String, tasks: [TeamTask], rate: Int
        var onTime: Int { tasks.count(where: TeamPace.onTime) }
    }

    /// The rate by board or by person, lowest first.
    func groups(byPerson: Bool) -> [Group] {
        var keys: [String] = [], map: [String: [TeamTask]] = [:]
        for t in finished {
            for k in byPerson ? t.assigneeIds : [t.boardId] {
                if map[k] == nil { keys.append(k) }
                map[k, default: []].append(t)
            }
        }
        return keys.map { k in
            let ts = map[k] ?? []
            return Group(id: k, name: byPerson ? x.person(k)?.name ?? "Someone" : x.boardName(k), tasks: ts, rate: Self.rate(ts) ?? 0)
        }.teamSorted { Double($0.rate != $1.rate ? $0.rate - $1.rate : $1.tasks.count - $0.tasks.count) }
    }
}

/// "Productivity deep dive": throughput by person, where work waits, quality and slippage.
@MainActor
struct TeamDeepDive {
    struct Series: Identifiable { let id: String, name: String, index: Int?, total: Int }
    struct Column: Identifiable {
        let week: TeamWeek
        let parts: [(series: Series, tasks: [TeamTask])]
        var count: Int { parts.reduce(0) { $0 + $1.tasks.count } }
        var id: Int { week.id }
    }
    struct Stage: Identifiable {
        let id: String, name: String, tasks: [TeamTask], average: Double, backlog: Bool
    }
    enum Pace { case faster, slower, same }

    let series: [Series]
    let columns: [Column]
    let peak: Int
    let stages: [Stage]
    let stagePeak: Double
    let reopened, rescheduled, urgentOld: [TeamTask]
    let urgentDays, otherDays: Double?
    let pace: Pace?

    init(_ x: TeamIndex) {
        let day = TeamIndex.day, end = x.end
        let weeks = TeamWeek.last8(x)
        let doneBy = { (id: String, w: TeamWeek) in (x.byPerson[id] ?? []).filter(w.has) }
        // The top five by eight-week total by name, everyone else together.
        let totals = x.members.map { u in (u, weeks.reduce(0) { $0 + doneBy(u.id, $1).count }) }.teamSorted { Double($1.1 - $0.1) }
        let top = totals.prefix(5).filter { $0.1 > 0 }
        let rest = totals.dropFirst(top.count)
        let others = Set(rest.map(\.0.id))
        let series = top.enumerated().map { Series(id: $1.0.id, name: $1.0.name, index: $0, total: $1.1) }
            + (rest.isEmpty ? [] : [Series(id: "rest", name: "Everyone else", index: nil, total: rest.reduce(0) { $0 + $1.1 })])
        self.series = series
        columns = weeks.map { w in
            Column(week: w, parts: series.map { s in
                (s, s.index == nil ? x.all.filter { t in w.has(t) && t.assigneeIds.contains(where: others.contains) } : doneBy(s.id, w))
            })
        }
        peak = max(1, columns.map(\.count).max() ?? 1)

        // Open work by stage: the list's name, across boards, slowest first.
        var keys: [String] = [], groups: [String: (name: String, tasks: [TeamTask], days: Double, backlog: Bool)] = [:]
        for t in x.live {
            guard let l = x.state.lists[t.listId] else { continue }
            let name = l.string("name"), key = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if groups[key] == nil { keys.append(key); groups[key] = (name, [], 0, x.firstLists.contains(l.id)) }
            groups[key]?.tasks.append(t)
            groups[key]?.days += (end - x.enteredStage(t, name)) / day
        }
        stages = keys.compactMap { k in groups[k].map { Stage(id: k, name: $0.name, tasks: $0.tasks, average: $0.days / Double($0.tasks.count), backlog: $0.backlog) } }
            .teamSorted { $1.average - $0.average }
        stagePeak = max(1, stages.map(\.average).max() ?? 1)

        let since = end - 30 * day
        reopened = x.all.filter { t in (x.state.activity[t.id] ?? []).contains { ($0.num("at") ?? 0) > since && $0.string("text").hasPrefix("reopened this task") } }
        rescheduled = x.all.filter { t in
            let changes = (x.state.activity[t.id] ?? []).filter { a in
                let s = a.string("text")
                return s.hasPrefix("set the due date to ") || s.hasPrefix("moved the due date to ")
            }.compactMap { $0.num("at") }.sorted()
            return changes.dropFirst().contains { $0 > since }
        }
        let done = x.all.filter { $0.done && $0.completedAt > since && $0.createdAt > 0 }
        let took = { (t: TeamTask) in max(0, (t.completedAt - t.createdAt) / day) }
        let hi = TeamMath.median(done.filter(\.isUrgentOrHigh).map(took)), lo = TeamMath.median(done.filter { !$0.isUrgentOrHigh }.map(took))
        urgentDays = hi; otherDays = lo
        // Within half a day counts as the same pace.
        if let hi, let lo { pace = hi < lo - 0.5 ? .faster : hi > lo + 0.5 ? .slower : .same } else { pace = nil }
        urgentOld = x.live.filter { $0.isUrgentOrHigh && TeamPace.age($0, x) >= 7 }
    }

    /// The slowest of the first five stages that isn't a board's starting list.
    var worst: Stage? { stages.prefix(5).first { !$0.backlog } }
}

/// "Team signals": work in progress, unanswered mentions, scope growth, when work gets done.
@MainActor
struct TeamSignals {
    static let weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    static let juggling = 6

    struct InProgress: Identifiable { let person: TeamPerson; let tasks: [TeamTask]; var id: String { person.id } }
    struct Waiting: Identifiable { let person: TeamPerson; let tasks: [TeamTask]; let count: Int; let oldest: Double; var id: String { person.id } }
    struct Growth: Identifiable {
        let board: Doc; let created, done: [TeamTask]
        var net: Int { created.count - done.count }
        var id: String { board.id }
        var name: String { board.string("name") }
    }

    let inProgress: [InProgress]
    let mentions: [Waiting]
    let growth: [Growth]
    let days: [[TeamTask]]

    init(_ x: TeamIndex) {
        let end = x.end, day = TeamIndex.day
        inProgress = x.members.map { u in InProgress(person: u, tasks: (x.byPerson[u.id] ?? []).filter { !$0.done && !x.firstLists.contains($0.listId) }) }
            .filter { !$0.tasks.isEmpty }.teamSorted { Double($1.tasks.count - $0.tasks.count) }

        // "@First" in a comment more than 48 hours old, with no later comment by that person.
        var byFirst: [String: [TeamPerson]] = [:]
        for u in x.members where !u.first.isEmpty { byFirst[u.first.lowercased(), default: []].append(u) }
        var order: [String] = [], waiting: [String: [(task: TeamTask, at: Double)]] = [:]
        for t in x.all {
            let cs = x.state.comments[t.id] ?? []
            for c in cs {
                let body = c.string("body"), at = c.num("createdAt") ?? 0
                guard body.contains("@"), end - at >= 48 * 3_600_000 else { continue }
                var names: [String] = []
                for m in body.matches(of: /@([A-Za-z][A-Za-z0-9_'\-]*)/) {
                    let n = m.1.lowercased()
                    if !names.contains(n) { names.append(n) }
                }
                for u in names.flatMap({ byFirst[$0] ?? [] }) where u.id != c.string("authorId") {
                    if cs.contains(where: { $0.string("authorId") == u.id && ($0.num("createdAt") ?? 0) > at }) { continue }
                    if waiting[u.id] == nil { order.append(u.id) }
                    waiting[u.id, default: []].append((t, at))
                }
            }
        }
        mentions = order.compactMap { id -> Waiting? in
            guard let u = x.person(id), let xs = waiting[id] else { return nil }
            var seen = Set<String>()
            return Waiting(person: u, tasks: xs.map(\.task).filter { seen.insert($0.id).inserted }, count: xs.count, oldest: xs.map(\.at).min() ?? 0)
        }.teamSorted { $0.count != $1.count ? Double($1.count - $0.count) : $0.oldest - $1.oldest }

        let since = end - 14 * day
        growth = x.boards.map { b in
            let ts = x.byBoard[b.id] ?? []
            return Growth(board: b, created: ts.filter { $0.createdAt > since }, done: ts.filter { $0.done && $0.completedAt > since })
        }.filter { !$0.created.isEmpty || !$0.done.isEmpty }.teamSorted { Double($1.net - $0.net) }

        var days = [[TeamTask]](repeating: [], count: 7)
        for t in x.all where t.done && t.completedAt > 0 && t.completedAt >= end - 56 * day {
            days[(T.weekday(TeamIndex.iso(t.completedAt)) + 6) % 7].append(t)
        }
        self.days = days
    }

    var jugglers: Int { inProgress.count { $0.tasks.count >= Self.juggling } }
    var growing: Int { growth.count { $0.net >= 5 } }
    var mentionCount: Int { mentions.reduce(0) { $0 + $1.count } }
    var completed: Int { days.reduce(0) { $0 + $1.count } }
    var busiest: String? {
        guard completed > 0, let most = days.map(\.count).max(), let i = days.firstIndex(where: { $0.count == most }) else { return nil }
        return Self.weekdays[i]
    }
    var weekendPercent: Int { TeamMath.percent(days[5].count + days[6].count, of: completed) }
}

/// "By person": open, overdue and done per member.
struct TeamLoadRow: Identifiable, Sendable {
    let person: TeamPerson
    let role: String
    let open, done, overdue: Int
    var id: String { person.id }
    var name: String { person.name }

    @MainActor static func all(_ x: TeamIndex) -> [TeamLoadRow] {
        (x.state.workspace?.strings("memberIds") ?? []).map { id in
            let u = x.state.users[id] ?? ["name": "Someone"]
            let mine = x.byPerson[id] ?? [], open = mine.filter { !$0.done }
            return TeamLoadRow(person: TeamPerson(id: id, u), role: u.str("title").flatMap { $0.isEmpty ? nil : $0 } ?? "Member",
                               open: open.count, done: mine.count - open.count, overdue: open.count(where: x.isOverdue))
        }.teamSorted { Double($1.open - $0.open) }
    }

    static let sorts: [TeamSort<TeamLoadRow>] = [
        TeamSort("overdue", "Most overdue") { a, b in a.overdue != b.overdue ? Double(b.overdue - a.overdue) : a.open != b.open ? Double(b.open - a.open) : a.name.teamCompare(b.name) },
        TeamSort("open", "Most open") { a, b in Double(a.open != b.open ? b.open - a.open : b.overdue - a.overdue) },
        TeamSort("done", "Most done") { a, b in a.done != b.done ? Double(b.done - a.done) : a.name.teamCompare(b.name) },
        TeamSort("name", "Name") { a, b in a.name.teamCompare(b.name) },
    ]
}

/// "Team activity": history and comments, newest first (`homeIdx().acts`).
struct TeamAct: Identifiable, Sendable {
    let id: String, userId: String, text: String, at: Double, task: TeamTask

    @MainActor static func all(_ x: TeamIndex) -> [TeamAct] {
        x.all.flatMap { t in
            (x.state.activity[t.id] ?? []).map { TeamAct(id: $0.id, userId: $0.string("userId"), text: $0.string("text"), at: $0.num("at") ?? 0, task: t) }
                + (x.state.comments[t.id] ?? []).map { TeamAct(id: $0.id, userId: $0.string("authorId"), text: "commented on", at: $0.num("createdAt") ?? 0, task: t) }
        }.teamSorted { $1.at - $0.at }
    }

    /// The icon and tile colour for what happened.
    var look: (icon: String, tint: UInt32) {
        let x = text.lowercased()
        if x.contains("complet") || x.contains("checked") || x.range(of: "marked .*done", options: .regularExpression) != nil { return ("check", 0xB4D18E) }
        if x.contains("comment") || x.contains("replied") || x.contains("mention") { return ("message-square", 0xA9D0D4) }
        if x.contains("moved") { return ("arrow-right", 0xE6CFA6) }
        if x.contains("creat") || x.contains("added") { return ("plus", 0xC9C3E3) }
        if x.contains("due") { return ("calendar", 0xE8A38B) }
        return ("pencil", 0xE3E7E4)
    }
}

/// A named order for a long list.
struct TeamSort<Item>: Sendable {
    let value: String, label: String
    let cmp: @Sendable (Item, Item) -> Double
    init(_ value: String, _ label: String, _ cmp: @escaping @Sendable (Item, Item) -> Double) { self.value = value; self.label = label; self.cmp = cmp }
}

extension TeamIndex {
    /// Plain facts for Keni's briefing: a summary, then one line per person and board, each
    /// starting with its id (`briefingFacts`).
    func briefingFacts(_ records: [TeamRecord]) -> String {
        let blockedBy = Dictionary(standups.rows.map { ($0.id, $0.blocked.count) }, uniquingKeysWith: { a, _ in a })
        var lines: [String] = []
        for r in records {
            guard let u = person(r.userId) else { continue }
            let judged = r.band == .new ? "too little due to judge" : "\(TeamMath.round((r.rate ?? 0) * 100))% on time (\(r.onTime) of \(r.due))"
            lines.append("[\(r.userId)] \(u.name)\(u.title.isEmpty ? "" : " (\(u.title))"): \(judged), \(r.overdueNow) overdue now, \(r.open) open, \(blockedBy[r.userId] ?? 0) blocked")
        }
        for h in health {
            let status = switch h.status { case .risk: "at risk"; case .attention: "needs attention"; case .good: "on track" }
            lines.append("[\(h.id)] Board \(h.name): \(status), \(h.open) open, \(h.overdue.count) overdue, \(h.doneRecent.count) done in 14 days, \(h.blocked) blocked, \(h.review) waiting in review, \(h.unassigned) with no one assigned")
        }
        let old = stuck.review.count { $0.days >= 5 }
        if old > 0 { lines.append("\(old) tasks have waited in review for 5 days or more.") }
        let named = { [self] (rs: [TeamRecord]) -> String in
            let names = rs.compactMap { person($0.userId)?.name }.filter { !$0.isEmpty }
            return names.isEmpty ? "no one" : names.joined(separator: ", ")
        }
        let boardsNamed = { [self] (s: TeamBoardStatus) -> String in
            let names = health.filter { $0.status == s }.map(\.name)
            return names.isEmpty ? "none" : names.joined(separator: ", ")
        }
        let avg = records.isEmpty ? 0 : Double(records.reduce(0) { $0 + $1.open }) / Double(records.count)
        return ([
            "Summary. Needs support: \(named(records.filter { $0.band == .support })).",
            "Doing great: \(records.count { $0.band == .great }) people. Too little due to judge: \(named(records.filter { $0.band == .new })).",
            "Boards at risk: \(boardsNamed(.risk)). Boards that need attention (not at risk): \(boardsNamed(.attention)).",
            "Has room for more work (half the team's average of \(TeamMath.round(avg)) open tasks or less): \(named(records.filter { $0.band != .new && TeamMath.load(open: Double($0.open), average: avg) == .room })).",
            "High load: \(named(records.filter { TeamMath.load(open: Double($0.open), average: avg) == .high })).",
        ] + lines).joined(separator: "\n")
    }
}
