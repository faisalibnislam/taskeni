import SwiftUI
import TaskeniKit

/// The Calendar view: month, week or agenda, with an Unscheduled tray beside it. Drag a card onto
/// a day to set its due date; recurring series show their later dates as dashed, projected events.
struct BoardCalendarMode: View {
    @Bindable var model: BoardModel
    @State private var anchor = ""

    private var firstWeekday: Int { Calendar.current.firstWeekday - 1 }

    var body: some View {
        let today = model.store.today
        let a = anchor.isEmpty ? today : anchor
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 12) {
                header(a, today: today)
                switch model.calendarMode {
                case .month: grid(BoardCalendarMath.monthGrid(a, firstWeekday: firstWeekday), anchor: a, today: today, tall: false)
                case .week: grid(BoardCalendarMath.weekGrid(a, firstWeekday: firstWeekday), anchor: a, today: today, tall: true)
                case .agenda: agenda(from: a, today: today)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            UnscheduledTray(model: model)
                .frame(width: 220)
        }
        .padding(.horizontal, Metrics.pageMargin)
        .padding(.vertical, 12)
    }

    // MARK: header

    private func header(_ a: String, today: String) -> some View {
        HStack(spacing: 8) {
            Picker("Layout", selection: $model.calendarMode) {
                ForEach(BoardModel.CalendarMode.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .accessibilityIdentifier("board.calendar.mode")
            ControlGroup {
                Button { shift(-1, a) } label: { Image(lucide: "chevron-left", size: 14) }
                    .accessibilityLabel("Previous")
                Button { shift(1, a) } label: { Image(lucide: "chevron-right", size: 14) }
                    .accessibilityLabel("Next")
            }
            .fixedSize()
            Button("Today") { Motion.perform(Motion.standard) { anchor = today } }
                .disabled(isCurrent(a, today: today))
            Text(title(a))
                .font(.title3.weight(.semibold))
                .contentTransition(.numericText())
                .accessibilityAddTraits(.isHeader)
            Spacer()
        }
    }

    private func title(_ a: String) -> String {
        guard let d = DueText.date(a) else { return a }
        let utc = TimeZone(identifier: "UTC")!
        switch model.calendarMode {
        case .month: return d.formatted(Date.FormatStyle(timeZone: utc).month(.wide).year())
        case .week:
            let days = BoardCalendarMath.weekGrid(a, firstWeekday: firstWeekday)
            return "\(DueText.short(days[0])) – \(DueText.short(days[6]))"
        case .agenda: return String(localized: "From \(DueText.short(a))")
        }
    }

    private func isCurrent(_ a: String, today: String) -> Bool {
        switch model.calendarMode {
        case .month: a.prefix(7) == today.prefix(7)
        case .week: BoardCalendarMath.weekGrid(a, firstWeekday: firstWeekday).contains(today)
        case .agenda: a == today
        }
    }

    private func shift(_ n: Int, _ a: String) {
        Motion.perform(Motion.standard) {
            switch model.calendarMode {
            case .month: anchor = BoardCalendarMath.shiftMonth(a, by: n)
            case .week: anchor = DueText.add(7 * n, to: a)
            case .agenda: anchor = DueText.add(21 * n, to: a)
            }
        }
    }

    // MARK: month and week

    private func grid(_ days: [String], anchor: String, today: String, tall: Bool) -> some View {
        let byDue = model.tasksByDue()
        let projected = model.projected(from: days.first ?? today, to: days.last ?? today)
        let marks = BoardMarks(model)
        let columns = Array(repeating: GridItem(.flexible(minimum: 60), spacing: 6), count: 7)
        let weekdays = (0..<7).map { i -> String in
            let day = days[i]
            return DueText.date(day)?.formatted(Date.FormatStyle(timeZone: TimeZone(identifier: "UTC")!).weekday(.abbreviated)) ?? ""
        }
        return ScrollView {
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(weekdays.indices, id: \.self) { i in
                    Text(weekdays[i].uppercased())
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Palette.tertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                }
                ForEach(days, id: \.self) { day in
                    let tasks = byDue[day] ?? []
                    // Only the day's own selected and focused events, so a selection change
                    // re-draws just the days it touches.
                    DayCell(model: model, day: day, today: today, tasks: tasks, projected: projected[day] ?? [],
                            inMonth: tall || day.prefix(7) == anchor.prefix(7), tall: tall,
                            selected: Set(tasks.map(\.id).filter(marks.selected)), focused: tasks.contains { $0.id == marks.focused } ? marks.focused : nil)
                        .equatable()
                }
            }
        }
        .gesture(DragGesture(minimumDistance: 40).onEnded { v in
            if abs(v.translation.width) > abs(v.translation.height) { shift(v.translation.width < 0 ? 1 : -1, anchor) }
        })
    }

    // MARK: agenda

    private func agenda(from a: String, today: String) -> some View {
        let byDue = model.tasksByDue()
        let last = DueText.add(20, to: a)
        let projected = model.projected(from: a, to: last)
        let days = (0..<21).map { DueText.add($0, to: a) }.filter { byDue[$0] != nil || projected[$0] != nil }
        let overdue = a == today ? byDue.filter { $0.key < today }.flatMap(\.value).filter { !$0.done } : []
        let marks = BoardMarks(model)
        return List {
            if !overdue.isEmpty {
                Section("Overdue") {
                    ForEach(overdue) { t in agendaRow(t, selected: marks.selected(t.id)) }
                }
            }
            ForEach(days, id: \.self) { day in
                Section {
                    ForEach(byDue[day] ?? []) { t in agendaRow(t, selected: marks.selected(t.id)) }
                    ForEach(projected[day] ?? []) { s in ProjectedEvent(series: s, wide: true) }
                } header: {
                    HStack {
                        Text(day == today ? String(localized: "Today") : (DueText.date(day)?.formatted(Date.FormatStyle(timeZone: TimeZone(identifier: "UTC")!).weekday(.wide).month(.wide).day()) ?? day))
                        Text("\((byDue[day] ?? []).count)").foregroundStyle(Palette.tertiary)
                    }
                    .dropDestination(for: TaskDragItem.self) { items, _ in
                        model.setDue(model.dragged(items.filter { $0.boardId == model.boardId }.map(\.id)), day)
                    }
                }
            }
        }
        .listStyle(.inset)
        .overlay {
            if days.isEmpty && overdue.isEmpty {
                EmptyState("Nothing Due in the Next Three Weeks", icon: "calendar", message: "Tasks with due dates on this board show up here, day by day.")
            }
        }
    }

    private func agendaRow(_ t: BoardTask, selected: Bool) -> some View {
        BoardListModeRow(model: model, task: t)
            .contentShape(Rectangle())
            .boardTaps(model, t.id)
            .listRowBackground(selected ? Palette.raised : Color.clear)
            .contextMenu { BoardTaskMenu(model: model, task: t) }
            .draggable(TaskDragItem(t, boardId: model.boardId))
    }
}

/// One day of the month or week grid: its number, up to a few events, +N more, a + on hover.
private struct DayCell: View, Equatable {
    let model: BoardModel
    let day: String
    let today: String
    let tasks: [BoardTask]
    let projected: [BoardSeries]
    let inMonth: Bool
    let tall: Bool
    /// The day's selected events and the keyboard's event, if it's on this day.
    let selected: Set<String>
    let focused: String?
    @State private var hovering = false
    @State private var targeted = false
    @State private var adding = false
    @State private var expanded = false

