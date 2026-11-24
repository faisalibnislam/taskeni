import AppKit
import SwiftUI
import TaskeniKit

/// Where a window opens (`openWindow(value:)`): a page, and a task opened as a page in it. `id`
/// keeps two windows on the same place apart (SwiftUI brings an open window with the same value to
/// the front rather than opening another).
struct WindowPlace: Codable, Hashable {
    var id = UUID()
    var board: String?
    var task: String?
    var page: String?
    /// A sidebar place (`AppSection.restorationKey`), the task in the panel and the frame: windows
    /// reopened after Quit (`WindowRestoration`).
    var section: String?
    var inspected: String?
    var frame: String?
    /// The window (its registered id, `WindowRestoration.entryID(of:)`) whose tab group this one
    /// joins: the window that asked for a new tab, or a restored group's first window.
    var tabHost: UUID?
    /// A restored tab's place in its group (1, 2, …); nil puts a new tab after its host.
    var tabIndex: Int?

    /// Join the tab group of the window that asked (⌘T, Open in New Tab).
    var asTab: Bool { tabHost != nil }

    /// `asTab: true` joins the tab group of `WindowTabs.host` if set, else the key Taskeni window,
    /// read now (when the tab is asked for), not when the new window appears.
    @MainActor
    init(id: UUID = UUID(), board: String? = nil, task: String? = nil, page: String? = nil, section: String? = nil,
         inspected: String? = nil, frame: String? = nil, asTab: Bool = false, tabHost: UUID? = nil, tabIndex: Int? = nil) {
        self.id = id
        self.board = board
        self.task = task
        self.page = page
        self.section = section
        self.inspected = inspected
        self.frame = frame
        self.tabHost = tabHost ?? (asTab ? WindowTabs.requestingWindowID() : nil)
        self.tabIndex = tabIndex
    }
}

/// One Taskeni window: signed out, the welcome and sign-in page; signed in, the sidebar, the page
/// and the trailing panel. Each window (and native tab) has its own `Router`; the key window's is
/// also `AppState.shared.router`, so links, notifications and the menu bar open in it.
struct MainWindow: View {
    var place: WindowPlace?
    @State private var router = Router(section: .home)
    @State private var window: NSWindow?
    /// The window's id in `WindowRestoration` (a place's own id, so restored tabs can name their group).
    @State private var id: UUID

    init(place: WindowPlace?) {
        self.place = place
        _id = State(initialValue: place?.id ?? UUID())
    }
    @Environment(\.appearsActive) private var appearsActive
    private let state = AppState.shared

