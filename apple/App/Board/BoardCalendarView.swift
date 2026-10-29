import SwiftUI
import TaskeniKit

/// Calendar view: the month with a mark on each day that has tasks due (red when overdue), and the
/// chosen day's tasks below. Swipe the month sideways or use the arrows; "Today" jumps back.
/// Tasks without a due date are listed at the end.
struct BoardCalendarView: View {
    let store: BoardStore
    @State private var month: Date = BoardCalendarView.startOfMonth(DueText.date(QuickAdd.today()) ?? Date())
    @State private var selected: String = QuickAdd.today()
    @State private var addingFor: String?
    @State private var newTitle = ""
    @State private var showUndated = false

    /// Dates are calendar days ("YYYY-MM-DD"), so all the arithmetic is in UTC.
    private static var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        c.firstWeekday = Calendar.current.firstWeekday
        return c
    }()

    static func startOfMonth(_ d: Date) -> Date { cal.date(from: cal.dateComponents([.year, .month], from: d)) ?? d }

    @Environment(\.horizontalSizeClass) private var hSize

    var body: some View {
        let byDay = Dictionary(grouping: store.visibleTasks.filter { $0.dueDate != nil }, by: { $0.dueDate! })
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                monthHeader
                grid(byDay)
                    .gesture(DragGesture(minimumDistance: 30).onEnded { v in
                        if v.translation.width < -40 { shift(1) } else if v.translation.width > 40 { shift(-1) }
                    })
                agenda(byDay[selected] ?? [])
                undated
            }
            .padding(.horizontal, hSize == .regular ? 32 : TK.pagePad)
            .padding(.top, 4)
            .padding(.bottom, 120)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .tkSheet(isPresented: Binding(get: { addingFor != nil }, set: { if !$0 { addingFor = nil } }),
                 title: "New task on \(DueText.label(addingFor ?? selected, today: store.today))") {
            TKNameForm(placeholder: "Task title", action: "Add task", text: $newTitle) {
                if let day = addingFor, let first = store.lists.first { store.addTask(newTitle, list: first.id, due: day) }
                newTitle = ""
            }
        }
    }

    /// The web's calendar toolbar: earlier, Today, later, then the month.
    private var monthHeader: some View {
        HStack(spacing: 8) {
            TKIconButton(icon: "chevron-left", label: "Previous month", variant: .secondary, size: .md) { shift(-1) }
                .frame(minWidth: 32, minHeight: 32)
            TKButton("Today", variant: .secondary, size: .sm) {
                tkWithAnimation(TK.Motion.normal) {
                    month = Self.startOfMonth(DueText.date(store.today) ?? Date())
                    selected = store.today
                }
            }
            TKIconButton(icon: "chevron-right", label: "Next month", variant: .secondary, size: .md) { shift(1) }
                .frame(minWidth: 32, minHeight: 32)
            Text(month.formatted(.dateTime.month(.wide).year().locale(Locale.current)))
                .font(TK.Font.of(15, .medium, .headline))
                .foregroundStyle(TK.ink)
                .contentTransition(.numericText())
                .padding(.leading, 4)
            Spacer()
        }
    }

    private func grid(_ byDay: [String: [BoardTask]]) -> some View {
        let days = monthDays()
        let symbols = Self.weekdaySymbols()
        return VStack(spacing: 6) {
            HStack(spacing: 0) {
                ForEach(Array(symbols.enumerated()), id: \.offset) { _, s in
                    Text(s).font(TK.Font.labelSm).foregroundStyle(TK.ink3).frame(maxWidth: .infinity)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 4) {
                ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                    if let day { dayCell(day, tasks: byDay[day] ?? []) } else { Color.clear.frame(height: 50) }
                }
            }
        }
        .padding(10)
        .tkCard(padding: 0)
    }

    private func dayCell(_ day: String, tasks: [BoardTask]) -> some View {
        let isToday = day == store.today
        let isSelected = day == selected
        let open = tasks.filter { !$0.done }
        let overdue = !open.isEmpty && day < store.today
        let shape = RoundedRectangle(cornerRadius: TK.R.md, style: .continuous)
        return Button {
            Haptics.select()
            tkWithAnimation(TK.Motion.fast) { selected = day }
        } label: {
            VStack(spacing: 4) {
                Text(String(Int(day.suffix(2)) ?? 0))
                    .font(TK.Font.of(13, isToday || isSelected ? .medium : .regular, .subheadline).monospacedDigit())
                    .foregroundStyle(isSelected ? TK.onAccent : isToday ? TK.ink : TK.ink2)
                    .frame(width: 32, height: 32)
                    .background(isSelected ? TK.accent : isToday ? TK.accentSubtle : .clear, in: shape)
                    .overlay(shape.strokeBorder(isToday && !isSelected ? TK.ink : .clear))
                HStack(spacing: 3) {
                    ForEach(0..<min(tasks.count, 3), id: \.self) { i in
                        Circle()
                            .fill(overdue ? TK.danger : tasks[i].done ? TK.disabled : TK.highlight)
                            .frame(width: 5, height: 5)
                    }
                }
                .frame(height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(DueText.label(day, today: store.today)), \(tasks.count) task\(tasks.count == 1 ? "" : "s")")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private func agenda(_ tasks: [BoardTask]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                TKSectionTitle(text: DueText.date(selected)?.formatted(.dateTime.weekday(.wide).month(.wide).day()) ?? selected)
                Spacer()
                TKButton("Add", icon: "plus", variant: .subtle, size: .sm) { addingFor = selected }
                    .disabled(store.lists.isEmpty)
            }
            if tasks.isEmpty {
                Text("Nothing due this day.")
                    .font(TK.Font.bodySm)
                    .foregroundStyle(TK.ink3)
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                    .tkCard(padding: 0)
            } else {
                taskPanel(tasks.sorted { ($0.dueTime ?? "99") < ($1.dueTime ?? "99") })
            }
        }
    }

    @ViewBuilder
    private var undated: some View {
        let tasks = store.visibleTasks.filter { $0.dueDate == nil && !$0.done }
        if !tasks.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Button {
                    Haptics.select()
                    tkWithAnimation(TK.Motion.normal) { showUndated.toggle() }
                } label: {
                    HStack(spacing: 8) {
                        TKIcon("chevron-right", size: 14).rotationEffect(.degrees(showUndated ? 90 : 0)).foregroundStyle(TK.ink3)
                        Text("No due date").font(TK.Font.label).foregroundStyle(TK.ink2)
                        Text("\(tasks.count)").font(TK.Font.labelSm).monospacedDigit().foregroundStyle(TK.ink3)
                        Spacer()
                    }
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if showUndated { taskPanel(tasks) }
            }
        }
    }

    /// Tasks as list rows on one white panel.
    private func taskPanel(_ tasks: [BoardTask]) -> some View {
        VStack(spacing: 0) {
            ForEach(tasks) { task in
                NavigationLink(value: Route.task(task.key.isEmpty ? task.id : task.key)) {
                    BoardListRow(task: task, store: store)
                }
                .buttonStyle(TKRowPressStyle(radius: 0))
                .boardTaskMenu(task, store: store)
                if task.id != tasks.last?.id { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
            }
        }
        .tkCard(padding: 0)
        .clipShape(RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
    }

    private func shift(_ months: Int) {
        Haptics.select()
        tkWithAnimation(TK.Motion.normal) { month = Self.cal.date(byAdding: .month, value: months, to: month) ?? month }
    }

    /// The month's days, padded with nils so the 1st falls on its weekday.
    private func monthDays() -> [String?] {
        let cal = Self.cal
        guard let range = cal.range(of: .day, in: .month, for: month) else { return [] }
        let weekday = cal.component(.weekday, from: month)
        let lead = (weekday - cal.firstWeekday + 7) % 7
        var out: [String?] = Array(repeating: nil, count: lead)
        for d in range {
            if let date = cal.date(byAdding: .day, value: d - 1, to: month) { out.append(DueText.string(date)) }
        }
        return out
    }

    private static func weekdaySymbols() -> [String] {
        let s = Calendar.current.veryShortStandaloneWeekdaySymbols
        let first = cal.firstWeekday - 1
        return Array(s[first...] + s[..<first])
    }
}
