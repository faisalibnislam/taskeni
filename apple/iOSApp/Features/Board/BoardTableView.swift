import SwiftUI
import TaskeniKit

/// The Table view: every task as a row. On iPad a system `Table` with columns for the list,
/// people, dates, priority, labels, checklist and key, sorted by tapping a column's header; on
/// iPhone (where a table collapses to one column) a list with a Sort By menu.
struct BoardTableView: View {
    let store: BoardStore
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var sort: BoardSort = .list
    @State private var reversed = false

    var body: some View {
        let rows = sortedRows
        Group {
            // Accessibility sizes get the stacked list on iPad too: ten columns can't hold that type.
            if hSize == .regular, !typeSize.isAccessibilitySize {
                BoardWideTable(store: store, rows: rows, sort: $sort, reversed: $reversed)
            } else {
                compact(rows)
            }
        }
        .overlay {
            if rows.isEmpty {
                let filtered = store.filtersActive || !store.search.isEmpty
                EmptyState(filtered ? String(localized: "No matching tasks") : String(localized: "No tasks yet"), icon: "table-2",
                           message: filtered ? String(localized: "Try clearing the filters.") : String(localized: "Add a task with the + button."))
            }
        }
        .refreshable { await store.load(quietly: true) }
    }

    private var sortedRows: [BoardTask] {
        let rows = store.tableRows(sortedBy: sort)
        return reversed ? rows.reversed() : rows
    }

    private func compact(_ rows: [BoardTask]) -> some View {
        List {
            Section {
                ForEach(rows) { task in
                    BoardListRow(task: task, store: store, showsList: true)
                }
            } header: {
                HStack {
                    Menu {
                        Picker("Sort By", selection: $sort) {
                            ForEach(BoardSort.allCases) { s in Text(s.title).tag(s) }
                        }
                        Toggle("Reverse Order", isOn: $reversed).toggleStyle(TaskeniSwitchStyle())
                    } label: {
                        Label(String(localized: "Sorted by \(sort.title)"), lucide: "arrow-up-down")
                            .font(.subheadline.weight(.medium))
                            .frame(minHeight: Metrics.touch)
                    }
                    .accessibilityIdentifier("board.table.sort")
                    Spacer()
                    Text("\(rows.count) tasks").font(.subheadline).foregroundStyle(Palette.secondary)
                }
                .textCase(nil)
            }
        }
        .listStyle(.insetGrouped)
        .groupedPage()
    }
}

extension BoardSort {
    /// The sort's name for menus and headers.
    var title: String {
        switch self {
        case .list: String(localized: "List")
        case .due: String(localized: "Due Date")
        case .priority: String(localized: "Priority")
        case .title: String(localized: "Title")
        case .recent: String(localized: "Newest")
        }
    }
}

/// Sort keys for the table's column headers. The store does the sorting; a header's comparator
/// only says which sort was picked.
extension BoardTask {
    var boardDueSortKey: String { (dueDate ?? "9999") + (dueTime ?? "99") }
    var boardPriorityRank: Int { ["urgent": 0, "high": 1, "medium": 2, "low": 3][priority] ?? 4 }
}

/// iPad: the system table.
private struct BoardWideTable: View {
    let store: BoardStore
    let rows: [BoardTask]
    @Binding var sort: BoardSort
    @Binding var reversed: Bool
    @State private var order = [KeyPathComparator(\BoardTask.order)]
    @State private var selection: Set<BoardTask.ID> = []
    @Environment(Router.self) private var router

    var body: some View {
        Table(rows, selection: $selection, sortOrder: $order) {
            TableColumn("Done") { (t: BoardTask) in
                CompletionButton(done: t.done, title: t.title) { store.setDone(t.id, !t.done, feedback: false) }
                    .disabled(t.isBoardPending)
            }
            .width(48)
            TableColumn("Title", value: \BoardTask.title) { t in
                Text(t.title)
                    .font(.taskName)
                    .foregroundStyle(t.done ? Palette.tertiary : Palette.ink)
                    .strikethrough(t.done, color: Palette.tertiary)
                    .lineLimit(2)
            }
            .width(min: 220, ideal: 300)
            TableColumn("List", value: \BoardTask.order) { t in
                Text(store.listName(t.listId)).foregroundStyle(Palette.secondary)
            }
            .width(min: 90, ideal: 120)
            TableColumn("Assignees") { (t: BoardTask) in
                let names = store.people(t.assigneeIds).map(\.name)
                if names.isEmpty { none } else { AvatarStack(names: names, size: 24) }
            }
            .width(min: 80, ideal: 110)
            TableColumn("Due", value: \BoardTask.boardDueSortKey) { t in
                if t.dueDate == nil { none } else {
                    DueBadge(status: DueStatus(due: t.dueDate, time: t.dueTime, done: t.done, today: store.today))
                }
            }
            .width(min: 90, ideal: 120)
            TableColumn("Start") { (t: BoardTask) in
                if let s = t.startDate { Text(DueText.label(s, today: store.today)).foregroundStyle(Palette.secondary) } else { none }
            }
            .width(min: 80, ideal: 100)
            TableColumn("Priority", value: \BoardTask.boardPriorityRank) { t in
                if t.priority == "none" { none } else { PriorityFlag(priority: t.priority, showsLabel: true) }
            }
            .width(min: 80, ideal: 100)
            TableColumn("Labels") { (t: BoardTask) in
                let labels = store.labels(t.labelIds)
                if labels.isEmpty { none } else {
                    HStack(spacing: 4) { ForEach(labels.prefix(2)) { LabelChip(name: $0.name, tone: $0.tone) } }
                }
            }
            .width(min: 100, ideal: 150)
            TableColumn("Checklist") { (t: BoardTask) in
                if t.checklistTotal == 0 { none } else { ProgressTag(done: t.checklistDone, total: t.checklistTotal) }
            }
            .width(min: 70, ideal: 88)
            TableColumn("Key", value: \BoardTask.createdAt) { t in
                Text(t.key.isEmpty ? "—" : t.key).font(.footnote.monospaced()).foregroundStyle(Palette.secondary)
            }
            .width(min: 70, ideal: 90)
        }
        .scrollContentBackground(.hidden)
        .background(Palette.background)
        .contextMenu(forSelectionType: BoardTask.ID.self) { ids in
            if let id = ids.first, let task = rows.first(where: { $0.id == id }) {
                BoardTaskMenu(task: task, store: store)
            }
        } primaryAction: { ids in
            guard let id = ids.first, let task = rows.first(where: { $0.id == id }), !task.isBoardPending else { return }
            router.currentPath.append(task.boardRoute)
        }
        .onChange(of: order) { _, new in
            guard let first = new.first else { return }
            reversed = first.order == .reverse
            switch first.keyPath {
            case \BoardTask.title: sort = .title
            case \BoardTask.boardDueSortKey: sort = .due
            case \BoardTask.boardPriorityRank: sort = .priority
            case \BoardTask.createdAt: sort = .recent
            default: sort = .list
            }
            // Newest first reads naturally; the header's "ascending" means newest at the top.
            if sort == .recent { reversed.toggle() }
        }
    }

    private var none: some View {
        Text("—").foregroundStyle(Palette.tertiary).accessibilityLabel("None")
    }
}
