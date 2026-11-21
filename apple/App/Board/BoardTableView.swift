import SwiftUI
import TaskeniKit

/// Table view: one row per task. The title column stays put; the rest (list, people, due, start,
/// priority, labels, checklist, key) scroll sideways. Sort from the menu at the top left.
struct BoardTableView: View {
    let store: BoardStore
    @Environment(\.horizontalSizeClass) private var hSize
    @State private var sort: Sort = .list
    @State private var sorting = false
    /// The rows on screen, give or take a block (see `BoardRowWindow`). Only the cells read it, so
    /// a step of the scroll redraws them and not the whole table.
    @State private var window = BoardScrollWindow()

    enum Sort: String, CaseIterable, Identifiable {
        case list = "List", due = "Due date", priority = "Priority", title = "Title", recent = "Newest"
        var id: String { rawValue }

        private static let rank = ["urgent": 0, "high": 1, "medium": 2, "low": 3, "none": 4]

        /// `tasks` in this order (`listOrder`: the board's list ids, left to right).
        func sorted(_ tasks: [BoardTask], listOrder: [String]) -> [BoardTask] {
            switch self {
            case .list:
                let listIndex = Dictionary(listOrder.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
                return tasks.sorted { (listIndex[$0.listId] ?? 0, $0.order) < (listIndex[$1.listId] ?? 0, $1.order) }
            case .due: return tasks.sorted { ($0.dueDate ?? "9999", $0.dueTime ?? "99") < ($1.dueDate ?? "9999", $1.dueTime ?? "99") }
            case .priority: return tasks.sorted { (Self.rank[$0.priority] ?? 4, $0.order) < (Self.rank[$1.priority] ?? 4, $1.order) }
            case .title: return tasks.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
            case .recent: return tasks.sorted { $0.createdAt > $1.createdAt }
            }
        }
    }

    static let rowHeight: CGFloat = 48
    private let headerHeight: CGFloat = 38
    static let columns: [(String, CGFloat)] = [("List", 120), ("Assignees", 110), ("Due", 104), ("Start", 96), ("Priority", 96), ("Labels", 150), ("Checklist", 88), ("Key", 84)]
    private var rowHeight: CGFloat { Self.rowHeight }
    private var columns: [(String, CGFloat)] { Self.columns }

