import SwiftUI
import TaskeniKit

/// Timeline view: each dated task as a bar from its start to its due date (one day when it has
/// only one of them), coloured by list. Names stay put on the left while the days scroll sideways;
/// a line marks today, where the view opens. Tasks with no dates are counted at the end.
struct BoardTimelineView: View {
    let store: BoardStore
    @Environment(\.horizontalSizeClass) private var hSize

    // Rows, day columns and the header grow with the text size, so a task's two lines and the
    // day numbers fit at the largest sizes (fixed, they overlapped).
    @ScaledMetric(relativeTo: .body) private var dayWidth: CGFloat = 34
    @ScaledMetric(relativeTo: .body) private var rowHeight: CGFloat = 46
    @ScaledMetric(relativeTo: .body) private var headerHeight: CGFloat = 50
    /// The day number's box grows with its own (footnote) text, so two digits always fit: at a
    /// fixed 24pt they shortened to "…" at the accessibility sizes.
    @ScaledMetric(relativeTo: .footnote) private var dayChip: CGFloat = 24
    /// The rows and days on screen, give or take a block (see `BoardRowWindow`). Only the bars and
    /// the grid read it, so a step of the scroll redraws them and not the names or the header.
    @State private var window = BoardScrollWindow()
    /// The days scroll sideways; the view opens with today near the leading edge.
    @State private var dayScroll = ScrollPosition(edge: .leading)

    var body: some View {
        let timeline = store.timeline()
        let today = timeline.today
        let firstDay = timeline.firstDay
        let dayCount = timeline.dayCount
        let rows = timeline.rows
        let undatedCount = timeline.undatedCount
        let labelWidth: CGFloat = hSize == .regular ? 240 : 172
        // Both sides' heights are set, not left to the layout: a lazy stack only estimates the rows
        // it hasn't built (from the taller header row too), and a taller names column stretched the
        // sideways side, whose header, centred in the extra height, pushed the bars down.
        let contentHeight = headerHeight + 8 + CGFloat(rows.count) * rowHeight

        if rows.isEmpty {
            EmptyState(icon: "chart-column", title: "Nothing on the timeline yet",
                       message: "Give tasks a start or due date and they show up here as bars.", actionTitle: nil, action: nil)
        } else {
            ScrollView(.vertical) {
                HStack(alignment: .top, spacing: 0) {
                    // Task names, fixed on the left, built as they scroll into view.
                    LazyVStack(alignment: .leading, spacing: 0) {
                        Text("\(rows.count) task\(rows.count == 1 ? "" : "s")")
                            .font(TK.Font.label)
                            .foregroundStyle(TK.ink2)
                            .frame(height: headerHeight, alignment: .bottomLeading)
                            .padding(.bottom, 8)
                        ForEach(rows) { row in
                            NavigationLink(value: Route.task(row.task.key.isEmpty ? row.task.id : row.task.key)) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(row.task.title)
                                        .font(TK.Font.taskTitleSmMedium)
                                        .foregroundStyle(row.task.done ? TK.ink3 : TK.ink)
                                        .strikethrough(row.task.done, color: TK.ink3)
                                        .lineLimit(1)
                                    Text(store.listName(row.task.listId))
                                        .font(TK.Font.meta)
                                        .foregroundStyle(TK.ink3)
                                        .lineLimit(1)
                                }
                                .frame(width: labelWidth - 12, height: rowHeight, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .boardTaskMenu(row.task, store: store)
                        }
                    }
                    .padding(.leading, 16)
                    .frame(width: labelWidth + 4, height: contentHeight, alignment: .topLeading)
                    .background(TK.surface)
                    .overlay(alignment: .trailing) { Rectangle().fill(TK.borderSubtle).frame(width: 1) }
                    .zIndex(1)

                    // The header and the bars scroll sideways together, in one scroll view.
                    ScrollView(.horizontal) {
                        VStack(alignment: .leading, spacing: 0) {
                            header(firstDay: firstDay, dayCount: dayCount, today: today)
                            BoardTimelineBars(timeline: timeline, store: store, window: window, dayWidth: dayWidth, rowHeight: rowHeight)
                        }
                        .padding(.trailing, 16)
                    }
                    .scrollIndicators(.hidden)
                    .frame(height: contentHeight, alignment: .top)
                    .scrollPosition($dayScroll)
                    .onScrollGeometryChange(for: Range<Int>?.self) { geo in
                        BoardRowWindow.days(in: geo.visibleRect, dayWidth: dayWidth)
                    } action: { _, days in if let days { window.days = days } }
                    .onAppear {
                        if let t = DueText.days(from: firstDay, to: DueText.add(-2, to: today)) { dayScroll.scrollTo(x: CGFloat(max(0, t)) * dayWidth) }
                    }
                }
                .padding(.bottom, 8)
                .clipShape(RoundedRectangle(cornerRadius: TK.R.xxl, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: TK.R.xxl, style: .continuous).strokeBorder(TK.borderSubtle) }
                .tkShadow(.xs, fill: TK.surface, radius: TK.R.xxl)
                .padding(.horizontal, hSize == .regular ? 32 : TK.pagePad)
                .padding(.top, 4)
                if undatedCount > 0 {
                    Text("\(undatedCount) task\(undatedCount == 1 ? " has" : "s have") no dates, so \(undatedCount == 1 ? "it isn't" : "they aren't") shown.")
                        .font(TK.Font.meta)
                        .foregroundStyle(TK.ink3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, hSize == .regular ? 32 : TK.pagePad)
                        .padding(.vertical, 12)
                }
                Color.clear.frame(height: 100)
            }
            .scrollIndicators(.hidden)
            // The rows start under the panel's 4pt top inset and the header (with its 8pt foot).
            .onScrollGeometryChange(for: Range<Int>.self) { geo in
                BoardRowWindow.rows(in: geo.visibleRect, rowsTop: 4 + headerHeight + 8, rowHeight: rowHeight)
            } action: { _, rows in window.rows = rows }
        }
    }

