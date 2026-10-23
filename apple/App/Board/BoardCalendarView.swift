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
            .padding(.horizontal, hSize == .regular ? 32 : 16)
            .padding(.vertical, hSize == .regular ? 4 : 16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .alert("New task on \(DueText.label(addingFor ?? selected, today: store.today))", isPresented: Binding(get: { addingFor != nil }, set: { if !$0 { addingFor = nil } })) {
            TextField("Task title", text: $newTitle)
            Button("Cancel", role: .cancel) { newTitle = "" }
            Button("Add") {
                if let day = addingFor, let first = store.lists.first { store.addTask(newTitle, list: first.id, due: day) }
                newTitle = ""
            }
        }
    }

    private var monthHeader: some View {
        HStack {
            Text(month.formatted(.dateTime.month(.wide).year().locale(Locale.current)))
                .font(.geist(.title3).weight(.semibold))
                .foregroundStyle(Theme.ink)
                .contentTransition(.numericText())
            Spacer()
            Button("Today") {
                withAnimation(.snappy) {
                    month = Self.startOfMonth(DueText.date(store.today) ?? Date())
                    selected = store.today
                }
            }
            .font(.geist(.subheadline).weight(.medium))
            .buttonStyle(.bordered)
            .tint(Theme.ink2)
            Button { shift(-1) } label: { Image(systemName: "chevron.left").frame(width: 36, height: 36) }
                .accessibilityLabel("Previous month")
            Button { shift(1) } label: { Image(systemName: "chevron.right").frame(width: 36, height: 36) }
                .accessibilityLabel("Next month")
        }
        .foregroundStyle(Theme.ink)
    }

    private func grid(_ byDay: [String: [BoardTask]]) -> some View {
        let days = monthDays()
        let symbols = Self.weekdaySymbols()
        return VStack(spacing: 6) {
            HStack(spacing: 0) {
                ForEach(Array(symbols.enumerated()), id: \.offset) { _, s in
                    Text(s).font(.geist(.caption).weight(.semibold)).foregroundStyle(Theme.ink3).frame(maxWidth: .infinity)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 4) {
                ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                    if let day { dayCell(day, tasks: byDay[day] ?? []) } else { Color.clear.frame(height: 50) }
                }
            }
        }
        .padding(10)
        .card()
    }

    private func dayCell(_ day: String, tasks: [BoardTask]) -> some View {
        let isToday = day == store.today
        let isSelected = day == selected
        let open = tasks.filter { !$0.done }
        let overdue = !open.isEmpty && day < store.today
        return Button {
            Haptics.select()
            withAnimation(.snappy) { selected = day }
        } label: {
            VStack(spacing: 4) {
                Text(String(Int(day.suffix(2)) ?? 0))
                    .font(.geist(.subheadline).weight(isToday || isSelected ? .semibold : .regular).monospacedDigit())
                    .foregroundStyle(isSelected ? Theme.onAction : isToday ? Theme.ink : Theme.ink2)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(isSelected ? Theme.action : .clear))
                    .overlay(Circle().strokeBorder(isToday && !isSelected ? Theme.ink : .clear, lineWidth: 1.5))
                HStack(spacing: 3) {
                    ForEach(0..<min(tasks.count, 3), id: \.self) { i in
                        Circle()
                            .fill(overdue ? Theme.danger : tasks[i].done ? Theme.ink3.opacity(0.5) : Theme.yellow)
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
                Text(DueText.date(selected)?.formatted(.dateTime.weekday(.wide).month(.wide).day()) ?? selected)
                    .font(.geist(.headline))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Button {
                    addingFor = selected
                } label: { Label("Add", systemImage: "plus").font(.geist(.subheadline).weight(.medium)) }
                    .foregroundStyle(Theme.ink2)
                    .disabled(store.lists.isEmpty)
            }
            if tasks.isEmpty {
                Text("Nothing due this day.")
                    .font(.geist(.subheadline))
                    .foregroundStyle(Theme.ink3)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .card()
            } else {
                VStack(spacing: 8) {
                    ForEach(tasks.sorted { ($0.dueTime ?? "99") < ($1.dueTime ?? "99") }) { task in
                        NavigationLink(value: Route.task(task.key.isEmpty ? task.id : task.key)) {
                            BoardListRow(task: task, store: store)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .card()
                        }
                        .buttonStyle(.plain)
                        .contextMenu { BoardTaskMenu(task: task, store: store) }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var undated: some View {
        let tasks = store.visibleTasks.filter { $0.dueDate == nil && !$0.done }
        if !tasks.isEmpty {
            DisclosureGroup(isExpanded: $showUndated) {
                VStack(spacing: 8) {
                    ForEach(tasks) { task in
                        NavigationLink(value: Route.task(task.key.isEmpty ? task.id : task.key)) {
                            BoardListRow(task: task, store: store)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .card()
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 8)
            } label: {
                Text("No due date · \(tasks.count)").font(.geist(.subheadline).weight(.semibold)).foregroundStyle(Theme.ink2)
            }
            .tint(Theme.ink2)
        }
    }

    private func shift(_ months: Int) {
        Haptics.select()
        withAnimation(.snappy) { month = Self.cal.date(byAdding: .month, value: months, to: month) ?? month }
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
