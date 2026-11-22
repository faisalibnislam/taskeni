import Foundation

/// Team analytics for the boards in scope, worked out the same way as the web's Home
/// (src/app-view/features/home/HomeExtras.jsx): board health, the weekly review, team overview,
/// insights, the productivity deep dive, team signals and per-person load.
@MainActor
struct TeamAnalytics {
    typealias T = AData.Task
    let clock: AClock
    let boards: [AData.Board]
    let allBoardCount: Int
    let tasks: [T]
    let boardById: [String: AData.Board]
    let listById: [String: AData.List]
    let firstListIds: Set<String>
    let actsByTask: [String: [AData.Activity]]
    let comments: [AData.Comment]
    let members: [AccountStore.Profile]
    let end: Double

    static let day = AClock.day

    init(store: AnalyticsStore, scope: Set<String>, clock: AClock) {
        self.clock = clock
        let visible = store.visibleBoards
        allBoardCount = visible.count
        boards = scope.isEmpty ? visible : visible.filter { scope.contains($0.id) }
        boardById = Dictionary(boards.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let ids = Set(boards.map(\.id))
        tasks = store.tasks.filter { !$0.archived && ids.contains($0.boardId) }
        listById = Dictionary(store.lists.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        // Each board's first list: the first live list in its list order (else the lowest order).
        var firsts = Set<String>()
        let byBoard = Dictionary(grouping: store.lists.filter { !$0.archived }, by: \.boardId)
        for b in boards {
            let live = byBoard[b.id] ?? []
            if let f = b.listOrder.first(where: { id in live.contains { $0.id == id } }) ?? live.min(by: { $0.order < $1.order })?.id { firsts.insert(f) }
        }
        firstListIds = firsts
        let taskIds = Set(tasks.map(\.id))
        var acts = store.activity.filter { taskIds.contains($0.taskId) }
        comments = store.comments.filter { taskIds.contains($0.taskId) }
        acts += comments.map { AData.Activity(taskId: $0.taskId, userId: $0.authorId, text: "commented on", at: $0.createdAt) }
        actsByTask = Dictionary(grouping: acts, by: \.taskId)
        members = AccountStore.shared.members.filter { $0.deleted != true }
        end = clock.end(clock.today)
    }

    var today: String { clock.today }
    var open: [T] { tasks.filter { !$0.done } }
    func isOverdue(_ t: T) -> Bool { !t.done && (t.dueDate.map { $0 < today } ?? false) }
    func name(_ id: String) -> String { AccountStore.shared.users[id]?.name ?? "Someone" }

    // MARK: - weekly review

    struct Week {
        var from: String, to: String
        var done: [T] = [], slipped: [T] = [], started: [T] = [], created: [T] = [], next: [T] = []
        var doneByBoard: [String: Int] = [:], slippedByBoard: [String: Int] = [:]
    }

    var week: Week {
        let from = clock.monday
        var w = Week(from: from, to: today)
        let fromMs = clock.start(from)
        let nextA = DueText.add(7, to: from), nextB = DueText.add(13, to: from)
        for t in tasks {
            if t.done, let c = t.completedAt, c >= fromMs { w.done.append(t); w.doneByBoard[t.boardId, default: 0] += 1 }
            if !t.done, let d = t.dueDate, d >= from, d < today { w.slipped.append(t); w.slippedByBoard[t.boardId, default: 0] += 1 }
            if !firstListIds.contains(t.listId), (actsByTask[t.id] ?? []).contains(where: { $0.at >= fromMs && Self.movedPattern($0.text) }) { w.started.append(t) }
            if t.createdAt >= fromMs { w.created.append(t) }
            if !t.done, let d = t.dueDate, d >= nextA, d <= nextB { w.next.append(t) }
        }
        return w
    }

    private static func movedPattern(_ s: String) -> Bool { s.hasPrefix("moved this from") || s.hasPrefix("moved this to") }

    // MARK: - board health

    enum Health: Int, Comparable {
        case risk = 0, attention = 1, good = 2
        static func < (a: Health, b: Health) -> Bool { a.rawValue < b.rawValue }
        var label: String {
            switch self {
            case .risk: return "At risk"
            case .attention: return "Needs attention"
            case .good: return "On track"
            }
        }
    }

    struct BoardRow: Identifiable {
        let board: AData.Board
        var id: String { board.id }
        let health: Health
        let why: [String]
        let score: Double
        let total: Int
        let open: Int
        let pct: Int
        let doneWeek: Int
        let missedWeek: Int
        /// 14 days of done / open / overdue counts, oldest first.
        let spark: [(done: Int, open: Int, overdue: Int)]
    }

    func boardRows() -> [BoardRow] {
        let w = week
        let byBoard = Dictionary(grouping: tasks, by: \.boardId)
        let since = clock.start(DueText.add(-13, to: today))
        let days = (0..<14).map { DueText.add($0 - 13, to: today) }
        return boards.map { b in
            let ts = byBoard[b.id] ?? []
            let open = ts.filter { !$0.done }
            let overdue = open.filter { isOverdue($0) }.count
            let doneRecent = ts.filter { $0.done && ($0.completedAt ?? 0) >= since }.count
            let unassigned = open.filter { $0.assigneeIds.isEmpty }.count
            let share = open.isEmpty ? 0 : Double(overdue) / Double(open.count)
            let health: Health
            if (overdue >= 2 && share >= 0.4) || (overdue >= 3 && doneRecent == 0) { health = .risk }
            else if overdue > 0 || (!open.isEmpty && doneRecent == 0) || (open.count >= 3 && Double(unassigned) / Double(open.count) > 0.5) { health = .attention }
            else { health = .good }
            var why: [String] = []
            if ts.isEmpty { why.append("no tasks yet") }
            else if open.isEmpty { why.append("all \(ts.count) tasks done") }
            else {
                why.append(overdue > 0 ? "\(overdue) of \(open.count) open \(overdue == 1 ? "is" : "are") overdue" : "nothing overdue")
                why.append(doneRecent > 0 ? "\(doneRecent) done in 14 days" : "nothing done in 14 days")
                if unassigned > 0 { why.append("\(unassigned) open with no one assigned") }
            }
            let spark = days.map { day -> (Int, Int, Int) in
                let dayEnd = clock.end(day)
                var d = 0, o = 0, v = 0
                for t in ts where t.createdAt <= dayEnd {
                    if t.done, (t.completedAt ?? t.updatedAt ?? 0) <= dayEnd { d += 1 }
                    else { o += 1; if let due = t.dueDate, due < day { v += 1 } }
                }
                return (d, o, v)
            }
            let lastDone = spark.last?.0 ?? 0
            let pct = ts.isEmpty ? 0 : Int((Double(lastDone) / Double(ts.count) * 100).rounded())
            let score = Double(doneRecent * 2 - overdue * 3 - unassigned) + Double(pct) / 25
            return BoardRow(board: b, health: health, why: why, score: score, total: ts.count, open: open.count, pct: pct,
                            doneWeek: w.doneByBoard[b.id] ?? 0, missedWeek: w.slippedByBoard[b.id] ?? 0,
                            spark: spark.map { (done: $0.0, open: $0.1, overdue: $0.2) })
        }
    }

    // MARK: - team overview

    struct Overview {
        var total = 0, done = 0, open = 0
        var overdue: [T] = [], soon: [T] = [], later: [T] = [], noDate: [T] = []
        var urgent: [T] = [], high: [T] = [], medium: [T] = [], low: [T] = []
        var pct: Int { total == 0 ? 0 : Int((Double(done) / Double(total) * 100).rounded()) }
        var people = 0
    }

    var overview: Overview {
        var o = Overview()
        o.total = tasks.count
        o.done = tasks.filter(\.done).count
        let week = DueText.add(7, to: today)
        for t in open {
            o.open += 1
            if let d = t.dueDate {
                if d < today { o.overdue.append(t) } else if d <= week { o.soon.append(t) } else { o.later.append(t) }
            } else { o.noDate.append(t) }
            switch t.priority {
            case "urgent": o.urgent.append(t)
            case "high": o.high.append(t)
            case "medium": o.medium.append(t)
            default: o.low.append(t)
            }
        }
        o.people = Set(tasks.flatMap(\.assigneeIds)).intersection(members.map(\.id)).count
        return o
    }

    // MARK: - insights

    /// 8 rolling weeks ending today: (lo, hi] in ms.
    var weekWindows: [(lo: Double, hi: Double)] {
        (0..<8).map { i in
            let hi = end - Double(7 - i) * 7 * Self.day
            return (hi - 7 * Self.day, hi)
        }
    }

    struct Velocity {
        var weeks: [Int]
        var thisWeek: Int { weeks.last ?? 0 }
        var average: Double
        var medianDays: Double?
        var backlog: Int
        var created14: Int
        var done14: Int
    }

    var velocity: Velocity {
        let weeks = weekWindows.map { w in tasks.filter { t in t.done && (t.completedAt.map { $0 > w.lo && $0 <= w.hi } ?? false) }.count }
        let avg = Double(weeks.prefix(7).reduce(0, +)) / 7
        let since30 = end - 30 * Self.day
        let cycles = tasks.compactMap { t -> Double? in
            guard t.done, let c = t.completedAt, c > since30 else { return nil }
            return max(0, (c - t.createdAt) / Self.day)
        }
        let since14 = end - 14 * Self.day
        let created = tasks.filter { $0.createdAt > since14 }.count
        let done = tasks.filter { $0.done && ($0.completedAt ?? 0) > since14 }.count
        return Velocity(weeks: weeks, average: avg, medianDays: Self.median(cycles), backlog: created - done, created14: created, done14: done)
    }

    struct Aging {
        var rows: [(task: T, age: Double, idle: Double)]
        var stuckCount: Int
        var medianAge: Double?
    }

    func lastTouched(_ t: T) -> Double {
        max(t.createdAt, (actsByTask[t.id] ?? []).map(\.at).max() ?? 0)
    }

    var aging: Aging {
        let rows = open.map { t in (task: t, age: (end - t.createdAt) / Self.day, idle: (end - lastTouched(t)) / Self.day) }
        let stuck = rows.filter { $0.idle >= 7 }.sorted { $0.idle > $1.idle }
        let shown = stuck.isEmpty ? Array(rows.sorted { $0.age > $1.age }.prefix(4)) : Array(stuck.prefix(4))
        return Aging(rows: shown, stuckCount: stuck.count, medianAge: Self.median(rows.map(\.age)))
    }

    var stuckTasks: [T] {
        open.filter { (end - lastTouched($0)) / Self.day >= 7 }.sorted { lastTouched($0) < lastTouched($1) }
    }

    struct OnTime {
        var rate: Int?
        var previous: Int?
        var count: Int
        var byBoard: [(id: String, name: String, rate: Int, count: Int)]
        var byPerson: [(id: String, name: String, rate: Int, count: Int)]
    }

    func onTime(_ t: T) -> Bool { (t.completedAt ?? .infinity) <= clock.end(t.dueDate ?? today) }

    func finishedWithDue(_ lo: Double, _ hi: Double) -> [T] {
        tasks.filter { t in t.done && t.dueDate != nil && (t.completedAt.map { $0 > lo && $0 <= hi } ?? false) }
    }

    var onTimeRate: OnTime {
        let now = finishedWithDue(end - 30 * Self.day, end)
        let before = finishedWithDue(end - 60 * Self.day, end - 30 * Self.day)
        func rate(_ ts: [T]) -> Int? { ts.isEmpty ? nil : Int((Double(ts.filter(onTime).count) / Double(ts.count) * 100).rounded()) }
        let boardGroups = Dictionary(grouping: now, by: \.boardId).map { id, ts in (id: id, name: boardById[id]?.name ?? "Board", rate: rate(ts) ?? 0, count: ts.count) }
        var personTasks: [String: [T]] = [:]
        for t in now { for a in t.assigneeIds { personTasks[a, default: []].append(t) } }
        let people = personTasks.map { id, ts in (id: id, name: name(id), rate: rate(ts) ?? 0, count: ts.count) }
        let order: ((id: String, name: String, rate: Int, count: Int), (id: String, name: String, rate: Int, count: Int)) -> Bool = { ($0.rate, $0.name) < ($1.rate, $1.name) }
        return OnTime(rate: rate(now), previous: rate(before), count: now.count, byBoard: boardGroups.sorted(by: order), byPerson: people.sorted(by: order))
    }

    // MARK: - productivity

    struct Throughput {
        var series: [(id: String, name: String, weeks: [Int], total: Int)]
    }

    var throughputByPerson: Throughput {
        let windows = weekWindows
        var per: [String: [Int]] = [:]
        for t in tasks where t.done {
            guard let c = t.completedAt, let i = windows.firstIndex(where: { c > $0.lo && c <= $0.hi }) else { continue }
            for a in t.assigneeIds { per[a, default: Array(repeating: 0, count: 8)][i] += 1 }
        }
        let memberIds = Set(members.map(\.id))
        let ranked = per.filter { memberIds.contains($0.key) }
            .map { (id: $0.key, name: name($0.key), weeks: $0.value, total: $0.value.reduce(0, +)) }
            .filter { $0.total > 0 }
            .sorted { ($0.total, $1.name) > ($1.total, $0.name) }
        var series = Array(ranked.prefix(5))
        let rest = ranked.dropFirst(5)
        if !rest.isEmpty {
            let weeks = (0..<8).map { i in rest.reduce(0) { $0 + $1.weeks[i] } }
            series.append((id: "_rest", name: "Everyone else", weeks: weeks, total: weeks.reduce(0, +)))
        }
        return Throughput(series: series)
    }

    struct Stage: Identifiable {
        var id: String { key }
        let key: String
        let name: String
        let backlog: Bool
        let avg: Double
        let count: Int
        let tasks: [T]
    }

    func enteredStage(_ t: T) -> Double {
        let list = (listById[t.listId]?.name ?? "").lowercased()
        let moves = (actsByTask[t.id] ?? []).filter { a in
            let s = a.text.lowercased()
            return !list.isEmpty && (s == "moved this to \(list)" || (s.hasPrefix("moved this") && s.hasSuffix(" to \(list)")))
        }
        return moves.map(\.at).max() ?? t.createdAt
    }

    var stages: [Stage] {
        var groups: [String: (name: String, backlog: Bool, days: [Double], tasks: [T])] = [:]
        for t in open {
            guard let l = listById[t.listId] else { continue }
            let key = l.name.lowercased()
            var g = groups[key] ?? (name: l.name, backlog: false, days: [], tasks: [])
            if firstListIds.contains(l.id) { g.backlog = true }
            g.days.append(max(0, (end - enteredStage(t)) / Self.day))
            g.tasks.append(t)
            groups[key] = g
        }
        return groups.map { k, g in Stage(key: k, name: g.name, backlog: g.backlog, avg: g.days.reduce(0, +) / Double(g.days.count), count: g.days.count, tasks: g.tasks) }
            .sorted { $0.avg > $1.avg }
    }

    struct Quality {
        var reopened: [T]
        var dueChanged: [T]
        var urgentStale: [T]
        var fastMedian: Double?
        var otherMedian: Double?
        var respected: String {
            guard let a = fastMedian, let b = otherMedian else { return "Not enough data" }
            if abs(a - b) <= 0.5 { return "Same pace" }
            return a < b ? "Yes, faster" : "No, slower"
        }
    }

    var quality: Quality {
        let since = end - 30 * Self.day
        let byId = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var reopened: [T] = [], changed: [T] = []
        for (id, acts) in actsByTask {
            guard let t = byId[id] else { continue }
            if acts.contains(where: { $0.at > since && $0.text.hasPrefix("reopened this task") }) { reopened.append(t) }
            let dues = acts.filter { $0.text.hasPrefix("set the due date to ") || $0.text.hasPrefix("moved the due date to ") }.sorted { $0.at < $1.at }
            if dues.dropFirst().contains(where: { $0.at > since }) { changed.append(t) }
        }
        let stale = open.filter { ($0.priority == "urgent" || $0.priority == "high") && (end - $0.createdAt) / Self.day >= 7 }
        let recent = tasks.filter { $0.done && ($0.completedAt ?? 0) > since }
        func cycle(_ ts: [T]) -> Double? { Self.median(ts.compactMap { t in t.completedAt.map { max(0, ($0 - t.createdAt) / Self.day) } }) }
        let fast = recent.filter { $0.priority == "urgent" || $0.priority == "high" }
        let other = recent.filter { $0.priority != "urgent" && $0.priority != "high" }
        return Quality(reopened: reopened, dueChanged: changed, urgentStale: stale, fastMedian: cycle(fast), otherMedian: cycle(other))
    }

    // MARK: - team signals

    /// Open work out of the first list, per member (only people with some).
    var wip: [(id: String, name: String, tasks: [T])] {
        let active = open.filter { !firstListIds.contains($0.listId) }
        return members.map { m in (id: m.id, name: m.name, tasks: active.filter { $0.assigneeIds.contains(m.id) }) }
            .filter { !$0.tasks.isEmpty }
            .sorted { ($0.tasks.count, $1.name) > ($1.tasks.count, $0.name) }
    }

    struct Mention { let personId: String; let task: T; let at: Double }

    /// @First mentions older than 48 hours the person hasn't answered on that task.
    var unansweredMentions: [(id: String, name: String, mentions: [Mention])] {
        let cutoff = Date().timeIntervalSince1970 * 1000 - 48 * 3_600_000
        var byFirst: [String: [String]] = [:]
        for m in members { if let f = m.name.split(separator: " ").first { byFirst[f.lowercased(), default: []].append(m.id) } }
        let byId = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let byTask = Dictionary(grouping: comments, by: \.taskId)
        var out: [String: [Mention]] = [:]
        let regex = /@([\p{L}\p{N}_'-]+)/
        for c in comments where c.createdAt < cutoff {
            guard let t = byId[c.taskId] else { continue }
            let names = Set(c.body.matches(of: regex).map { String($0.1).lowercased() })
            for n in names {
                for pid in byFirst[n] ?? [] where pid != c.authorId {
                    let replied = (byTask[c.taskId] ?? []).contains { $0.authorId == pid && $0.createdAt > c.createdAt }
                    if !replied { out[pid, default: []].append(Mention(personId: pid, task: t, at: c.createdAt)) }
                }
            }
        }
        return out.map { (id: $0.key, name: name($0.key), mentions: $0.value.sorted { $0.at < $1.at }) }
            .sorted { ($0.mentions.count, $1.name) > ($1.mentions.count, $0.name) }
    }

    struct Growth: Identifiable { var id: String { board.id }; let board: AData.Board; let created: Int; let done: Int; var net: Int { created - done } }

    var scopeGrowth: [Growth] {
        let since = end - 14 * Self.day
        return boards.map { b in
            let ts = tasks.filter { $0.boardId == b.id }
            return Growth(board: b, created: ts.filter { $0.createdAt > since }.count, done: ts.filter { $0.done && ($0.completedAt ?? 0) > since }.count)
        }
        .filter { $0.created > 0 || $0.done > 0 }
        .sorted { ($0.net, $1.board.name) > ($1.net, $0.board.name) }
    }

    /// Completions per weekday (Monday first) over the last 8 weeks.
    var byWeekday: [Int] {
        let since = end - 56 * Self.day
        var days = Array(repeating: 0, count: 7)
        for t in tasks where t.done { if let c = t.completedAt, c > since { days[clock.weekdayIndex(c)] += 1 } }
        return days
    }

    // MARK: - people

    struct Load: Identifiable {
        let person: AccountStore.Profile
        var id: String { person.id }
        let open: [T]
        let done: [T]
        let overdue: [T]
        var tag: String?
    }

    var load: (rows: [Load], unassigned: [T], average: Double) {
        var rows = members.map { m in
            let mine = tasks.filter { $0.assigneeIds.contains(m.id) }
            return Load(person: m, open: mine.filter { !$0.done }, done: mine.filter(\.done), overdue: mine.filter { isOverdue($0) })
        }
        let avg = rows.isEmpty ? 0 : Double(rows.reduce(0) { $0 + $1.open.count }) / Double(rows.count)
        for i in rows.indices {
            let o = Double(rows[i].open.count)
            if o >= avg * 1.5 && o - avg >= 3 { rows[i].tag = "High load" }
            else if o <= avg * 0.5 && avg - o >= 2 { rows[i].tag = "Has room" }
        }
        return (rows, open.filter { $0.assigneeIds.isEmpty }, avg)
    }

    struct Scorecard {
        struct Stat: Identifiable {
            var id: String { label }
            let label: String
            let value: Double?
            let team: Double?
            let higherIsBetter: Bool
            let format: (Double?) -> String
            var tone: Int {
                guard let v = value, let t = team, t > 0 else { return 0 }
                let worse = higherIsBetter ? v < t * 0.8 : v > t * 1.25
                let better = higherIsBetter ? v > t * 1.25 : v < t * 0.8
                return worse ? -1 : (better ? 1 : 0)
            }
        }
        let stats: [Stat]
        let weeks: [Int]
        /// `id` is the task, time and text together: stable across reloads, unlike a row's position.
        let updates: [(id: String, text: String, task: T, at: Double)]
    }

    func scorecard(_ personId: String) -> Scorecard {
        let since = end - 30 * Self.day
        func numbers(_ id: String) -> (open: Double, overdue: Double, wip: Double, done: Double, onTime: Double?, cycle: Double?) {
            let mine = tasks.filter { $0.assigneeIds.contains(id) }
            let o = mine.filter { !$0.done }
            let d = mine.filter { $0.done && ($0.completedAt ?? 0) > since }
            let due = d.filter { $0.dueDate != nil }
            let rate = due.isEmpty ? nil : Double(due.filter(onTime).count) / Double(due.count) * 100
            let cycle = Self.median(d.compactMap { t in t.completedAt.map { max(0, ($0 - t.createdAt) / Self.day) } })
            return (Double(o.count), Double(o.filter { isOverdue($0) }.count), Double(o.filter { !firstListIds.contains($0.listId) }.count), Double(d.count), rate, cycle)
        }
        let me = numbers(personId)
        let team = members.map { numbers($0.id) }
        func avg(_ xs: [Double?]) -> Double? { let v = xs.compactMap { $0 }; return v.isEmpty ? nil : v.reduce(0, +) / Double(v.count) }
        let count: (Double?) -> String = { $0.map { String(Int($0.rounded())) } ?? "—" }
        let pct: (Double?) -> String = { $0.map { "\(Int($0.rounded()))%" } ?? "—" }
        let stats: [Scorecard.Stat] = [
            .init(label: "Open now", value: me.open, team: avg(team.map(\.open)), higherIsBetter: false, format: count),
            .init(label: "Overdue", value: me.overdue, team: avg(team.map(\.overdue)), higherIsBetter: false, format: count),
            .init(label: "In progress", value: me.wip, team: avg(team.map(\.wip)), higherIsBetter: false, format: count),
            .init(label: "Done in 30 days", value: me.done, team: avg(team.map(\.done)), higherIsBetter: true, format: count),
            .init(label: "On time", value: me.onTime, team: avg(team.map(\.onTime)), higherIsBetter: true, format: pct),
            .init(label: "Days to done", value: me.cycle, team: avg(team.map(\.cycle)), higherIsBetter: false, format: { Self.daysText($0) }),
        ]
        let weeks = weekWindows.map { w in tasks.filter { t in t.done && t.assigneeIds.contains(personId) && (t.completedAt.map { $0 > w.lo && $0 <= w.hi } ?? false) }.count }
        let mine = tasks.filter { $0.assigneeIds.contains(personId) }
        let updates = mine.flatMap { t in (actsByTask[t.id] ?? []).filter { $0.userId == personId }.map { (id: "\(t.id)|\($0.at)|\($0.text)", text: $0.text, task: t, at: $0.at) } }
            .sorted { $0.at > $1.at }
        return Scorecard(stats: stats, weeks: weeks, updates: Array(updates.prefix(6)))
    }

    // MARK: - helpers

    static func median(_ xs: [Double]) -> Double? {
        guard !xs.isEmpty else { return nil }
        let s = xs.sorted()
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }

    /// "under a day", "2.5 days", "12 days", or "—".
    static func daysText(_ d: Double?) -> String {
        guard let d else { return "—" }
        if d < 1 { return "under a day" }
        var n = d < 10 ? String(format: "%.1f", d) : String(Int(d.rounded()))
        if n.hasSuffix(".0") { n.removeLast(2) }
        return "\(n) \(n == "1" ? "day" : "days")"
    }

    /// Open first, then by due date, then by priority: how lists behind a number are sorted.
    static func sorted(_ ts: [T]) -> [T] {
        let rank = ["urgent": 0, "high": 1, "medium": 2, "low": 3]
        return ts.sorted { a, b in
            if a.done != b.done { return !a.done }
            let da = a.dueDate ?? "9999", db = b.dueDate ?? "9999"
            if da != db { return da < db }
            return (rank[a.priority] ?? 4) < (rank[b.priority] ?? 4)
        }
    }
}
