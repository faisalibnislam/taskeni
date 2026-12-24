import Foundation
import TaskeniKit

/// Date maths the board views share (src/shared/core.ts).
enum BoardCal {
    static func lastDayOfMonth(_ year: Int, _ month0: Int) -> Int {
        let leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
        return [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][month0]
    }

    /// `addMonthsClamped`: the same (or preferred) day n months on, clipped to the month's end.
    static func addMonthsClamped(_ iso: String, _ n: Int, day preferred: Int? = nil) -> String {
        let p = iso.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return iso }
        let total = p[0] * 12 + (p[1] - 1) + n
        let y = Int((Double(total) / 12).rounded(.down)), m = total - y * 12
        return "\(y)-\(T.pad(m + 1))-\(T.pad(min(preferred ?? p[2], lastDayOfMonth(y, m))))"
    }

    /// Sunday to Saturday around a day (`weekGrid`).
    static func weekGrid(_ anchor: String) -> [String] {
        let start = T.addDays(anchor, -T.weekday(anchor))
        return (0..<7).map { T.addDays(start, $0) }
    }

    /// Whole days from a to b.
    static func daysBetween(_ a: String, _ b: String) -> Int {
        Int((T.fromISO(b).timeIntervalSince(T.fromISO(a)) / 86_400).rounded())
    }

    static func nextMonday(_ today: String) -> String {
        let d = (8 - T.weekday(today)) % 7
        return T.addDays(today, d == 0 ? 7 : d)
    }
}

/// Repeating tasks (src/shared/core.ts): what the calendar and cards need.
enum BoardRecurrence {
    /// Occurrences are made this many days ahead.
    static let lookahead = 7

    /// `enumerateOccurrences`.
    static func occurrences(_ rule: Doc, until: String? = nil, max: Int = 600) -> [String] {
        guard let start = rule.str("startDate"), !start.isEmpty else { return [] }
        var res: [String] = []
        let end = rule.doc("end"), type = end.string("type", "never"), freq = rule.string("freq"), unit = rule.string("unit")
        let every = Swift.max(1, rule.int("interval") ?? 1)
        let stop = { (iso: String) in type == "on" && end.str("date").map { iso > $0 } ?? false }
        let full = { type == "after" && res.count >= (end.int("count") ?? 1) || res.count >= max }
        if freq == "weekly" || (freq == "custom" && unit == "week") {
            let picked = (rule["weekdays"]?.array ?? []).compactMap(\.int).sorted()
            let days = picked.isEmpty ? [T.weekday(start)] : picked
            var week = T.addDays(start, -T.weekday(start))
            for _ in 0..<520 {
                for wd in days {
                    let iso = T.addDays(week, wd)
                    if iso < start { continue }
                    if stop(iso) { return res }
                    res.append(iso)
                    if full() { return res }
                }
                if let until, week > until { return res }
                week = T.addDays(week, 7 * every)
            }
            return res
        }
        var cur = start
        for _ in 0..<1400 {
            let wd = T.weekday(cur)
            if freq != "weekdays" || (1...5).contains(wd) {
                if stop(cur) { return res }
                res.append(cur)
                if full() { return res }
            }
            if let until, cur > until { return res }
            if freq == "monthly" || (freq == "custom" && unit == "month") { cur = BoardCal.addMonthsClamped(cur, every, day: rule.int("monthDay")) }
            else { cur = T.addDays(cur, freq == "custom" && unit == "day" ? every : 1) }
        }
        return res
    }

    /// "Weekly", "Every 2 weeks" (`shortCadence`).
    static func shortCadence(_ rule: Doc) -> String {
        switch rule.string("freq") {
        case "daily": return "Daily"
        case "weekdays": return "Weekdays"
        case "weekly": return "Weekly"
        case "monthly": return "Monthly"
        default:
            let i = max(1, rule.int("interval") ?? 1)
            return "Every \(i) \(rule.string("unit", "day"))" + (i > 1 ? "s" : "")
        }
    }
}

/// How long a task has sat in its list (src/shared/stale.ts).
enum BoardStale {
    static let day: Double = 86_400_000

    static func enteredAt(_ t: Doc) -> Double {
        for k in ["listEnteredAt", "updatedAt", "createdAt"] { if let v = t.num(k), v > 0 { return v } }
        return 0
    }

    static func daysInList(_ t: Doc, now: Double) -> Int {
        let at = enteredAt(t)
        return at > 0 ? max(0, Int(((now - at) / day).rounded(.down))) : 0
    }

    static func chip(_ t: Doc, _ list: Doc?, now: Double) -> String? {
        guard let list, let limit = list.num("staleDays"), limit > 0, !t.bool("done"), now - enteredAt(t) > limit * day else { return nil }
        return "\(daysInList(t, now: now))d in " + list.string("name")
    }

    /// Nobody has touched it for max(limit, 7) days: the card steps back.
    static func isUntouched(_ t: Doc, _ limit: Double?, now: Double) -> Bool {
        guard let limit, limit > 0, !t.bool("done") else { return false }
        let last = t.num("updatedAt") ?? t.num("createdAt") ?? 0
        return last > 0 && now - last > max(limit, 7) * day
    }
}

/// Snoozing (src/shared/snooze.ts).
enum BoardSnooze {
    static func isSnoozed(_ t: Doc, today: String) -> Bool { (t.str("snoozedUntil") ?? "") > today }

    static func picks(_ today: String) -> [(label: String, date: String)] {
        [("Tomorrow", T.addDays(today, 1)), ("Next Monday", BoardCal.nextMonday(today)), ("Next month", BoardCal.addMonthsClamped(today, 1))]
    }

    static func isISODate(_ s: String) -> Bool {
        guard s.wholeMatch(of: /\d{4}-\d{2}-\d{2}/) != nil else { return false }
        let p = s.split(separator: "-").compactMap { Int($0) }
        return (1...12).contains(p[1]) && (1...BoardCal.lastDayOfMonth(p[0], p[1] - 1)).contains(p[2])
    }

    /// "friday", "in 2 weeks", "Dec 3": nil when it isn't a date after today.
    static func parse(_ text: String, today: String) -> String? {
        let s = text.trimmingCharacters(in: .whitespaces)
        if s.isEmpty { return nil }
        if isISODate(s) { return s > today ? s : nil }
        return QuickAdd.parse(s, context: QuickAddContext(today: today)).dueDate.flatMap { $0 > today ? $0 : nil }
    }
}
