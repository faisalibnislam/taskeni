import SwiftUI
import TaskeniKit

/// The Calendar view: a month with each day's tasks as dots (red when a past day still has open
/// work), the chosen day's tasks below it, then the open tasks with no due date. Swipe the month
/// or use the arrows; Today comes back to this month.
struct BoardCalendarView: View {
    let store: BoardStore
    @State private var month: Date
    @State private var selected: String
    @State private var showUndated = true
    @State private var adding = false
    @State private var newTitle = ""
    /// Which way the month last changed (1 later, -1 earlier): the grid pushes in from that side.
    @State private var direction = 1
    @Environment(\.dynamicTypeSize) private var typeSize

    init(store: BoardStore) {
        self.store = store
        let today = store.today
        _selected = State(initialValue: today)
        _month = State(initialValue: BoardMonth.start(of: today))
    }

    var body: some View {
        let byDay = Dictionary(grouping: store.visibleTasks.filter { $0.dueDate != nil }, by: { $0.dueDate! })
        let dayTasks = (byDay[selected] ?? []).sorted { ($0.dueTime ?? "99", $0.order) < ($1.dueTime ?? "99", $1.order) }
        let undated = store.visibleTasks.filter { $0.dueDate == nil && !$0.done }
        List {
            Section {
                BoardMonthGrid(month: month, direction: direction, selected: $selected, today: store.today, byDay: byDay, shift: shift)
                    .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
                    .cellBackground()
            } header: {
                monthHeader
            }
            Section {
                if dayTasks.isEmpty {
                    Text("Nothing due this day.").foregroundStyle(Palette.tertiary).cellBackground()
                }
                ForEach(dayTasks) { BoardListRow(task: $0, store: store, showsList: true) }
            } header: {
                let dayHeader = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout())
                dayHeader {
                    Text(BoardMonth.dayTitle(selected)).font(.headline).foregroundStyle(Palette.ink)
                    if !typeSize.isAccessibilitySize { Spacer() }
                    Button {
                        newTitle = ""
                        adding = true
                    } label: {
                        Label("Add", lucide: "plus").font(.subheadline.weight(.medium))
                    }
                    .disabled(store.lists.isEmpty)
                    .frame(minHeight: Metrics.touch)
                    .accessibilityLabel(String(localized: "Add a task due \(BoardMonth.dayTitle(selected))"))
                    .accessibilityIdentifier("board.calendar.add")
                }
                .textCase(nil)
            }
            if !undated.isEmpty {
                Section {
                    if showUndated {
                        ForEach(undated) { BoardListRow(task: $0, store: store, showsList: true) }
                    }
                } header: {
                    Button {
                        Motion.perform { showUndated.toggle() }
                    } label: {
                        HStack {
                            Text("No Due Date").font(.headline).foregroundStyle(Palette.ink)
                            Text("\(undated.count)").monospacedDigit().foregroundStyle(Palette.secondary)
                            Spacer()
                            Image(lucide: "chevron-down", size: 18)
                                .foregroundStyle(Palette.secondary)
                                .rotationEffect(.degrees(showUndated ? 0 : -90))
                        }
                        .frame(minHeight: Metrics.touch)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .textCase(nil)
                    .accessibilityValue(showUndated ? String(localized: "Expanded") : String(localized: "Collapsed"))
                    .accessibilityAddTraits(.isHeader)
                }
            }
        }
        .listStyle(.insetGrouped)
        .groupedPage()
        .refreshable { await store.load(quietly: true) }
        .alert(String(localized: "New Task on \(BoardMonth.dayTitle(selected))"), isPresented: $adding) {
            TextField("Task name", text: $newTitle)
            Button("Cancel", role: .cancel) {}
            Button("Add Task") {
                if let list = store.lists.first { store.addTask(newTitle, list: list.id, due: selected) }
            }
        } message: {
            if let list = store.lists.first { Text("It goes in \(list.name).") }
        }
    }

