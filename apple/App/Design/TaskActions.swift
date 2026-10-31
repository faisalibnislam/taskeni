import SwiftUI
import TaskeniKit

/// The actions every task row carries: a native context menu (press and hold, or right-click with
/// a pointer) and native swipe actions in lists (right to finish, left for Tomorrow / Next week).
/// Outside a List the kit's own swipe stands in (`swipes`). Each action is also an accessibility
/// action, so nothing depends on a gesture.
struct TaskActions: ViewModifier {
    @Environment(Router.self) private var router
    let task: TaskSummary
    @Bindable var state: AppState
    /// The kit's swipe, for rows that aren't in a List (List rows get the native swipe actions).
    var swipes = true
    @Environment(\.openWindow) private var openWindow
    @Environment(\.supportsMultipleWindows) private var multipleWindows
    @Environment(\.horizontalSizeClass) private var hSize
    @State private var sharing = false

    func body(content: Content) -> some View {
        let rowed = content
            .tkSwipe(
                leading: !swipes ? [] : [TKSwipeAction(title: task.done ? "Reopen" : "Done", icon: task.done ? "repeat" : "check",
                                        fill: task.done ? TK.stateWarning : TK.stateSuccess, ink: TK.inkFixed) { toggle() }],
                trailing: !swipes ? [] : [
                    TKSwipeAction(title: "Tomorrow", icon: "sun", fill: TK.stateWarning, ink: TK.inkFixed) { due(DueText.add(1, to: state.today)) },
                    TKSwipeAction(title: "Next week", icon: "calendar-days", fill: TK.stateInfo, ink: TK.inkFixed) { due(DueText.nextWeek(from: state.today)) },
                ])
            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                Button(task.done ? "Reopen" : "Done", systemImage: task.done ? "arrow.uturn.backward" : "checkmark") { toggle() }
                    .tint(TK.success)
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button("Next Week", systemImage: "calendar") { due(DueText.nextWeek(from: state.today)) }.tint(TK.info)
                Button("Tomorrow", systemImage: "sun.max") { due(DueText.add(1, to: state.today)) }.tint(TK.warning)
            }
            .contextMenu { menu }
            .accessibilityAction(named: task.done ? "Mark not done" : "Mark done") { toggle() }
            .accessibilityAction(named: "Due tomorrow") { due(DueText.add(1, to: state.today)) }
            .accessibilityAction(named: "Due next week") { due(DueText.nextWeek(from: state.today)) }
            .sheet(isPresented: $sharing) { ShareSheet(items: [state.taskURL(task.boardId, task.id)]).presentationDetents([.medium, .large]) }
        if hSize == .regular {
            rowed.draggable(state.taskURL(task.boardId, task.id))
        } else {
            rowed
        }
    }

    @ViewBuilder
    private var menu: some View {
        Button(task.done ? "Mark Not Done" : "Mark Done", systemImage: task.done ? "arrow.uturn.backward.circle" : "checkmark.circle") { toggle() }
        Menu("Reschedule", systemImage: "calendar") {
            Button("Today", systemImage: "star") { due(state.today) }
            Button("Tomorrow", systemImage: "sun.max") { due(DueText.add(1, to: state.today)) }
            Button("Next Week", systemImage: "calendar") { due(DueText.nextWeek(from: state.today)) }
            if task.dueDate != nil {
                Divider()
                Button("Remove Due Date", systemImage: "xmark", role: .destructive) { due(nil) }
            }
        }
        Picker(selection: Binding(get: { task.priority }, set: { state.setPriority(task, $0) })) {
            ForEach(Theme.priorities, id: \.value) { p in Text(p.label).tag(p.value) }
        } label: {
            Label("Priority", systemImage: "flag")
        }
        .pickerStyle(.menu)
        Divider()
        Button("Open \(task.board)", systemImage: "square.grid.2x2") { router.openBoard(task.boardId) }
        if multipleWindows {
            Button("Open in New Window", systemImage: "macwindow.badge.plus") { openWindow(value: task.key) }
        }
        Divider()
        Button("Copy Link", systemImage: "link") {
            Clipboard.copy(state.taskURL(task.boardId, task.id))
            state.toast = ToastMessage(text: "Link copied", icon: "link")
        }
        Button("Share…", systemImage: "square.and.arrow.up") { sharing = true }
    }

    private func toggle() {
        Haptics.success()
        state.toggleDone(task)
    }

    private func due(_ day: String?) {
        state.reschedule(task, to: day)
    }
}

extension View {
    func taskActions(_ task: TaskSummary, state: AppState, swipes: Bool = true) -> some View { modifier(TaskActions(task: task, state: state, swipes: swipes)) }
}
