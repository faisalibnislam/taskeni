import Foundation
import Observation
import TaskeniKit

/// One week's timesheet (`reports:timesheet`, math in src/shared/timesheet.ts): hours logged per
/// person per day, Monday to Sunday in the workspace's time zone, with each task's estimate
/// against what was logged. Minutes throughout.
struct Timesheet: Equatable {
    struct Person: Identifiable, Equatable {
        let userId: String
        var minutes: [Double]
        var total: Double
        var billable: Double
        var id: String { userId }
    }

    struct Entry: Identifiable, Equatable {
        let id: String
        let taskId: String
        let userId: String
        let day: String
        let minutes: Double
        let billable: Bool
        let at: Double
    }

    struct TaskRow: Identifiable, Equatable {
        let id: String
        let key: String
        let title: String
        let boardId: String
        let estimate: Double?
        let logged: Double
        let week: Double
        let billable: Double
    }

    /// A task with its time logs, as the server reads it (for the demo and tests).
    struct SheetTask {
        let id: String
        let key: String
        let title: String
        let boardId: String
        var estimate: Double? = nil
        /// (id, userId, minutes, at ms, billable)
        var logs: [(id: String?, userId: String?, minutes: Double, at: Double?, billable: Bool)]
    }

    var start: String
    var days: [String]
    var people: [Person]
    var dayTotals: [Double]
    var total: Double
    var billable: Double
    var entries: [Entry]
    var tasks: [TaskRow]
    var truncated = false

    static func == (a: Timesheet, b: Timesheet) -> Bool {
        a.start == b.start && a.people == b.people && a.entries == b.entries && a.tasks == b.tasks && a.truncated == b.truncated
    }

    var billableShare: Int? { total > 0 ? Int((billable / total * 100).rounded()) : nil }

    func task(_ id: String) -> TaskRow? { tasks.first { $0.id == id } }

    /// The entries behind a cell: one person (or everyone) on one day (or the whole week).
    func entries(userId: String?, day: String?) -> [Entry] {
        entries.filter { (userId == nil || $0.userId == userId) && (day == nil || $0.day == day) }
    }

    // MARK: parsing

    static func parse(_ v: JSONValue) -> Timesheet? {
        guard let start = v["start"].string else { return nil }
        let people = v["people"].array.compactMap { p -> Person? in
            guard let id = p["userId"].string else { return nil }
            return Person(userId: id, minutes: p["minutes"].array.map { $0.double ?? 0 }, total: p["total"].double ?? 0, billable: p["billable"].double ?? 0)
        }
        let entries = v["entries"].array.compactMap { e -> Entry? in
            guard let id = e["id"].string, let t = e["taskId"].string, let u = e["userId"].string, let d = e["day"].string else { return nil }
            return Entry(id: id, taskId: t, userId: u, day: d, minutes: e["minutes"].double ?? 0, billable: e["billable"].bool == true, at: e["at"].double ?? 0)
        }
        let tasks = v["tasks"].array.compactMap { t -> TaskRow? in
            guard let id = t["id"].string else { return nil }
            return TaskRow(id: id, key: t["key"].string ?? "", title: t["title"].string ?? "", boardId: t["boardId"].string ?? "",
                           estimate: t["estimate"].double, logged: t["logged"].double ?? 0, week: t["week"].double ?? 0, billable: t["billable"].double ?? 0)
        }
        return Timesheet(start: start, days: v["days"].array.compactMap(\.string), people: people, dayTotals: v["dayTotals"].array.map { $0.double ?? 0 },
                         total: v["total"].double ?? 0, billable: v["billable"].double ?? 0, entries: entries, tasks: tasks, truncated: v["truncated"].bool == true)
    }

    // MARK: the math (a port of computeTimesheet)