    private var monthHeader: some View {
        let isCurrent = BoardMonth.start(of: store.today) == month
        let title = Text(BoardMonth.title(month))
            .font(.title3.weight(.semibold))
            .foregroundStyle(Palette.ink)
            .contentTransition(.numericText())
            .accessibilityAddTraits(.isHeader)
        // At accessibility sizes the month gets its own line above the buttons.
        return VStack(alignment: .leading, spacing: 4) {
            if typeSize.isAccessibilitySize { title }
            monthButtons(isCurrent: isCurrent, title: typeSize.isAccessibilitySize ? nil : title)
        }
        .textCase(nil)
    }

    private func monthButtons(isCurrent: Bool, title: (some View)?) -> some View {
        HStack(spacing: 4) {
            if let title { title }
            Spacer(minLength: 8)
            if !isCurrent {
                Button("Today") {
                    let current = BoardMonth.start(of: store.today)
                    direction = current > month ? 1 : -1
                    Motion.perform(Motion.move) {
                        month = current
                        selected = store.today
                    }
                }
                .font(.subheadline.weight(.medium))
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
            }
            Button { shift(-1) } label: {
                Image(lucide: "chevron-left", size: 20).frame(width: Metrics.touch, height: Metrics.touch).contentShape(Rectangle())
                    .contentShape(.hoverEffect, Circle())
                    .hoverEffect(.highlight)
            }
            .accessibilityLabel("Previous Month")
            Button { shift(1) } label: {
                Image(lucide: "chevron-right", size: 20).frame(width: Metrics.touch, height: Metrics.touch).contentShape(Rectangle())
                    .contentShape(.hoverEffect, Circle())
                    .hoverEffect(.highlight)
            }
            .accessibilityLabel("Next Month")
        }
        .buttonStyle(.plain)
        .foregroundStyle(Palette.ink)
    }

    private func shift(_ by: Int) {
        Haptics.select()
        direction = by
        Motion.perform(Motion.move) {
            month = BoardMonth.add(by, to: month)
            // Keep a day of the new month selected: today when it's this month, else the 1st.
            selected = BoardMonth.start(of: store.today) == month ? store.today : DueText.string(month)
        }
    }
}

/// The month grid: weekday initials, then the days.
private struct BoardMonthGrid: View {
    let month: Date
    let direction: Int
    @Binding var selected: String
    let today: String
    let byDay: [String: [BoardTask]]
    let shift: (Int) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)
        VStack(spacing: 6) {
            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(Array(BoardMonth.weekdaySymbols().enumerated()), id: \.offset) { _, symbol in
                    Text(symbol)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Palette.tertiary)
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                }
            }
            // A new month pushes in from the side it came from (a cross-fade with Reduce Motion);
            // the ZStack lets the old and new month overlap while they pass.
            ZStack(alignment: .top) {
                LazyVGrid(columns: columns, spacing: 2) {
                    ForEach(BoardMonth.cells(month)) { cell in
                        if let day = cell.day {
                            BoardDayCell(day: day, today: today, selected: day == selected, tasks: byDay[day] ?? []) {
                                Haptics.select()
                                Motion.perform(Motion.snappy) { selected = day }
                            }
                        } else {
                            Color.clear.frame(minHeight: 48).accessibilityHidden(true)
                        }
                    }
                }
                .id(month)
                .transition(reduce ? .opacity : .push(from: direction > 0 ? .trailing : .leading))
            }
            .clipped()
        }
        // A month has to fit seven columns: the grid stops growing at the first accessibility
        // size (VoiceOver reads each day in full).
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .simultaneousGesture(
            DragGesture(minimumDistance: 30).onEnded { value in
                let dx = value.translation.width
                guard abs(dx) > 40, abs(dx) > abs(value.translation.height) else { return }
                // Leading-to-trailing goes back in time (mirrored in right-to-left layouts).
                shift(dx > 0 ? -1 : 1)
            }
        )
    }
}

