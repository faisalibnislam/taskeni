import SwiftUI
import TaskeniKit

/// The Table view: a system table with sortable, resizable, reorderable columns the person can
/// show or hide (right-click the header), custom fields and votes as columns, and the list totals
/// underneath. The column layout is kept per board.
struct BoardTableMode: View {
    let model: BoardModel
    @State private var customization = TableColumnCustomization<BoardTask>()
    @State private var reversed = false
    @State private var restored = false

    var body: some View {
        let rows = reversed ? Array(model.sortedRows.reversed()) : model.sortedRows
        Table(of: BoardTask.self, selection: selection, sortOrder: sortOrder, columnCustomization: $customization) {
            mainColumns
            moreColumns
        } rows: {
            ForEach(rows) { t in
                TableRow(t).draggable(TaskDragItem(t, boardId: model.boardId))
            }
        }
        .contextMenu(forSelectionType: String.self) { ids in
            if let id = ids.first, let t = model.task(id) { BoardTaskMenu(model: model, task: t) }
        } primaryAction: { ids in
            if let id = ids.first { model.openPage(id) }
        }
        .modifier(BoardKeys(model: model))
        .safeAreaInset(edge: .bottom, spacing: 0) { totals }
        .overlay {
            if rows.isEmpty {
                EmptyState(model.filtersActive || !model.search.isEmpty ? "No Matching Tasks" : "No Tasks Yet", icon: "table-2",
                           message: model.filtersActive || !model.search.isEmpty ? "Try clearing the filters." : "Add a task with N or the New Task button.")
            }
        }
        .onAppear(perform: restore)
        .onChange(of: customization) { _, c in
            if let data = try? JSONEncoder().encode(c) { UserDefaults.standard.set(data, forKey: "boardTable.\(model.boardId)") }
        }
        .accessibilityIdentifier("board.tableView")
    }

    private typealias Sort = KeyPathComparator<BoardTask>

    @TableColumnBuilder<BoardTask, Sort> private var mainColumns: some TableColumnContent<BoardTask, Sort> {
        TableColumn("Title", value: \BoardTask.title) { (t: BoardTask) in BoardTableCell(model: model, task: t, column: .title) }
            .width(min: 180, ideal: 300)
            .customizationID("title")
            .disabledCustomizationBehavior(.visibility)
        TableColumn("Key", value: \BoardTask.key) { (t: BoardTask) in BoardTableCell(model: model, task: t, column: .key) }
            .width(min: 56, ideal: 72)
            .customizationID("key")
        TableColumn("List", value: \BoardTask.order) { (t: BoardTask) in BoardTableCell(model: model, task: t, column: .list) }
            .width(min: 80, ideal: 120)
            .customizationID("list")
        TableColumn("Assignees") { (t: BoardTask) in BoardTableCell(model: model, task: t, column: .assignees) }
            .width(min: 70, ideal: 120)
            .customizationID("assignees")
        TableColumn("Due", value: \BoardTask.tableDue) { (t: BoardTask) in BoardTableCell(model: model, task: t, column: .due) }
            .width(min: 70, ideal: 110)
            .customizationID("due")
        TableColumn("Start", value: \BoardTask.tableStart) { (t: BoardTask) in BoardTableCell(model: model, task: t, column: .start) }
            .width(min: 60, ideal: 90)
            .customizationID("start")
            .defaultVisibility(.hidden)
        TableColumn("Priority", value: \BoardTask.tablePriority) { (t: BoardTask) in BoardTableCell(model: model, task: t, column: .priority) }
            .width(min: 60, ideal: 90)
            .customizationID("priority")
    }