    private func header(firstDay: String, dayCount: Int, today: String) -> some View {
        // Up to 400 days: built as they scroll into view.
        LazyHStack(alignment: .top, spacing: 0) {
            ForEach(0..<dayCount, id: \.self) { i in
                let day = DueText.add(i, to: firstDay)
                let date = DueText.date(day) ?? Date()
                let isFirst = day.hasSuffix("-01") || i == 0
                VStack(spacing: 3) {
                    Text(isFirst ? date.formatted(.dateTime.month(.abbreviated).locale(Locale.current)) : " ")
                        .font(TK.Font.labelSm)
                        .foregroundStyle(TK.ink2)
                        .fixedSize()
                        .frame(width: dayWidth, alignment: .leading)
                    Text(String(Int(day.suffix(2)) ?? 0))
                        .font((day == today ? TK.Font.label : TK.Font.meta).monospacedDigit())
                        .foregroundStyle(day == today ? TK.onAccent : TK.ink3)
                        .lineLimit(1)
                        // Last resort only: the box already grows with the text.
                        .minimumScaleFactor(0.75)
                        .frame(width: min(dayChip, dayWidth - 2), height: dayChip)
                        .background { RoundedRectangle(cornerRadius: TK.R.md, style: .continuous).fill(day == today ? TK.accent : .clear) }
                }
                .frame(width: dayWidth, height: headerHeight, alignment: .bottom)
                .padding(.bottom, 8)
            }
        }
        .frame(height: headerHeight + 8, alignment: .top)
    }
}

/// The Timeline's bars laid out from the visible tasks: the first day shown, the number of days and
/// each dated task's start and span. Built once per change of the tasks or the day (`BoardStore.timeline()`).
struct BoardTimeline {
    struct Row: Identifiable, Equatable {
        let task: BoardTask
        let start: Int // days from the first day shown
        let span: Int
        var id: String { task.id }
    }

