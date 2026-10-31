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
            LazyVStack(alignment: .leading, spacing: 22) {
                ForEach(store.lists) { list in
                    let tasks = store.tasks(in: list.id)
                    VStack(alignment: .leading, spacing: 10) {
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
                                        .padding(.vertical, 14)
                                    Rectangle().fill(TK.borderSubtle).frame(height: 1)
                                }
                                ForEach(tasks) { task in
                                    NavigationLink(value: Route.task(task.key.isEmpty ? task.id : task.key)) {
                                        BoardListRow(task: task, store: store, dense: hSize == .regular)
                                    }
                                    .buttonStyle(TKRowPressStyle(radius: 0))
                                    .disabled(task.id.hasPrefix("pending-"))
                                    .boardTaskMenu(task, store: store)
                                    Rectangle().fill(TK.borderSubtle).frame(height: 1)
                                }
                                addRow(list)
                            }
                            .tkCard(padding: 0)
                            .clipShape(RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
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
                HStack(spacing: 6) {
                    TKIcon("plus", size: 15)
                    Text("Add task").font(TK.Font.bodySm)
                }
                .foregroundStyle(TK.ink3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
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
    /// Kept for callers; the row reads the same everywhere.
    var dense = true

    var body: some View {
        let labels = store.labels(task.labelIds)
        let people = store.people(task.assigneeIds)
        let due = task.dueDate.map { DueWords($0, time: task.dueTime, today: store.today, done: task.done) }
        HStack(alignment: .top, spacing: 4) {
            Button {
                Haptics.success()
                store.setDone(task.id, !task.done)
            } label: {
                CompletionCircle(done: task.done).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, -10)
            .accessibilityLabel(task.done ? "Mark not done" : "Mark done")
            VStack(alignment: .leading, spacing: 3) {
                Text(task.title)
                    .font(TK.Font.body)
                    .foregroundStyle(task.done ? TK.ink3 : TK.ink)
                    .strikethrough(task.done, color: TK.ink3)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if due != nil || !labels.isEmpty || task.checklistTotal > 0 {
                    HStack(spacing: 8) {
                        if let due { Text(due.text).foregroundStyle(due.tint) }
                        if task.checklistTotal > 0 {
                            Label("\(task.checklistDone)/\(task.checklistTotal)", systemImage: "checklist")
                                .labelStyle(.titleAndIcon)
                                .foregroundStyle(TK.ink3)
                                .accessibilityLabel("Checklist \(task.checklistDone) of \(task.checklistTotal)")
                        }
                        ForEach(labels.prefix(2)) { LabelChip(name: $0.name, tone: $0.tone) }
                    }
                    .font(TK.Font.subheadline)
                    .lineLimit(1)
                }
            }
            if let flag = PriorityGlyph(task.priority) { flag.padding(.top, 4) }
            if let p = people.first {
                Avatar(name: p.name, color: p.color, image: p.avatar, size: 24).padding(.leading, 4)
            }
        }
        .padding(.leading, 6)
        .padding(.trailing, 12)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: task.done ? "Mark not done" : "Mark done") { store.setDone(task.id, !task.done) }
    }
}
