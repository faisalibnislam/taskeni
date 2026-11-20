import SwiftUI
import TaskeniKit

/// Swipe actions and the press-and-hold menu shared by every native task list, drawn by the kit:
/// swipe right to finish, left to reveal Tomorrow / Next week (tap one); press and hold for the
/// system context menu.
struct TaskActions: ViewModifier {
    @Environment(Router.self) private var router
    let task: TaskSummary
    @Bindable var state: AppState
    var swipes = true
    @Environment(\.openWindow) private var openWindow
    @Environment(\.supportsMultipleWindows) private var multipleWindows
    @Environment(\.horizontalSizeClass) private var hSize
    @State private var sharing = false

    func body(content: Content) -> some View {
        let swiped = content
            .tkSwipe(
                leading: !swipes ? [] : [TKSwipeAction(title: task.done ? "Reopen" : "Done", icon: task.done ? "repeat" : "check",
                                        fill: task.done ? TK.stateWarning : TK.stateSuccess, ink: TK.inkFixed) { Haptics.success(); state.toggleDone(task) }],
                trailing: !swipes ? [] : [
                    TKSwipeAction(title: "Tomorrow", icon: "sun", fill: TK.stateWarning, ink: TK.inkFixed) {
                        Haptics.tap(); state.reschedule(task, to: DueText.add(1, to: state.today))
                    },
                    TKSwipeAction(title: "Next week", icon: "calendar-days", fill: TK.stateInfo, ink: TK.inkFixed) {
                        Haptics.tap(); state.reschedule(task, to: DueText.nextWeek(from: state.today))
                    },
                ],
                // Moving a date is easy to do by accident: a long swipe left only opens the tiles.
                fullTrailing: false)
            .contextMenu { menuItems }
            .sheet(isPresented: $sharing) { ShareSheet(items: [state.taskURL(task.boardId, task.id)]).presentationDetents([.medium, .large]) }
        if hSize == .regular {
            swiped.draggable(state.taskURL(task.boardId, task.id))
        } else {
            swiped
        }
    }

    @ViewBuilder
    private var menuItems: some View {
        Button(task.done ? "Mark not done" : "Mark done", systemImage: task.done ? "arrow.uturn.backward.circle" : "checkmark.circle") {
            state.toggleDone(task)
        }
        Menu("Reschedule", systemImage: "calendar") {
            Button("Today", systemImage: "calendar") { state.reschedule(task, to: state.today) }
            Button("Tomorrow", systemImage: "sun.max") { state.reschedule(task, to: DueText.add(1, to: state.today)) }
            Button("Next week", systemImage: "calendar.badge.clock") { state.reschedule(task, to: DueText.nextWeek(from: state.today)) }
            if task.dueDate != nil {
                Button("Remove due date", systemImage: "xmark", role: .destructive) { state.reschedule(task, to: nil) }
            }
        }
        Picker(selection: Binding(get: { task.priority }, set: { state.setPriority(task, $0) })) {
            ForEach(Theme.priorities, id: \.value) { p in Text(p.label).tag(p.value) }
        } label: {
            Label("Priority", systemImage: "flag")
        }
        .pickerStyle(.menu)
        Section {
            Button("Open \(task.board)", systemImage: "rectangle.split.3x1") { router.openBoard(task.boardId) }
            if multipleWindows {
                Button("Open in new window", systemImage: "macwindow.badge.plus") { openWindow(value: task.key) }
            }
        }
        Section {
            Button("Copy link", systemImage: "link") {
                Clipboard.copy(state.taskURL(task.boardId, task.id))
                state.toast = ToastMessage(text: "Link copied", icon: "link")
            }
            Button("Share…", systemImage: "square.and.arrow.up") { sharing = true }
        }
    }
}

extension View {
    func taskActions(_ task: TaskSummary, state: AppState, swipes: Bool = true) -> some View { modifier(TaskActions(task: task, state: state, swipes: swipes)) }
}
