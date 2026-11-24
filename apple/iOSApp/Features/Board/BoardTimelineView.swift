import SwiftUI
import TaskeniKit

/// The Timeline view: dated tasks as bars from start to due date, coloured by list, on a strip
/// of days with weekends shaded and a line at today. The names stay put on the leading side as
/// the days scroll; it opens a couple of days before today. Rows and day labels are lazy, so a
/// long board only draws what's on screen.
struct BoardTimelineView: View {
    let store: BoardStore
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var dayWidth: CGFloat = 34
    @ScaledMetric(relativeTo: .body) private var rowHeight: CGFloat = 46
    @ScaledMetric(relativeTo: .body) private var nameBase: CGFloat = 172
    @State private var position = ScrollPosition(edge: .leading)

    private var nameWidth: CGFloat {
        hSize == .regular ? min(nameBase * 1.4, 360) : min(nameBase, typeSize.isAccessibilitySize ? 250 : 220)
    }

    var body: some View {
        let timeline = store.timeline()
        let listIndex = Dictionary(store.lists.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
        Group {
            if timeline.rows.isEmpty {
                EmptyState(String(localized: "Nothing on the timeline yet"), icon: "chart-column",
                           message: String(localized: "Give tasks a start or due date and they show up here as bars."))
            } else {
                chart(timeline, listIndex: listIndex)
            }
        }
        .background(Palette.surface)
    }

    private func chart(_ t: BoardTimeline, listIndex: [String: Int]) -> some View {
        let width = CGFloat(t.dayCount) * dayWidth
        return ScrollView(.horizontal) {
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    Section {
                        ForEach(t.rows) { row in
                            BoardTimelineRow(row: row, store: store, listIndex: listIndex[row.task.listId] ?? 0,
                                             dayWidth: dayWidth, rowHeight: rowHeight, nameWidth: nameWidth, trackWidth: width)
                        }
                        if t.undatedCount > 0 {
                            Text(t.undatedCount == 1 ? String(localized: "1 task has no dates, so it isn't shown.")
                                                     : String(localized: "\(t.undatedCount) tasks have no dates, so they aren't shown."))
                                .font(.footnote)
                                .foregroundStyle(Palette.secondary)
                                .padding(Metrics.pageMargin)
                                .frame(width: min(nameWidth * 2, 480), alignment: .leading)
                                .background(Palette.surface)
                                .modifier(BoardPinnedLeading())
                        }
                    } header: {
                        BoardTimelineHeader(timeline: t, count: t.rows.count, dayWidth: dayWidth, nameWidth: nameWidth)
                    }
                }
                .frame(width: nameWidth + width, alignment: .leading)
                .background(alignment: .topLeading) {
                    BoardTimelineGrid(timeline: t, dayWidth: dayWidth)
                        .frame(width: width)
                        .padding(.leading, nameWidth)
                }
            }
            .scrollIndicators(.hidden)
            // The pinned day header meets the toolbar: a hard edge keeps the two apart.
            .scrollEdgeEffectStyle(.hard, for: .top)
            .refreshable { await store.load(quietly: true) }
        }
        .scrollPosition($position)
        .scrollIndicators(.hidden)
        .onAppear {
            let start = max(0, (t.todayIndex ?? 0) - 2)
            position.scrollTo(x: CGFloat(start) * dayWidth)
        }
    }
}

/// Keeps a view at the leading edge while the timeline scrolls sideways.
private struct BoardPinnedLeading: ViewModifier {
    func body(content: Content) -> some View {
        content.visualEffect { content, proxy in
            content.offset(x: max(0, -proxy.frame(in: .scrollView(axis: .horizontal)).minX))
        }
        .zIndex(1)
    }
}

/// Day labels along the top (the month on its 1st), pinned while the rows scroll up.
private struct BoardTimelineHeader: View {
    let timeline: BoardTimeline
    let count: Int
    let dayWidth: CGFloat
    let nameWidth: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            Text(count == 1 ? String(localized: "1 task") : String(localized: "\(count) tasks"))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Palette.secondary)
                .padding(.horizontal, 12)
                .frame(width: nameWidth, alignment: .leading)
                .frame(maxHeight: .infinity)
                .background(Palette.surface)
                .overlay(alignment: .trailing) { Palette.separator.frame(width: 1) }
                .modifier(BoardPinnedLeading())
            LazyHStack(spacing: 0) {
                ForEach(0..<timeline.dayCount, id: \.self) { i in
                    BoardTimelineDayLabel(day: DueText.add(i, to: timeline.firstDay), isToday: i == timeline.todayIndex, first: i == 0)
                        .frame(width: dayWidth)
                }
            }
        }
        .frame(minHeight: 50)
        .background(.bar)
        .overlay(alignment: .bottom) { Palette.separator.frame(height: 1) }
        .accessibilityHidden(true)
    }
}

