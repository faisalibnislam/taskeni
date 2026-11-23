import AppKit
import Sparkle
import SwiftUI
import TaskeniKit
import UserNotifications

/// The AppKit side of the app: Sparkle, the menu bar item and its panel, the floating quick-add
/// bar and its global shortcut, the Dock (menu, badge, visibility), links, notifications and push.
@MainActor
final class MacAppDelegate: NSObject, NSApplicationDelegate {
    static private(set) weak var shared: MacAppDelegate?

    /// Sparkle: checks taskeni.app's appcast daily (and from Taskeni › Check for Updates…), shows
    /// what's new, then installs and relaunches. Debug builds don't check by themselves.
    #if DEBUG
    let updater = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil)
    #else
    let updater = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
    #endif

    let state = AppState.shared
    /// Set by the first window: opens a main window (the SwiftUI scene's `openWindow`).
    var openWindowAction: ((WindowPlace) -> Void)?
    private(set) var menuBar: MenuBarController?
    private(set) var quickAddBar: QuickAddPanelController?
    private var summary: DailySummaryScheduler?
    private var hotKeyID: UInt32?

    override init() {
        super.init()
        Self.shared = self
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        // taskeni:// links (share extension hand-off, notifications, Shortcuts) when no window
        // takes them (SwiftUI's onOpenURL handles them while one is open).
        NSAppleEventManager.shared().setEventHandler(self, andSelector: #selector(handleURLEvent(_:reply:)),
                                                     forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
        NSWindow.allowsAutomaticWindowTabbing = true
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Opened at login: stay in the menu bar until Taskeni is opened.
        WindowRestoration.shared.launchedAtLogin = NSAppleEventManager.shared().currentAppleEvent?
            .paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        // Menu-bar-only (Settings › General) is applied once the first window exists; changing
        // the activation policy before launch finishes stops SwiftUI opening it.
        if UserDefaults.standard.object(forKey: Self.showInDockKey) as? Bool == false { applyDockVisibility() }
        Notifier.shared.activate()
        Notifier.shared.onOpenLink = { [weak self] target in
            switch target {
            case .file(let url): NSWorkspace.shared.activateFileViewerSelecting([url])
            case .url(let url): self?.handle(url)
            }
        }
        NotificationCenter.default.addObserver(forName: .taskeniOpenURL, object: nil, queue: .main) { [weak self] note in
            guard let url = note.object as? URL else { return }
            MainActor.assumeIsolated { self?.handle(url) }
        }
        NotificationCenter.default.addObserver(forName: .taskeniShowQuickAdd, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.showQuickAddBar() }
        }

        menuBar = MenuBarController(state: state)
        quickAddBar = QuickAddPanelController(state: state)
        _ = registerHotKey()
        summary = DailySummaryScheduler(state: state)
        summary?.reschedule()

        #if DEBUG
        // Sample-data runs (tests, screenshots) come to the front, so selections draw as active.
        if ProcessInfo.processInfo.arguments.contains("--demo-data") { NSApp.activate() }
        #endif
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            if self.mainWindows.isEmpty {
                // Launched outside Launch Services (a terminal, the UI test runner): SwiftUI opens
                // its first window on the "open application" event, so ask Launch Services for it.
                let config = NSWorkspace.OpenConfiguration()
                config.activates = true
                _ = try? await NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config)
            }
        }
        if state.isLinked {
            Task {
                await state.refreshAll(automatic: true)
                await PushRegistrar.shared.registerIfPossible()
            }
        }
    }

    func application(_ application: NSApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let hex = PushRegistration.hex(deviceToken)
        Task { await PushRegistrar.shared.didRegister(hex) }
    }

    func application(_ application: NSApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        // Expected without the aps-environment entitlement. The app works without push.
    }

    func applicationWillTerminate(_ notification: Notification) {
        WindowRestoration.shared.saveNow()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { showMainWindow() }
        return true
    }

    /// Closing the windows keeps Taskeni in the menu bar.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    // MARK: windows

    /// The main windows (not Settings, panels or the menu bar's).
    var mainWindows: [NSWindow] {
        NSApp.windows.filter { $0.tabbingIdentifier == "taskeni.main" }
    }

    /// Brings a main window forward, opening one if there's none.
    func showMainWindow(_ place: WindowPlace? = nil) {
        NSApp.activate()
        if let place {
            openWindowAction?(place)
            return
        }
        if let w = mainWindows.first(where: { $0.isVisible || $0.isMiniaturized }) {
            if w.isMiniaturized { w.deminiaturize(nil) }
            w.makeKeyAndOrderFront(nil)
        } else {
            openWindowAction?(WindowPlace())
        }
    }

    /// Runs `action` against the front window's router, opening a window first when none shows.
    func inFrontWindow(_ action: @escaping @MainActor (Router) -> Void) {
        let hadWindow = mainWindows.contains { $0.isVisible }
        showMainWindow()
        if hadWindow {
            action(state.router)
        } else {
            // The new window's router becomes the app's front router once it appears.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(250))
                action(state.router)
            }
        }
    }

    // MARK: quick add

    /// The floating quick-add bar (the global shortcut, File › Quick Add…).
    func showQuickAddBar() {
        guard state.isLinked else { showMainWindow(); return }
        quickAddBar?.toggle()
    }

    /// (Re)registers the global quick-add shortcut. Returns false if the combination is taken.
    @discardableResult
    func registerHotKey() -> Bool {
        unregisterHotKey()
        let prefs = state.prefs
        guard prefs.hotKeyEnabled else { return true }
        hotKeyID = HotKeyCenter.shared.register(keyCode: prefs.hotKeyCode, modifiers: prefs.hotKeyModifiers) { [weak self] in
            self?.showQuickAddBar()
        }
        return hotKeyID != nil
    }

    func unregisterHotKey() {
        if let id = hotKeyID { HotKeyCenter.shared.unregister(id) }
        hotKeyID = nil
    }

    func rescheduleSummary() { summary?.reschedule() }
    func sendSummaryNow() async { await summary?.send(force: true) }

    // MARK: Dock

    /// Settings › General › Show in Dock (on by default). Off: menu bar only.
    static let showInDockKey = "showInDock"

    func applyDockVisibility() {
        let show = UserDefaults.standard.object(forKey: Self.showInDockKey) as? Bool ?? true
        NSApp.setActivationPolicy(show ? .regular : .accessory)
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        menu.addItem(DockMenuItem("New Task") { [weak self] in self?.inFrontWindow { $0.openQuickAdd() } })
        menu.addItem(DockMenuItem("New Window") { [weak self] in self?.showMainWindow(WindowPlace()) })
        guard state.isLinked else { return menu }

        menu.addItem(.separator())
        menu.addItem(NSMenuItem.sectionHeader(title: String(localized: "Due Today")))
        let due = ((state.home?.overdue ?? []) + (state.home?.dueToday ?? [])).filter { !$0.done }
        if due.isEmpty {
            let none = NSMenuItem(title: state.home == nil ? String(localized: "Loading…") : String(localized: "Nothing due today"), action: nil, keyEquivalent: "")
            none.isEnabled = false
            menu.addItem(none)
        }
        for task in due.prefix(12) {
            let key = task.key
            let item = DockMenuItem("\(task.key)  \(task.title)") { [weak self] in self?.inFrontWindow { $0.openTask(key) } }
            item.toolTip = task.board
            menu.addItem(item)
        }

        let sections = BoardSection.sections(BoardSection.glances(state))
        if !sections.isEmpty {
            menu.addItem(.separator())
            let holder = NSMenuItem(title: String(localized: "Boards"), action: nil, keyEquivalent: "")
            let sub = NSMenu(title: String(localized: "Boards"))
            for section in sections {
                if let title = section.title { sub.addItem(NSMenuItem.sectionHeader(title: title)) }
                for b in section.boards {
                    let id = b.id
                    let item = DockMenuItem(b.name) { [weak self] in self?.inFrontWindow { $0.openBoard(id) } }
                    item.image = Lucide.nsImage(Lucide.icon(b.icon) != nil ? b.icon : "columns-3", size: 14)
                    sub.addItem(item)
                }
            }
            holder.submenu = sub
            menu.addItem(holder)
        }
        return menu
    }

    // MARK: links

    @objc private func handleURLEvent(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let s = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue, let url = URL(string: s) else { return }
        handle(url)
    }

    /// taskeni:// links and web app addresses: a quick add, a task, a page, or a shared task.
    func handle(_ url: URL) {
        if url.scheme == DeepLink.scheme, let link = DeepLink(url: url) {
            switch link {
            case .quickAdd:
                showQuickAddBar()
                return
            case .addTask(let title, let description):
                Task { await addSharedTask(title: title, description: description) }
                return
            default:
                break
            }
        }
        inFrontWindow { [state] router in
            state.router = router
            state.open(url)
        }
    }

    /// Task hand-off from the share extension: created on the default board, with a notification.
    private func addSharedTask(title: String, description: String?) async {
        do {
            guard let api = state.session.api() else { throw APIError.missingToken }
            var board = state.defaultBoardID
            if board == nil { board = try await api.boards().boards.first?.id }
            guard let board else { throw APIError.badRequest(String(localized: "Pick a default board in Settings first.")) }
            let task = try await api.createTask(NewTask(board: board, title: title, description: description))
            Notifier.shared.post(.created, title: String(localized: "Added \(task.key)"), body: "\(task.title) — \(task.board)",
                                 link: DeepLink.openTask(task.key).url)
            await state.refreshHome()
        } catch {
            Notifier.shared.post(.error, title: String(localized: "Couldn't add the shared task"), body: error.localizedDescription)
        }
    }
}

/// A menu item that runs a closure (Dock and status-item menus).
final class DockMenuItem: NSMenuItem {
    private let run: @MainActor @Sendable () -> Void

    init(_ title: String, _ run: @escaping @MainActor @Sendable () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError() }

    @objc private func fire() {
        let run = run
        MainActor.assumeIsolated { run() }
    }
}
