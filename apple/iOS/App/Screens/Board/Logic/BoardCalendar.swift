import Foundation
import TaskeniKit

/// The calendar view's maths (controller.jsx `calVM`).
struct BoardCalendarModel {
    enum Mode: String { case month, week, agenda }

    struct Event: Identifiable {
        enum Kind { case task(Doc), projected }
        let id: String
        let title: String
        let tone: String
        let time: String
        let done: Bool
        let kind: Kind
    }

    struct Day: Identifiable {
        let iso: String
        let outside: Bool
        let today: Bool
        let events: [Event]
        var id: String { iso }
        var number: Int { Int(iso.suffix(2)) ?? 0 }
    }

    struct AgendaDay: Identifiable {
        let iso: String
        let label: String
        let tasks: [Doc]
        var id: String { iso }
    }

    let mode: Mode
    let anchor: String
    let today: String
    let label: String
    let unscheduled: [Doc]
    private let dated: [Doc]
    private let series: [Doc]

    init(mode: Mode, anchor: String, today: String, tasks: [Doc], series: [Doc]) {
        self.mode = mode; self.anchor = anchor; self.today = today; self.series = series.filter { !$0.bool("ended") }
        dated = tasks.filter { !$0.string("dueDate").isEmpty }
        unscheduled = tasks.filter { $0.string("dueDate").isEmpty && !$0.bool("done") }
        let week = BoardCal.weekGrid(anchor), month = (Int(anchor.dropFirst(5).prefix(2)) ?? 1) - 1
        label = mode == .week ? T.fmtShort(week[0]) + " – " + T.fmtLong(week[6]) : T.monLong[month] + " " + anchor.prefix(4)
    }

    var days: [Day] {
        let month = String(anchor.prefix(7))
        let isos = mode == .week ? BoardCal.weekGrid(anchor)
            : T.monthGrid(year: Int(anchor.prefix(4)) ?? 2026, month: (Int(anchor.dropFirst(5).prefix(2)) ?? 1) - 1)
        let projected = projections(isos)
        return isos.map { iso in
            let real = Self.on(iso, dated).map { t in
                Event(id: t.id, title: t.string("title"), tone: Self.tone(t, today: today),
                      time: t.str("dueTime").map { T.fmtTime($0).replacingOccurrences(of: ":00", with: "") } ?? "", done: t.bool("done"), kind: .task(t))
            }
            return Day(iso: iso, outside: mode == .month && !iso.hasPrefix(month), today: iso == today, events: real + (projected[iso] ?? []))
        }
    }

    /// Three weeks of days that have something due, from today (or the week's start).
    var agenda: [AgendaDay] {
        (0..<21).compactMap { i in
            let iso = T.addDays(today, i), rows = Self.on(iso, dated)
            return rows.isEmpty ? nil : AgendaDay(iso: iso, label: iso == today ? "Today · " + T.fmtLong(iso) : T.fmtWeekdayLong(iso), tasks: rows)
        }
    }

    /// Events shown in a cell before "+N more".
    var limit: Int { mode == .week ? 8 : 3 }

    func step(_ n: Int) -> String { mode == .week ? T.addDays(anchor, 7 * n) : BoardCal.addMonthsClamped(anchor, n, day: 1) }

    /// `tasksOnDate`: a task with a start shows on every day to its due date.
    static func on(_ iso: String, _ tasks: [Doc]) -> [Doc] {
        tasks.filter { t in
            let due = t.string("dueDate"), start = t.string("startDate")
            return !start.isEmpty && !due.isEmpty ? iso >= start && iso <= due : due == iso
        }
    }

    /// `eventTone`.
    static func tone(_ t: Doc, today: String) -> String {
        let due = t.string("dueDate")
        if t.bool("done") { return "gray" }
        if !due.isEmpty && due < today { return "danger" }
        if t.str("seriesId") != nil { return "blue" }
        return due == today ? "amber" : "lavender"
    }

    /// `projectedOn`: future occurrences of repeating tasks that aren't tasks yet.
    private func projections(_ isos: [String]) -> [String: [Event]] {
        guard let last = isos.last, !series.isEmpty else { return [:] }
        let from = T.addDays(today, BoardRecurrence.lookahead)
        var out: [String: [Event]] = [:]
        for s in series {
            let skipped = Set(s.strings("skipped")), made = s.doc("generated")
            for iso in BoardRecurrence.occurrences(s.doc("rule"), until: last, max: 400) where iso > from && iso >= isos[0] && iso <= last {
                if skipped.contains(iso) || made[iso].map({ $0 != .null }) ?? false { continue }
                out[iso, default: []].append(Event(id: s.id + iso, title: s.doc("template").string("title") + " · projected", tone: "gray", time: "", done: false, kind: .projected))
            }
        }
        return out
    }
}

/// The timeline view's maths (controller.jsx `timelineVM`): 28 days, a bar per dated task.
struct BoardTimelineModel {
    static let count = 28

    struct Row: Identifiable {
        enum Look { case open, overdue, done }
        let task: Doc
        /// First day of the bar, and how many days it covers, inside the range.
        let start: Int, length: Int
        let look: Look
        var id: String { task.id }
    }

    let start: String
    let today: String
    let days: [String]
    let rows: [Row]
    let undated: Int
    var end: String { days[days.count - 1] }
    var range: String { T.fmtLong(start) + " – " + T.fmtLong(end) }
    /// Where today is in the range, if it's in it.
    var todayIndex: Int? { days.firstIndex(of: today) }

    init(tasks: [Doc], start: String, today: String) {
        self.start = start; self.today = today
        let days = (0..<Self.count).map { T.addDays(start, $0) }
        self.days = days
        let end = days[Self.count - 1]
        let span = { (t: Doc) -> (String, String)? in
            let s = t.string("startDate"), d = t.string("dueDate")
            if s.isEmpty && d.isEmpty { return nil }
            return (s.isEmpty ? d : s, d.isEmpty ? s : d)
        }
        undated = tasks.count { span($0) == nil }
        var inRange: [(task: Doc, from: String, to: String)] = []
        for t in tasks { if let (a, b) = span(t), b >= start, a <= end { inRange.append((t, a, b)) } }
        let sorted = inRange.enumerated().sorted { x, y in
            x.element.from == y.element.from ? x.offset < y.offset : x.element.from < y.element.from
        }
        rows = sorted.map { _, r -> Row in
            let s0 = max(0, BoardCal.daysBetween(start, r.from)), e0 = min(Self.count - 1, BoardCal.daysBetween(start, r.to))
            let due = r.task.string("dueDate")
            let look: Row.Look = r.task.bool("done") ? .done : !due.isEmpty && due < today ? .overdue : .open
            return Row(task: r.task, start: s0, length: max(1, e0 - s0 + 1), look: look)
        }
    }

    static func isWeekend(_ iso: String) -> Bool { [0, 6].contains(T.weekday(iso)) }
}
