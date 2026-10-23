import SwiftUI
import TaskeniKit

/// List view: every task in one column, grouped by list. Sections fold away; swipe right to
/// complete, long-press to move; each section adds tasks at its foot.
struct BoardListView: View {
    let store: BoardStore
    @State private var folded: Set<String> = []
    @State private var addingIn: String?
    @State private var newTitle = ""
    @FocusState private var addFocused: Bool

    var body: some View {
        List {
            ForEach(store.lists) { list in
                let tasks = store.tasks(in: list.id)
                Section {
                    if !folded.contains(list.id) {
                        ForEach(tasks) { task in
                            NavigationLink(value: Route.task(task.key.isEmpty ? task.id : task.key)) {
                                BoardListRow(task: task, store: store)
                            }
                            .disabled(task.id.hasPrefix("pending-"))
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                Button { store.setDone(task.id, !task.done) } label: {
                                    Label(task.done ? "Not done" : "Done", systemImage: task.done ? "arrow.uturn.backward" : "checkmark")
                                }
                                .tint(task.done ? Theme.ink3 : Theme.success)
                            }
                            .contextMenu { BoardTaskMenu(task: task, store: store) }
                            .cardRow()
                        }
                        addRow(list)
                    }
                } header: {
                    Button {
                        withAnimation(.snappy) { if folded.contains(list.id) { folded.remove(list.id) } else { folded.insert(list.id) } }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "chevron.right")
                                .font(.geist(.caption).weight(.bold))
                                .rotationEffect(.degrees(folded.contains(list.id) ? 0 : 90))
                            Text(list.name).font(.geist(.subheadline).weight(.semibold))
                            Text("\(tasks.count)").font(.geist(.caption).monospacedDigit()).foregroundStyle(Theme.ink3)
                            Spacer()
                        }
                        .foregroundStyle(Theme.ink)
                        .textCase(nil)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(list.name), \(tasks.count) tasks")
                    .accessibilityHint(folded.contains(list.id) ? "Shows the tasks" : "Hides the tasks")
                }
            }
        }
        .groupedList()
        .scrollContentBackground(.hidden)
    }

    @ViewBuilder
    private func addRow(_ list: BoardDetail.List) -> some View {
        if addingIn == list.id {
            TextField("New task in \(list.name)", text: $newTitle)
                .focused($addFocused)
                .submitLabel(.done)
                .onSubmit {
                    store.addTask(newTitle, list: list.id)
                    newTitle = ""
                    addFocused = true
                }
                .onChange(of: addFocused) { _, focused in if !focused && newTitle.isEmpty { addingIn = nil } }
                .cardRow()
        } else {
            Button {
                addingIn = list.id
                addFocused = true
            } label: {
                Label("Add task", systemImage: "plus").foregroundStyle(Theme.ink2)
            }
            .cardRow()
        }
    }
}

struct BoardListRow: View {
    let task: BoardTask
    let store: BoardStore

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            CheckCircle(done: task.done) { store.setDone(task.id, !task.done) }
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(task.title)
                        .font(.geist(.body))
                        .foregroundStyle(task.done ? Theme.ink3 : Theme.ink)
                        .strikethrough(task.done, color: Theme.ink3)
                        .lineLimit(3)
                    Spacer(minLength: 0)
                    if task.priority != "none" { PriorityFlag(priority: task.priority) }
                }
                let labels = store.labels(task.labelIds)
                if !labels.isEmpty {
                    HStack(spacing: 4) { ForEach(labels.prefix(3)) { LabelChip(name: $0.name, tone: $0.tone) } }
                }
                HStack(spacing: 8) {
                    if let due = task.dueDate { DueChip(due: due, time: task.dueTime, today: store.today, done: task.done) }
                    CardMeta(task: task, people: store.people(task.assigneeIds), today: store.today)
                }
            }
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: task.done ? "Mark not done" : "Mark done") { store.setDone(task.id, !task.done) }
    }
}