private struct BoardTimelineDayLabel: View {
    let day: String
    let isToday: Bool
    let first: Bool

    var body: some View {
        let date = DueText.date(day) ?? .now
        let n = BoardMonth.cal.component(.day, from: date)
        VStack(spacing: 2) {
            Text(n == 1 || first ? date.formatted(Date.FormatStyle(timeZone: TimeZone(identifier: "UTC")!).month(.abbreviated)) : " ")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Palette.secondary)
                .fixedSize()
            Text("\(n)")
                .font(.caption.weight(isToday ? .bold : .regular))
                .monospacedDigit()
                .foregroundStyle(isToday ? Palette.inkFixed : Palette.ink)
                .frame(minWidth: 24, minHeight: 22)
                .background { if isToday { Capsule().fill(Palette.highlight) } }
        }
        .padding(.vertical, 4)
    }
}

/// Weekend shading, day lines and the line at today, behind the bars.
private struct BoardTimelineGrid: View {
    let timeline: BoardTimeline
    let dayWidth: CGFloat

    var body: some View {
        let first = timeline.firstWeekday - 1 // 0 = Sunday
        ZStack(alignment: .topLeading) {
            Path { p in
                for i in 0..<timeline.dayCount {
                    let wd = (first + i) % 7
                    if wd == 0 || wd == 6 { p.addRect(CGRect(x: CGFloat(i) * dayWidth, y: 0, width: dayWidth, height: 10_000)) }
                }
            }
            .fill(Palette.sunken.opacity(0.6))
            Path { p in
                for i in 0...timeline.dayCount {
                    p.move(to: CGPoint(x: CGFloat(i) * dayWidth, y: 0))
                    p.addLine(to: CGPoint(x: CGFloat(i) * dayWidth, y: 10_000))
                }
            }
            .stroke(Palette.separator.opacity(0.5), lineWidth: 0.5)
            if let today = timeline.todayIndex {
                Palette.highlight
                    .frame(width: 2)
                    .offset(x: (CGFloat(today) + 0.5) * dayWidth - 1)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .clipped()
        .accessibilityHidden(true)
    }
}

/// One task: its name (pinned at the leading edge) and its bar.
private struct BoardTimelineRow: View {
    let row: BoardTimeline.Row
    let store: BoardStore
    let listIndex: Int
    let dayWidth: CGFloat
    let rowHeight: CGFloat
    let nameWidth: CGFloat
    let trackWidth: CGFloat
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let task = row.task
        let barWidth = CGFloat(row.span) * dayWidth - 4
        NavigationLink(value: task.boardRoute) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(task.title)
                        .font(.taskNameSmall)
                        .foregroundStyle(task.done ? Palette.tertiary : Palette.ink)
                        .strikethrough(task.done, color: Palette.tertiary)
                        .lineLimit(typeSize.isAccessibilitySize ? 4 : 1)
                    Text(store.listName(task.listId))
                        .font(.caption)
                        .foregroundStyle(Palette.secondary)
                        .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .frame(width: nameWidth, alignment: .leading)
                .frame(minHeight: rowHeight)
                .background(Palette.surface)
                .overlay(alignment: .trailing) { Palette.separator.frame(width: 1) }
                .modifier(BoardPinnedLeading())
                ZStack(alignment: .leading) {
                    Color.clear
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Palette.list(listIndex))
                        .overlay(alignment: .leading) {
                            if barWidth >= 64 {
                                Text(task.title)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(Palette.inkFixed)
                                    .strikethrough(task.done, color: Palette.inkFixed)
                                    .lineLimit(1)
                                    .padding(.horizontal, 8)
                            }
                        }
                        .frame(width: barWidth, height: max(22, rowHeight - 18))
                        .opacity(task.done ? 0.45 : 1)
                        .offset(x: CGFloat(row.start) * dayWidth + 2)
                }
                .frame(width: trackWidth)
            }
            .frame(minHeight: rowHeight)
            .fixedSize(horizontal: false, vertical: true)
            .overlay(alignment: .bottom) { Palette.separator.opacity(0.5).frame(height: 0.5) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(task.isBoardPending)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("board.timeline.\(task.id)")
        .boardTaskAccessibilityActions(task, store: store)
        .contextMenu { BoardTaskMenu(task: task, store: store) }
    }

    private var spoken: String {
        let days = row.span == 1 ? String(localized: "1 day") : String(localized: "\(row.span) days")
        return "\(BoardTaskSpeech.label(row.task, store: store, showsList: true)), \(days)"
    }
}
