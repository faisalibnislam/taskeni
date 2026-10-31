import Observation
import SwiftUI

/// The iPhone's tab bar: four destinations and More.
enum PhoneTab: Hashable { case home, myTasks, boards, inbox, more }

/// One window's place in the app: the section, each section's stack of pages, and its sheets.
/// iPad uses `section` (the sidebar selection) and the per-section paths; iPhone uses `tab`, with
/// Home, My tasks, Boards and Inbox keeping their own paths and More holding the rest in `morePath`.
/// Shared screens read it from the environment (`@Environment(Router.self)`).
@MainActor
@Observable
final class Router {
    var section: AppSection = .home
    var tab: PhoneTab = .home
    var homePath: [Route] = []
    var myTasksPath: [Route] = []
    var boardsPath: [Route] = []
    var inboxPath: [Route] = []
    var searchPath: [Route] = []
    var teamPath: [Route] = []
    var activityPath: [Route] = []
    /// iPhone's More tab: a secondary page (`.page`) and whatever was opened from it.
    var morePath: [Route] = []
    /// The Team page's tab (People, Today, Boards, Insights), as the web's /team/<tab>.
    var teamTab = "people"
    /// Where an opened task should scroll and flash, by task key or id: a comment ("c-<id>"), an
    /// activity entry ("a-<id>"), Assignees ("tf-assignees") or Due date ("tf-due"). Read once.
    var taskFocus: [String: String] = [:]
    var showQuickAdd = false
    var quickAddDraft: String?
    /// Board to preselect in quick add (opened from a board screen).
    var quickAddBoardID: String?
    /// Settings as a sheet (kept for callers that ask for it; the shells show Settings as a page).
    var showSettings = false
    /// The Keni AI assistant: a sheet on iPhone, the inspector column on iPad.
    var showAssistant = false
    /// A question to open the assistant with ("Catch me up"), used once.
    var assistantQuestion: String?
    /// True while the sidebar layout is showing (iPad regular width).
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
        morePath = []
    }

    // MARK: sections

    /// Sections the iPhone keeps under More.
    static func isMore(_ s: AppSection) -> Bool {
        switch s {
        case .home, .myTasks, .boards, .board, .inbox: return false
        default: return true
        }
    }

    static func tab(for s: AppSection) -> PhoneTab {
        switch s {
        case .home: return .home
        case .myTasks: return .myTasks
        case .boards, .board: return .boards
        case .inbox: return .inbox
        default: return .more
        }
    }

    /// Shows a section where it was left (a sidebar row or tab picked again keeps its stack).
    func show(_ s: AppSection) {
        section = s
        guard !usesSidebar else { return }
        tab = Self.tab(for: s)
        switch s {
        case .board(let id):
            if boardsPath.first != .board(id) { boardsPath = [.board(id)] }
        case _ where Self.isMore(s):
            if morePath.first != .page(s) { morePath = [.page(s)] }
        default: break
        }
    }

    /// Starts a section at its first page ("Open Inbox", a link to a section).
    func go(_ s: AppSection) {
        switch s {
        case .home: homePath = []
        case .myTasks: myTasksPath = []
        case .boards, .board: boardsPath = []
        case .inbox: inboxPath = []
        case .search: searchPath = []
        case .team: teamPath = []
        case .activity: activityPath = []
        default: break
        }
        if !usesSidebar, Self.isMore(s) { morePath = [] }
        show(s)
    }

    /// The tab bar picked a tab: its stack is kept as it was.
    func select(_ t: PhoneTab) {
        tab = t
        switch t {
        case .home: section = .home
        case .myTasks: section = .myTasks
        case .boards: if case .board(let id)? = boardsPath.first { section = .board(id) } else { section = .boards }
        case .inbox: section = .inbox
        case .more: if case .page(let s)? = morePath.first { section = s } else { section = .more }
        }
    }

    /// Pushes onto the stack on screen.
    func push(_ r: Route) {
        if usesSidebar {
            switch section {
            case .home: homePath.append(r)
            case .myTasks: myTasksPath.append(r)
            case .boards, .board: boardsPath.append(r)
            case .inbox: inboxPath.append(r)
            case .search: searchPath.append(r)
            case .team: teamPath.append(r)
            case .activity: activityPath.append(r)
            case .settings, .reports, .analytics, .members, .more:
                section = .home
                homePath = [r]
            }
        } else {
            switch tab {
            case .home: homePath.append(r)
            case .myTasks: myTasksPath.append(r)
            case .boards: boardsPath.append(r)
            case .inbox: inboxPath.append(r)
            case .more: morePath.append(r)
            }
        }
    }

    // MARK: links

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
        case "inbox": show(.inbox)
        case "my": openMyTasks()
        case "search": show(.search)
        case "reports": show(.reports)
        case "activity": go(.activity)
        case "team":
            let tabs = ["today", "boards", "insights"]
            if parts.count >= 2, tabs.contains(parts[1]) { teamTab = parts[1]; go(.team) }
            else if parts.count >= 2 { openPerson(parts[1]) }
            else { go(.team) }
        case "boards": go(.boards)
        case "members": show(.members)
        case "new": showQuickAdd = true
        case "keni": showAssistant = true
        case "settings": show(.settings)
        default: go(.home)
        }
    }

    func openTask(_ key: String, focus: String? = nil) {
        showQuickAdd = false
        if let focus, !focus.isEmpty { taskFocus[key] = focus }
        push(.task(key))
    }

    /// My tasks, at its list.
    func openMyTasks() { go(.myTasks) }

    /// A person's 1:1 page on the Team page.
    func openPerson(_ id: String) {
        showQuickAdd = false
        if usesSidebar {
            if section != .team { section = .team; teamPath = [] }
            if teamPath.last != .person(id) { teamPath.append(.person(id)) }
        } else {
            show(.team)
            if morePath.last != .person(id) { morePath.append(.person(id)) }
        }
    }

    func openBoard(_ id: String) {
        showQuickAdd = false
        if usesSidebar {
            if section != .board(id) { boardsPath = [] }
            section = .board(id)
        } else {
            section = .board(id)
            tab = .boards
            boardsPath = [.board(id)]
        }
    }

    // MARK: layout changes

    /// The window crossed between the sidebar (regular) and tab (compact) layouts: carry the place
    /// over, so the same board, page and task stay on screen.
    func adopt(sidebar: Bool) {
        guard sidebar != usesSidebar else { return }
        usesSidebar = sidebar
        if sidebar {
            switch tab {
            case .home: section = .home
            case .myTasks: section = .myTasks
            case .inbox: section = .inbox
            case .boards:
                if case .board(let id)? = boardsPath.first {
                    section = .board(id)
                    boardsPath.removeFirst()
                } else { section = .boards }
            case .more:
                if case .page(let s)? = morePath.first {
                    section = s
                    let rest = Array(morePath.dropFirst())
                    switch s {
                    case .search: searchPath = rest
                    case .team: teamPath = rest
                    case .activity: activityPath = rest
                    default: if !rest.isEmpty { homePath = rest; section = .home }
                    }
                } else { section = .home }
                morePath = []
            }
        } else {
            tab = Self.tab(for: section)
            switch section {
            case .board(let id): boardsPath = [.board(id)] + boardsPath
            case .search: morePath = [.page(.search)] + searchPath; searchPath = []
            case .team: morePath = [.page(.team)] + teamPath; teamPath = []
            case .activity: morePath = [.page(.activity)] + activityPath; activityPath = []
            case .settings, .reports, .analytics, .members: morePath = [.page(section)]
            default: break
            }
        }
    }
}

extension Notification.Name {
    /// The Mac's View menu picked a view for a board: `object` is the board id, `userInfo["view"]`
    /// the view's raw value.
    static let taskeniSetBoardView = Notification.Name("app.taskeni.setBoardView")
}
