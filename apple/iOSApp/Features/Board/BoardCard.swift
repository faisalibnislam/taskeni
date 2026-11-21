import SwiftUI
import TaskeniKit

/// A task as a card in a board column: labels, the name in Geist, then due date, priority,
/// checklist, subtasks, files and the people on it. Tapping it opens the task.
struct BoardCard: View {
    let task: BoardTask
    let store: BoardStore
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let labels = store.labels(task.labelIds)
        let people = store.people(task.assigneeIds)
        VStack(alignment: .leading, spacing: 8) {
            if let cover = task.coverUrl, let url = URL(string: cover) {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Palette.raised
                }
                .frame(height: 76)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)
            }
            if !labels.isEmpty {
                HStack(spacing: 4) {
                    ForEach(labels.prefix(3)) { LabelChip(name: $0.name, tone: $0.tone) }
                    if labels.count > 3 {
                        Text("+\(labels.count - 3)").font(.caption).foregroundStyle(Palette.secondary)
                    }
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if task.done {
                    Icon("circle-check", size: 16, relativeTo: .body).foregroundStyle(Palette.success)
                }
                Text(task.title)
                    .font(.taskName)
                    .foregroundStyle(task.done ? Palette.tertiary : Palette.ink)
                    .strikethrough(task.done, color: Palette.tertiary)
                    .lineLimit(typeSize.isAccessibilitySize ? 8 : 5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                // With nothing else to show, the people sit beside the name.
                if !hasMeta, !typeSize.isAccessibilitySize { avatars(people) }
            }
            if hasMeta || typeSize.isAccessibilitySize { meta(people: people) }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .opacity(task.id.hasPrefix("pending-") ? 0.6 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(BoardTaskSpeech.label(task, store: store))
        .accessibilityHint(task.id.hasPrefix("pending-") ? String(localized: "Saving") : String(localized: "Opens the task"))
    }

    private var hasMeta: Bool {
        task.dueDate != nil || task.priority != "none" || task.checklistTotal > 0 || task.subtasksTotal > 0 || task.files > 0
    }

    @ViewBuilder private func meta(people: [Person]) -> some View {
        let due = DueStatus(due: task.dueDate, time: task.dueTime, done: task.done, today: store.today)
        if hasMeta || !people.isEmpty {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    metaItems(due)
                    Spacer(minLength: 0)
                    avatars(people)
                }
                VStack(alignment: .leading, spacing: 4) {
                    metaItems(due)
                    avatars(people)
                }
            }
        }
    }

    @ViewBuilder private func metaItems(_ due: DueStatus) -> some View {
        DueBadge(status: due)
        PriorityFlag(priority: task.priority)
        ProgressTag(done: task.checklistDone, total: task.checklistTotal)
        ProgressTag(done: task.subtasksDone, total: task.subtasksTotal, icon: "git-branch")
        if task.files > 0 {
            HStack(spacing: 3) {
                Icon("paperclip", size: 13, relativeTo: .footnote)
                Text("\(task.files)").monospacedDigit()
            }
            .font(.footnote)
            .foregroundStyle(Palette.secondary)
        }
    }

    @ViewBuilder private func avatars(_ people: [Person]) -> some View {
        if !people.isEmpty {
            AvatarStack(names: people.map(\.name), size: 22)
        }
    }
}

/// What VoiceOver reads for a board task: name, state, due date, priority, list and people.
enum BoardTaskSpeech {
    @MainActor static func label(_ task: BoardTask, store: BoardStore, showsList: Bool = false) -> String {
        var parts = [task.title]
        if task.done { parts.append(String(localized: "Done")) }
        let due = DueStatus(due: task.dueDate, time: task.dueTime, done: task.done, today: store.today)
        if due.kind != .none { parts.append(due.spoken) }
        if task.priority != "none" { parts.append(String(localized: "\(Palette.priority(task.priority).label) priority")) }
        if showsList { parts.append(store.listName(task.listId)) }
        let labels = store.labels(task.labelIds).map(\.name)
        if !labels.isEmpty { parts.append(labels.formatted(.list(type: .and))) }
        if task.checklistTotal > 0 { parts.append(String(localized: "Checklist \(task.checklistDone) of \(task.checklistTotal)")) }
        let people = store.people(task.assigneeIds).map(\.name)
        if !people.isEmpty { parts.append(String(localized: "Assigned to \(people.formatted(.list(type: .and)))")) }
        return parts.joined(separator: ", ")
    }
}

