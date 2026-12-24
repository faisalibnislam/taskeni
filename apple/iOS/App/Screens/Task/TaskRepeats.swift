import SwiftUI
import TaskeniKit

/// The Repeats dialog (View.jsx `rec`, controller `recVM`): how often, from when, until when, and a
/// preview of the next dates; for a series also pause, skip, end and detach.
struct TaskRepeatsDialog: View {
    let engine: Engine
    let toasts: Toasts
    let taskId: String
    var start: Doc?
    let close: () -> Void
    @State private var rule: Doc = [:]
    @State private var numbers: [String: String] = [:]
    @State private var picking: String?
    @State private var ending: TKConfirm?

    private var today: String { T.todayISO() }

    var body: some View {
        let s = engine.state, t = s.tasks[taskId] ?? [:], series = TaskRecurrence.series(s, of: t)
        TKDialog(series == nil ? "Make this task recurring" : "Recurring schedule",
                 description: series == nil ? "Taskeni creates a separate task for each occurrence. Comments and activity are never copied forward."
                    : "Each occurrence is its own task with its own completion, comments, and activity.", large: true) {
            if !rule.isEmpty { form(series) }
        } footer: {
            TaskFooter {
                TKButton("Cancel", variant: .subtle, fullWidth: true, action: close)
                if series != nil {
                    TKButton("Detach this task", variant: .destructiveSubtle, fullWidth: true) {
                        engine.edit { TaskRecurrence.detach(&$0, taskId) }
                        close()
                        toasts.push(Toast(title: "This task no longer repeats"))
                    }
                }
                TKButton(series == nil ? "Add schedule" : "Save schedule", variant: .primary, fullWidth: true) { save(new: series == nil) }
            }
        }
        .tkConfirm($ending)
        .onAppear { if rule.isEmpty { rule = start ?? series?.doc("rule") ?? TaskRecurrence.defaultRule(for: t) } }
    }

    private func save(new: Bool) {
        engine.edit { TaskRecurrence.save(&$0, taskId, rule: rule) }
        close()
        toasts.push(Toast(tone: .success, title: new ? "Recurring schedule added" : "Schedule updated"))
    }

    // MARK: the form