    let today: String
    let firstDay: String
    let dayCount: Int
    /// Today's column, from the first day shown.
    let todayIndex: Int?
    /// The weekday of the first day shown (1 = Sunday … 7 = Saturday).
    let firstWeekday: Int
    let rows: [Row]
    let undatedCount: Int

    private static let utc: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }()

    init(tasks: [BoardTask], today: String) {
        let dated = tasks.filter { $0.startDate != nil || $0.dueDate != nil }
        let firstDay = DueText.add(-7, to: min(dated.compactMap { $0.startDate ?? $0.dueDate }.min() ?? today, today))
        let lastDay = DueText.add(21, to: max(dated.compactMap { $0.dueDate ?? $0.startDate }.max() ?? today, today))
        // Each date parsed once: a task's offset from the first day, then its span from that.
        let first = DueText.date(firstDay)
        func offset(_ day: String) -> Int? {
            guard let first, let d = DueText.date(day) else { return nil }
            return Int((d.timeIntervalSince(first) / 86_400).rounded())
        }
        self.today = today
        self.firstDay = firstDay
        dayCount = min(max(DueText.days(from: firstDay, to: lastDay) ?? 30, 30), 400)
        todayIndex = offset(today)
        firstWeekday = Self.utc.component(.weekday, from: first ?? Date())
        undatedCount = tasks.count - dated.count
        rows = dated.map { t -> Row in
            let s = t.startDate ?? t.dueDate!
            let e = max(t.dueDate ?? s, s)
            let start = offset(s)
            let end = e == s ? start : offset(e)
            let span = start.flatMap { a in end.map { $0 - a } } ?? 0
            return Row(task: t, start: start ?? 0, span: max(1, span + 1))
        }
        // Open work first, by start; finished tasks after it.
        .sorted { ($0.task.done ? 1 : 0, $0.start, $0.task.order) < ($1.task.done ? 1 : 0, $1.start, $1.task.order) }
    }
}

/// The bars on screen, the grid behind them and the line at today. Inside the sideways scroll
/// view a lazy stack would build every bar (that scroll view is as tall as all of them), so only
/// the rows on screen are built, and the grid is drawn behind just those, for the days on screen.
/// The only views that read the scroll window.
private struct BoardTimelineBars: View {
    let timeline: BoardTimeline
    let store: BoardStore
    let window: BoardScrollWindow
    let dayWidth: CGFloat
    let rowHeight: CGFloat

    var body: some View {
        let rows = timeline.rows
        let shown = window.rows.clamped(to: rows.indices)
        let shownTop = CGFloat(shown.lowerBound) * rowHeight
        // Until the sideways scroll view reports its days: the ones around today, where it opens.
        let days = (window.days
            ?? BoardRowWindow.days(in: CGRect(x: CGFloat(max(0, (timeline.todayIndex ?? 0) - 2)) * dayWidth, y: 0, width: 1_400, height: 1), dayWidth: dayWidth)
            ?? 0..<timeline.dayCount)
            .clamped(to: 0..<timeline.dayCount)
        // On a whole point, so the hairlines land where they did on one canvas of every day.
        let originX = (CGFloat(days.lowerBound) * dayWidth).rounded(.down)
        ZStack(alignment: .topLeading) {
            // Placed with padding rather than an offset, so each one's layout frame is where it's drawn.
            BoardTimelineGrid(days: days, originX: originX, rows: shown.count, firstWeekday: timeline.firstWeekday, dayWidth: dayWidth, rowHeight: rowHeight)
                .padding(.leading, originX)
                .padding(.top, shownTop)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(rows[shown]) { row in BoardTimelineBar(row: row, store: store, dayWidth: dayWidth, rowHeight: rowHeight) }
            }
            .padding(.top, shownTop)
            if let t = timeline.todayIndex {
                Rectangle()
                    .fill(TK.highlight)
                    .frame(width: 2, height: CGFloat(rows.count) * rowHeight)
                    .offset(x: CGFloat(t) * dayWidth + dayWidth / 2 - 1)
                    .accessibilityHidden(true)
            }
        }
        .frame(width: CGFloat(timeline.dayCount) * dayWidth, height: CGFloat(rows.count) * rowHeight, alignment: .topLeading)
        // The whole area takes touches, as the grid's canvas did, so a sideways swipe can start
        // on an empty day (the grid's shapes only cover their lines).
        .contentShape(Rectangle())
    }
}

