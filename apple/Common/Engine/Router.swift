import Observation
import SwiftUI

/// The app's places: a tab (iPhone tab bar, iPad sidebar) and what's pushed onto it.
///
/// iPhone: Home, My tasks, Inbox, Boards and Search in the tab bar. Boards open inside Boards;
/// workspace pages (Team, Reports, Activity, Analytics, and the workspace admin pages) are pushed
/// from Home's Workspace section.
///
/// iPad: the same tabs become a sidebar, with two more sections: every board (each its own tab)
/// and the workspace pages. Settings (your own settings) is a sheet everywhere, from the account
/// button.
enum AppSection: Hashable {
    case home, myTasks, boards, inbox, search
    case team, reports, activity, analytics
    /// A workspace admin page (Workspace Settings, Members, Plan, …): a sidebar tab on iPad,
    /// pushed from Home's Workspace section on iPhone (owner, 2026-11-24). Import and Trash are
    /// pushed from Data and Trash.
    case admin(SettingsPage)
    /// A board's own sidebar tab (iPad). On iPhone it becomes Boards › board.
    case board(String)
    /// Kept for links and launch arguments: `settings` opens the Settings sheet, `members` the
    /// Members page.
    case settings, members
    #if os(macOS)
    /// Mac-only sidebar pages: the web's Timesheet and Workload, and workspace settings (the Mac
    /// keeps personal preferences in its Settings window and workspace admin in the main window).
    case timesheet, workload, workspaceSettings
    #endif

    /// A workspace admin page (`admin(_:)`).
    var isAdminPage: Bool {
        if case .admin = self { return true }
        return false
    }

    /// Workspace pages: sidebar tabs on iPad, pushed onto the current tab on iPhone.
    var isWorkspacePage: Bool {
        switch self {
        case .team, .reports, .activity, .analytics, .admin: true
        #if os(macOS)
        case .timesheet, .workload, .workspaceSettings: true
        #endif
        default: false
        }
    }
}

/// A page pushed onto a tab's navigation stack.
enum Route: Hashable {
    /// A task, by key ("TSK-12") or id.
    case task(String)
    case board(String)
    case boardSettings(String)
    case myTasks
    /// A teammate's 1:1 page (Team).
    case person(String)
    /// A workspace page pushed on iPhone (Team, Reports, Activity, Analytics).
    case section(AppSection)
}

/// A settings page, as links and buttons ask for one. Your own pages (profile, security,
/// notifications, appearance, your data) open in the Settings sheet; the workspace admin pages
/// open in the Workspace section (`isWorkspaceAdmin`).
enum SettingsPage: String, Hashable, CaseIterable {
    case root, profile, security, notifications, appearance, workspace, members, plan, integrations, developers, data, trash, importData
    /// The workspace's export, with Import and Trash (the web's "Data & Trash").
    case workspaceData

    /// Workspace admin pages: in the Workspace section (Home on iPhone, the sidebar on iPad), not
    /// in the Settings sheet. Every role sees them, as on the web; each page limits what members
    /// and guests can change.
    var isWorkspaceAdmin: Bool {
        switch self {
        case .workspace, .members, .plan, .integrations, .developers, .workspaceData, .trash, .importData: true
        default: false
        }
    }

    /// The Workspace section's entry a workspace admin page lives under: Import and Trash are
    /// pushed from Data and Trash; the rest are entries of their own.
    var workspaceEntry: SettingsPage {
        switch self {
        case .trash, .importData: .workspaceData
        default: self
        }
    }

    /// The Workspace section's admin entries, in order.
    static let workspaceEntries: [SettingsPage] = [.workspace, .members, .plan, .integrations, .developers, .workspaceData]

    /// The entry's title in the sidebar and on Home (and its page's title).
    var workspaceTitle: String {
        switch self {
        case .workspace: String(localized: "Workspace Settings")
        case .members: String(localized: "Members")
        case .plan: String(localized: "Plan")
        case .integrations: String(localized: "Integrations")
        case .developers: String(localized: "API and Agents")
        case .workspaceData: String(localized: "Data and Trash")
        case .trash: String(localized: "Trash")
        case .importData: String(localized: "Import")
        default: String(localized: "Settings")
        }
    }

    /// The entry's Lucide icon in the sidebar and on Home.
    var workspaceIcon: String {
        switch self {
        case .workspace: "settings"
        case .members: "user-plus"
        case .plan: "sparkles"
        case .integrations: "zap"
        case .developers: "code"
        case .workspaceData: "database"
        case .trash: "trash"
        case .importData: "file-up"
        default: "settings"
        }
    }
}

