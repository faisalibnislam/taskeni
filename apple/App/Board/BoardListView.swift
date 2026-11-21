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
            LazyVStack(alignment: .leading, spacing: 24) {
                ForEach(store.lists) { list in
                    let tasks = store.tasks(in: list.id)
                    VStack(alignment: .leading, spacing: 12) {
                        Button {
                            tkWithAnimation(TK.Motion.normal) { if folded.contains(list.id) { folded.remove(list.id) } else { folded.insert(list.id) } }
                        } label: {
                            HStack(spacing: 8) {
                                TKIcon("chevron-right", size: 14)
                                    .rotationEffect(.degrees(folded.contains(list.id) ? 0 : 90))
                                    .foregroundStyle(TK.ink3)
                                Text(list.name).font(TK.Font.label).foregroundStyle(TK.ink2)
                                Text("\(tasks.count)").font(TK.Font.labelSm).monospacedDigit().foregroundStyle(TK.ink3)
                                Spacer()
                            }
                            .frame(minHeight: 28)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(list.name), \(tasks.count) tasks")
                        .accessibilityHint(folded.contains(list.id) ? "Shows the tasks" : "Hides the tasks")
                        if !folded.contains(list.id) {
                            VStack(spacing: 0) {
                                if tasks.isEmpty {
                                    Text("No tasks in this list yet.")
                                        .font(TK.Font.bodySm)
                                        .foregroundStyle(TK.ink3)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 16)
                                    Rectangle().fill(TK.borderSubtle).frame(height: 1)
                                }
                                ForEach(tasks) { task in
                                    NavigationLink(value: Route.task(task.key.isEmpty ? task.id : task.key)) {
                                        BoardListRow(task: task, store: store, dense: hSize == .regular)
                                    }
                                    .buttonStyle(TKRowPressStyle(radius: 0))
                                    .tkZoomSource(task.key.isEmpty ? task.id : task.key)
                                    .disabled(task.id.hasPrefix("pending-"))
                                    .boardTaskMenu(task, store: store)
                                    Rectangle().fill(TK.borderSubtle).frame(height: 1)
                                }
                                addRow(list)
                            }
                            .tkCard(padding: 0, radius: TK.R.list)
                            .clipShape(RoundedRectangle(cornerRadius: TK.R.list, style: .continuous))
                        }
                    }
                }
            }
            .padding(.horizontal, hSize == .regular ? 32 : TK.pagePad)
            .padding(.top, 4)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private func addRow(_ list: BoardDetail.List) -> some View {
        if addingIn == list.id {
            TextField("", text: $newTitle, prompt: Text("New task in \(list.name)").foregroundStyle(TK.placeholder))
                .focused($addFocused)
                .submitLabel(.done)
                .onSubmit {
                    store.addTask(newTitle, list: list.id)
                    newTitle = ""
                    addFocused = true
                }
                .onChange(of: addFocused) { _, focused in if !focused && newTitle.isEmpty { addingIn = nil } }
                .font(TK.Font.bodySm)
                .foregroundStyle(TK.ink)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
        } else {
            Button {
                addingIn = list.id
                addFocused = true
            } label: {
                HStack(spacing: 8) {
                    TKIcon("plus", size: 15)
                    Text("Add task").font(TK.Font.bodySm)
                }
                .foregroundStyle(TK.ink3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(TKRowPressStyle(radius: 0))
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
        HStack(spacing: 12) {
            Button {
                Haptics.success()
                store.setDone(task.id, !task.done)
            } label: {
                TKCheckbox(on: task.done).frame(width: 28, height: 44).tkHitArea(8)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(task.done ? "Mark not done" : "Mark done")
            if task.priority != "none" {
                Circle().fill(TK.priority(task.priority).dot).frame(width: 7, height: 7)
                    .accessibilityLabel("\(task.priority.capitalized) priority")
            }
            Text(task.title)
                .font(TK.Font.taskTitleSm)
                .foregroundStyle(task.done ? TK.ink3 : TK.ink)
                .strikethrough(task.done, color: TK.ink3)
                .lineLimit(dense ? 1 : 2)
                .frame(maxWidth: .infinity, alignment: .leading)
            if task.checklistTotal > 0 && dense {
                HStack(spacing: 3) {
                    TKIcon("circle-check", size: 13)
                    Text("\(task.checklistDone)/\(task.checklistTotal)").font(TK.Font.labelSm).monospacedDigit()
                }
                .foregroundStyle(TK.ink3)
            }
            if dense { ForEach(labels.prefix(2)) { LabelChip(name: $0.name, tone: $0.tone) } }
            if let due = task.dueDate { DueChip(due: due, time: task.dueTime, today: store.today, done: task.done) }
            if let p = people.first {
                Avatar(name: p.name, color: p.color, image: p.avatar, size: 24)
            } else {
                Color.clear.frame(width: 24, height: 24)
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, 12)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: task.done ? "Mark not done" : "Mark done") { store.setDone(task.id, !task.done) }
    }
}