    var body: some View {
        let rows = store.tableRows(sortedBy: sort)
        let titleWidth: CGFloat = hSize == .regular ? 300 : 170
        // Both sides' heights are set, not left to the layout: a lazy stack only estimates the rows
        // it hasn't built, so the title column could come out taller or shorter than the cells.
        let contentHeight = headerHeight + CGFloat(rows.count) * rowHeight
        if rows.isEmpty {
            EmptyState(icon: "table-2", title: store.filtersActive || !store.search.isEmpty ? "No matching tasks" : "No tasks yet",
                       message: store.filtersActive ? "Try clearing the filters." : "Add a task with the + button.", actionTitle: nil, action: nil)
        } else {
            ScrollView(.vertical) {
                HStack(alignment: .top, spacing: 0) {
                    // The title column is built as it scrolls into view.
                    LazyVStack(alignment: .leading, spacing: 0) {
                        Button { sorting = true } label: {
                            HStack(spacing: 4) {
                                Text("Title").font(TK.Font.label)
                                TKIcon("chevron-down", size: 13)
                                Text(sort == .title ? "" : "· \(sort.rawValue)").font(TK.Font.labelSm)
                            }
                            .foregroundStyle(TK.ink2)
                            .frame(maxWidth: .infinity, minHeight: headerHeight, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Sort by \(sort.rawValue)")
                        ForEach(rows) { task in
                            NavigationLink(value: Route.task(task.key.isEmpty ? task.id : task.key)) {
                                HStack(spacing: 12) {
                                    CheckCircle(done: task.done, size: 24) { store.setDone(task.id, !task.done) }
                                    Text(task.title)
                                        .font(TK.Font.taskTitleSm)
                                        .foregroundStyle(task.done ? TK.ink3 : TK.ink)
                                        .strikethrough(task.done, color: TK.ink3)
                                        .lineLimit(2)
                                    Spacer(minLength: 0)
                                }
                                .frame(width: titleWidth - 16, height: rowHeight, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .boardTaskMenu(task, store: store)
                            .overlay(alignment: .bottom) { Rectangle().fill(TK.borderSubtle).frame(height: 1).padding(.leading, -16) }
                        }
                    }
                    .padding(.leading, 16)
                    .frame(width: titleWidth, height: contentHeight, alignment: .topLeading)
                    .background(alignment: .top) { TK.subtle.frame(height: headerHeight) }
                    .background(TK.surface)
                    .overlay(alignment: .trailing) { Rectangle().fill(TK.borderSubtle).frame(width: 1) }
                    .zIndex(1)

                    ScrollView(.horizontal) {
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(spacing: 0) {
                                ForEach(columns, id: \.0) { c in
                                    Text(c.0).font(TK.Font.label).foregroundStyle(TK.ink2)
                                        .frame(width: c.1, height: headerHeight, alignment: .leading)
                                        .padding(.leading, 12)
                                }
                            }
                            .background(TK.subtle)
                            BoardTableCells(rows: rows, store: store, window: window)
                        }
                        .padding(.trailing, 16)
                    }
                    .scrollIndicators(.hidden)
                    .frame(height: contentHeight, alignment: .top)
                }
                // As on the web: the table on a white panel.
                .clipShape(RoundedRectangle(cornerRadius: TK.R.xxl, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: TK.R.xxl, style: .continuous).strokeBorder(TK.borderSubtle) }
                .tkShadow(.xs, fill: TK.surface, radius: TK.R.xxl)
                .padding(.horizontal, hSize == .regular ? 32 : TK.pagePad)
                .padding(.top, 4)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
            // The rows start under the panel's 4pt top inset and the header.
            .onScrollGeometryChange(for: Range<Int>.self) { geo in
                BoardRowWindow.rows(in: geo.visibleRect, rowsTop: 4 + headerHeight, rowHeight: rowHeight)
            } action: { _, rows in window.rows = rows }
            .tkSheet(isPresented: $sorting, title: "Sort by") {
                VStack(spacing: 0) {
                    ForEach(Sort.allCases) { o in
                        TKMenuRow(title: o.rawValue, checked: o == sort) {
                            sorting = false
                            sort = o
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 16)
            }
        }
    }
}

/// The table's cells, for the rows on screen only: inside the sideways scroll view a lazy stack
/// would build every row (that scroll view is as tall as all of them), so the rows on screen are
/// built between spacers that keep the full height. The only view that reads the row window.
private struct BoardTableCells: View {
    let rows: [BoardTask]
    let store: BoardStore
    let window: BoardScrollWindow

    var body: some View {
        let rowHeight = BoardTableView.rowHeight
        let shown = window.rows.clamped(to: rows.indices)
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: CGFloat(shown.lowerBound) * rowHeight)
            ForEach(rows[shown]) { task in
                BoardTableRow(task: task, store: store)
                    .frame(height: rowHeight)
                    .overlay(alignment: .bottom) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
            }
            Color.clear.frame(height: CGFloat(rows.count - shown.upperBound) * rowHeight)
        }
    }
}

/// One task's cells, right of the title column.
private struct BoardTableRow: View {
    let task: BoardTask
    let store: BoardStore

    private static let priorityLabels = Dictionary(Theme.priorities.map { ($0.value, $0.label) }, uniquingKeysWith: { a, _ in a })

    var body: some View {
        let t = task
        let columns = BoardTableView.columns
        HStack(spacing: 0) {
            cell(columns[0].1) { Text(store.listName(t.listId)).font(TK.Font.bodySm).foregroundStyle(TK.ink2).lineLimit(1) }
            cell(columns[1].1) {
                let people = store.people(t.assigneeIds)
                if people.isEmpty { dash } else { AvatarStack(names: people.map(\.name), people: people, size: 22) }
            }
            cell(columns[2].1) { if let d = t.dueDate { DueChip(due: d, time: t.dueTime, today: store.today, done: t.done) } else { dash } }
            cell(columns[3].1) { if let s = t.startDate { Text(DueText.label(s, today: store.today)).font(TK.Font.bodySm).foregroundStyle(TK.ink2) } else { dash } }
            cell(columns[4].1) {
                if t.priority == "none" { dash } else {
                    let tone = TK.priority(t.priority)
                    HStack(spacing: 4) {
                        TKIcon("flag", size: 13, weight: 1.75).foregroundStyle(tone.dot)
                        Text(Self.priorityLabels[t.priority] ?? t.priority)
                    }
                    .font(TK.Font.label)
                    .foregroundStyle(tone.ink)
                    .padding(.horizontal, 8)
                    .frame(height: 22)
                    .background(PriorityFlag.tint(t.priority), in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
                }
            }
            cell(columns[5].1) {
                let labels = store.labels(t.labelIds)
                if labels.isEmpty { dash } else { HStack(spacing: 4) { ForEach(labels.prefix(2)) { LabelChip(name: $0.name, tone: $0.tone) } } }
            }
            cell(columns[6].1) {
                if t.checklistTotal == 0 { dash } else {
                    Text("\(t.checklistDone)/\(t.checklistTotal)").font(TK.Font.bodySm).monospacedDigit()
                        .foregroundStyle(t.checklistDone == t.checklistTotal ? TK.success : TK.ink2)
                }
            }
            cell(columns[7].1) { Text(t.key).font(TK.Font.bodySm).monospacedDigit().foregroundStyle(TK.ink3) }
        }
    }

    private var dash: some View { Text("—").font(TK.Font.bodySm).foregroundStyle(TK.disabled).accessibilityLabel("None") }

    private func cell<V: View>(_ width: CGFloat, @ViewBuilder _ content: () -> V) -> some View {
        content().frame(width: width, alignment: .leading).padding(.leading, 12)
    }
}

/// The rows of a fixed-row-height table that are on screen, rounded out to blocks of `block` rows
/// with a block to spare on each side. For rows that can't sit in a lazy stack: the cells of the
/// table and the bars of the timeline scroll sideways inside the page's vertical scroll view, where
/// a lazy stack is as tall as all its rows and so builds every one. Rounding to blocks means the
/// view updates every `block` rows of scrolling, not on every frame.
enum BoardRowWindow {
    static let block = 12
    static let initial = 0..<(block * 3)

    static func rows(in visible: CGRect, rowsTop: CGFloat, rowHeight: CGFloat) -> Range<Int> {
        guard rowHeight > 0, visible.height > 0 else { return initial }
        let first = Int(((visible.minY - rowsTop) / rowHeight).rounded(.down))
        let last = Int(((visible.maxY - rowsTop) / rowHeight).rounded(.up))
        let lower = max(0, (first / block - 1) * block)
        let upper = max(lower + block, (last / block + 2) * block)
        return lower..<upper
    }

    /// The same for the Timeline's day columns, in blocks of `dayBlock` days: the grid behind the
    /// bars is drawn for these days only (all of them made a canvas up to about 13,600pt wide).
    static let dayBlock = 16

    static func days(in visible: CGRect, dayWidth: CGFloat) -> Range<Int>? {
        guard dayWidth > 0, visible.width > 0 else { return nil }
        let first = Int((visible.minX / dayWidth).rounded(.down))
        let last = Int((visible.maxX / dayWidth).rounded(.up))
        let lower = max(0, (first / dayBlock - 1) * dayBlock)
        let upper = max(lower + dayBlock, (last / dayBlock + 2) * dayBlock)
        return lower..<upper
    }
}

/// Where a board's sideways-scrolled rows are scrolled to, in blocks (see `BoardRowWindow`). A
/// reference the view keeps, written by the scroll view and read only by the views that draw the
/// rows on screen, so a step of the scroll re-renders just those and not the whole view.
@MainActor
@Observable
final class BoardScrollWindow {
    var rows = BoardRowWindow.initial
    /// The Timeline's days on screen (nil until its sideways scroll view reports them).
    var days: Range<Int>?
}