    /// People × days for the week starting `start` (a Monday), with per-task estimate against actual.
    static func compute(_ tasks: [SheetTask], start: String, zone: TimeZone, people ids: [String] = []) -> Timesheet {
        let days = (0..<7).map { DueText.add($0, to: start) }
        let index = Dictionary(uniqueKeysWithValues: days.enumerated().map { ($1, $0) })
        let clock = AClock(today: start, zone: zone)
        var people: [String: Person] = [:]
        func person(_ id: String) -> Person { people[id] ?? Person(userId: id, minutes: Array(repeating: 0, count: 7), total: 0, billable: 0) }
        for id in ids { people[id] = person(id) }
        var dayTotals = Array(repeating: 0.0, count: 7)
        var entries: [Entry] = []
        var rows: [TaskRow] = []
        var total = 0.0, billable = 0.0
        for t in tasks {
            var logged = 0.0, week = 0.0, bill = 0.0
            for (n, l) in t.logs.enumerated() {
                let minutes = max(0, l.minutes.isFinite ? l.minutes : 0)
                logged += minutes
                guard minutes > 0, let at = l.at, let userId = l.userId else { continue }
                let day = clock.dayOf(at)
                guard let i = index[day] else { continue }
                var p = person(userId)
                p.minutes[i] += minutes
                p.total += minutes
                dayTotals[i] += minutes
                total += minutes
                week += minutes
                if l.billable { p.billable += minutes; billable += minutes; bill += minutes }
                people[userId] = p
                entries.append(Entry(id: l.id ?? "\(t.id):\(n)", taskId: t.id, userId: userId, day: day, minutes: minutes, billable: l.billable, at: at))
            }
            if week > 0 { rows.append(TaskRow(id: t.id, key: t.key, title: t.title, boardId: t.boardId, estimate: t.estimate, logged: logged, week: week, billable: bill)) }
        }
        rows.sort { $0.week != $1.week ? $0.week > $1.week : $0.key < $1.key }
        entries.sort { $0.at < $1.at }
        let list = people.values.sorted { $0.total != $1.total ? $0.total > $1.total : $0.userId < $1.userId }
        return Timesheet(start: start, days: days, people: list, dayTotals: dayTotals, total: total, billable: billable, entries: entries, tasks: rows)
    }

    // MARK: CSV

    /// The grid: one row per person with time, hours per day, total and billable, then totals.
    func csvRows(name: (String) -> String) -> [[String]] {
        let h = { (m: Double) in TeamFormat.hours(m) }
        let head = ["Person"] + days + ["Total hours", "Billable hours"]
        let rows = people.filter { $0.total > 0 }.map { [name($0.userId)] + $0.minutes.map(h) + [h($0.total), h($0.billable)] }
        return [head] + rows + [["Total"] + dayTotals.map(h) + [h(total), h(billable)]]
    }

    /// Every entry behind the grid.
    func entryCsvRows(name: (String) -> String) -> [[String]] {
        [["Date", "Person", "Task", "Title", "Hours", "Billable"]] + entries.map { e in
            let t = task(e.taskId)
            return [e.day, name(e.userId), t?.key ?? "", t?.title ?? "", TeamFormat.hours(e.minutes), e.billable ? "Yes" : "No"]
        }
    }
}

/// The Timesheet page's data: the week, the board filter and the sheet.
@MainActor
@Observable
final class TimesheetStore {
    /// This week's Monday in the workspace's time zone, worked out when the page opens.
    let thisWeek: String
    var start: String { didSet { if start != oldValue { reload() } } }
    var boardId: String? { didSet { if boardId != oldValue { reload() } } }

    private(set) var sheet: Timesheet?
    private(set) var loading = false
    private(set) var loaded = false
    private(set) var notInPlan = false
    var error: String?
    @ObservationIgnored private var request = 0

    init() {
        let monday = Self.monday(of: Self.today())
        thisWeek = monday
        start = monday
    }

    static var zone: TimeZone { AccountStore.shared.workspace?.timezone.flatMap(TimeZone.init(identifier:)) ?? .current }

    /// Today in the workspace's time zone.
    static func today() -> String { AClock(today: "", zone: zone).dayOf(Date().timeIntervalSince1970 * 1000) }

    static func monday(of day: String) -> String { AClock(today: day, zone: .current).monday }

    var end: String { DueText.add(6, to: start) }

    func move(_ weeks: Int) { start = DueText.add(7 * weeks, to: start) }

    private var isDemo: Bool {
        #if DEBUG
        AppState.shared.isDemo
        #else
        false
        #endif
    }

    private func reload() { Task { await load() } }

    func load() async {
        #if DEBUG
        if isDemo { TeamDemo.seedPeople(); sheet = TimesheetDemo.sheet(start: start, boardId: boardId); loaded = true; return }
        #endif
        if let plan = AccountStore.shared.workspace?.plan, plan != "pro", plan != "business" { notInPlan = true; return }
        guard let client = AppState.shared.session.convex(), let wsId = AccountStore.shared.wsId else { return }
        request += 1
        let mine = request
        loading = true
        defer { if mine == request { loading = false } }
        do {
            let r = try await client.query("reports:timesheet", ["wsId": .string(wsId), "start": .string(start), "boardId": boardId.map(JSONValue.string) ?? .null])
            guard mine == request else { return }
            sheet = Timesheet.parse(r)
            error = nil
            loaded = true
        } catch {
            guard mine == request else { return }
            let text = errorText(error)
            if text.contains("part of the Pro plan") { notInPlan = true } else { self.error = text }
        }
    }

    var scopeName: String {
        guard let boardId else { return String(localized: "All boards") }
        return AppState.shared.boards.first { $0.id == boardId }?.name ?? String(localized: "Board")
    }

    static func name(_ userId: String) -> String { AccountStore.shared.users[userId]?.name ?? String(localized: "Former member") }
}
