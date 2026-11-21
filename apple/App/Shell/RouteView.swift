import SwiftUI
import UIKit
import TaskeniKit

/// The page for a route pushed onto a tab's stack.
struct RouteView: View {
    let route: Route
    @Bindable var state: AppState
    var body: some View {
        switch route {
        case .task(let key): TaskDetailView(key: key, state: state).tkZoomDestination(key)
        // Keyed by board, so another board gets its own store (the store is seeded once per view).
        case .board(let id): BoardScreen(boardId: id, state: state).id(id)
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
                ToastView(toast: toast) { state.toast = nil }
                    .padding(.top, 8)
                    .transition(.tkSlide(.top))
                    .id(toast.id)
                    .task(id: toast.id) {
                        // Said aloud with VoiceOver, which otherwise misses a toast entirely.
                        AccessibilityNotification.Announcement(toast.undoTitle.map { "\(toast.text). \($0) available." } ?? toast.text).post()
                        // Errors stay until dismissed. Undo stays longer with VoiceOver, so it can
                        // be reached in time.
                        guard !toast.isError else { return }
                        let voiceOver = UIAccessibility.isVoiceOverRunning
                        let seconds: Double = toast.undo == nil ? (voiceOver ? 5 : 2.6) : (voiceOver ? 12 : 4.5)
                        try? await Task.sleep(for: .seconds(seconds))
                        if state.toast?.id == toast.id { state.toast = nil }
                    }
            }
        }
        // One animation source for the toast: in on the slow ease-out, out on the quick fade.
        .tkAnimation(state.toast == nil ? TK.Motion.fadeOut : TK.Motion.slowOut, value: state.toast?.id)
    }
}


/// A workspace page pushed inside a tab on iPhone (iPad shows these as sidebar tabs).
struct WorkspacePage: View {
    let section: AppSection
    @Bindable var state: AppState

    var body: some View {
        switch section {
        // The web's settings form (its pages too, see `SettingsPage`).
        case .settings: SettingsView(state: state)
        case .team: TeamView()
        case .activity: ActivityView(state: state)
        case .reports: ReportsView()
        case .analytics: TeamAnalyticsView().navigationTitle("Team analytics")
        case .members: MembersView()
        default: EmptyView()
        }
    }
}
