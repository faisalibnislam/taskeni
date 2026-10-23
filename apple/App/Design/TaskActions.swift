import SwiftUI
import TaskeniKit

/// Swipe actions and the long-press menu shared by every native task list.
struct TaskActions: ViewModifier {
    @Environment(Router.self) private var router
    let task: TaskSummary
    @Bindable var state: AppState
    @Environment(\.openWindow) private var openWindow
    @Environment(\.supportsMultipleWindows) private var multipleWindows

    func body(content: Content) -> some View {
        content
            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                Button {
                    state.toggleDone(task)
                } label: {
                    Label(task.done ? "Reopen" : "Done", systemImage: task.done ? "arrow.uturn.backward" : "checkmark")
                }
                .tint(task.done ? .orange : Color(platform: PlatformColor(hex: 0x92A96B)))
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button {
                    Haptics.tap()
                    state.reschedule(task, to: DueText.nextWeek(from: state.today))
                } label: { Label("Next week", systemImage: "calendar.badge.clock") }
                    .tint(Color(platform: PlatformColor(hex: 0x7AB5BA)))
                Button {
                    Haptics.tap()
                    state.reschedule(task, to: DueText.add(1, to: state.today))
                } label: { Label("Tomorrow", systemImage: "sun.max") }
                    .tint(Color(platform: PlatformColor(hex: 0xE3C534)))
            }
            .contextMenu {
                Button { state.toggleDone(task) } label: {
                    Label(task.done ? "Mark not done" : "Mark done", systemImage: task.done ? "circle" : "checkmark.circle")
                }
                Menu {
                    Button("Today") { state.reschedule(task, to: state.today) }
                    Button("Tomorrow") { state.reschedule(task, to: DueText.add(1, to: state.today)) }
                    Button("Next week") { state.reschedule(task, to: DueText.nextWeek(from: state.today)) }
                    if task.dueDate != nil {
                        Divider()
                        Button("Remove due date", role: .destructive) { state.reschedule(task, to: nil) }
                    }
                } label: { Label("Reschedule", systemImage: "calendar") }
                .plainMenu()
                Menu {
                    ForEach(Theme.priorities, id: \.value) { p in
                        Button {
                            state.setPriority(task, p.value)
                        } label: {
                            if task.priority == p.value { Label(p.label, systemImage: "checkmark") } else { Text(p.label) }
                        }
                    }
                } label: { Label("Priority", systemImage: "flag") }
                .plainMenu()
                Divider()
                Button { router.openBoard(task.boardId) } label: { Label("Open \(task.board)", systemImage: "square.grid.2x2") }
                if multipleWindows {
                    Button { openWindow(value: task.key) } label: { Label("Open in New Window", systemImage: "macwindow.badge.plus") }
                }
                Button {
                    Clipboard.copy(state.taskURL(task.boardId, task.id))
                    state.toast = ToastMessage(text: "Link copied", icon: "link")
                } label: { Label("Copy Link", systemImage: "link") }
                ShareLink(item: state.taskURL(task.boardId, task.id), subject: Text(task.title)) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
            } preview: {
                TaskPreview(task: task, today: state.today)
            }
            .draggable(state.taskURL(task.boardId, task.id))
    }
}

extension View {
    func taskActions(_ task: TaskSummary, state: AppState) -> some View { modifier(TaskActions(task: task, state: state)) }
}

/// Long-press preview of a task.
struct TaskPreview: View {
    let task: TaskSummary
    let today: String
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(task.key).font(.geist(.caption).monospacedDigit()).foregroundStyle(Theme.ink3)
                Text("·").foregroundStyle(Theme.ink3)
                Text(task.board).font(.geist(.caption)).foregroundStyle(Theme.ink3)
                if !task.list.isEmpty {
                    Image(systemName: "chevron.right").font(.geist(.caption2)).foregroundStyle(Theme.ink3)
                    Text(task.list).font(.geist(.caption)).foregroundStyle(Theme.ink3)
                }
            }
            Text(task.title).font(.geist(.title3).weight(.semibold)).foregroundStyle(Theme.ink)
            HStack(spacing: 10) {
                if let due = task.dueDate { DueChip(due: due, time: task.dueTime, today: today, done: task.done) }
                PriorityFlag(priority: task.priority)
                Spacer()
                AvatarStack(names: task.assignees)
            }
        }
        .padding(18)
        .frame(width: 320, alignment: .leading)
        .background(Theme.card)
    }
}
