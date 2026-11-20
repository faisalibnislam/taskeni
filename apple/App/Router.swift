import Observation
import SwiftUI

/// One window's place in the app: the section, each section's stack of pages, and its sheets.
/// The iPhone/iPad app has one; every Mac window has its own, so two windows can show different
/// boards. Shared screens read it from the environment (`@Environment(Router.self)`).
@MainActor
@Observable
final class Router {
    var section: AppSection = .home
    var homePath: [Route] = []
    var myTasksPath: [Route] = []
    var boardsPath: [Route] = []
    var inboxPath: [Route] = []
    var searchPath: [Route] = []
    var teamPath: [Route] = []
    var activityPath: [Route] = []
    /// The Team page's tab (People, Today, Boards, Insights), as the web's /team/<tab>.
    var teamTab = "people"
    /// Where an opened task should scroll and flash, by task key or id: a comment ("c-<id>"), an
    /// activity entry ("a-<id>"), Assignees ("tf-assignees") or Due date ("tf-due"). Read once.
    var taskFocus: [String: String] = [:]
    var showQuickAdd = false
    var quickAddDraft: String?
    /// Board to preselect in quick add (opened from a board screen).
    var quickAddBoardID: String?
    /// Settings as a sheet (iPhone and narrow iPad windows; the sidebar shows it as a section).
    var showSettings = false
    /// Search from the phone's top bar, as a sheet (the sidebar has a Search section instead).
    var showSearch = false
    /// The Keni AI assistant, as a sheet.
    var showAssistant = false
    /// A question to open the assistant with ("Catch me up"), used once.
    var assistantQuestion: String?
    /// True while a sidebar layout is showing (iPad, Mac): boards are sidebar sections there.
    var usesSidebar = false

    init(section: AppSection = .home, sidebar: Bool = false) {
        self.section = section
        usesSidebar = sidebar
    }

    func reset() {
        homePath = []
        myTasksPath = []
        boardsPath = []
        inboxPath = []
        searchPath = []
        teamPath = []
        activityPath = []
    }

    /// App paths: /b/<board>/t/<task> → task screen; /b/<board> → board; settings, members and the
    /// rest → their native screens.
    func openWebPath(_ path: String) {
        // A shared comment link: /b/<board>/t/<task>#c-<comment> opens at that comment.
        let hash = path.split(separator: "#", maxSplits: 1).dropFirst().first.map(String.init)
        let parts = (path.split(separator: "#").first.map(String.init) ?? path).split(separator: "/").map(String.init)
        if parts.count >= 4, parts[0] == "b", parts[2] == "t" { openTask(parts[3], focus: hash); return }
        if parts.count >= 2, parts[0] == "b" { openBoard(parts[1]); return }
        if parts.first != "new" { showQuickAdd = false }
        switch parts.first {
        case "inbox": section = .inbox
        case "my": openMyTasks()
        case "search": go(.search)
        case "reports": go(.reports)
        case "activity": go(.activity)
        case "team":
            let tabs = ["today", "boards", "insights"]
            let person = parts.count >= 2 && !tabs.contains(parts[1]) ? parts[1] : nil
            if parts.count >= 2, tabs.contains(parts[1]) { teamTab = parts[1] }
            go(.team)
            if let person { openPerson(person) }
        case "boards": go(.boards)
        case "members": go(.members)
        case "new": showQuickAdd = true
        case "keni": showAssistant = true
        case "settings": go(.settings)
        default:
            section = .home
            homePath = []
        }
    }

    func openTask(_ key: String, focus: String? = nil) {
        showQuickAdd = false
        if let focus, !focus.isEmpty { taskFocus[key] = focus }
        switch section {
        case .home: homePath.append(.task(key))
        case .myTasks: myTasksPath.append(.task(key))
        case .boards, .board: boardsPath.append(.task(key))
        case .inbox: inboxPath.append(.task(key))
        case .search: searchPath.append(.task(key))
        case .team: teamPath.append(.task(key))
        case .activity: activityPath.append(.task(key))
        case .settings, .reports, .analytics, .members:
            section = .home
            homePath = [.task(key)]
        }
    }

    /// Workspace pages: sidebar tabs on iPad, pushed inside the current tab on iPhone.
    static func isWorkspacePage(_ s: AppSection) -> Bool {
        switch s {
        case .settings, .team, .activity, .reports, .analytics, .members: return true
        default: return false
        }
    }

    /// The stack of the tab that's showing (iPhone pushes pages onto it).
    var currentPath: [Route] {
        get {
            switch section {
            case .home: homePath
            case .myTasks: myTasksPath
            case .boards, .board: boardsPath
            case .inbox: inboxPath
            case .search: searchPath
            case .team: teamPath
            case .activity: activityPath
            default: homePath
            }
        }
        set {
            switch section {
            case .home: homePath = newValue
            case .myTasks: myTasksPath = newValue
            case .boards, .board: boardsPath = newValue
            case .inbox: inboxPath = newValue
            case .search: searchPath = newValue
            case .team: teamPath = newValue
            case .activity: activityPath = newValue
            default: homePath = newValue
            }
        }
    }

    /// Picks a sidebar section and starts it at its first page (as the web's navigation does).
    /// On iPhone a workspace page is pushed inside the current tab instead (Team analytics is
    /// always pushed: it's opened from Team).
    func go(_ to: AppSection) {
        showSettings = false
        showSearch = false
        if Self.isWorkspacePage(to), !usesSidebar || to == .analytics {
            if Self.isWorkspacePage(section) { section = .home }
            if currentPath.last != .section(to) { currentPath.append(.section(to)) }
            return
        }
        switch to {
        case .home: homePath = []
        case .myTasks: myTasksPath = []
        case .boards, .board: boardsPath = []
        case .inbox: inboxPath = []
        case .search: searchPath = []
        case .team: teamPath = []
        case .activity: activityPath = []
        default: break
        }
        section = to
    }

    /// My tasks, as its own section.
    func openMyTasks() {
        // A sidebar tab on iPad, a tab-bar item on iPhone.
        myTasksPath = []
        section = .myTasks
    }

    /// A person's 1:1 page on the Team page.
    func openPerson(_ id: String) {
        showQuickAdd = false
        if !usesSidebar {
            if currentPath.last != .person(id) { currentPath.append(.person(id)) }
            return
        }
        if section != .team { section = .team; teamPath = [] }
        if teamPath.last != .person(id) { teamPath.append(.person(id)) }
    }

    func openBoard(_ id: String) {
        showQuickAdd = false
        if usesSidebar {
            // A different board must not inherit the previous board's task stack.
            boardsPath = []
            section = .board(id)
        } else {
            section = .boards
            boardsPath = [.board(id)]
        }
    }
}

extension Notification.Name {
    /// The Mac's View menu picked a view for a board: `object` is the board id, `userInfo["view"]`
    /// the view's raw value.
    static let taskeniSetBoardView = Notification.Name("app.taskeni.setBoardView")
}
