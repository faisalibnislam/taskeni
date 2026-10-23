import SwiftUI
import TaskeniKit

/// A task as a card on the board: cover, title, labels, and one quiet line of what matters (due,
/// checklist, subtasks, files, people). Done tasks fade back with a strikethrough.
struct BoardCard: View {
    let task: BoardTask
    let store: BoardStore

    var body: some View {
        let labels = store.labels(task.labelIds)
        let people = store.people(task.assigneeIds)
        VStack(alignment: .leading, spacing: 0) {
            if let cover = task.coverUrl.flatMap(URL.init(string:)) {
                AsyncImage(url: cover) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        Theme.muted
                    }
                }
                .frame(height: 104)
                .frame(maxWidth: .infinity)
                .clipped()
                .accessibilityHidden(true)
            }
            // The web's TaskCard: labels, the title, priority and due, then the key, counts and people.
            VStack(alignment: .leading, spacing: 0) {
                if !labels.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(labels.prefix(3)) { LabelChip(name: $0.name, tone: $0.tone) }
                        if labels.count > 3 { Text("+\(labels.count - 3)").font(.geist(.caption2).weight(.medium)).foregroundStyle(Theme.ink3) }
                    }
                    .padding(.bottom, 8)
                }
                Text(task.title)
                    .font(.geist(size: 13, relativeTo: .subheadline))
                    .lineSpacing(2)
                    .foregroundStyle(task.done ? Theme.ink3 : Theme.ink)
                    .strikethrough(task.done, color: Theme.ink3)
                    .lineLimit(4)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if task.priority != "none" || task.dueDate != nil {
                    HStack(spacing: 6) {
                        if task.priority != "none" { PriorityFlag(priority: task.priority) }
                        if let due = task.dueDate { DueChip(due: due, time: task.dueTime, today: store.today, done: task.done) }
                    }
                    .padding(.top, 9)
                }
                CardMeta(task: task, people: people, today: store.today)
                    .padding(.top, 10)
            }
            .padding(12)
        }
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Theme.line))
        .shadow(color: .black.opacity(0.05), radius: 1, y: 1)
        .opacity(task.id.hasPrefix("pending-") ? 0.6 : 1)
        .contentShape(.dragPreview, RoundedRectangle(cornerRadius: 6, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the task")
    }
}

/// The bottom line of a card, as on the web: the task key, then checklist, subtasks and files,
/// then the people.
struct CardMeta: View {
    let task: BoardTask
    let people: [Person]
    let today: String

    var body: some View {
        HStack(spacing: 10) {
            Text(task.key).font(.geist(size: 12, relativeTo: .caption).monospacedDigit()).foregroundStyle(Theme.ink3)
            Spacer(minLength: 0)
            if task.checklistTotal > 0 {
                meta("checkmark.circle", "\(task.checklistDone)/\(task.checklistTotal)", done: task.checklistDone == task.checklistTotal)
            }
            if task.subtasksTotal > 0 {
                meta("square.stack.3d.up", "\(task.subtasksDone)/\(task.subtasksTotal)", done: task.subtasksDone == task.subtasksTotal)
            }
            if task.files > 0 { meta("paperclip", "\(task.files)", done: false) }
            if !people.isEmpty { AvatarStack(names: people.map(\.name), people: people, size: 22) }
        }
    }

    private func meta(_ icon: String, _ text: String, done: Bool) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon).font(.geist(.caption2).weight(.semibold))
            Text(text).font(.geist(.caption).monospacedDigit())
        }
        .foregroundStyle(done ? Theme.success : Theme.ink3)
    }
}

/// Long-press actions for a task anywhere on the board.
struct BoardTaskMenu: View {
    let task: BoardTask
    let store: BoardStore

    var body: some View {
        Button { store.setDone(task.id, !task.done) } label: {
            Label(task.done ? "Mark not done" : "Mark done", systemImage: task.done ? "arrow.uturn.backward.circle" : "checkmark.circle")
        }
        Menu {
            ForEach(store.lists) { list in
                Button { store.move(task.id, to: list.id, index: nil) } label: {
                    if list.id == task.listId { Label(list.name, systemImage: "checkmark") } else { Text(list.name) }
                }
                .disabled(list.id == task.listId)
            }
        } label: { Label("Move to", systemImage: "arrow.right.square") }
        .plainMenu()
        Divider()
        Button {
            Clipboard.copy(store.taskURL(task))
            Haptics.tap()
        } label: { Label("Copy link", systemImage: "link") }
        ShareLink(item: store.taskURL(task)) { Label("Share", systemImage: "square.and.arrow.up") }
    }
}
