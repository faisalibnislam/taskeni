import SwiftUI
import TaskeniKit

/// The page for a route pushed onto a tab's stack.
struct RouteView: View {
    let route: Route
    @Bindable var state: AppState
    var body: some View {
        switch route {
        case .task(let key): TaskDetailView(key: key, state: state).tkZoomDestination(key)
        case .board(let id): BoardScreen(boardId: id, state: state)
        case .myTasks: MyTasksView(state: state)
        case .person(let id): TeamPersonView(userId: id)
        case .section(let page): WorkspacePage(section: page, state: state)
        }
    }
}

struct ToastHost: View {
    @Bindable var state: AppState
    var body: some View {
        ZStack {
            if let toast = state.toast {
                ToastView(toast: toast) { tkWithAnimation(TK.Motion.fadeOut) { state.toast = nil } }
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .id(toast.id)
                    .task(id: toast.id) {
                        try? await Task.sleep(for: .seconds(toast.undo == nil ? 2.6 : 4.5))
                        if state.toast?.id == toast.id { tkWithAnimation(TK.Motion.fadeOut) { state.toast = nil } }
                    }
            }
        }
        .tkAnimation(TK.Motion.slowOut, value: state.toast)
    }
}


/// A workspace page pushed inside a tab on iPhone (iPad shows these as sidebar tabs).
struct WorkspacePage: View {
    let section: AppSection
    @Bindable var state: AppState

    var body: some View {
        switch section {
        // A native grouped form on iPhone (its pages too, see `SettingsPage`).
        case .settings: SettingsView(state: state).formStyle(.grouped).environment(\.tkNativeRows, true)
        case .team: TeamView()
        case .activity: ActivityView(state: state)
        case .reports: ReportsView()
        case .analytics: TeamAnalyticsView().navigationTitle("Team analytics")
        case .members: MembersView()
        default: EmptyView()
        }
    }
}