    @TableColumnBuilder<BoardTask, Sort> private var moreColumns: some TableColumnContent<BoardTask, Sort> {
        TableColumn("Labels") { (t: BoardTask) in BoardTableCell(model: model, task: t, column: .labels) }
            .width(min: 80, ideal: 150)
            .customizationID("labels")
        TableColumn("Checklist") { (t: BoardTask) in BoardTableCell(model: model, task: t, column: .checklist) }
            .width(min: 60, ideal: 80)
            .customizationID("checklist")
        TableColumn("Votes", value: \BoardTask.tableVotesMarker) { (t: BoardTask) in BoardTableCell(model: model, task: t, column: .votes) }
            .width(min: 44, ideal: 56)
            .customizationID("votes")
            .defaultVisibility(model.extras.votesOn ? .visible : .hidden)
        TableColumn("Updated", value: \BoardTask.tableUpdatedMarker) { (t: BoardTask) in BoardTableCell(model: model, task: t, column: .updated) }
            .width(min: 70, ideal: 110)
            .customizationID("updated")
            .defaultVisibility(.hidden)
        TableColumnForEach(model.extras.fields) { (f: BoardViewField) in
            TableColumn(f.name) { (t: BoardTask) in BoardTableCell(model: model, task: t, column: .field(f)) }
                .width(min: 60, ideal: 110)
                .customizationID("field.\(f.id)")
        }
    }

    private func restore() {
        guard !restored else { return }
        restored = true
        if let data = UserDefaults.standard.data(forKey: "boardTable.\(model.boardId)"),
           let c = try? JSONDecoder().decode(TableColumnCustomization<BoardTask>.self, from: data) { customization = c }
    }

    /// The list totals under the table, when the board adds a number up.
    @ViewBuilder private var totals: some View {
        if model.extras.listTotals != nil {
            let groups = model.listGroups().compactMap { g in model.total(g.tasks).map { (g.list.name, $0) } }
            if !groups.isEmpty {
                HStack(spacing: 16) {
                    Text("Totals").font(.callout.weight(.semibold))
                    ForEach(groups, id: \.0) { name, total in
                        Text("\(name) \(total)").font(.callout).monospacedDigit().foregroundStyle(Palette.secondary)
                    }
                    Spacer()
                    if let all = model.total(model.derived.shown) { Text(String(localized: "All \(all)")).font(.callout.weight(.medium)).monospacedDigit() }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Palette.raised)
                .overlay(alignment: .top) { Divider() }
            }
        }
    }

    private var selection: Binding<Set<String>> {
        Binding(get: {
            model.selection.isEmpty ? (model.focused.map { [$0] } ?? []) : model.selection
        }, set: { new in
            if new.count <= 1 {
                model.selection = []
                if let id = new.first, id != model.focused { model.focus(id) } else if new.isEmpty { model.focused = nil }
            } else {
                model.selection = new
            }
        })
    }

    /// The header's sort, tied to the board's sort (shared with List and the toolbar's Sort menu).
    private var sortOrder: Binding<[KeyPathComparator<BoardTask>]> {
        Binding(get: {
            let kp: PartialKeyPath<BoardTask> = switch model.sort {
            case .list: \BoardTask.order
            case .due: \BoardTask.tableDue
            case .priority: \BoardTask.tablePriority
            case .title: \BoardTask.title
            case .updated: \BoardTask.tableUpdatedMarker
            case .votes: \BoardTask.tableVotesMarker
            }
            return [Self.comparator(kp, reversed ? .reverse : .forward)]
        }, set: { new in
            guard let c = new.first else { return }
            let order: BoardOrder? = switch c.keyPath {
            case \BoardTask.order: .list
            case \BoardTask.tableDue: .due
            case \BoardTask.tablePriority: .priority
            case \BoardTask.title, \BoardTask.key: .title
            case \BoardTask.tableUpdatedMarker: .updated
            case \BoardTask.tableVotesMarker: .votes
            default: nil
            }
            if let order {
                if order != model.sort { model.sort = order; reversed = false } else { reversed = c.order == .reverse }
            }
        })
    }