    var body: some View {
        Group {
            if state.isLinked && !Self.debugSignedOut {
                MainSplitView(state: state, router: router)
                    .transition(.opacity)
            } else {
                WelcomeView(state: state)
                    .transition(.opacity)
            }
        }
        .motion(Motion.standard, value: state.isLinked)
        #if DEBUG
        .modifier(DebugTypeSize())
        #endif
        .environment(router)
        // List Density (Settings › General, shared with the web): tighter task rows when compact.
        .environment(\.compactRows, AccountStore.shared.prefs["density"]?.string == "compact")
        .tint(Palette.accent)
        .focusedSceneValue(\.router, router)
        .background(WindowReader { window = $0 })
        .onAppear {
            router.adapt(wide: true)
            apply(place)
            // A new window opens at Start Page (Settings › General); saved windows restore over it.
            if place == nil, !Self.debugLaunchSection { router.section = Self.startSection }
            #if DEBUG
            // `--section <name>` (with `--demo-data`): open a screen for tests and screenshots.
            let args = ProcessInfo.processInfo.arguments
            if place == nil || place?.board == nil, let i = args.firstIndex(of: "--section"), i + 1 < args.count {
                router.applyLaunchSection(args[i + 1])
                if args[i + 1] == "task" { router.homePath = []; router.openTaskPage("TSK-12") }
            }
            #endif
            if appearsActive { state.router = router }
            AccountStore.shared.applyAppearance()
            #if DEBUG
            // `--appearance light|dark` (Debug): screenshots in either mode, whatever Settings says.
            let a = ProcessInfo.processInfo.arguments
            if let i = a.firstIndex(of: "--appearance"), i + 1 < a.count {
                NSApp.appearance = NSAppearance(named: a[i + 1] == "dark" ? .darkAqua : .aqua)
            }
            #endif
        }
        .onChange(of: appearsActive) { _, active in if active { state.router = router } }
        .onChange(of: window) { _, w in
            guard let w else { return }
            w.tabbingIdentifier = "taskeni.main"
            if let f = place?.frame, place?.asTab != true {
                WindowRestoration.shared.apply(.init(section: "", frame: f), to: router, window: w, page: false)
            }
            let delegate = MacAppDelegate.shared
            let restoredInBackground = WindowRestoration.shared.register(id, router: router, window: w, place: place)
            if place == nil, !Self.debugLaunchSection {
                // A link or notification that launched Taskeni keeps this window for itself.
                WindowRestoration.shared.restore(into: router, window: w, id: id, keepPage: delegate?.hasPendingWindowActions == true) {
                    delegate?.openWindowAction?($0)
                }
            }
            // Links, notifications and Shortcuts that arrived before any window run here now.
            if !restoredInBackground { delegate?.windowIsReady(router) }
        }
        .onDisappear { WindowRestoration.shared.unregister(id) }
        .onChange(of: router.section) { WindowRestoration.shared.saveSoon() }
        .onChange(of: router.currentPath) { WindowRestoration.shared.saveSoon() }
        .onChange(of: router.inspectedTask) { WindowRestoration.shared.saveSoon() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didMoveNotification)) { note in
            if (note.object as? NSWindow) === window { WindowRestoration.shared.saveSoon() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didEndLiveResizeNotification)) { note in
            if (note.object as? NSWindow) === window { WindowRestoration.shared.saveSoon() }
        }
    }

    /// The account's Start Page: Home, My Tasks, All Boards or Inbox.
    private static var startSection: AppSection {
        switch AccountStore.shared.prefs["startPage"]?.string {
        case "my": .myTasks
        case "boards": .boards
        case "inbox": .inbox
        default: .home
        }
    }

    /// `--signed-out` (Debug): the welcome and sign-in screen in the main window, for tests and
    /// screenshots, whatever account this Mac has.
    private static var debugSignedOut: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("--signed-out")
        #else
        false
        #endif
    }

    /// Debug runs that open a given screen don't restore saved windows.
    private static var debugLaunchSection: Bool {
        #if DEBUG
        let a = ProcessInfo.processInfo.arguments
        if a.contains("--restore-windows") { return false }
        return a.contains("--section") || a.contains("--demo-data")
        #else
        return false
        #endif
    }

    private func apply(_ place: WindowPlace?) {
        guard let place else { return }
        if let key = place.section, let section = AppSection(restorationKey: key) {
            if case .board(let id) = section { router.openBoard(id) } else { router.section = section }
        }
        if let key = place.inspected { router.openTask(key) }
        if let board = place.board { router.openBoard(board) }
        if let page = place.page { router.openWebPath(page) }
        if let task = place.task { router.openTaskPage(task) }
    }
}

