import SwiftUI
import TaskeniKit

/// A task as a card on the board (DS.TaskCard): cover, labels, the title, priority and due, then
/// checklist, subtasks, files and people on the right. Done tasks fade back with a strikethrough.
struct BoardCard: View {
    let task: BoardTask
    let store: BoardStore
    var dragging = false

    var body: some View {
        let labels = store.labels(task.labelIds)
        let people = store.people(task.assigneeIds)
        let shape = RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            if let cover = task.coverUrl.flatMap(URL.init(string:)) {
                AsyncImage(url: cover) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() } else { TK.muted }
                }
                .frame(height: 76)
                .frame(maxWidth: .infinity)
                .clipped()
                .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 0) {
                if !labels.isEmpty {
                    FlowLayout(spacing: 4, lineSpacing: 4) {
                        ForEach(labels) { LabelChip(name: $0.name, tone: $0.tone) }
                    }
                    .padding(.bottom, 8)
                }
                Text(task.title)
                    .font(TK.Font.of(13, .regular, .subheadline))
                    .lineSpacing(2.5)
                    .foregroundStyle(task.done ? TK.ink3 : TK.ink)
                    .strikethrough(task.done, color: TK.ink3)
                    .lineLimit(5)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if task.priority != "none" || task.dueDate != nil {
                    HStack(spacing: 6) {
                        PriorityFlag(priority: task.priority)
                        if let due = task.dueDate { DueChip(due: due, time: task.dueTime, today: store.today, done: task.done) }
                    }
                    .padding(.top, 9)
                }
                CardMeta(task: task, people: people, today: store.today)
            }
            .padding(12)
        }
        .background(TK.surface, in: shape)
        .clipShape(shape)
        .overlay(shape.strokeBorder(TK.borderSubtle))
        .tkShadow(dragging ? .drag : .xs)
        .rotationEffect(.degrees(dragging ? -1.4 : 0))
        .opacity(task.id.hasPrefix("pending-") ? 0.6 : 1)
        .contentShape(.dragPreview, shape)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the task")
    }
}

/// The bottom line of a card, as on the web: checklist, subtasks and files, then the people, all
/// on the right. Nothing when there's nothing to show.
struct CardMeta: View {
    let task: BoardTask
    let people: [Person]
    let today: String

    var body: some View {
        if task.checklistTotal > 0 || task.subtasksTotal > 0 || task.files > 0 || !people.isEmpty {
            HStack(spacing: 10) {
                Spacer(minLength: 0)
                if task.files > 0 { meta("paperclip", "\(task.files)", done: false) }
                if task.checklistTotal > 0 {
                    meta("circle-check", "\(task.checklistDone)/\(task.checklistTotal)", done: task.checklistDone == task.checklistTotal)
                }
                if task.subtasksTotal > 0 {
                    meta("list", "\(task.subtasksDone)/\(task.subtasksTotal)", done: task.subtasksDone == task.subtasksTotal)
                }
                if !people.isEmpty { AvatarStack(names: people.map(\.name), people: people, size: 22) }
            }
            .padding(.top, 10)
        }
    }

    private func meta(_ icon: String, _ text: String, done: Bool) -> some View {
        HStack(spacing: 3) {
            TKIcon(icon, size: 13)
            Text(text).font(TK.Font.labelSm).monospacedDigit()
        }
        .foregroundStyle(done ? TK.success : TK.ink3)
    }
}

/// A task's actions anywhere on the board, as the web's card menu (a custom sheet of rows).
struct BoardTaskMenu: View {
    let task: BoardTask
    let store: BoardStore
    @Environment(\.tkDismiss) private var dismiss
    @State private var moving = false
    @State private var sharing = false

    var body: some View {
        VStack(spacing: 0) {
            if moving {
                ForEach(store.lists) { list in
                    TKMenuRow(icon: list.id == store.completionListId ? "circle-check" : "columns-3", title: list.name, checked: list.id == task.listId) {
                        dismiss()
                        if list.id != task.listId { store.move(task.id, to: list.id, index: nil) }
                    }
                }
            } else {
                TKMenuRow(icon: task.done ? "repeat" : "circle-check", title: task.done ? "Mark not done" : "Mark done") {
                    dismiss()
                    store.setDone(task.id, !task.done)
                }
                TKMenuRow(icon: "arrow-right", title: "Move to", detail: store.listName(task.listId)) {
                    tkWithAnimation(TK.Motion.normal) { moving = true }
                }
                TKMenuRow(icon: "link", title: "Copy link") {
                    dismiss()
                    Clipboard.copy(store.taskURL(task))
                    AppState.shared.toast = ToastMessage(text: "Link copied", icon: "link")
                }
                TKMenuRow(icon: "share-2", title: "Share") { sharing = true }
            }
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 16)
        .sheet(isPresented: $sharing) { ShareSheet(items: [store.taskURL(task)]).presentationDetents([.medium, .large]) }
    }
}

extension View {
    /// Press and hold for the task's actions (the web's card menu), in a custom sheet.
    func boardTaskMenu(_ task: BoardTask, store: BoardStore) -> some View {
        modifier(BoardTaskMenuHost(task: task, store: store))
    }
}

private struct BoardTaskMenuHost: ViewModifier {
    let task: BoardTask
    let store: BoardStore
    @State private var open = false

    func body(content: Content) -> some View {
        content
            .simultaneousGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                Haptics.tap()
                open = true
            })
            .accessibilityAction(named: "Actions") { open = true }
            .tkSheet(isPresented: $open, title: task.title) { BoardTaskMenu(task: task, store: store) }
    }
}
