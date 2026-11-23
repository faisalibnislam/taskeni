import SwiftUI
import TaskeniKit

/// The menu bar's Taskeni commands. Window commands act on the key window's router (a focused
/// scene value); with no Taskeni window in front they open one first.
struct TaskeniCommands: Commands {
    @FocusedValue(\.router) private var focused: Router?
    /// The Inbox's selected card: ⌘O opens its task when the panel shows none.
    @FocusedValue(\.inboxActions) private var inbox
    /// The focused page's own reload, for View › Reload.
    @FocusedValue(\.workspaceActions) private var workspace
    @FocusedValue(\.boardModel) private var board
    /// The task the Task menu acts on: ⌥⌘C copies its link instead of the page's.
    @FocusedValue(\.taskActions) private var shownTask
    @Environment(\.openWindow) private var openWindow
    private let state = AppState.shared

    /// The key window's router, else the app's front one.
    private var router: Router { focused ?? state.router }

    var body: some Commands {
        // File
        CommandGroup(replacing: .newItem) {
            Button("New Task") { router.openQuickAdd() }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(!state.isLinked)
            Button("New Board…") { NewBoardRequest.shared.open(in: router) }
                .disabled(!NewBoardRequest.allowed)
            Button("New Window") { openWindow(id: "main") }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            Button("New Tab") {
                WindowTabs.host = NSApp.keyWindow
                openWindow(id: "place", value: WindowPlace(asTab: true))
            }
            .keyboardShortcut("t", modifiers: .command)
            Button("Quick Add…") { MacAppDelegate.shared?.showQuickAddBar() }
                .disabled(!state.isLinked)
            Divider()
            Button("Open Task") {
                if let key = router.inspectedTask { router.openTaskPage(key) } else { inbox?.openTask() }
            }
            .keyboardShortcut("o", modifiers: .command)
            .disabled(router.inspectedTask == nil && !(inbox?.hasSelection ?? false))
            Button("Open Task in New Window") {
                if let key = router.inspectedTask { openWindow(id: "place", value: WindowPlace(task: key)) }
            }
            .keyboardShortcut("o", modifiers: [.command, .option])
            .disabled(router.inspectedTask == nil)
        }
        CommandGroup(after: .newItem) {
            Divider()
            Button("Open in Browser") { Platform.open(currentWebURL) }
            // ⌥⌘C (⇧⌘C is Show Colors). With a task in the key window it's Task › Copy Link's.
            Button("Copy Link to Page") { Clipboard.copy(currentWebURL) }
                .keyboardShortcut(hasTask ? nil : KeyboardShortcut("c", modifiers: [.command, .option]))
        }

        // View
        CommandGroup(before: .sidebar) {
            Button(router.showAssistant && router.showInspector ? "Hide Keni AI" : "Show Keni AI") { router.toggleAssistant() }
                .keyboardShortcut("j", modifiers: .command)
                .disabled(!state.isLinked)
            Button("Command Palette…") { router.showPalette = true }
                .keyboardShortcut("k", modifiers: .command)
                .disabled(!state.isLinked)
            Divider()
            Button("Reload") { reload() }
                .keyboardShortcut("r", modifiers: .command)
            Divider()
        }
        SidebarCommands()
        InspectorCommands()
        ToolbarCommands()
        SectionCommands()

        // Go
        CommandMenu("Go") {
            Button("Back") { if !router.currentPath.isEmpty { router.currentPath.removeLast() } }
                .keyboardShortcut("[", modifiers: .command)
                .disabled(router.currentPath.isEmpty)
            Divider()
            Button("Home") { router.go(.home) }.keyboardShortcut("h", modifiers: [.command, .shift])
            Button("My Tasks") { router.openMyTasks() }.keyboardShortcut("m", modifiers: [.command, .shift])
            Button("Inbox") { router.go(.inbox) }.keyboardShortcut("i", modifiers: [.command, .shift])
            Button("Boards") { router.go(.boards) }.keyboardShortcut("b", modifiers: [.command, .shift])
            Button("Search") { router.go(.search) }.keyboardShortcut("f", modifiers: .command)
            Divider()
            Button("Team") { router.go(.team) }
            Button("Reports") { router.go(.reports) }
            Button("Activity") { router.go(.activity) }
            Button("Analytics") { router.go(.analytics) }
            Button("Timesheet") { router.go(.timesheet) }
            Button("Workload") { router.go(.workload) }
            Button("Workspace Settings") { router.go(.workspaceSettings) }
            switchWorkspaceMenu
            let sections = BoardSection.sections(BoardSection.glances(state))
            if !sections.isEmpty {
                Divider()
                let boards = sections.flatMap(\.boards)
                ForEach(Array(boards.enumerated()), id: \.element.id) { i, board in
                    if i < 9 {
                        Button(board.name) { router.openBoard(board.id) }
                            .keyboardShortcut(KeyEquivalent(Character(String(i + 1))), modifiers: [.command, .option])
                    } else {
                        Button(board.name) { router.openBoard(board.id) }
                    }
                }
            }
        }

        // App-specific menus after Go, from general to specific (HIG: the-menu-bar.md).
        BoardCommands()
        TaskCommands()
        InboxCommands()
        WorkspaceCommands()
        KeniCommands()

        // Help
        CommandGroup(replacing: .help) {
            Button("Taskeni Help") { Platform.open(URL(string: "https://taskeni.app/help")!) }
            Button("Keyboard Shortcuts") { Platform.open(URL(string: "https://taskeni.app/help/keyboard-shortcuts")!) }
        }
    }

    /// Whether the Task menu has a task (it then carries ⌥⌘C).
    private var hasTask: Bool { TaskCommands.target(shown: shownTask, router: focused) != nil }

    /// View › Reload (⌘R, the only reload shortcut): the workspace's data, and the page in front's
    /// own (a board or a workspace page).
    private func reload() {
        workspace?.refresh?()
        if let board { Task { await board.load(quietly: true) } }
        // Home, boards, the Inbox (so its page too), the account and the timer.
        Task { await state.refreshAll() }
    }

    /// Go › Switch Workspace: every workspace you're in, the current one checked.
    private var switchWorkspaceMenu: some View {
        let account = AccountStore.shared
        let current = Binding<String>(get: { account.workspace?.id ?? "" }, set: { id in
            guard id != account.workspace?.id, let ws = account.memberWorkspaces.first(where: { $0.id == id }) else { return }
            WorkspaceSwitch.to(id: ws.id, name: ws.name)
        })
        return Menu("Switch Workspace") {
            Picker("Workspace", selection: current) {
                ForEach(account.memberWorkspaces, id: \.id) { Text($0.name).tag($0.id) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        }
        .disabled(account.memberWorkspaces.count < 2)
    }

    /// The web address of what the key window shows (Open in Browser, Copy Link).
    private var currentWebURL: URL {
        let server = state.server
        if let key = router.inspectedTask, router.showInspector, !router.showAssistant,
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
