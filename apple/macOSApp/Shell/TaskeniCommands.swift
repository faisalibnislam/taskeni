import SwiftUI
import TaskeniKit

/// The menu bar's Taskeni commands. Window commands act on the key window's router (a focused
/// scene value). With no Taskeni window key (Settings, the menu bar panel or the quick-add bar in
/// front), commands that open or go somewhere bring the front Taskeni window forward first (or open
/// one), and commands that read a window's page are disabled: nothing changes in a hidden window.
struct TaskeniCommands: Commands {
    @FocusedValue(\.router) private var focused: Router?
    /// The Inbox's selected card: ⌘O opens its task when the panel shows none.
    @FocusedValue(\.inboxActions) private var inbox
    /// The focused page's own reload, for View › Reload.
    @FocusedValue(\.workspaceActions) private var workspace
    @FocusedValue(\.boardModel) private var board
    /// The task the Task menu acts on: ⌥⌘C copies its link instead of the page's.
    @FocusedValue(\.taskActions) private var shownTask
    /// Edit › Find… and Go › Search Taskeni: the page's own filter field, else the toolbar's.
    @FocusedValue(\.findInPage) private var findInPage
    @FocusedValue(\.focusWindowSearch) private var focusWindowSearch
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    private let state = AppState.shared
    private let updates = UpdaterModel.shared

    /// Runs `action` on the key window's router, else on the front Taskeni window's (raised, or
    /// opened if there's none).
    private func act(_ action: @escaping @MainActor (Router) -> Void) {
        if let focused { action(focused) } else { MacAppDelegate.shared?.inFrontWindow(action) }
    }

    var body: some Commands {
        // Taskeni
        CommandGroup(after: .appInfo) {
            Button("Check for Updates…") { updates.checkForUpdates() }
                .disabled(!updates.canCheckForUpdates)
        }

        // File
        CommandGroup(replacing: .newItem) {
            Button("New Task") { act { $0.openQuickAdd() } }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(!state.isLinked)
            Button("New Board…") { act { NewBoardRequest.shared.open(in: $0) } }
                .disabled(!NewBoardRequest.allowed)
            Button("New Window") { openWindow(id: "main") }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            Button("New Tab") { openWindow(id: "place", value: WindowPlace(asTab: true)) }
                .keyboardShortcut("t", modifiers: .command)
            Button("Quick Add…") { MacAppDelegate.shared?.showQuickAddBar() }
                .disabled(!state.isLinked)
            Divider()
            Button("Open Task") {
                if let key = focused?.inspectedTask { focused?.openTaskPage(key) } else { inbox?.openTask() }
            }
            .keyboardShortcut("o", modifiers: .command)
            .disabled(focused?.inspectedTask == nil && !(inbox?.hasSelection ?? false))
            Button("Open Task in New Window") {
                if let key = focused?.inspectedTask { openWindow(id: "place", value: WindowPlace(task: key)) }
            }
            .keyboardShortcut("o", modifiers: [.command, .option])
            .disabled(focused?.inspectedTask == nil)
        }
        CommandGroup(after: .newItem) {
            Divider()
            Button("Open in Browser") { if let focused { Platform.open(PageLink.webURL(of: focused)) } }
                .disabled(focused == nil)
            // ⌥⌘C (⇧⌘C is Show Colors). With a task in the key window it's Task › Copy Link's.
            Button("Copy Link to Page") { if let focused { Clipboard.copy(PageLink.webURL(of: focused)) } }
                .keyboardShortcut(hasTask ? nil : KeyboardShortcut("c", modifiers: [.command, .option]))
                .disabled(focused == nil)
        }

        // Edit › Find… (⌘F): the cursor goes to the page's own filter field when it has one, else
        // to the window's search field. Go › Search Taskeni (⌥⌘F) always uses the window's.
        CommandGroup(after: .textEditing) {
            Button("Find…") {
                if let findInPage { findInPage() } else if let focusWindowSearch { focusWindowSearch() }
            }
            .keyboardShortcut("f", modifiers: .command)
            .disabled(findInPage == nil && focusWindowSearch == nil)
        }

        // View
        CommandGroup(before: .sidebar) {
            Button(focused?.showAssistant == true && focused?.showInspector == true ? "Hide Keni AI" : "Show Keni AI") {
                act { $0.toggleAssistant() }
            }
            .keyboardShortcut("j", modifiers: .command)
            .disabled(!state.isLinked)
            Button("Command Palette…") { act { $0.showPalette = true } }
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
            Button("Back") { if let focused, !focused.currentPath.isEmpty { focused.currentPath.removeLast() } }
                .keyboardShortcut("[", modifiers: .command)
                .disabled(focused?.currentPath.isEmpty ?? true)
            Divider()
            Button("Home") { act { $0.go(.home) } }.keyboardShortcut("h", modifiers: [.command, .shift])
            Button("My Tasks") { act { $0.openMyTasks() } }.keyboardShortcut("m", modifiers: [.command, .shift])
            Button("Inbox") { act { $0.go(.inbox) } }.keyboardShortcut("i", modifiers: [.command, .shift])
            Button("Boards") { act { $0.go(.boards) } }.keyboardShortcut("b", modifiers: [.command, .shift])
            Button("Search Taskeni") { searchTaskeni() }
                .keyboardShortcut("f", modifiers: [.command, .option])
            Divider()
            Button("Team") { act { $0.go(.team) } }
            Button("Reports") { act { $0.go(.reports) } }
            Button("Activity") { act { $0.go(.activity) } }
            Button("Analytics") { act { $0.go(.analytics) } }
            Button("Timesheet") { act { $0.go(.timesheet) } }
            Button("Workload") { act { $0.go(.workload) } }
            Button("Workspace Settings") { act { $0.go(.workspaceSettings) } }
            switchWorkspaceMenu
            let sections = BoardSection.sections(BoardSection.glances(state))
            if !sections.isEmpty {
                Divider()
                let boards = sections.flatMap(\.boards)
                ForEach(Array(boards.enumerated()), id: \.element.id) { i, board in
                    let id = board.id
                    if i < 9 {
                        Button(board.name) { act { $0.openBoard(id) } }
                            .keyboardShortcut(KeyEquivalent(Character(String(i + 1))), modifiers: [.command, .option])
                    } else {
                        Button(board.name) { act { $0.openBoard(id) } }
                    }
                }
            }
        }

        // App-specific menus after Go, from general to specific (HIG: the-menu-bar.md).
        UndoCommands()
        BoardCommands()
        TaskCommands()
        InboxCommands()
        WorkspaceCommands()
        KeniCommands()

        // Help
        CommandGroup(replacing: .help) {
            Button("Taskeni Help") { Platform.open(URL(string: "https://taskeni.app/help")!) }
            // The Shortcuts pane in Settings (it lists your own Quick Add shortcut too); the web
            // page is linked from there.
            Button("Keyboard Shortcuts") {
                MacSettingsRouter.shared.tab = .shortcuts
                openSettings()
            }
            .keyboardShortcut("/", modifiers: .command)
        }
    }

    /// Go › Search Taskeni: the cursor in the window's search field (results show as you type);
    /// with text already there, the Search page too.
    private func searchTaskeni() {
        if let focused, let focusWindowSearch {
            if !focused.searchText.isEmpty { focused.go(.search) }
            focusWindowSearch()
        } else {
            act { $0.go(.search) }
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
}