/// A board task's menu (context menus in every view): done, move to another list, move to the
/// top or bottom of its list (Board view), copy and share its link.
struct BoardTaskMenu: View {
    let task: BoardTask
    let store: BoardStore
    var reorder = false

    var body: some View {
        let state = AppState.shared
        Button {
            store.setDone(task.id, !task.done)
        } label: {
            Label(task.done ? String(localized: "Mark as Not Done") : String(localized: "Mark as Done"), lucide: task.done ? "rotate-ccw" : "circle-check")
        }
        Menu {
            ForEach(store.lists) { list in
                Button {
                    store.move(task.id, to: list.id, index: nil)
                } label: {
                    if list.id == task.listId { Label(list.name, lucide: "check") } else { Text(list.name) }
                }
                .disabled(list.id == task.listId)
            }
        } label: {
            Label("Move To", lucide: "arrow-right")
        }
        if reorder {
            let siblings = store.tasks(in: task.listId)
            let i = siblings.firstIndex { $0.id == task.id } ?? 0
            if i > 0 {
                Button { store.move(task.id, to: task.listId, index: 0) } label: { Label("Move to Top", lucide: "arrow-up") }
            }
            if i < siblings.count - 1 {
                Button { store.move(task.id, to: task.listId, index: nil) } label: { Label("Move to Bottom", lucide: "chevron-down") }
            }
        }
        Divider()
        let url = store.taskURL(task)
        Button {
            Clipboard.copy(url)
            state.toast = ToastMessage(text: String(localized: "Link copied"), icon: "link")
        } label: { Label("Copy Link", lucide: "link") }
        ShareLink(item: url, subject: Text(task.title)) { Label("Share…", lucide: "share-2") }
    }
}

extension View {
    /// The task menu's actions for VoiceOver (on a row or card combined into one element).
    func boardTaskAccessibilityActions(_ task: BoardTask, store: BoardStore) -> some View {
        accessibilityActions {
            Button(task.done ? String(localized: "Mark as Not Done") : String(localized: "Mark as Done")) { store.setDone(task.id, !task.done) }
            ForEach(store.lists.filter { $0.id != task.listId }) { list in
                Button(String(localized: "Move to \(list.name)")) { store.move(task.id, to: list.id, index: nil) }
            }
        }
    }
}

/// The route to a board task's page.
extension BoardTask {
    var boardRoute: Route { .task(key.isEmpty ? id : key) }
    var isBoardPending: Bool { id.hasPrefix("pending-") }
}

/// A field that adds tasks one after another: Return adds the task and keeps the keyboard up for
/// the next one. Quick-add syntax works (dates, !priority, @person, #label).
struct BoardComposer: View {
    let placeholder: String
    @Binding var text: String
    var focus: FocusState<Bool>.Binding
    let submit: (String) -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField(placeholder, text: $text, axis: .vertical)
                .font(.taskName)
                .lineLimit(1...5)
                .focused(focus)
                .submitLabel(.next)
                .padding(10)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityIdentifier("board.newTask")
                .onChange(of: text) { _, new in
                    // Return types a newline in a multi-line field: take it as "add".
                    guard new.contains("\n") else { return }
                    text = new.replacingOccurrences(of: "\n", with: "")
                    commit()
                }
            HStack {
                Button("Add Task", action: commit)
                    .buttonStyle(.borderedProminent)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("board.addTask")
                Button("Cancel", role: .cancel, action: cancel)
                    .buttonStyle(.borderless)
                    .frame(minHeight: Metrics.touch)
            }
        }
    }

    private func commit() {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        submit(t)
        text = ""
        focus.wrappedValue = true
    }
}
