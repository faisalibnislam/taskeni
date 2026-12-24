import Foundation
import TaskeniKit

/// `reports:data` (convex/reports.ts): per week, how long work took, how much was finished, and what
/// was overdue; and the average time in each column.
struct ReportData: Equatable, Sendable {
    struct Week: Equatable, Sendable { let start: String, end: String }
    struct Cycle: Equatable, Sendable { let median: Double?, p85: Double?, count: Int }
    struct Column: Equatable, Sendable, Identifiable { let name: String, avgDays: Double, tasks: Int; var id: String { name } }

    let weeks: [Week]
    let cycle: [Cycle]
    let throughput: [Int]
    let overdue: [Int]
    let columns: [Column]
    let tasks: Int
    let truncated: Bool

    /// Nil when there's nothing to report (no answer, or no tasks).
    init?(_ v: JSONValue) {
        guard let tasks = v["tasks"].int, tasks > 0 else { return nil }
        self.tasks = tasks
        weeks = v["weeks"].array.map { Week(start: $0["start"].string ?? "", end: $0["end"].string ?? "") }
        cycle = v["cycle"].array.map { Cycle(median: $0["median"].double, p85: $0["p85"].double, count: $0["count"].int ?? 0) }
        throughput = v["throughput"].array.map { $0.int ?? 0 }
        overdue = v["overdue"].array.map { $0.int ?? 0 }
        columns = v["columns"].array.map { Column(name: $0["name"].string ?? "", avgDays: $0["avgDays"].double ?? 0, tasks: $0["tasks"].int ?? 0) }
        truncated = v["truncated"].bool ?? false
        guard !weeks.isEmpty, cycle.count == weeks.count, throughput.count == weeks.count, overdue.count == weeks.count else { return nil }
    }

    var completed: Int { throughput.reduce(0, +) }
    var weeklyAverage: String { TeamMath.tenth(Double(completed) / Double(weeks.count)) }
    /// The latest week in which something was finished.
    var lastCycle: Cycle? { cycle.last { $0.count > 0 } }
    var longestWait: String? { columns.teamSorted { $1.avgDays - $0.avgDays }.first?.name }

    // The CSV rows of each chart, header first (src/shared/reports.ts).
    var cycleRows: [[CSV.Cell]] {
        [["Week start", "Week end", "Tasks completed", "Median days", "85th percentile days"]]
            + zip(weeks, cycle).map { [.text($0.start), .text($0.end), .int($1.count), .number($1.median), .number($1.p85)] }
    }
    var throughputRows: [[CSV.Cell]] { [["Week start", "Week end", "Tasks completed"]] + zip(weeks, throughput).map { [.text($0.start), .text($0.end), .int($1)] } }
    var overdueRows: [[CSV.Cell]] { [["Week start", "Week end", "Open overdue tasks at week end"]] + zip(weeks, overdue).map { [.text($0.start), .text($0.end), .int($1)] } }
    var columnRows: [[CSV.Cell]] { [["Column", "Average days", "Tasks"]] + columns.map { [.text($0.name), .number($0.avgDays), .int($0.tasks)] } }
}

/// `reports:timesheet`: minutes per person per day for one week, with the entries behind them.
struct TimesheetData: Equatable, Sendable {
    struct Person: Equatable, Sendable, Identifiable { let userId: String, minutes: [Double], total: Double, billable: Double; var id: String { userId } }
    struct Entry: Equatable, Sendable, Identifiable { let id: String, taskId: String, userId: String, day: String, minutes: Double, billable: Bool }
    struct Task: Equatable, Sendable, Identifiable { let id: String, key: String, title: String, estimate: Double?, logged: Double, week: Double }

    let days: [String]
    let people: [Person]
    let dayTotals: [Double]
    let total: Double, billable: Double
    let entries: [Entry]
    let tasks: [Task]
    let truncated: Bool

    init?(_ v: JSONValue) {
        let days = v["days"].array.compactMap(\.string)
        guard days.count == 7 else { return nil }
        self.days = days
        let week = { (x: JSONValue) in (0..<7).map { x[$0].double ?? 0 } }
        people = v["people"].array.map { Person(userId: $0["userId"].string ?? "", minutes: week($0["minutes"]), total: $0["total"].double ?? 0, billable: $0["billable"].double ?? 0) }
        dayTotals = week(v["dayTotals"])
        total = v["total"].double ?? 0; billable = v["billable"].double ?? 0
        entries = v["entries"].array.map {
            Entry(id: $0["id"].string ?? "", taskId: $0["taskId"].string ?? "", userId: $0["userId"].string ?? "", day: $0["day"].string ?? "", minutes: $0["minutes"].double ?? 0, billable: $0["billable"].bool ?? false)
        }
        tasks = v["tasks"].array.map {
            Task(id: $0["id"].string ?? "", key: $0["key"].string ?? "", title: $0["title"].string ?? "", estimate: $0["estimate"].double.flatMap { $0 > 0 ? $0 : nil }, logged: $0["logged"].double ?? 0, week: $0["week"].double ?? 0)
        }
        truncated = v["truncated"].bool ?? false
    }

