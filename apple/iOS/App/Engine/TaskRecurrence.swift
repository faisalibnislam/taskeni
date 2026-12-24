import Foundation
import TaskeniKit

/// Recurrence math (src/shared/core.ts, "recurrence"), on a rule as the store keeps it:
/// `{freq, interval, unit, weekdays, monthDay, startDate, time, end: {type, date, count}}`.
@MainActor
enum TaskRecurrence {
    private static let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = .current; return c }()

    static func lastDay(ofYear y: Int, month m0: Int) -> Int {
        guard let d = cal.date(from: DateComponents(year: y, month: m0 + 1, day: 1)) else { return 30 }
        return cal.range(of: .day, in: .month, for: d)?.count ?? 30
    }

    static func day(_ iso: String) -> Int { Int(iso.suffix(2)) ?? 1 }

    static func addMonthsClamped(_ iso: String, _ n: Int, preferDay: Int? = nil) -> String {
        let p = iso.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return iso }
        let m = p[1] - 1 + n
        let ny = p[0] + Int((Double(m) / 12).rounded(.down)), nm = ((m % 12) + 12) % 12
        let want = (preferDay ?? 0) > 0 ? preferDay ?? p[2] : p[2]
        return "\(ny)-\(T.pad(nm + 1))-\(T.pad(min(want, lastDay(ofYear: ny, month: nm))))"
    }

    private static func weekdays(_ rule: Doc) -> [Int] {
        let w = (rule["weekdays"]?.array ?? []).compactMap(\.int).sorted()
        return w.isEmpty ? [T.weekday(rule.string("startDate"))] : w
    }

    private static func interval(_ rule: Doc) -> Int { max(1, rule.int("interval") ?? 1) }

    /// `enumerateOccurrences`: every date the rule gives, from its start.
    static func occurrences(_ rule: Doc?, until: String? = nil, max limit: Int = 600) -> [String] {
        var res: [String] = []
        guard let rule, isDate(rule.string("startDate")) else { return res }
        let start = rule.string("startDate")
        let end = rule.doc("end")
        let freq = rule.string("freq"), unit = rule.string("unit")
        func stopOn(_ iso: String) -> Bool { end.str("type") == "on" && !end.string("date").isEmpty && iso > end.string("date") }
        func full() -> Bool { (end.str("type") == "after" && res.count >= Swift.max(1, end.int("count") ?? 1)) || res.count >= limit }
        if freq == "weekly" || (freq == "custom" && unit == "week") {
            let days = weekdays(rule)
            var week = T.addDays(start, -T.weekday(start))
            for _ in 0..<520 {
                for wd in days {
                    let iso = T.addDays(week, wd)
                    if iso < start { continue }
                    if stopOn(iso) { return res }
                    res.append(iso)
                    if full() { return res }
                }
                if let until, week > until { return res }
                week = T.addDays(week, 7 * interval(rule))
            }
            return res
        }
        var cur = start
        for _ in 0..<1400 {
            if freq != "weekdays" || (1...5).contains(T.weekday(cur)) {
                if stopOn(cur) { return res }
                res.append(cur)
                if full() { return res }
            }
            if let until, cur > until { return res }
            if freq == "monthly" || (freq == "custom" && unit == "month") {
                cur = addMonthsClamped(cur, interval(rule), preferDay: rule.int("monthDay"))
            } else if freq == "custom" && unit == "day" {
                cur = T.addDays(cur, interval(rule))
            } else {
                cur = T.addDays(cur, 1)
            }
        }
        return res
    }

    /// A monthly rule's preferred day doesn't exist in that date's month.
    static func isClamped(_ rule: Doc, _ iso: String) -> Bool {
        guard rule.str("freq") == "monthly" || (rule.str("freq") == "custom" && rule.str("unit") == "month"),
              let want = rule.int("monthDay"), want > 0 else { return false }
        let p = iso.split(separator: "-").compactMap { Int($0) }
        return p.count == 3 && want > lastDay(ofYear: p[0], month: p[1] - 1)
    }

    /// "Weekly on Mon, Wed, until Mar 1, 2027".
    static func summary(_ rule: Doc?) -> String {
        guard let rule else { return "Does not repeat" }
        let i = interval(rule)
        var base: String
        switch rule.string("freq") {
        case "daily": base = "Daily"
        case "weekdays": base = "Every weekday"
        case "weekly": base = "Weekly on " + weekdays(rule).map { T.dow[$0 % 7] }.joined(separator: ", ")
        case "monthly":
            let d = rule.int("monthDay") ?? 0
            base = "Monthly on day \(d > 0 ? d : day(rule.string("startDate")))"
        case "custom":
            let unit = rule.str("unit") == "month" ? "month" : rule.str("unit") == "week" ? "week" : "day"
            base = i == 1 ? "Every \(unit)" : "Every \(i) \(unit)s"
            let days = (rule["weekdays"]?.array ?? []).compactMap(\.int).sorted()
            if unit == "week", !days.isEmpty { base += " on " + days.map { T.dow[$0 % 7] }.joined(separator: ", ") }
        default: base = "Custom"
        }
        let end = rule.doc("end")
        if end.str("type") == "on", !end.string("date").isEmpty { base += ", until " + T.fmtLong(end.string("date")) }
        if end.str("type") == "after", let n = end.int("count"), n > 0 { base += ", \(n) times" }
        return base
    }

    /// The next date after a day that isn't skipped.
    static func next(_ series: Doc, after iso: String) -> String? {
        let skipped = Set(series.strings("skipped"))
        return occurrences(series.doc("rule"), max: 400).first { $0 > iso && !skipped.contains($0) }
    }

    static func isDate(_ s: String) -> Bool { s.wholeMatch(of: /\d{4}-\d{2}-\d{2}/) != nil }

    /// What the dialog starts with for a task that doesn't repeat yet (`openSeriesEditor`).
    static func defaultRule(for t: Doc, today: String = T.todayISO()) -> Doc {
        let from = t.str("dueDate") ?? today
        return ["freq": "weekly", "interval": 1, "unit": "week", "weekdays": [.num(T.weekday(from))], "monthDay": .num(day(from)),
                "startDate": .string(from), "time": .string(t.str("dueTime") ?? "09:00"), "end": ["type": "never"]]
    }

    /// Quick add's "every monday" as a rule (`ruleFrom` in QuickAdd.jsx).
    static func rule(from r: QuickAddRepeat, start: String, time: String?) -> Doc {
        let days = (r.weekdays ?? []).isEmpty ? [T.weekday(start)] : r.weekdays ?? []
        return ["freq": .string(r.freq.rawValue), "interval": 1,
                "unit": r.freq == .monthly ? "month" : r.freq == .daily ? "day" : "week",
                "weekdays": .array(days.map { .num($0) }), "monthDay": .num(r.monthDay ?? day(start)),
                "startDate": .string(start), "time": .string(time ?? "09:00"), "end": ["type": "never"]]
    }

    // MARK: store edits (controller.jsx saveSeries, scopedEdit, rescheduleTask, recVM)

    /// Saves the dialog: changes the task's series, or makes one with this task as its template.
    static func save(_ s: inout AppState, _ taskId: String, rule: Doc) {
        guard let t = s.tasks[taskId] else { return }
        if let sid = t.str("seriesId"), s.series[sid] != nil {
            s.series[sid]?["rule"] = .object(rule)
            s.series[sid]?["ended"] = false
            TaskOps.log(&s, taskId, "changed the recurring schedule for this and future occurrences")
            return
        }
        makeSeries(&s, taskId, rule: rule)
    }

    /// A series with this task as its template and first occurrence.
    static func makeSeries(_ s: inout AppState, _ taskId: String, rule: Doc) {
        guard var t = s.tasks[taskId] else { return }
        let id = UID.make("s")
        let occurrence = t.str("dueDate") ?? rule.string("startDate")
        let checklists = t.docs("checklists").map { cl -> Doc in
            ["title": cl["title"] ?? "Checklist", "items": .docs(cl.docs("items").map { ["text": $0["text"] ?? ""] })]
        }
        s.series[id] = [
            "id": .string(id), "boardId": t["boardId"] ?? .null, "listId": t["listId"] ?? .null, "rule": .object(rule),
            "template": ["title": t["title"] ?? "", "description": t["description"] ?? "", "assigneeIds": t["assigneeIds"] ?? .array([]),
                         "labelIds": t["labelIds"] ?? .array([]), "priority": t["priority"] ?? "none", "checklists": .docs(checklists)],
            "paused": false, "ended": false, "skipped": .array([]), "generated": .object([occurrence: .string(taskId)]),
            "createdAt": .nowMs, "createdBy": .string(s.userId),
        ]
        t["seriesId"] = .string(id)
        t["occurrenceDate"] = .string(occurrence)
        if t.str("dueDate") == nil { t["dueDate"] = .string(rule.string("startDate")) }
        s.tasks[taskId] = t
        TaskOps.log(&s, taskId, "made this task recurring")
    }

    /// The live series a task belongs to.
    static func series(_ s: AppState, of t: Doc) -> Doc? { t.str("seriesId").flatMap { s.series[$0] } }

    /// A change to one occurrence, or to it and the series' template ("This and future").
    static func scopedPatch(_ s: inout AppState, _ taskId: String, _ patch: Doc, label: String, future: Bool?) {
        guard let t = s.tasks[taskId] else { return }
        if future == true, let sid = t.str("seriesId"), var series = s.series[sid] {
            var template = series.doc("template")
            for (k, v) in patch { template[k] = v }
            series["template"] = .object(template)
            s.series[sid] = series
        }
        let suffix = future == nil ? "" : future == true ? " (this and future occurrences)" : " (this occurrence)"
        TaskOps.patch(&s, taskId, patch, log: label + suffix)
    }

    /// `rescheduleTask`: the new day; a task with a start date keeps its length and starts that day.
    static func reschedule(_ s: inout AppState, _ taskId: String, to iso: String, future: Bool) {
        guard var t = s.tasks[taskId] else { return }
        if future, let sid = t.str("seriesId"), var rule = s.series[sid]?.doc("rule") {
            rule["startDate"] = .string(iso)
            rule["monthDay"] = .num(day(iso))
            if !(rule["weekdays"]?.array ?? []).isEmpty { rule["weekdays"] = [.num(T.weekday(iso))] }
            s.series[sid]?["rule"] = .object(rule)
        }
        var due = iso
        if let start = t.str("startDate"), let was = t.str("dueDate") {
            let span = Calendar.current.dateComponents([.day], from: T.fromISO(start), to: T.fromISO(was)).day ?? 0
            t["startDate"] = .string(iso)
            due = T.addDays(iso, span)
        }
        t["dueDate"] = .string(due)
        s.tasks[taskId] = t
        TaskOps.log(&s, taskId, "moved the due date to " + T.fmtLong(due))
    }

    /// "Skip next occurrence": the date skipped, or nil when nothing is left.
    static func skipNext(_ s: inout AppState, _ seriesId: String, today: String = T.todayISO()) -> String? {
        guard var series = s.series[seriesId], let next = next(series, after: today) else { return nil }
        series["skipped"] = .strings(series.strings("skipped") + [next])
        var generated = series.doc("generated")
        if let made = generated.str(next), s.tasks[made] != nil {
            s.tasks[made] = nil
            generated[next] = nil
            series["generated"] = .object(generated)
        }
        s.series[seriesId] = series
        return next
    }

    /// "Detach this task": it no longer repeats; the series goes on.
    static func detach(_ s: inout AppState, _ taskId: String) {
        s.tasks[taskId]?["seriesId"] = .null
        s.tasks[taskId]?["occurrenceDate"] = .null
        s.tasks[taskId]?["updatedAt"] = .nowMs
    }
}
