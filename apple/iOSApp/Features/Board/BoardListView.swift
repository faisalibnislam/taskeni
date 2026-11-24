import SwiftUI
import TaskeniKit

/// The List view: one section per list, folding open and shut, with task rows, swipe actions,
/// drag to reorder and an Add Task row at the end of each list.
struct BoardListView: View {
    let store: BoardStore
    @State private var folded: Set<String> = []
    @State private var addingIn: String?
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        List {
            ForEach(Array(store.lists.enumerated()), id: \.element.id) { index, list in
                let tasks = store.tasks(in: list.id)
                Section {
                    if !folded.contains(list.id) {
                        ForEach(tasks) { task in
                            BoardListRow(task: task, store: store, next: nextList(after: index))
                        }
                        .onMove { from, to in move(tasks, from: from, to: to, list: list.id) }
                        if tasks.isEmpty, addingIn != list.id {
                            Text(store.filtersActive || !store.search.isEmpty ? "No matching tasks." : "No tasks in this list yet.")
                                .font(.subheadline)
                                .foregroundStyle(Palette.tertiary)
                                .cellBackground()
                        }
                        addRow(list)
                    }
                } header: {
                    header(list, index: index, count: tasks.count)
                }
            }
        }
        .listStyle(.insetGrouped)
        .groupedPage()
        .refreshable { await store.load(quietly: true) }
        .onChange(of: focused) { _, on in
            if !on, draft.trimmingCharacters(in: .whitespaces).isEmpty { addingIn = nil }
        }
    }

    private func nextList(after index: Int) -> BoardDetail.List? {
        index + 1 < store.lists.count ? store.lists[index + 1] : nil
    }

    private func header(_ list: BoardDetail.List, index: Int, count: Int) -> some View {
        let isFolded = folded.contains(list.id)
        return Button {
            Motion.perform {
                if isFolded { folded.remove(list.id) } else { folded.insert(list.id) }
            }
        } label: {
            HStack(spacing: 8) {
                Circle().fill(Palette.list(index)).frame(width: 10, height: 10)
                Text(list.name).font(.headline).foregroundStyle(Palette.ink)
                Text("\(count)").font(.subheadline).monospacedDigit().foregroundStyle(Palette.secondary)
                Spacer(minLength: 8)
                Image(lucide: "chevron-down", size: 18)
                    .foregroundStyle(Palette.secondary)
                    .rotationEffect(.degrees(isFolded ? -90 : 0))
            }
            .frame(minHeight: Metrics.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .textCase(nil)
        .accessibilityLabel(String(localized: "\(list.name), \(count) tasks"))
        .accessibilityValue(isFolded ? String(localized: "Collapsed") : String(localized: "Expanded"))
        .accessibilityHint(isFolded ? String(localized: "Shows the tasks") : String(localized: "Hides the tasks"))
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private func addRow(_ list: BoardDetail.List) -> some View {
        if addingIn == list.id {
            TextField(String(localized: "New task in \(list.name)"), text: $draft)
                .font(.taskName)
                .focused($focused)
                .submitLabel(.next)
                .onSubmit {
                    store.addTask(draft, list: list.id)
                    draft = ""
                    focused = true
                }
                .accessibilityIdentifier("board.newTask")
                .cellBackground()
        } else {
            Button {
                draft = ""
                addingIn = list.id
                focused = true
            } label: {
                Label("Add Task", lucide: "plus").foregroundStyle(Palette.secondary)
            }
            .cellBackground()
        }
    }

    /// `onMove` offsets count the row being moved; the store wants its place among the others.
    private func move(_ tasks: [BoardTask], from: IndexSet, to: Int, list: String) {
        guard let i = from.first, tasks.indices.contains(i) else { return }
        // Filters may hide tasks: place relative to the visible neighbour, in the full list.
        let all = store.tasks.filter { $0.listId == list && $0.id != tasks[i].id }.sorted { $0.order < $1.order }
        let visible = tasks.filter { $0.id != tasks[i].id }
        let slot = i < to ? to - 1 : to
        let index: Int? = slot < visible.count ? all.firstIndex { $0.id == visible[slot].id } : nil
        store.move(tasks[i].id, to: list, index: index)
    }
}

/// A board task in the List view (and the Calendar's agenda): the shared task row, built from
/// the board's values, with Done on a leading swipe and Move to the next list on a trailing one.
struct BoardListRow: View {
    let task: BoardTask
    let store: BoardStore
    var next: BoardDetail.List? = nil
    var showsList = false

    var body: some View {
        let labels = store.labels(task.labelIds)
        NavigationLink(value: task.boardRoute) {
            TaskRowContent(
                title: task.title,
                done: task.done,
                due: DueStatus(due: task.dueDate, time: task.dueTime, done: task.done, today: store.today),
                priority: task.priority,
                board: showsList ? store.listName(task.listId) : nil,
                key: task.key.isEmpty ? nil : task.key,
                assignees: store.people(task.assigneeIds).map(\.name),
                labels: labels.map { ($0.name, $0.tone) },
                checklist: task.checklistTotal > 0 ? (task.checklistDone, task.checklistTotal) : nil,
                toggle: task.isBoardPending ? nil : { store.setDone(task.id, !task.done, feedback: false) }
            )
            .opacity(task.isBoardPending ? 0.6 : 1)
        }
        .disabled(task.isBoardPending)
        .cellBackground()
        .accessibilityIdentifier("board.row.\(task.id)")
        .boardTaskAccessibilityActions(task, store: store)
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button { store.setDone(task.id, !task.done) } label: {
                Label(task.done ? String(localized: "Reopen") : String(localized: "Done"), lucide: task.done ? "rotate-ccw" : "check")
            }
            .tint(Palette.swipeDone)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if let next {
                Button { store.move(task.id, to: next.id, index: nil) } label: {
                    Label(String(localized: "Move to \(next.name)"), lucide: "arrow-right")
                }
                .tint(Palette.swipeInfo)
            }
        }
        .contextMenu { BoardTaskMenu(task: task, store: store) }
    }
}