    func billable(_ userId: String, _ day: String) -> Double {
        entries.filter { $0.userId == userId && $0.day == day && $0.billable }.reduce(0) { $0 + $1.minutes }
    }

    /// Monday of a date's week (src/shared/timesheet.ts `weekStart`).
    static func monday(_ iso: String) -> String { T.addDays(iso, -((T.weekday(iso) + 6) % 7)) }

    /// Today in the workspace's time zone (`todayInZone`; UTC when it has none).
    static func today(in zone: String?, at date: Date = Date()) -> String {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: zone ?? "UTC") ?? .current
        let p = c.dateComponents([.year, .month, .day], from: date)
        return "\(p.year ?? 2026)-\(T.pad(p.month ?? 1))-\(T.pad(p.day ?? 1))"
    }

    /// Hours with at most one decimal: 90 → 1.5.
    static func hours(_ minutes: Double) -> Double { Double(TeamMath.round(minutes / 60 * 10)) / 10 }

    /// "1h 30m" (src/shared/numbers.ts `fmtMinutes`).
    static func duration(_ minutes: Double) -> String {
        let m = TeamMath.round(minutes)
        if m <= 0 { return "0m" }
        let h = m / 60, r = m % 60
        return (h > 0 ? TeamMath.grouped(h) + "h" : "") + (h > 0 && r > 0 ? " " : "") + (r > 0 ? "\(r)m" : "")
    }

    func rows(_ name: (String) -> String) -> [[CSV.Cell]] {
        let h = { (m: Double) in CSV.Cell.number(Self.hours(m)) }
        return [[CSV.Cell.text("Person")] + days.map(CSV.Cell.text) + ["Total hours", "Billable hours"]]
            + people.filter { $0.total > 0 }.map { p in [.text(name(p.userId))] + p.minutes.map(h) + [h(p.total), h(p.billable)] }
            + [["Total"] + dayTotals.map(h) + [h(total), h(billable)]]
    }

    func entryRows(_ name: (String) -> String) -> [[CSV.Cell]] {
        let byId = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return [["Date", "Person", "Task", "Title", "Hours", "Billable"]] + entries.map { e in
            [.text(e.day), .text(name(e.userId)), .text(byId[e.taskId]?.key ?? ""), .text(byId[e.taskId]?.title ?? ""), .number(Self.hours(e.minutes)), .text(e.billable ? "Yes" : "No")]
        }
    }
}

/// src/shared/csv.ts `toCsv`: RFC 4180 with CRLF and a BOM, and nothing a spreadsheet would run.
enum CSV {
    enum Cell: Equatable, Sendable, ExpressibleByStringLiteral {
        case text(String), number(Double?), int(Int)
        init(stringLiteral value: String) { self = .text(value) }

        var string: String {
            switch self {
            case .text(let s): s
            case .int(let n): "\(n)"
            case .number(let n): n.map { $0 == $0.rounded() ? "\(Int($0))" : "\($0)" } ?? ""
            }
        }
    }

    static func field(_ c: Cell) -> String {
        var s = c.string
        if let f = s.unicodeScalars.first, "=+-@\t\r".unicodeScalars.contains(f), s.wholeMatch(of: /-\d+(\.\d+)?/) == nil { s = "'" + s }
        let quote = s.unicodeScalars.contains { "\",\r\n".unicodeScalars.contains($0) } || s.hasPrefix(" ") || s.hasSuffix(" ")
        return quote ? "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : s
    }

    static func text(_ rows: [[Cell]]) -> String { "\u{FEFF}" + rows.map { $0.map(field).joined(separator: ",") + "\r\n" }.joined() }

    /// "Cycle time All boards 12 weeks" → "Cycle-time-All-boards-12-weeks.csv".
    static func fileName(_ name: String) -> String { name.replacing(/[^A-Za-z0-9_.\-]+/, with: "-") + ".csv" }

    static func write(_ name: String, _ rows: [[Cell]]) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("exports", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(fileName(name))
        try Data(text(rows).utf8).write(to: url, options: .atomic)
        return url
    }
}