/// Where the window is: the selected tab, each tab's stack, and the sheets over them. Screens read
/// it from the environment (`@Environment(Router.self)`) or through `AppState.shared.router`.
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
    var reportsPath: [Route] = []
    var activityPath: [Route] = []
    var analyticsPath: [Route] = []
    /// Each workspace admin page's stack (iPad sidebar).
    var adminPaths: [SettingsPage: [Route]] = [:]
    /// Each board tab's stack (iPad sidebar).
    var boardTabPaths: [String: [Route]] = [:]

    /// The Team page's tab (People, Today, Boards, Insights), as the web's /team/<tab>.
    var teamTab = "people"
    /// Where an opened task should scroll and highlight, by task key or id: a comment ("c-<id>"),
    /// an activity entry ("a-<id>"), Assignees ("tf-assignees") or Due date ("tf-due"). Read once.
    var taskFocus: [String: String] = [:]

    // Sheets
    var showQuickAdd = false
    var quickAddDraft: String?
    /// Board to preselect in Quick add (opened from a board).
    var quickAddBoardID: String?
    /// List to preselect in Quick add (a board column's add button).
    var quickAddListID: String?
    var showSettings = false
    var settingsPage: SettingsPage = .root
    var showAssistant = false
    /// A question to open Keni AI with ("Catch me up"), used once.
    var assistantQuestion: String?
    /// The toolbar item a sheet grows out of (its zoom transition source id); nil presents a plain
    /// sheet. Set by `openQuickAdd(from:)`.
    var sheetSource: String?

    /// Regular width with the sidebar available (iPad full screen and large windows). Set by the
    /// shell; decides whether boards and workspace pages are tabs or pushed pages.
    var wide = false

    #if os(macOS)
    /// The task in the window's trailing panel (the Mac opens tasks beside the list; `openTaskPage`
    /// opens one as a page). Keni AI takes the panel's place while `showAssistant` is on.
    var inspectedTask: String?
    /// Whether the trailing panel is showing (a task, Keni AI, or its empty state).
    var showInspector = false
    /// The stacks of the Mac-only pages.
    var macPaths: [String: [Route]] = [:]
    /// The search field's text in the window's toolbar.
    var searchText = ""
    /// The command palette (⌘K).
    var showPalette = false
    #endif

    init(section: AppSection = .home) {
        self.section = section
    }

    func reset() {
        homePath = []; myTasksPath = []; boardsPath = []; inboxPath = []; searchPath = []
        teamPath = []; reportsPath = []; activityPath = []; analyticsPath = []; adminPaths = [:]; boardTabPaths = [:]
    }

    // MARK: Quick add

    /// Opens Quick add. `source` is the toolbar item it zooms out of (`QuickAddSource`); without
    /// one (a keyboard shortcut, the menu bar, a link, a drop) it opens as a plain sheet.
    func openQuickAdd(from source: String? = nil) {
        sheetSource = source
        showQuickAdd = true
    }

    // MARK: stacks

    /// The stack of the tab that's showing.
    var currentPath: [Route] {
        get { path(for: section) }
        set { setPath(newValue, for: section) }
    }

    func path(for s: AppSection) -> [Route] {
        switch s {
        case .home, .settings, .members: homePath
        case .myTasks: myTasksPath
        case .boards: boardsPath
        case .inbox: inboxPath
        case .search: searchPath
        case .team: teamPath
        case .reports: reportsPath
        case .activity: activityPath
        case .analytics: analyticsPath
        case .admin(let page): adminPaths[page] ?? []
        case .board(let id): boardTabPaths[id] ?? []
        #if os(macOS)
        case .timesheet: macPaths["timesheet"] ?? []
        case .workload: macPaths["workload"] ?? []
        case .workspaceSettings: macPaths["workspaceSettings"] ?? []
        #endif
        }
    }

    func setPath(_ p: [Route], for s: AppSection) {
        switch s {
        case .home, .settings, .members: homePath = p
        case .myTasks: myTasksPath = p
        case .boards: boardsPath = p
        case .inbox: inboxPath = p
        case .search: searchPath = p
        case .team: teamPath = p
        case .reports: reportsPath = p
        case .activity: activityPath = p
        case .analytics: analyticsPath = p
        case .admin(let page): adminPaths[page] = p
        case .board(let id): boardTabPaths[id] = p
        #if os(macOS)
        case .timesheet: macPaths["timesheet"] = p
        case .workload: macPaths["workload"] = p
        case .workspaceSettings: macPaths["workspaceSettings"] = p
        #endif
        }
    }

    func binding(for s: AppSection) -> Binding<[Route]> {
        Binding(get: { self.path(for: s) }, set: { self.setPath($0, for: s) })
    }

    // MARK: navigation

    /// Selects a tab at its first page. On iPhone a workspace page is pushed onto the current tab
    /// and a board opens inside Boards; Settings opens the Settings sheet, Members its workspace page.
    func go(_ to: AppSection) {
        switch to {
        case .settings: openSettings(); return
        case .members: openSettings(.members); return
        case .board(let id): openBoard(id); return
        default: break
        }
        if to.isWorkspacePage, !wide {
            if section.isWorkspacePage || isBoardTab(section) { section = .home }
            if currentPath.last != .section(to) { currentPath.append(.section(to)) }
            return
        }
        setPath([], for: to)
        section = to
    }

    /// Opens a settings page where it lives: your own pages in the Settings sheet, workspace
    /// admin pages in the Workspace section (closing the sheet if it's open).
    func openSettings(_ page: SettingsPage = .root) {
        #if os(macOS)
        // The Mac window routes it (`MainWindow`): personal pages to the Settings window, workspace
        // admin pages to Workspace Settings in the main window.
        settingsPage = page
        showSettings = true
        #else
        if page.isWorkspaceAdmin {
            openWorkspacePage(page)
            return
        }
        settingsPage = page
        showSettings = true
        #endif
    }

    /// A workspace admin page: its sidebar tab on iPad (Import and Trash pushed onto Data and
    /// Trash), pushed onto the current tab on iPhone. On the Mac, Workspace Settings in the window.
    func openWorkspacePage(_ page: SettingsPage) {
        #if os(macOS)
        openSettings(page)
        #else
        showSettings = false
        showQuickAdd = false
        let entry = page.workspaceEntry
        go(.admin(entry))
        if page != entry, currentPath.last != .section(.admin(page)) {
            currentPath.append(.section(.admin(page)))
        }
        #endif
    }

    func openMyTasks() {
        myTasksPath = []
        section = .myTasks
    }

    func openTask(_ key: String, focus: String? = nil) {
        showQuickAdd = false
        if let focus, !focus.isEmpty { taskFocus[key] = focus }
        #if os(macOS)
        // Beside the list, in the trailing panel (a page only when asked: `openTaskPage`).
        inspectedTask = key
        showAssistant = false
        showInspector = true
        #else
        if case .search = section, wide == false { searchPath.append(.task(key)); return }
        if currentPath.last != .task(key) { currentPath.append(.task(key)) }
        #endif
    }

    #if os(macOS)
    /// The task as a page in the content column (double-click, ⌘O, Return).
    func openTaskPage(_ key: String, focus: String? = nil) {
        showQuickAdd = false
        if let focus, !focus.isEmpty { taskFocus[key] = focus }
        if currentPath.last != .task(key) { currentPath.append(.task(key)) }
    }

    /// Keni AI in the trailing panel (⌘J toggles it).
    func toggleAssistant() {
        if showAssistant && showInspector { showAssistant = false; showInspector = inspectedTask != nil; return }
        showAssistant = true
        showInspector = true
    }
    #endif

    func openPerson(_ id: String) {
        showQuickAdd = false
        if currentPath.last != .person(id) { currentPath.append(.person(id)) }
    }

    /// A board: its own sidebar tab on iPad, Boards › board on iPhone.
    func openBoard(_ id: String) {
        showQuickAdd = false
        if wide {
            boardTabPaths[id] = []
            section = .board(id)
        } else {
            section = .boards
            boardsPath = [.board(id)]
        }
    }

    private func isBoardTab(_ s: AppSection) -> Bool {
        if case .board = s { return true }
        return false
    }

    /// Moves the place into the layout the window now has (rotation, Split View, launch): boards and
    /// workspace pages become tabs on iPad and pushed pages on iPhone.
    func adapt(wide: Bool) {
        guard wide != self.wide || !adapted else { return }
        adapted = true
        self.wide = wide
        if wide {
            // Boards › board (› task) becomes the board's tab.
            if section == .boards, case .board(let id)? = boardsPath.first {
                boardTabPaths[id] = Array(boardsPath.dropFirst())
                boardsPath = []
                section = .board(id)
            }
            // A pushed workspace page becomes its tab.
            if let i = currentPath.firstIndex(where: { if case .section = $0 { true } else { false } }), case .section(let page) = currentPath[i] {
                let rest = Array(currentPath[(i + 1)...])
                currentPath = Array(currentPath[..<i])
                setPath(rest, for: page)
                section = page
            }
        } else {
            if case .board(let id) = section {
                boardsPath = [.board(id)] + (boardTabPaths[id] ?? [])
                section = .boards
            } else if section.isWorkspacePage {
                let page = section
                let rest = path(for: page)
                section = .home
                homePath = [.section(page)] + rest
            }
        }
    }
    @ObservationIgnored private var adapted = false

    // MARK: links

    /// App paths: /b/<board>/t/<task>[#c-<comment>] → the task; /b/<board> → the board; the rest
    /// → their screens.
    func openWebPath(_ path: String) {
        let hash = path.split(separator: "#", maxSplits: 1).dropFirst().first.map(String.init)
        let parts = (path.split(separator: "#").first.map(String.init) ?? path).split(separator: "/").map(String.init)
        if parts.count >= 4, parts[0] == "b", parts[2] == "t" { openTask(parts[3], focus: hash); return }
        if parts.count >= 2, parts[0] == "b" { openBoard(parts[1]); return }
        if parts.first != "new" { showQuickAdd = false }
        switch parts.first {
        case "inbox": go(.inbox)
        case "my": openMyTasks()
        case "search": go(.search)
        case "reports": go(.reports)
        case "activity": go(.activity)
        case "analytics": go(.analytics)
        case "team":
            let tabs = ["today", "boards", "insights"]
            let person = parts.count >= 2 && !tabs.contains(parts[1]) ? parts[1] : nil
            if parts.count >= 2, tabs.contains(parts[1]) { teamTab = parts[1] }
            go(.team)
            if let person { openPerson(person) }
        case "boards": go(.boards)
        case "members": openSettings(.members)
        case "new": openQuickAdd()
        case "keni": showAssistant = true
        case "settings":
            // The web's tab names first (/settings/billing), then the app's own.
            let web: [String: SettingsPage] = ["general": .workspace, "billing": .plan, "api": .developers,
                                               "data": .workspaceData, "my-account": .data]
            let page = parts.count >= 2 ? (web[parts[1]] ?? SettingsPage(rawValue: parts[1])) : nil
            openSettings(page ?? .root)
        default:
            section = .home
            homePath = []
        }
    }

    /// `--section <name>` (Debug, with `--demo-data`): opens a screen for tests and screenshots.
    func applyLaunchSection(_ name: String) {
        switch name {
        case "home": section = .home
        case "mytasks": section = .myTasks
        case "inbox": section = .inbox
        case "search": section = .search
        case "boards": section = .boards
        case "board":
            // Board columns, whatever view the sample board was left in.
            UserDefaults.standard.set("board", forKey: "boardView.b_marketing")
            openBoard("b_marketing")
        case "board-list", "board-table", "board-calendar", "board-timeline":
            UserDefaults.standard.set(String(name.dropFirst(6)), forKey: "boardView.b_marketing")
            openBoard("b_marketing")
        case "board-board":
            UserDefaults.standard.set("board", forKey: "boardView.b_marketing")
            openBoard("b_marketing")
        case "boardsettings": section = .boards; boardsPath = [.board("b_marketing"), .boardSettings("b_marketing")]
        case "task": homePath = [.task("TSK-12")]
        case "team": go(.team)
        case "person": go(.team); openPerson("u_marco")
        case "reports": go(.reports)
        case "activity": go(.activity)
        case "analytics": go(.analytics)
        case "settings", "account": openSettings()
        case "keni": showAssistant = true
        #if DEBUG && os(iOS)
        case "live-activity", "widgets", "widgets-empty", "widgets-stale", "widgets-signed-out",
             "share-demo", "share-signed-out": TimerStopObserver.applyDemoSection(name)
        #endif
        case "quickadd":
            openQuickAdd()
            quickAddDraft = "Write brief tomorrow 3pm !high #design @priya"
        #if os(macOS)
        case "timesheet": go(.timesheet)
        case "workload": go(.workload)
        case "workspace-settings": go(.workspaceSettings)
        case "palette": showPalette = true
        case "panel-task": openTask("TSK-12")
        case "panel-keni": toggleAssistant()
        case "task-page": openTaskPage("TSK-12")
        #endif
        default:
            if name.hasPrefix("settings."), let page = SettingsPage(rawValue: String(name.dropFirst(9))) { openSettings(page) }
        }
    }
}

extension Notification.Name {
    /// The Mac's View menu picked a view for a board (kept for the shared intents).
    static let taskeniSetBoardView = Notification.Name("app.taskeni.setBoardView")
}
