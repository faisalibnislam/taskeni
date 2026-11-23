import SwiftUI
import TaskeniKit

/// The Timeline view: dated tasks as bars from start to due across a row of days. Drawing is
/// windowed both ways: rows come from a lazy stack, and the day header, weekend shading and day
/// lines are drawn only for the days in view. The task names stay pinned on the leading side.
struct BoardTimelineMode: View {
    let model: BoardModel
    @State private var offset: CGPoint = .zero
    @State private var viewport: CGSize = .zero
    @State private var position = ScrollPosition()
    @State private var opened = false
    @ScaledMetric(relativeTo: .body) private var dayWidth: CGFloat = 32
    @ScaledMetric(relativeTo: .body) private var rowHeight: CGFloat = 34
    @ScaledMetric(relativeTo: .body) private var headerHeight: CGFloat = 44
    @ScaledMetric(relativeTo: .body) private var nameWidth: CGFloat = 240

    var body: some View {
        let tl = model.timeline()
        let listIndex = model.listIndex
        if tl.rows.isEmpty {
            EmptyState("Nothing on the Timeline Yet", icon: "chart-column", message: "Give tasks a start or due date and they show up here as bars.")
        } else {
            let width = nameWidth + CGFloat(tl.dayCount) * dayWidth
            let visible = visibleDays(tl)
            VStack(spacing: 0) {
                ScrollView([.horizontal, .vertical]) {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                        Section {
                            ForEach(tl.rows) { row in
                                TimelineRow(model: model, row: row, listIndex: listIndex[row.task.listId] ?? 0, dayWidth: dayWidth, rowHeight: rowHeight,
                                            nameWidth: nameWidth, width: width)
                            }
                        } header: {
                            header(tl, visible: visible, width: width)
                        }
                    }
                    .frame(width: width, alignment: .leading)
                    .background(alignment: .topLeading) { grid(tl, visible: visible, rows: tl.rows.count) }
                }
                .scrollPosition($position)
                .onScrollGeometryChange(for: CGPoint.self) { $0.visibleRect.origin } action: { _, new in
                    offset = CGPoint(x: max(0, new.x), y: new.y)
                }
                .onGeometryChange(for: CGSize.self) { $0.size } action: { viewport = $0 }
                .onAppear {
                    guard !opened, let today = tl.todayIndex else { return }
                    opened = true
                    let x = max(0, CGFloat(today - 2) * dayWidth)
                    position.scrollTo(x: x)
                    offset.x = x
                }
                if tl.undatedCount > 0 {
                    Text(tl.undatedCount == 1 ? "1 task has no dates, so it isn't shown." : "\(tl.undatedCount) tasks have no dates, so they aren't shown.")
                        .font(.caption)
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
        let first = max(0, Int(((offset.x) / dayWidth).rounded(.down)) - 4)
        let count = Int(((viewport.width == 0 ? 1600 : viewport.width) / dayWidth).rounded(.up)) + 8
        return first..<min(tl.dayCount, first + count)
    }

    private func dayX(_ i: Int) -> CGFloat { nameWidth + CGFloat(i) * dayWidth }

    private func header(_ tl: BoardTimeline, visible: Range<Int>, width: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Rectangle().fill(Palette.page).frame(width: width, height: headerHeight)
            ForEach(Array(visible), id: \.self) { i in
                let day = DueText.add(i, to: tl.firstDay)
                let num = Int(day.suffix(2)) ?? 0
                VStack(spacing: 1) {
                    Text(num == 1 || i == visible.lowerBound ? (DueText.date(day)?.formatted(Date.FormatStyle(timeZone: TimeZone(identifier: "UTC")!).month(.abbreviated)) ?? "") : " ")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Palette.secondary)
                    Text("\(num)")
                        .font(.caption.weight(i == tl.todayIndex ? .bold : .regular))
                        .monospacedDigit()
                        .foregroundStyle(i == tl.todayIndex ? Palette.onAccent : Palette.secondary)
                        .frame(minWidth: 20, minHeight: 18)
                        .background { if i == tl.todayIndex { Capsule().fill(Palette.highlight) } }
                }
                .frame(width: dayWidth, height: headerHeight)
                .offset(x: dayX(i))
            }
            Text("\(tl.rows.count) tasks")
                .font(.headline)
                .padding(.horizontal, 12)
                .frame(width: nameWidth, height: headerHeight, alignment: .leading)
                .background(Palette.page)
                .modifier(PinnedLeading())
                .accessibilityAddTraits(.isHeader)
        }
        .frame(width: width, height: headerHeight, alignment: .topLeading)
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.separator).frame(height: 0.5) }
    }

    /// Weekend shading, day lines and the today line, for the days in view only.
    private func grid(_ tl: BoardTimeline, visible: Range<Int>, rows: Int) -> some View {
        let height = headerHeight + CGFloat(rows) * rowHeight
        return ZStack(alignment: .topLeading) {
            ForEach(Array(visible), id: \.self) { i in
                let weekday = (tl.firstWeekday - 1 + i) % 7 // 0 = Sunday
                Rectangle()
                    .fill(weekday == 0 || weekday == 6 ? Palette.raised : Color.clear)
                    .overlay(alignment: .leading) { Rectangle().fill(Palette.separator.opacity(0.5)).frame(width: 0.5) }
                    .frame(width: dayWidth, height: height)
                    .offset(x: dayX(i))
            }
            if let t = tl.todayIndex, visible.contains(t) {
                Rectangle().fill(Palette.highlight).frame(width: 2, height: height)
                    .offset(x: dayX(t) + dayWidth / 2 - 1)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct TimelineRow: View {
    let model: BoardModel
    let row: BoardTimeline.Row
    let listIndex: Int
    let dayWidth: CGFloat
    let rowHeight: CGFloat
    let nameWidth: CGFloat
    let width: CGFloat

    var body: some View {
        let t = row.task
        let barWidth = max(CGFloat(row.span) * dayWidth - 4, dayWidth - 4)
        let focused = model.focused == t.id || model.selection.contains(t.id)
        ZStack(alignment: .leading) {
            Color.clear.frame(width: width, height: rowHeight)
            HStack(spacing: 4) {
                if barWidth >= 64 {
                    Text(t.title).font(.caption.weight(.medium)).lineLimit(1).strikethrough(t.done).foregroundStyle(Palette.inkFixed)
                }
            }
            .padding(.horizontal, 6)
            .frame(width: barWidth, height: rowHeight - 12, alignment: .leading)
            .background(Palette.list(listIndex).opacity(t.done ? 0.45 : 1), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay { if focused { RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Palette.accent, lineWidth: 1.5) } }
            .overlay(alignment: .leading) {
                if barWidth < 64 {
                    Text(t.title).font(.caption).lineLimit(1).foregroundStyle(Palette.secondary).fixedSize().offset(x: barWidth + 6)
                }
            }
            .offset(x: nameWidth + CGFloat(row.start) * dayWidth + 2)
            .help("\(t.title), \(row.span) days")
            VStack(alignment: .leading, spacing: 0) {
                Text(t.title).font(.callout).lineLimit(1).strikethrough(t.done).foregroundStyle(t.done ? Palette.tertiary : Palette.ink)
                Text(model.store.listName(t.listId)).font(.caption2).foregroundStyle(Palette.tertiary).lineLimit(1)
            }
            .padding(.horizontal, 12)
            .frame(width: nameWidth, height: rowHeight, alignment: .leading)
            .background(focused ? Palette.raised : Palette.page)
            .overlay(alignment: .trailing) { Rectangle().fill(Palette.separator).frame(width: 0.5) }
            .modifier(PinnedLeading())
        }
        .frame(width: width, height: rowHeight, alignment: .leading)
        .contentShape(Rectangle())
        .boardTaps(model, t.id)
        .contextMenu { BoardTaskMenu(model: model, task: t) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "\(t.title), \(row.span) days"))
        .accessibilityAddTraits(.isButton)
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
