import Foundation
import TaskeniKit

/// The web address of what a window shows: Open in Browser, Copy Link to Page and Handoff.
@MainActor
enum PageLink {
    /// The task in the panel (when `includeTask`), else the page.
    static func webURL(of router: Router, state: AppState = .shared, includeTask: Bool = true) -> URL {
        let server = state.server
        if includeTask, let key = router.inspectedTask, router.showInspector, !router.showAssistant,
           let t = state.taskDetailCache[key] {
            return server.taskURL(boardId: t.boardId, taskId: t.id)
        }
        switch router.section {
        case .board(let id): return server.appURL(path: "/b/\(id)")
        case .myTasks: return server.appURL(path: "/my")
        case .inbox: return server.appURL(path: "/inbox")
        case .boards: return server.appURL(path: "/boards")
        case .team: return server.appURL(path: "/team")
        case .reports: return server.appURL(path: "/reports")
        case .activity: return server.appURL(path: "/activity")
        case .analytics: return server.appURL(path: "/analytics")
        case .workspaceSettings: return server.appURL(path: "/settings")
        default: return server.appURL(path: "/home")
        }
    }
}

/// Handoff for the page a main window shows (`NSUserActivity`). The task view advertises its own.
@MainActor
enum PageActivity {
    /// Also needed in `NSUserActivityTypes` (Info.plist) for the apps that continue it.
    static let type = "app.taskeni.page.view"

    static func title(_ section: AppSection) -> String {
        switch section {
        case .board(let id):
            AppState.shared.home?.boards.first { $0.id == id }?.name ?? String(localized: "Board")
        case .myTasks: String(localized: "My Tasks")
        case .inbox: String(localized: "Inbox")
        case .boards: String(localized: "Boards")
        case .search: String(localized: "Search")
        case .team: String(localized: "Team")
        case .reports: String(localized: "Reports")
        case .activity: String(localized: "Activity")
        case .analytics: String(localized: "Analytics")
        case .timesheet: String(localized: "Timesheet")
        case .workload: String(localized: "Workload")
        case .workspaceSettings: String(localized: "Workspace Settings")
        default: String(localized: "Home")
        }
    }
}
