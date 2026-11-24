import SwiftUI
import TaskeniKit

// Time tracking (timer, entries, billable, estimate, subtask rollup) and the Repeats editor.

struct TaskTimeSection: View {
    @Bindable var store: TaskStore
    let task: TaskDoc
    @State private var showsAll = false

    private var engine: TaskEngine { .shared }

    var body: some View {
        let logs = task.timeLogs.sorted { $0.at > $1.at }
        let tracked = logs.reduce(0) { $0 + $1.minutes }
        if store.canEdit || tracked > 0 || task.estimate != nil {
            Section {
                summary(tracked: tracked)
                rollup(tracked: tracked)
                timerRow
                ForEach(showsAll ? logs : Array(logs.prefix(6))) { l in entry(l) }
                if logs.count > 6 {
                    Button(showsAll ? String(localized: "Show Fewer") : String(localized: "Show All \(logs.count) Entries")) { Motion.perform { showsAll.toggle() } }
                        .buttonStyle(.borderless)
                }
            } header: {
                Text("Time")
            }
            .accessibilityIdentifier("task.time")
        }
    }

    @ViewBuilder
    private func summary(tracked: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(TimerStore.format(tracked) + String(localized: " tracked") + (task.estimate.map { String(localized: " of \(TimerStore.format($0)) estimated") } ?? ""))
                .monospacedDigit()
            if let e = task.estimate, e > 0 {
                ProgressView(value: Double(min(tracked, e)), total: Double(e))
                    .tint(tracked > e ? Palette.danger : Palette.accent)
                    .accessibilityLabel(String(localized: "\(Int(Double(tracked) / Double(e) * 100)) percent of the estimate"))
            }
        }
    }

    @ViewBuilder
    private func rollup(tracked: Int) -> some View {
        let subs = engine.subtasks(of: task.id)
        let logged = subs.reduce(0) { $0 + $1.timeLogs.reduce(0) { $0 + $1.minutes } }
        let estimated = subs.reduce(0) { $0 + ($1.estimate ?? 0) }
        if logged > 0 || estimated > 0 {
            Text("+ " + [logged > 0 ? String(localized: "\(TimerStore.format(logged)) tracked") : nil,
                         estimated > 0 ? String(localized: "\(TimerStore.format(estimated)) estimated") : nil].compactMap { $0 }.joined(separator: ", ")
                 + String(localized: " in subtasks"))
                .font(.subheadline)
                .foregroundStyle(Palette.secondary)
                .help(String(localized: "With them: \(TimerStore.format(tracked + logged)) tracked"))
        }
    }

    @ViewBuilder
    private var timerRow: some View {
        let me = engine.me
        let run = task.timer
        HStack(spacing: 8) {
            if let run, run.userId == me {
                // The system counts the seconds (no per-second rebuild of the button).
                let start = min(Date(ms: run.startedAt), .now)
                Button { engine.stopTimer(task) } label: {
                    Label {
                        Text("Stop \(Text(timerInterval: start...Date.distantFuture, countsDown: false))")
                    } icon: {
                        Icon("square-stop")
                    }
                    .monospacedDigit()
                }
                .buttonStyle(.prominent)
                .accessibilityLabel("Stop the timer and log the time")
                .accessibilityIdentifier("task.timer.stop")
            } else {
                Button { engine.startTimer(task) } label: { Label("Start Timer", lucide: "play") }
                    .disabled(!store.canEdit)
                    .accessibilityIdentifier("task.timer")
            }
            Button { store.picker = .log } label: { Label("Log Time…", lucide: "clock") }
                .disabled(!store.canEdit)
                .popover(isPresented: Binding(get: { store.picker == .log }, set: { if !$0 { store.picker = nil } })) {
                    TaskDurationPopover(title: String(localized: "Log Time"), prompt: String(localized: "How long did you spend? For example 45m, 1h 30m or 2h."),
                                        initial: "", action: String(localized: "Log Time")) { m in
                        if let m { engine.logTime(task, minutes: m) }
                        store.picker = nil
                    }
                }
                .accessibilityIdentifier("task.logTime")
            Spacer()
            if let run, run.userId != me {
                Label(String(localized: "\(engine.firstName(run.userId)) is tracking time"), lucide: "timer")
                    .font(.subheadline)
                    .foregroundStyle(Palette.secondary)
            }
        }
        .controlSize(.small)
    }

    private func entry(_ l: TimeLog) -> some View {
        let mine = l.userId == engine.me
        return HStack(spacing: 8) {
            Text(TimerStore.format(l.minutes)).monospacedDigit().frame(minWidth: 52, alignment: .leading)
            Text("\(engine.name(l.userId)) · \(RelTime.text(l.at))").font(.subheadline).foregroundStyle(Palette.secondary).lineLimit(1)
            Spacer()
            Button { if mine { engine.toggleBillable(task, l) } } label: {
                Icon("circle-dollar-sign", size: 14).foregroundStyle(l.billable ? Palette.success : Palette.tertiary)
            }
            .buttonStyle(.borderless)
            .disabled(!mine)
            .help(mine ? (l.billable ? "Billable. Click to mark not billable." : "Not billable. Click to mark billable.") : (l.billable ? "Billable" : "Not billable"))
            .accessibilityLabel(l.billable ? "Billable" : "Not billable")
            .accessibilityAddTraits(.isToggle)
            if mine {
                Button { engine.removeLog(task, l) } label: { Icon("x", size: 12).foregroundStyle(Palette.secondary) }
                    .buttonStyle(.borderless)
                    .help("Remove This Entry")
                    .accessibilityLabel(String(localized: "Remove the \(TimerStore.format(l.minutes)) entry"))
            }
        }
        .contextMenu {
            if mine {
                Button { engine.toggleBillable(task, l) } label: { Label(l.billable ? String(localized: "Mark Not Billable") : String(localized: "Mark Billable"), lucide: "circle-dollar-sign") }
                Button(role: .destructive) { engine.removeLog(task, l) } label: { Label("Remove Entry", lucide: "trash") }
            }
        }
    }
}

