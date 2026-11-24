import SwiftUI
import TaskeniKit

/// The Timeline view: dated tasks as bars from start to due across a row of days. Drawing is
/// windowed both ways: rows come from a lazy stack, and the day header, weekend shading and day
/// lines are drawn only for the days in view. The task names stay pinned on the leading side.
///
/// Scrolling only re-draws when the first day in view changes (not per pixel, and never for
/// vertical scrolling), and then only the header and the grid: the rows are their own view.
struct BoardTimelineMode: View {
    let model: BoardModel
    @State private var firstDay = 0
    @State private var viewportWidth: CGFloat = 0
    @State private var position = ScrollPosition()
    @State private var opened = false
    @ScaledMetric(relativeTo: .body) private var dayWidth: CGFloat = 32
    @ScaledMetric(relativeTo: .body) private var rowHeight: CGFloat = 34
    @ScaledMetric(relativeTo: .body) private var headerHeight: CGFloat = 44
    @ScaledMetric(relativeTo: .body) private var nameWidth: CGFloat = 240

    var body: some View {
        let tl = model.timeline()
        if tl.rows.isEmpty {
            EmptyState("Nothing on the Timeline Yet", icon: "chart-column", message: "Give tasks a start or due date and they show up here as bars.")
        } else {
            let width = nameWidth + CGFloat(tl.dayCount) * dayWidth
            let visible = visibleDays(tl)
            let metrics = TimelineMetrics(dayWidth: dayWidth, rowHeight: rowHeight, headerHeight: headerHeight, nameWidth: nameWidth, width: width)
            VStack(spacing: 0) {
                ScrollView([.horizontal, .vertical]) {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                        Section {
                            TimelineRows(model: model, rows: tl.rows, listIndex: model.listIndex, metrics: metrics)
                                .equatable()
                        } header: {
                            TimelineHeader(tl: tl, visible: visible, metrics: metrics)
                        }
                    }
                    .frame(width: width, alignment: .leading)
                    .background(alignment: .topLeading) { TimelineGrid(tl: tl, visible: visible, metrics: metrics) }
                }
                .scrollPosition($position)
                .onScrollGeometryChange(for: Int.self) { Int(max(0, $0.visibleRect.minX) / dayWidth) } action: { _, day in
                    firstDay = day
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { viewportWidth = $0 }
                .onAppear {
                    guard !opened, let today = tl.todayIndex else { return }
                    opened = true
                    let x = max(0, CGFloat(today - 2) * dayWidth)
                    position.scrollTo(x: x)
                    firstDay = max(0, today - 2)
                }
                if tl.undatedCount > 0 {
                    Text(tl.undatedCount == 1 ? "1 task has no dates, so it isn't shown." : "\(tl.undatedCount) tasks have no dates, so they aren't shown.")
                        .font(.subheadline)
                        .foregroundStyle(Palette.tertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Metrics.pageMargin)
                        .padding(.vertical, 6)
                }
            }
        }
    }

    /// The days in view, with a few either side.
    private func visibleDays(_ tl: BoardTimeline) -> Range<Int> {
        let first = max(0, firstDay - 4)
        let count = Int(((viewportWidth == 0 ? 1600 : viewportWidth) / dayWidth).rounded(.up)) + 8
        return first..<min(tl.dayCount, first + count)
    }
}

/// The Timeline's sizes, scaled with the text size.
private struct TimelineMetrics: Equatable {
    let dayWidth: CGFloat
    let rowHeight: CGFloat
    let headerHeight: CGFloat
    let nameWidth: CGFloat
    let width: CGFloat

    func dayX(_ i: Int) -> CGFloat { nameWidth + CGFloat(i) * dayWidth }
}

/// The day numbers (with the month at its first day) for the days in view, and the task count.
private struct TimelineHeader: View {
    let tl: BoardTimeline
    let visible: Range<Int>
    let metrics: TimelineMetrics

    var body: some View {
        let m = metrics
        ZStack(alignment: .topLeading) {
            Rectangle().fill(Palette.page).frame(width: m.width, height: m.headerHeight)
            ForEach(Array(visible), id: \.self) { i in
                let day = DueText.add(i, to: tl.firstDay)
                let num = Int(day.suffix(2)) ?? 0
                VStack(spacing: 1) {
                    Text(num == 1 || i == visible.lowerBound ? (DueText.date(day)?.formatted(Date.FormatStyle(timeZone: TimeZone(identifier: "UTC")!).month(.abbreviated)) ?? "") : " ")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(Palette.secondary)
                    Text("\(num)")
                        .font(.subheadline.weight(i == tl.todayIndex ? .bold : .regular))
                        .monospacedDigit()
                        .foregroundStyle(i == tl.todayIndex ? Palette.onAccent : Palette.secondary)
                        .frame(minWidth: 20, minHeight: 18)
                        .background { if i == tl.todayIndex { Capsule().fill(Palette.highlight) } }
                }
                .frame(width: m.dayWidth, height: m.headerHeight)
                .offset(x: m.dayX(i))
            }
            Text("\(tl.rows.count) tasks")
                .font(.body.weight(.semibold))
                .padding(.horizontal, 12)
                .frame(width: m.nameWidth, height: m.headerHeight, alignment: .leading)
                .background(Palette.page)
                .modifier(PinnedLeading())
                .accessibilityAddTraits(.isHeader)
        }
        .frame(width: m.width, height: m.headerHeight, alignment: .topLeading)
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.separator).frame(height: 0.5) }
    }
}