/// Signed in: `NavigationSplitView` (sidebar | page) with the task / Keni AI panel as an
/// inspector, the unified Liquid Glass toolbar and the window's search field.
struct MainSplitView: View {
    @Bindable var state: AppState
    @Bindable var router: Router
    @State private var columns: NavigationSplitViewVisibility = .all
    /// The toolbar's search field: Edit › Find… (⌘F) and Go › Search Taskeni (⌥⌘F) put the cursor in it.
    @FocusState private var searchFocused: Bool
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            Sidebar(state: state, router: router)
                .navigationSplitViewColumnWidth(min: 200, ideal: 236, max: 340)
        } detail: {
            NavigationStack(path: router.binding(for: router.section)) {
                SectionPage(section: router.section)
                    .navigationDestination(for: Route.self) { RouteView(route: $0) }
            }
            .id(router.section)
            // New Task, Keni and the panel, then a gap, then the page's own items.
            .toolbar { WindowToolbar(router: router) }
            .overlay(alignment: .top) { ToastOverlay(state: state) }
        }
        .inspector(isPresented: $router.showInspector) {
            InspectorPanel(router: router)
                .inspectorColumnWidth(min: Metrics.inspectorMin, ideal: Metrics.inspectorIdeal, max: Metrics.inspectorMax)
        }
        .searchable(text: $router.searchText, placement: .toolbar, prompt: Text("Search"))
        .searchFocused($searchFocused)
        .focusedSceneValue(\.focusWindowSearch, WindowAction { searchFocused = true })
        // Handoff: another Mac or an iPhone continues on the same page (in Safari without the app).
        // A task open in the panel or as a page advertises its own activity.
        .userActivity(PageActivity.type, isActive: state.isLinked) { activity in
            activity.title = PageActivity.title(router.section)
            activity.webpageURL = PageLink.webURL(of: router, state: state, includeTask: false)
            activity.targetContentIdentifier = router.section.restorationKey
            activity.isEligibleForHandoff = true
        }
        .onSubmit(of: .search) { if !router.searchText.isEmpty { router.go(.search) } }
        .onChange(of: router.searchText) { _, text in
            // Typing in the toolbar's field shows results; clearing it goes back.
            if !text.isEmpty, router.section != .search { router.go(.search) }
        }
        .sheet(isPresented: $router.showQuickAdd, onDismiss: {
            router.quickAddListID = nil
            router.quickAddBoardID = nil
            router.quickAddDraft = nil
        }) {
            QuickAddView()
        }
        .sheet(isPresented: $router.showPalette) {
            CommandPalette()
        }
        .onChange(of: router.showSettings) { _, on in
            guard on else { return }
            router.showSettings = false
            // Personal pages live in the Settings window; workspace pages in the main window.
            switch router.settingsPage {
            case .root, .profile, .security, .notifications, .appearance:
                MacSettingsRouter.shared.page = router.settingsPage
                openSettings()
            default:
                WorkspaceSettingsRouter.shared.page = router.settingsPage
                router.go(.workspaceSettings)
            }
        }
        // Text or a link dropped on the window from another app becomes a new task (Quick Add).
        // A Taskeni card arrives as its own type first, so one let go over empty space, the
        // sidebar or the panel is ignored instead of turning into its text.
        .dropDestination(for: TaskClip.self) { items, _ in
            guard !items.contains(where: { $0.task != nil }) else { return }
            var draft: String?
            switch items.first {
            case .url(let url) where !url.isFileURL: draft = url.absoluteString
            case .text(let text): draft = text.trimmingCharacters(in: .whitespacesAndNewlines)
            default: break
            }
            guard let draft, !draft.isEmpty else { return }
            router.quickAddDraft = String(draft.prefix(300))
            router.openQuickAdd()
        }
        .onChange(of: router.inspectedTask) { _, key in
            // Selecting a task in a list shows it in the panel.
            if key != nil { router.showAssistant = false; router.showInspector = true }
        }
        .task {
            if state.home == nil { await state.refreshAll(automatic: true) }
        }
    }
}

/// The page for a sidebar item.
struct SectionPage: View {
    let section: AppSection
    var body: some View {
        switch section {
        case .home, .settings, .members: HomeView()
        case .myTasks: MyTasksView()
        case .inbox: InboxView()
        case .search: SearchView()
        case .boards: BoardsView()
        case .board(let id): BoardView(boardId: id).id(id)
        case .team: TeamView()
        case .reports: ReportsView()
        case .activity: ActivityView()
        case .analytics: AnalyticsView()
        case .timesheet: TimesheetView()
        case .workload: WorkloadView()
        case .workspaceSettings, .admin: WorkspaceSettingsView()
        }
    }
}

