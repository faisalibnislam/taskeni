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
    /// The rows on screen, give or take a block (see `BoardRowWindow`).
    @State private var window = BoardRowWindow.initial
    /// The days scroll sideways; the view opens with today near the leading edge.
    @State private var dayScroll = ScrollPosition(edge: .leading)

    private struct Row: Identifiable {
        let task: BoardTask
        let start: Int // days from the first day shown
        let span: Int
        var id: String { task.id }
    }

    var body: some View {
        let today = store.today
        let dated = store.visibleTasks.filter { $0.startDate != nil || $0.dueDate != nil }
        let undatedCount = store.visibleTasks.count - dated.count
        let firstDay = DueText.add(-7, to: min(dated.compactMap { $0.startDate ?? $0.dueDate }.min() ?? today, today))
        let lastDay = DueText.add(21, to: max(dated.compactMap { $0.dueDate ?? $0.startDate }.max() ?? today, today))
        let dayCount = min(max(DueText.days(from: firstDay, to: lastDay) ?? 30, 30), 400)
        let rows = dated.map { t -> Row in
            let s = t.startDate ?? t.dueDate!
            let e = max(t.dueDate ?? s, s)
            return Row(task: t, start: DueText.days(from: firstDay, to: s) ?? 0, span: max(1, (DueText.days(from: s, to: e) ?? 0) + 1))
        }
        // Open work first, by start; finished tasks after it.
        .sorted { ($0.task.done ? 1 : 0, $0.start, $0.task.order) < ($1.task.done ? 1 : 0, $1.start, $1.task.order) }
        let labelWidth: CGFloat = hSize == .regular ? 240 : 172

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
                    .frame(width: labelWidth + 4, alignment: .leading)
                    .background(TK.surface)
                    .overlay(alignment: .trailing) { Rectangle().fill(TK.borderSubtle).frame(width: 1) }
                    .zIndex(1)

                    // The header and the bars scroll sideways together, in one scroll view.
                    ScrollView(.horizontal) {
                        VStack(alignment: .leading, spacing: 0) {
                            header(firstDay: firstDay, dayCount: dayCount, today: today)
                            // Inside the sideways scroll view a lazy stack would build every bar
                            // (that scroll view is as tall as all of them), so only the rows on
                            // screen are built, and the grid is drawn behind just those.
                            let shown = window.clamped(to: rows.indices)
                            let shownTop = CGFloat(shown.lowerBound) * rowHeight
                            ZStack(alignment: .topLeading) {
                                grid(firstDay: firstDay, dayCount: dayCount, rows: shown.count)
                                    .offset(y: shownTop)
                                VStack(alignment: .leading, spacing: 0) {
                                    ForEach(rows[shown]) { row in bar(row) }
                                }
                                .offset(y: shownTop)
                                if let t = DueText.days(from: firstDay, to: today) {
                                    Rectangle()
                                        .fill(TK.highlight)
                                        .frame(width: 2, height: CGFloat(rows.count) * rowHeight)
                                        .offset(x: CGFloat(t) * dayWidth + dayWidth / 2 - 1)
                                        .accessibilityHidden(true)
                                }
                            }
                            .frame(width: CGFloat(dayCount) * dayWidth, height: CGFloat(rows.count) * rowHeight, alignment: .topLeading)
                        }
                        .padding(.trailing, 16)
                    }
                    .scrollIndicators(.hidden)
                    .scrollPosition($dayScroll)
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
            } action: { _, rows in window = rows }
        }
    }

    private func header(firstDay: String, dayCount: Int, today: String) -> some View {
        // Up to 400 days: built as they scroll into view.
        LazyHStack(spacing: 0) {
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
    }

    /// Weekend shading and day lines behind `rows` bars (the ones on screen).
    private func grid(firstDay: String, dayCount: Int, rows: Int) -> some View {
        let height = CGFloat(rows) * rowHeight
        let start = DueText.date(firstDay) ?? Date()
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let weekend = TK.subtle
        let line = TK.borderSubtle
        return Canvas { ctx, size in
            for i in 0..<dayCount {
                let x = CGFloat(i) * dayWidth
                let wd = cal.component(.weekday, from: start.addingTimeInterval(Double(i) * 86_400))
                if wd == 1 || wd == 7 { ctx.fill(Path(CGRect(x: x, y: 0, width: dayWidth, height: size.height)), with: .color(weekend)) }
                ctx.fill(Path(CGRect(x: x, y: 0, width: 0.5, height: size.height)), with: .color(line))
            }
            for r in 0...rows {
                ctx.fill(Path(CGRect(x: 0, y: CGFloat(r) * rowHeight, width: size.width, height: 0.5)), with: .color(line))
            }
        }
        .frame(width: CGFloat(dayCount) * dayWidth, height: height)
        .accessibilityHidden(true)
    }

    private func bar(_ row: Row) -> some View {
        let index = store.lists.firstIndex { $0.id == row.task.listId } ?? 0
        let palette = BoardStyle.palette
        let fill = Color(platform: PlatformColor(hex: UInt32(palette[(index * 5 + 2) % palette.count].hex.dropFirst(), radix: 16) ?? 0xC1D9FF))
        let width = CGFloat(row.span) * dayWidth - 6
        return NavigationLink(value: Route.task(row.task.key.isEmpty ? row.task.id : row.task.key)) {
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