    @ViewBuilder private func form(_ series: Doc?) -> some View {
        let freq = rule.string("freq", "weekly"), unit = rule.string("unit", "week"), end = rule.doc("end"), ends = end.string("type", "never")
        VStack(alignment: .leading, spacing: 16) {
            select("Repeats", [("daily", "Daily"), ("weekdays", "Every weekday"), ("weekly", "Weekly on selected days"), ("monthly", "Monthly"), ("custom", "Custom interval")], freq) { rule["freq"] = .string($0) }
            if freq == "weekly" || (freq == "custom" && unit == "week") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("On these days").tkFont(.label).foregroundStyle(TK.textSecondary)
                    FlowRow(spacing: 16, lineSpacing: 20) { ForEach(0..<7, id: \.self) { day($0) } }
                }
            }
            if freq == "custom" {
                HStack(alignment: .top, spacing: 12) {
                    number("Every", "interval", rule.int("interval") ?? 1, 1...999) { rule["interval"] = .num($0) }
                    select("Unit", [("day", "Days"), ("week", "Weeks"), ("month", "Months")], unit) { rule["unit"] = .string($0) }
                }
            }
            if freq == "monthly" || (freq == "custom" && unit == "month") {
                number("Day of the month", "monthDay", rule.int("monthDay") ?? 1, 1...31, hint: "If a month is shorter than this, the occurrence lands on that month’s last day.") { rule["monthDay"] = .num($0) }
            }
            pair {
                date("Starting", "start", rule.string("startDate", today)) { rule["startDate"] = .string($0) }
                time
            }
            pair {
                select("Ends", [("never", "Never ends"), ("on", "Ends on a date"), ("after", "Ends after a number of occurrences")], ends) { v in
                    rule["end"] = ["type": .string(v), "date": .string(end.str("date") ?? T.addDays(today, 90)), "count": .num(end.int("count") ?? 10)]
                }
                if ends == "on" { date("End date", "end", end.string("date", today)) { setEnd("date", .string($0)) } }
                if ends == "after" { number("Number of occurrences", "count", end.int("count") ?? 10, 1...999) { setEnd("count", .num($0)) } }
            }
            preview(series)
            if let series { actions(series) }
        }
    }

    private func setEnd(_ k: String, _ v: JSONValue) { var e = rule.doc("end"); e[k] = v; rule["end"] = .object(e) }

    /// Side by side when both fit (180 each), else one under the other.
    private func pair<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        let c = content()
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 12) { c.frame(minWidth: 180, maxWidth: .infinity, alignment: .leading) }.frame(minWidth: 420)
            VStack(alignment: .leading, spacing: 12) { c }
        }
    }

    private func select(_ label: String, _ options: [(String, String)], _ value: String, _ set: @escaping (String) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).tkFont(.label).foregroundStyle(TK.textSecondary)
            TKSelect(options: options.map { ($0.0, $0.1) }, selection: Binding { value } set: { set($0) }, placeholder: label)
        }
        .frame(maxWidth: 260, alignment: .leading)
    }

    private func day(_ i: Int) -> some View {
        let days = (rule["weekdays"]?.array ?? []).compactMap(\.int), on = days.contains(i)
        return TaskCheck(label: T.dow[i], checked: on) { rule["weekdays"] = .array((on ? days.filter { $0 != i } : days + [i]).map { .num($0) }) }
    }

    private func number(_ label: String, _ key: String, _ value: Int, _ range: ClosedRange<Int>, hint: String? = nil, _ set: @escaping (Int) -> Void) -> some View {
        TKInput(label, placeholder: "\(range.lowerBound)", text: Binding { numbers[key] ?? "\(value)" } set: { v in
            let digits = String(v.filter { $0.isASCII && $0.isNumber }.prefix(3))
            numbers[key] = digits
            set(min(range.upperBound, max(range.lowerBound, Int(digits) ?? range.lowerBound)))
        }, hint: hint)
        .keyboardType(.numberPad)
    }

    private func date(_ label: String, _ key: String, _ value: String, _ set: @escaping (String) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).tkFont(.label).foregroundStyle(TK.textSecondary)
            Button { picking = key } label: {
                HStack { Text(value).tkFont(.control(16, .regular)).foregroundStyle(TK.textPrimary); Spacer(minLength: 0); TKIcon("calendar", size: 16).foregroundStyle(TK.textTertiary) }
                    .modifier(TKFieldBox())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(label)).accessibilityValue(Text(T.fmtLong(value)))
            .tkPopover(isPresented: Binding { picking == key } set: { if !$0 { picking = nil } }, width: 300) {
                TKDatePicker(value: value, shortcuts: false) { set($0); picking = nil }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var time: some View {
        let p = rule.string("time", "09:00").split(separator: ":").compactMap { Int($0) }
        let at = Calendar.current.date(bySettingHour: p.first ?? 9, minute: p.count > 1 ? p[1] : 0, second: 0, of: Date()) ?? Date()
        return VStack(alignment: .leading, spacing: 8) {
            Text("Time").tkFont(.label).foregroundStyle(TK.textSecondary)
            HStack {
                DatePicker("Time", selection: Binding { at } set: { d in
                    let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                    rule["time"] = .string("\(T.pad(c.hour ?? 9)):\(T.pad(c.minute ?? 0))")
                }, displayedComponents: .hourAndMinute).labelsHidden().tint(TK.textPrimary)
                Spacer(minLength: 0)
                TKIcon("clock", size: 16).foregroundStyle(TK.textTertiary)
            }
            .modifier(TKFieldBox(padX: 8))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: what it gives

    private func preview(_ series: Doc?) -> some View {
        let dates = Array(TaskRecurrence.occurrences(rule, max: 60).filter { $0 >= today }.prefix(5))
        let clamped = dates.filter { TaskRecurrence.isClamped(rule, $0) }
        let next = series?.bool("paused") == true ? "Paused. Resume to generate occurrences again."
            : dates.first.map { "Next occurrence " + T.fmtLong($0) + ". Upcoming dates:" } ?? "No occurrences left in this schedule."
        return VStack(alignment: .leading, spacing: 0) {
            Text(TaskRecurrence.summary(rule)).tkFont(TKType.bodySm.with(weight: .medium)).foregroundStyle(TK.textPrimary).padding(.bottom, 8)
            Text(next).tkFont(.bodySm).foregroundStyle(TK.textSecondary).padding(.bottom, 12)
            FlowRow(spacing: 8) { ForEach(Array(dates.enumerated()), id: \.element) { i, d in TKTag(text: T.fmtWeekdayLong(d), tone: i == 0 ? "orange" : "gray", size: .sm) } }
            if !clamped.isEmpty {
                Text("Day \(rule.int("monthDay") ?? 31) does not exist in every month, so \(clamped.map { T.fmtLong($0) }.joined(separator: " and ")) use that month’s last day.")
                    .tkFont(.meta).foregroundStyle(TK.textWarning).padding(.top, 12)
            }
            Text("Scheduled in the workspace time zone: \(engine.state.workspace?.str("timezone") ?? TimeZone.current.identifier).").tkFont(.meta).foregroundStyle(TK.textTertiary).padding(.top, 12)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(TK.surfaceSubtle, in: .rect(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderSubtle, lineWidth: 1))
    }

    private func actions(_ series: Doc) -> some View {
        let paused = series.bool("paused")
        return FlowRow(spacing: 8) {
            TKButton(paused ? "Resume series" : "Pause series", icon: paused ? "arrow-right" : "clock", size: .sm) {
                engine.edit { $0.series[series.id]?["paused"] = .bool(!paused) }
                toasts.push(Toast(title: paused ? "Series resumed" : "Series paused"))
            }
            TKButton("Skip next occurrence", icon: "arrow-right", size: .sm) {
                var day: String?
                engine.edit { day = TaskRecurrence.skipNext(&$0, series.id) }
                toasts.push(Toast(title: day.map { "Skipped " + T.fmtLong($0) } ?? "Nothing left to skip"))
            }
            TKButton("End series", icon: "x", variant: .destructiveSubtle, size: .sm) {
                ending = TKConfirm(title: "End this series?", message: "Existing tasks stay.", action: "End series") {
                    engine.edit { $0.series[series.id]?["ended"] = true }
                    close()
                    toasts.push(Toast(title: "Series ended"))
                }
            }
        }
        .padding(.top, 4)
    }
}