    private static func comparator(_ kp: PartialKeyPath<BoardTask>, _ order: SortOrder) -> KeyPathComparator<BoardTask> {
        switch kp {
        case \BoardTask.order: KeyPathComparator(\BoardTask.order, order: order)
        case \BoardTask.tableDue: KeyPathComparator(\BoardTask.tableDue, order: order)
        case \BoardTask.tablePriority: KeyPathComparator(\BoardTask.tablePriority, order: order)
        case \BoardTask.tableUpdatedMarker: KeyPathComparator(\BoardTask.tableUpdatedMarker, order: order)
        case \BoardTask.tableVotesMarker: KeyPathComparator(\BoardTask.tableVotesMarker, order: order)
        default: KeyPathComparator(\BoardTask.title, order: order)
        }
    }
}

/// Sort keys for the Table's headers. The rows come sorted from the model (`BoardOrder`); these
/// key paths only say which header was clicked.
extension BoardTask {
    var tableDue: String { (dueDate ?? "9999") + (dueTime ?? "99") }
    var tableStart: String { startDate ?? "9999" }
    var tablePriority: Int { BoardOrder.rank[priority] ?? 4 }
    var tableUpdatedMarker: Double { createdAt }
    var tableVotesMarker: Int { 0 }
}

/// One table cell, drawn by column.
private struct BoardTableCell: View {
    enum Column { case title, key, list, assignees, due, start, priority, labels, checklist, votes, updated, field(BoardViewField) }
    let model: BoardModel
    let task: BoardTask
    let column: Column

    var body: some View {
        let t = task
        let store = model.store
        switch column {
        case .title:
            HStack(spacing: 6) {
                CompletionButton(done: t.done, title: t.title, size: 14, compact: true) { model.setDone([t.id]) }
                Text(t.title)
                    .font(.taskName)
                    .foregroundStyle(t.done ? Palette.tertiary : Palette.ink)
                    .strikethrough(t.done, color: Palette.tertiary)
                    .lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("board.table.\(t.key)")
        case .key: Text(t.key).monospacedDigit().foregroundStyle(Palette.secondary)
        case .list: Text(store.listName(t.listId))
        case .assignees:
            let people = store.people(t.assigneeIds)
            if people.isEmpty { none } else {
                HStack(spacing: 4) {
                    AvatarStack(names: people.map(\.name), size: 16)
                    if people.count == 1 { Text(people[0].firstName).lineLimit(1) }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(people.map(\.name).joined(separator: ", "))
            }
        case .due:
            if t.dueDate == nil { none } else { DueBadge(status: DueStatus(due: t.dueDate, time: t.dueTime, done: t.done, today: store.today), font: .callout) }
        case .start:
            if let s = t.startDate { Text(DueText.label(s, today: store.today)) } else { none }
        case .priority:
            if t.priority == "none" { none } else { PriorityFlag(priority: t.priority, showsLabel: true) }
        case .labels:
            let labels = store.labels(t.labelIds)
            if labels.isEmpty { none } else { HStack(spacing: 4) { ForEach(labels.prefix(3)) { LabelChip(name: $0.name, tone: $0.tone) } } }
        case .checklist:
            if t.checklistTotal == 0 { none } else { ProgressTag(done: t.checklistDone, total: t.checklistTotal) }
        case .votes:
            let n = model.extras.voteCount(t.id)
            if n == 0 { none } else { Text("\(n)").monospacedDigit() }
        case .updated:
            let at = model.extras.extra(t.id)?.updatedAt ?? t.createdAt
            if at > 0 { Text(RelTime.text(at)).foregroundStyle(Palette.secondary) } else { none }
        case .field(let f):
            let v = f.text(model.extras.extra(t.id)?.custom[f.id])
            if v.isEmpty { none } else if f.isNumeric { Text(v).monospacedDigit() } else { Text(v).lineLimit(1) }
        }
    }

    private var none: some View {
        Text("—").foregroundStyle(Palette.tertiary).accessibilityLabel("None")
    }
}