// MARK: - Repeats

/// Makes a task recurring, or edits its series: daily, weekdays, weekly on days, monthly on a
/// day, or a custom interval; a start, a time and an end; the next dates. Pause, skip the next
/// one, end the series or detach this task.
struct TaskSeriesEditor: View {
    let task: TaskDoc
    @Environment(\.dismiss) private var dismiss
    @State private var rule = RecurrenceRule(startDate: "2026-01-01")
    @State private var confirmEnd = false

    private var engine: TaskEngine { .shared }
    private var existing: (rule: RecurrenceRule, paused: Bool)? { engine.seriesRule(engine.task(task.id) ?? task) }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    Picker("Repeats", selection: $rule.freq) {
                        ForEach(RecurrenceRule.Freq.allCases) { Text($0.label).tag($0) }
                    }
                    if rule.freq == .custom {
                        HStack {
                            Stepper(value: $rule.interval, in: 1...99) { Text("Every \(rule.interval)") }
                            Picker("Unit", selection: $rule.unit) {
                                Text("Days").tag("day")
                                Text("Weeks").tag("week")
                                Text("Months").tag("month")
                            }
                            .labelsHidden()
                            .fixedSize()
                        }
                    }
                    if rule.weeklyish {
                        LabeledContent("On") {
                            HStack(spacing: 4) {
                                ForEach(0..<7, id: \.self) { d in
                                    let on = rule.weekdays.contains(d)
                                    Toggle(RecurrenceRule.dayNames[d], isOn: Binding(get: { on }, set: { v in
                                        if v { rule.weekdays.append(d) } else { rule.weekdays.removeAll { $0 == d } }
                                    }))
                                    .toggleStyle(.button)
                                    .controlSize(.small)
                                }
                            }
                        }
                    }
                    if rule.monthlyish {
                        Stepper(value: $rule.monthDay, in: 1...31) { Text("On day \(rule.monthDay)") }
                    }
                } footer: {
                    if rule.monthlyish, rule.monthDay > 28 {
                        Text("If a month is shorter, it lands on that month's last day.").font(.subheadline).foregroundStyle(Palette.secondary)
                    }
                }
                Section {
                    DatePicker("Starts", selection: dayBinding(\.startDate), displayedComponents: .date)
                    DatePicker("Time", selection: Binding(get: { TaskDatePopover.clock(rule.time) ?? Date() }, set: { rule.time = TaskDatePopover.hhmm($0) }),
                               displayedComponents: .hourAndMinute)
                    Picker("Ends", selection: $rule.end) {
                        ForEach(RecurrenceRule.End.allCases) { Text($0.label).tag($0) }
                    }
                    if rule.end == .on {
                        DatePicker("End Date", selection: Binding(get: { DueText.pickerDate(rule.endDate ?? DueText.add(90, to: engine.today)) ?? Date() },
                                                                   set: { rule.endDate = DueText.day(fromPicker: $0) }), displayedComponents: .date)
                    }
                    if rule.end == .after {
                        Stepper(value: $rule.endCount, in: 1...500) { Text("After \(rule.endCount) times") }
                    }
                }
                Section {
                    LabeledContent("Summary", value: rule.summary)
                    let upcoming = rule.occurrences(max: 60).filter { $0 >= engine.today }.prefix(5)
                    if existing?.paused == true {
                        Text("Paused. Resume to make occurrences again.").foregroundStyle(Palette.secondary)
                    } else if upcoming.isEmpty {
                        Text("No occurrences left in this schedule.").foregroundStyle(Palette.secondary)
                    } else {
                        LabeledContent("Next") {
                            Text(upcoming.map { DueText.label($0, today: engine.today) + (rule.isClamped($0) ? "*" : "") }.joined(separator: ", "))
                                .multilineTextAlignment(.trailing)
                        }
                    }
                } footer: {
                    Text("Each occurrence is its own task, with its own completion, comments and history. Scheduled in the workspace's time zone.")
                        .font(.subheadline).foregroundStyle(Palette.secondary)
                }
                if existing != nil {
                    Section {
                        HStack {
                            Button(existing?.paused == true ? String(localized: "Resume Series") : String(localized: "Pause Series")) {
                                engine.setSeriesPaused(task, !(existing?.paused ?? false))
                            }
                            Button("Skip Next") { engine.skipNext(task) }
                            Spacer()
                            Button("End Series…", role: .destructive) { confirmEnd = true }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            HStack {
                if existing != nil {
                    Button("Detach This Task", role: .destructive) {
                        engine.detachSeries(task)
                        dismiss()
                    }
                    .help("This task stops repeating; the series and its other tasks stay.")
                }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(existing == nil ? String(localized: "Add Schedule") : String(localized: "Save Schedule")) {
                    engine.saveSeries(engine.task(task.id) ?? task, rule: rule)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.prominent)
            }
            .padding([.horizontal, .bottom], 20)
            .padding(.top, 4)
        }
        .frame(width: 480, height: 600)
        .navigationTitle(existing == nil ? String(localized: "Make This Task Recurring") : String(localized: "Recurring Schedule"))
        .onAppear { load() }
        .confirmationDialog("End this series?", isPresented: $confirmEnd, titleVisibility: .visible) {
            Button("End Series", role: .destructive) { engine.endSeries(task); dismiss() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Existing tasks stay.")
        }
        .accessibilityIdentifier("task.seriesEditor")
    }

    private func load() {
        if let e = existing { rule = e.rule; return }
        let start = task.dueDate ?? engine.today
        var r = RecurrenceRule(startDate: start)
        r.weekdays = [RecurrenceRule.weekday(start)]
        r.monthDay = RecurrenceRule.dayOfMonth(start)
        r.time = task.dueTime ?? "09:00"
        rule = r
    }

    private func dayBinding(_ path: WritableKeyPath<RecurrenceRule, String>) -> Binding<Date> {
        Binding(get: { DueText.pickerDate(rule[keyPath: path]) ?? Date() }, set: { rule[keyPath: path] = DueText.day(fromPicker: $0) })
    }
}