/// A page pushed onto the content column's stack.
struct RouteView: View {
    let route: Route
    var body: some View {
        switch route {
        case .task(let key): TaskView(key: key)
        case .board(let id): BoardView(boardId: id).id(id)
        case .boardSettings(let id): BoardSettingsView(boardId: id)
        case .myTasks: MyTasksView()
        case .person(let id): PersonView(userId: id)
        case .section(let page): SectionPage(section: page)
        }
    }
}

/// The trailing panel: Keni AI while it's open, else the selected task, else a hint.
struct InspectorPanel: View {
    @Bindable var router: Router

    var body: some View {
        Group {
            if router.showAssistant {
                KeniView(question: router.assistantQuestion)
            } else if let key = router.inspectedTask {
                TaskInspector(key: key)
                    .id(key)
            } else {
                EmptyState(String(localized: "No Task Selected"), icon: "panel-right",
                           message: String(localized: "Select a task to see its details here."))
            }
        }
        .onChange(of: router.showAssistant) { _, on in if !on { router.assistantQuestion = nil } }
    }
}

// MARK: - Focused values (menu commands act on the key window)

extension FocusedValues {
    @Entry var router: Router?
    /// Puts the cursor in the window's toolbar search field (Go › Search Taskeni, and Edit › Find…
    /// when the page has no field of its own).
    @Entry var focusWindowSearch: WindowAction?
    /// A page's own filter field (a board's Search This Board, the Inbox's search): pages publish
    /// it with `.focusedSceneValue(\.findInPage, WindowAction { fieldFocused = true })` and
    /// Edit › Find… (⌘F) focuses it instead of the toolbar field.
    @Entry var findInPage: WindowAction?
}

/// A window's action for a menu command (a focused value).
struct WindowAction {
    let run: @MainActor () -> Void
    init(_ run: @escaping @MainActor () -> Void) { self.run = run }
    @MainActor func callAsFunction() { run() }
}

// MARK: - The NSWindow behind a SwiftUI view

/// Reads the hosting `NSWindow` (window tabs, restoration, frame).
struct WindowReader: NSViewRepresentable {
    let found: (NSWindow?) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = ReaderView()
        view.found = found
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    final class ReaderView: NSView {
        var found: ((NSWindow?) -> Void)?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            let w = window
            DispatchQueue.main.async { [found] in found?(w) }
        }
    }
}

/// Native window tabs: a window opened with `asTab` joins the tab group of the window that asked
/// for it (⌘T, Open in New Tab). The asking window's id travels in the `WindowPlace`
/// (`tabHost`), so two quick requests can't swap hosts; `WindowRestoration.register` does the join.
@MainActor
enum WindowTabs {
    /// The window asking for a tab, if the caller sets it just before making the `WindowPlace`
    /// (else the key Taskeni window is used). Read and cleared by `WindowPlace(asTab: true)`.
    static weak var host: NSWindow?

    /// The registered id of the window asking for a tab.
    static func requestingWindowID() -> UUID? {
        defer { host = nil }
        let restoration = WindowRestoration.shared
        return restoration.entryID(of: host) ?? restoration.entryID(of: NSApp.keyWindow) ?? restoration.frontmost()?.id
    }
}

#if DEBUG
/// `--type-size xxxLarge` (Debug): a larger text size for screenshots and layout checks.
private struct DebugTypeSize: ViewModifier {
    func body(content: Content) -> some View {
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "--type-size"), i + 1 < args.count {
            let sizes: [String: DynamicTypeSize] = ["large": .large, "xLarge": .xLarge, "xxLarge": .xxLarge, "xxxLarge": .xxxLarge,
                                                    "accessibility1": .accessibility1, "accessibility3": .accessibility3, "accessibility5": .accessibility5]
            content.dynamicTypeSize(sizes[args[i + 1]] ?? .large)
        } else {
            content
        }
    }
}
#endif