/// Weekend shading and day lines behind `rows` bars (the ones on screen), for `days` only. Drawn
/// from `originX`, the leading edge of the first of `days`. Filled shapes, not a `Canvas`: a
/// canvas draws into a layer of its own, which stopped drawing partway down once the rows on
/// screen were far down a long board.
private struct BoardTimelineGrid: View {
    let days: Range<Int>
    let originX: CGFloat
    let rows: Int
    let firstWeekday: Int
    let dayWidth: CGFloat
    let rowHeight: CGFloat

    var body: some View {
        let lines = Lines(days: days, originX: originX, rows: rows, firstWeekday: firstWeekday, dayWidth: dayWidth, rowHeight: rowHeight, weekends: false)
        var weekends = lines
        weekends.weekends = true
        return ZStack(alignment: .topLeading) {
            weekends.fill(TK.subtle)
            lines.fill(TK.borderSubtle)
        }
        .frame(width: max(0, CGFloat(days.upperBound) * dayWidth - originX), height: CGFloat(rows) * rowHeight)
        .accessibilityHidden(true)
    }

    /// The weekend days' columns, or the hairlines: one down each day's leading edge and one
    /// across each row's top and the last row's foot.
    struct Lines: Shape {
        let days: Range<Int>
        let originX: CGFloat
        let rows: Int
        let firstWeekday: Int
        let dayWidth: CGFloat
        let rowHeight: CGFloat
        var weekends: Bool

        func path(in rect: CGRect) -> Path {
            var p = Path()
            for i in days {
                let x = CGFloat(i) * dayWidth - originX
                if weekends {
                    let wd = (firstWeekday - 1 + i) % 7 + 1
                    if wd == 1 || wd == 7 { p.addRect(CGRect(x: x, y: 0, width: dayWidth, height: rect.height)) }
                } else {
                    p.addRect(CGRect(x: x, y: 0, width: 0.5, height: rect.height))
                }
            }
            if !weekends {
                for r in 0...rows { p.addRect(CGRect(x: 0, y: CGFloat(r) * rowHeight, width: rect.width, height: 0.5)) }
            }
            return p
        }
    }
}

/// One task's bar, from its start to its due date.
private struct BoardTimelineBar: View {
    let row: BoardTimeline.Row
    let store: BoardStore
    let dayWidth: CGFloat
    let rowHeight: CGFloat

    var body: some View {
        let index = store.lists.firstIndex { $0.id == row.task.listId } ?? 0
        let palette = BoardStyle.palette
        let fill = Color(platform: PlatformColor(hex: UInt32(palette[(index * 5 + 2) % palette.count].hex.dropFirst(), radix: 16) ?? 0xC1D9FF))
        let width = CGFloat(row.span) * dayWidth - 6
        NavigationLink(value: Route.task(row.task.key.isEmpty ? row.task.id : row.task.key)) {
            // A one-day bar is too narrow for any of the title: it showed a lone "…". The title
            // stays in the list on the left (and in VoiceOver), so short bars are plain.
            Text(width >= 64 ? row.task.title : "")
                .font(TK.Font.label)
                .foregroundStyle(TK.inkFixed)
                .strikethrough(row.task.done)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .frame(width: width, height: 30, alignment: .leading)
                .background(fill.opacity(row.task.done ? 0.45 : 1), in: RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous).strokeBorder(TK.inkFixed.opacity(0.1)) }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .offset(x: CGFloat(row.start) * dayWidth + 3)
        .frame(height: rowHeight, alignment: .leading)
        .boardTaskMenu(row.task, store: store)
        .accessibilityLabel("\(row.task.title), \(row.span) day\(row.span == 1 ? "" : "s")")
    }
}
