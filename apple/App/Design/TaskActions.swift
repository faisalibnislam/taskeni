import SwiftUI
import TaskeniKit

/// Swipe actions and the press-and-hold menu shared by every native task list, drawn by the kit:
/// swipe right to finish, left to reveal Tomorrow / Next week (tap one); hold for the full menu.
struct TaskActions: ViewModifier {
    @Environment(Router.self) private var router
    let task: TaskSummary
    @Bindable var state: AppState
    var swipes = true
    @Environment(\.openWindow) private var openWindow
    @Environment(\.supportsMultipleWindows) private var multipleWindows
    @Environment(\.horizontalSizeClass) private var hSize
    @State private var menu = false
    @State private var page: Page = .main
    @State private var sharing = false

    enum Page { case main, reschedule, priority }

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
            .onMenuGesture { page = .main; menu = true }
            .accessibilityAction(named: "More actions") { page = .main; menu = true }
            .tkSheet(isPresented: $menu, title: task.title) { sheet }
            .sheet(isPresented: $sharing) { ShareSheet(items: [state.taskURL(task.boardId, task.id)]).presentationDetents([.medium, .large]) }
        if hSize == .regular {
            swiped.draggable(state.taskURL(task.boardId, task.id))
        } else {
            swiped
        }
    }

    @ViewBuilder
    private var sheet: some View {
        VStack(spacing: 0) {
            switch page {
            case .main:
                TKMenuRow(icon: task.done ? "repeat" : "circle-check", title: task.done ? "Mark not done" : "Mark done") {
                    menu = false; state.toggleDone(task)
                }
                TKMenuRow(icon: "calendar", title: "Reschedule", detail: task.dueDate.map { DueText.label($0, today: state.today) }) { go(.reschedule) }
                TKMenuRow(icon: "flag", title: "Priority", detail: Theme.priorities.first { $0.value == task.priority }?.label) { go(.priority) }
                TKMenuRow(icon: "columns-3", title: "Open \(task.board)") { menu = false; router.openBoard(task.boardId) }
                if multipleWindows {
                    TKMenuRow(icon: "maximize-2", title: "Open in new window") { menu = false; openWindow(value: task.key) }
                }
                TKMenuRow(icon: "link", title: "Copy link") {
                    menu = false
                    Clipboard.copy(state.taskURL(task.boardId, task.id))
                    state.toast = ToastMessage(text: "Link copied", icon: "link")
                }
                TKMenuRow(icon: "share-2", title: "Share") {
                    menu = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { sharing = true }
                }
            case .reschedule:
                TKMenuRow(icon: "calendar", title: "Today", checked: task.dueDate == state.today) { due(state.today) }
                TKMenuRow(icon: "sun", title: "Tomorrow") { due(DueText.add(1, to: state.today)) }
                TKMenuRow(icon: "calendar-days", title: "Next week") { due(DueText.nextWeek(from: state.today)) }
                if task.dueDate != nil {
                    TKMenuRow(icon: "x", title: "Remove due date", danger: true) { due(nil) }
                }
            case .priority:
                ForEach(Theme.priorities, id: \.value) { p in
                    TKMenuRow(title: p.label, checked: task.priority == p.value) {
                        menu = false
                        state.setPriority(task, p.value)
                    }
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 16)
    }

    private func go(_ p: Page) { tkWithAnimation(TK.Motion.normal) { page = p } }

    private func due(_ day: String?) {
        menu = false
        state.reschedule(task, to: day)
    }
}

extension View {
    func taskActions(_ task: TaskSummary, state: AppState, swipes: Bool = true) -> some View { modifier(TaskActions(task: task, state: state, swipes: swipes)) }
}