private struct BoardDayCell: View {
    let day: String
    let today: String
    let selected: Bool
    let tasks: [BoardTask]
    let action: () -> Void
    @ScaledMetric(relativeTo: .body) private var circle: CGFloat = 34

    var body: some View {
        let isToday = day == today
        let overdue = day < today && tasks.contains { !$0.done }
        let number = DueText.date(day).map { BoardMonth.cal.component(.day, from: $0) } ?? 0
        Button(action: action) {
            VStack(spacing: 3) {
                Text("\(number)")
                    .font(.body.weight(isToday || selected ? .semibold : .regular))
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .foregroundStyle(selected ? Palette.onAccent : Palette.ink)
                    .frame(width: min(circle, 46), height: min(circle, 46))
                    .background {
                        if selected {
                            Circle().fill(Palette.accent)
                        } else if isToday {
                            Circle().strokeBorder(Palette.highlight, lineWidth: 2)
                        }
                    }
                HStack(spacing: 3) {
                    ForEach(tasks.prefix(3)) { t in
                        Circle()
                            .fill(overdue && !t.done ? Palette.danger : (t.done ? Palette.tertiary.opacity(0.5) : Palette.secondary))
                            .frame(width: 5, height: 5)
                    }
                }
                .frame(height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityText(overdue: overdue, isToday: isToday))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("board.calendar.day.\(day)")
    }

    private func accessibilityText(overdue: Bool, isToday: Bool) -> String {
        var parts = [BoardMonth.dayTitle(day)]
        if isToday { parts.append(String(localized: "Today")) }
        if !tasks.isEmpty { parts.append(tasks.count == 1 ? String(localized: "1 task") : String(localized: "\(tasks.count) tasks")) }
        if overdue { parts.append(String(localized: "overdue")) }
        return parts.joined(separator: ", ")
    }
}

/// Month arithmetic on calendar days ("yyyy-MM-dd", UTC midnight, as `DueText` reads them), with
/// the device's first weekday.
enum BoardMonth {
    static let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        c.firstWeekday = Calendar.current.firstWeekday
        c.locale = Locale.current
        return c
    }()

    static func start(of day: String) -> Date {
        let d = DueText.date(day) ?? .now
        return cal.date(from: cal.dateComponents([.year, .month], from: d)) ?? d
    }

    static func add(_ months: Int, to month: Date) -> Date {
        cal.date(byAdding: .month, value: months, to: month) ?? month
    }

    /// The month's days, with nils first so the 1st lands under its weekday.
    static func days(_ month: Date) -> [String?] {
        let count = cal.range(of: .day, in: .month, for: month)?.count ?? 30
        let weekday = cal.component(.weekday, from: month)
        let lead = (weekday - cal.firstWeekday + 7) % 7
        let days: [String?] = (0..<count).map { i in cal.date(byAdding: .day, value: i, to: month).map(DueText.string) }
        return Array(repeating: nil, count: lead) + days
    }

    struct Cell: Identifiable {
        let id: String
        let day: String?
    }

    /// `days` with stable ids (the day, or its padding slot).
    static func cells(_ month: Date) -> [Cell] {
        days(month).enumerated().map { i, d in Cell(id: d ?? "pad-\(i)", day: d) }
    }

    static func weekdaySymbols() -> [String] {
        let symbols = cal.veryShortStandaloneWeekdaySymbols
        let first = cal.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    private static let utc = TimeZone(identifier: "UTC")!

    static func title(_ month: Date) -> String {
        month.formatted(Date.FormatStyle(timeZone: utc).month(.wide).year())
    }

    /// "Tuesday, November 4".
    static func dayTitle(_ day: String) -> String {
        guard let d = DueText.date(day) else { return day }
        return d.formatted(Date.FormatStyle(timeZone: utc).weekday(.wide).month(.wide).day())
    }
}