    var body: some View {
        let limit = tall ? 12 : 3
        let isToday = day == today
        let past = day < today
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(String(Int(day.suffix(2)) ?? 0))
                    .font(.callout.weight(isToday ? .bold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(isToday ? Palette.onAccent : (inMonth ? Palette.ink : Palette.tertiary))
                    .frame(minWidth: 22, minHeight: 22)
                    .background { if isToday { Circle().fill(Palette.highlight) } }
                Spacer()
                if hovering || adding {
                    Button { adding = true } label: { Image(lucide: "plus", size: 12).frame(width: 20, height: 20).contentShape(Rectangle()) }
                        .buttonStyle(.borderless)
                        .help("Add a task on \(DueText.short(day))")
                        .accessibilityLabel(String(localized: "Add a task on \(DueText.short(day))"))
                        .popover(isPresented: $adding) { AddOnDay(model: model, day: day) }
                }
            }
            ForEach(tasks.prefix(expanded ? tasks.count : limit)) { t in
                CalendarEvent(model: model, task: t, overdue: past && !t.done, selected: selected.contains(t.id), focused: focused == t.id)
            }
            if tasks.count > limit && !expanded {
                Button(String(localized: "+\(tasks.count - limit) More")) { Motion.perform { expanded = true } }
                    .buttonStyle(.plain)
                    .font(.subheadline)
                    .foregroundStyle(Palette.secondary)
            }
            ForEach(projected.prefix(2)) { ProjectedEvent(series: $0, wide: false) }
            Spacer(minLength: 0)
        }
        .padding(6)
        .frame(maxWidth: .infinity, minHeight: tall ? 320 : 104, alignment: .topLeading)
        .debugModal(delay: 2) { if $0 == "board.calendarAdd", day == today { adding = true } }
        .background(targeted ? Palette.highlightFill : (inMonth ? Palette.surface : Palette.raised.opacity(0.6)), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(targeted ? Palette.highlight : Palette.separator, lineWidth: targeted ? 2 : 0.5)
        }
        .onHover { hovering = $0 }
        .taskDrop(targeted: $targeted) { items in
            let ids = model.dragged(items.filter { $0.boardId == model.boardId }.map(\.id))
            guard !ids.isEmpty else { return }
            model.setDue(ids, day)
        }
        .contextMenu {
            Button("Add Task on \(DueText.short(day))…") { adding = true }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(dayLabel)
    }

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.model === b.model && a.day == b.day && a.today == b.today && a.tasks == b.tasks && a.projected.map(\.id) == b.projected.map(\.id)
            && a.inMonth == b.inMonth && a.tall == b.tall && a.selected == b.selected && a.focused == b.focused
    }