/// Weekend shading, day lines and the today line, for the days in view only.
private struct TimelineGrid: View {
    let tl: BoardTimeline
    let visible: Range<Int>
    let metrics: TimelineMetrics

    var body: some View {
        let m = metrics
        let height = m.headerHeight + CGFloat(tl.rows.count) * m.rowHeight
        ZStack(alignment: .topLeading) {
            ForEach(Array(visible), id: \.self) { i in
                let weekday = (tl.firstWeekday - 1 + i) % 7 // 0 = Sunday
                Rectangle()
                    .fill(weekday == 0 || weekday == 6 ? Palette.raised : Color.clear)
                    .overlay(alignment: .leading) { Rectangle().fill(Palette.separator.opacity(0.5)).frame(width: 0.5) }
                    .frame(width: m.dayWidth, height: height)
                    .offset(x: m.dayX(i))
            }
            if let t = tl.todayIndex, visible.contains(t) {
                Rectangle().fill(Palette.highlight).frame(width: 2, height: height)
                    .offset(x: m.dayX(t) + m.dayWidth / 2 - 1)
            }
        }
        .accessibilityHidden(true)
    }
}

/// The bars. Reads the board's focus and selection once for every row, and is skipped while
/// only the scroll position changes.
private struct TimelineRows: View, Equatable {
    let model: BoardModel
    let rows: [BoardTimeline.Row]
    let listIndex: [String: Int]
    let metrics: TimelineMetrics

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.model === b.model && a.metrics == b.metrics && a.listIndex == b.listIndex && a.rows == b.rows
    }

    var body: some View {
        let marks = BoardMarks(model)
        ForEach(rows) { row in
            TimelineRow(model: model, row: row, listIndex: listIndex[row.task.listId] ?? 0, metrics: metrics,
                        highlighted: marks.selected(row.task.id) || marks.focused == row.task.id)
        }
    }
}

private struct TimelineRow: View {
    let model: BoardModel
    let row: BoardTimeline.Row
    let listIndex: Int
    let metrics: TimelineMetrics
    let highlighted: Bool

    var body: some View {
        let t = row.task
        let m = metrics
        let barWidth = max(CGFloat(row.span) * m.dayWidth - 4, m.dayWidth - 4)
        let focused = highlighted
        ZStack(alignment: .leading) {
            Color.clear.frame(width: m.width, height: m.rowHeight)
            HStack(spacing: 4) {
                if barWidth >= 64 {
                    Text(t.title).font(.subheadline.weight(.medium)).lineLimit(1).strikethrough(t.done).foregroundStyle(Palette.inkFixed)
                }
            }
            .padding(.horizontal, 6)
            .frame(width: barWidth, height: m.rowHeight - 12, alignment: .leading)
            .background(Palette.list(listIndex).opacity(t.done ? 0.45 : 1), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay { if focused { RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Palette.accent, lineWidth: 1.5) } }
            .overlay(alignment: .leading) {
                if barWidth < 64 {
                    Text(t.title).font(.subheadline).lineLimit(1).foregroundStyle(Palette.secondary).fixedSize().offset(x: barWidth + 6)
                }
            }
            .offset(x: m.nameWidth + CGFloat(row.start) * m.dayWidth + 2)
            .help("\(t.title), \(row.span) days")
            VStack(alignment: .leading, spacing: 0) {
                Text(t.title).font(.callout).lineLimit(1).strikethrough(t.done).foregroundStyle(t.done ? Palette.tertiary : Palette.ink)
                Text(model.store.listName(t.listId)).font(.caption2).foregroundStyle(Palette.tertiary).lineLimit(1)
            }
            .padding(.horizontal, 12)
            .frame(width: m.nameWidth, height: m.rowHeight, alignment: .leading)
            .background(focused ? Palette.raised : Palette.page)
            .overlay(alignment: .trailing) { Rectangle().fill(Palette.separator).frame(width: 0.5) }
            .modifier(PinnedLeading())
        }
        .frame(width: m.width, height: m.rowHeight, alignment: .leading)
        .contentShape(Rectangle())
        .boardTaps(model, t.id)
        .contextMenu { BoardTaskMenu(model: model, task: t) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "\(t.title), \(row.span) days"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(highlighted ? .isSelected : [])
        .accessibilityIdentifier("board.bar.\(t.key)")
    }
}

/// Keeps a view on the scroll view's leading edge as the content scrolls sideways (the Timeline's
/// task names), drawn by the renderer rather than re-laid out on every scroll step.
private struct PinnedLeading: ViewModifier {
    func body(content: Content) -> some View {
        content.visualEffect { view, proxy in
            view.offset(x: max(0, -proxy.frame(in: .scrollView).minX))
        }
    }
}
