import SwiftUI
import TaskeniKit

/// List view, as on the web: a white panel per list (folds away) of one-line rows with a
/// checkbox, the priority dot, the title, labels, due date, key and people; each list adds tasks
/// at its foot; long-press a row to move it.
struct BoardListView: View {
    let store: BoardStore
    @State private var folded: Set<String> = []
    @State private var addingIn: String?
    @State private var newTitle = ""
    @FocusState private var addFocused: Bool
    @Environment(\.horizontalSizeClass) private var hSize

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                ForEach(store.lists) { list in
                    let tasks = store.tasks(in: list.id)
                    VStack(alignment: .leading, spacing: 6) {
                        Button {
                            withAnimation(.snappy) { if folded.contains(list.id) { folded.remove(list.id) } else { folded.insert(list.id) } }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 10, weight: .semibold))
                                    .rotationEffect(.degrees(folded.contains(list.id) ? 0 : 90))
                                    .foregroundStyle(Theme.ink3)
                                Text(list.name).font(.geist(size: 13, weight: .medium, relativeTo: .footnote))
                                Text("\(tasks.count)").font(.geist(size: 12, relativeTo: .caption).monospacedDigit()).foregroundStyle(Theme.ink3)
                                Spacer()
                            }
                            .foregroundStyle(Theme.ink)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(list.name), \(tasks.count) tasks")
                        .accessibilityHint(folded.contains(list.id) ? "Shows the tasks" : "Hides the tasks")
                        if !folded.contains(list.id) {
                            VStack(spacing: 0) {
                                if tasks.isEmpty {
                                    Text("No tasks in this list yet.")
                                        .font(.geist(size: 13, relativeTo: .footnote))
                                        .foregroundStyle(Theme.ink3)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.horizontal, 14)
                                        .frame(minHeight: 40)
                                    Rectangle().fill(Web.borderSubtle).frame(height: 1)
                                }
                                ForEach(tasks) { task in
                                    NavigationLink(value: Route.task(task.key.isEmpty ? task.id : task.key)) {
                                        BoardListRow(task: task, store: store, dense: hSize == .regular)
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(task.id.hasPrefix("pending-"))
                                    .contextMenu { BoardTaskMenu(task: task, store: store) }
                                    Rectangle().fill(Web.borderSubtle).frame(height: 1)
                                }
                                addRow(list)
                            }
                            .webPanel()
                        }
                    }
                }
            }
            .padding(.horizontal, hSize == .regular ? 32 : 16)
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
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
                .font(.geist(size: 13.5, relativeTo: .subheadline))
                .padding(.horizontal, 14)
                .frame(minHeight: 40)
        } else {
            Button {
                addingIn = list.id
                addFocused = true
            } label: {
                Label("Add task", systemImage: "plus")
                    .font(.geist(size: 13, relativeTo: .footnote))
                    .foregroundStyle(Theme.ink2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

struct BoardListRow: View {
    let task: BoardTask
    let store: BoardStore
    var dense = true

    var body: some View {
        let labels = store.labels(task.labelIds)
        let people = store.people(task.assigneeIds)
        HStack(spacing: 10) {
            Button { store.setDone(task.id, !task.done) } label: {
                Image(systemName: task.done ? "checkmark.square.fill" : "square")
                    .font(.system(size: 15))
                    .foregroundStyle(task.done ? Theme.success : Theme.ink3)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(task.done ? "Mark not done" : "Mark done")
            if task.priority != "none" {
                Circle().fill(Theme.priority(task.priority)).frame(width: 7, height: 7)
                    .accessibilityLabel("\(task.priority.capitalized) priority")
            }
            Text(task.title)
                .font(.geist(size: 13.5, relativeTo: .subheadline))
                .foregroundStyle(task.done ? Theme.ink3 : Theme.ink)
                .strikethrough(task.done, color: Theme.ink3)
                .lineLimit(dense ? 1 : 2)
            Spacer(minLength: 8)
            if dense { ForEach(labels.prefix(2)) { LabelChip(name: $0.name, tone: $0.tone) } }
            if let due = task.dueDate { DueChip(due: due, time: task.dueTime, today: store.today, done: task.done) }
            if dense { Text(task.key).font(.geist(size: 12, relativeTo: .caption).monospacedDigit()).foregroundStyle(Theme.ink3).fixedSize() }
            if !people.isEmpty { AvatarStack(names: people.map(\.name), people: people, size: 22) }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 42)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: task.done ? "Mark not done" : "Mark done") { store.setDone(task.id, !task.done) }
    }
}