    private var dayLabel: String {
        var s = DueText.label(day, today: today)
        if !tasks.isEmpty { s += ", " + String(localized: "\(tasks.count) tasks") }
        if day < today, tasks.contains(where: { !$0.done }) { s += ", " + String(localized: "overdue") }
        return s
    }
}

/// A task on a calendar day: a tinted pill, struck through when done.
private struct CalendarEvent: View {
    let model: BoardModel
    let task: BoardTask
    let overdue: Bool
    var selected = false
    var focused = false

    var body: some View {
        let tone = model.store.labels(task.labelIds).first.map { Tone.of($0.tone) } ?? Tone.of("gray")
        HStack(spacing: 4) {
            if task.done { Icon("circle-check", size: 11, relativeTo: .subheadline).foregroundStyle(Palette.success) }
            if let time = DueText.time(task.dueTime) { Text(time).font(.caption2).monospacedDigit().foregroundStyle(tone.ink.opacity(0.8)) }
            Text(task.title)
                .font(.subheadline)
                .lineLimit(1)
                .strikethrough(task.done)
                .foregroundStyle(overdue ? Palette.danger : tone.ink)
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(selected ? Palette.highlightFill : tone.fill, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
        .overlay {
            if focused || selected { RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Palette.accent, lineWidth: 1) }
        }
        .contentShape(Rectangle())
        .boardTaps(model, task.id)
        .contextMenu { BoardTaskMenu(model: model, task: task) }
        .taskDrag(task, model: model)
        .help(task.title)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(BoardTaskSpeech.label(task, model: model))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("board.event.\(task.key)")
    }
}

/// A later date of a recurring series: dashed, grey, "· projected".
private struct ProjectedEvent: View {
    let series: BoardSeries
    let wide: Bool

    var body: some View {
        HStack(spacing: 4) {
            Icon("repeat", size: 11, relativeTo: .subheadline)
            Text(series.title).lineLimit(1)
            if wide { Text("projected").foregroundStyle(Palette.tertiary) }
        }
        .font(.subheadline)
        .foregroundStyle(Palette.secondary)
        .padding(.horizontal, 5)
        .padding(.vertical, 2)
        .frame(maxWidth: wide ? nil : .infinity, alignment: .leading)
        .overlay {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .strokeBorder(Palette.secondary.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
        }
        .help(series.paused ? String(localized: "\(series.title) · projected (paused)") : String(localized: "\(series.title) · projected"))
        .accessibilityLabel(String(localized: "\(series.title), projected recurring task"))
    }
}

private struct AddOnDay: View {
    let model: BoardModel
    let day: String
    @State private var title = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("New Task on \(DueText.short(day))").font(.dialogHeading)
            TextField("Task name", text: $title)
                .textFieldStyle(.roundedBorder)
                .frame(width: 240)
                .onSubmit(add)
            HStack {
                Spacer()
                Button("Add", action: add).buttonStyle(.prominent).keyboardShortcut(.defaultAction)
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty || model.lists.isEmpty)
            }
        }
        .padding(14)
    }

    private func add() {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, let list = model.lists.first?.id else { return }
        model.store.addTask(t, list: list, due: day)
        dismiss()
    }
}

/// Open tasks with no due date, to drag onto a day (or set a date).
private struct UnscheduledTray: View {
    let model: BoardModel

    var body: some View {
        let tasks = model.unscheduled
        let marks = BoardMarks(model)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Unscheduled").font(.body.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Text("\(tasks.count)").font(.subheadline).monospacedDigit().foregroundStyle(Palette.secondary)
            }
            Text("Drag a task onto a day to schedule it.").font(.subheadline).foregroundStyle(Palette.tertiary)
            if tasks.isEmpty {
                Text("Every open task has a date.").font(.callout).foregroundStyle(Palette.tertiary).padding(.top, 4)
            }
            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(tasks) { t in
                        VStack(alignment: .leading, spacing: 4) {
                            BoardCardCell(model: model, task: t, look: marks.look(t.id)).equatable()
                            Button { model.sheet = .due([t.id]) } label: { Label("Set a Date", lucide: "calendar") }
                                .buttonStyle(.borderless)
                                .controlSize(.small)
                        }
                    }
                }
            }
        }
        .padding(12)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Palette.sunken, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Unscheduled tasks")
        .accessibilityIdentifier("board.unscheduled")
    }
}
