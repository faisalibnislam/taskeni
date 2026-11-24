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

    /// Sparkle: checks taskeni.app's appcast daily (Settings › General › Updates) and from Taskeni ›
    /// Check for Updates…, shows what's new, then installs and relaunches. Debug builds and
    /// `--demo-data` runs never contact the feed (`UpdaterModel.updatesEnabled`).
    var updater: SPUStandardUpdaterController { UpdaterModel.shared.controller }

    let state = AppState.shared
    /// Set by the first window: opens a main window (the SwiftUI scene's `openWindow`).
    var openWindowAction: ((WindowPlace) -> Void)?
    /// Set by the first window: opens the Settings window (the scene's `openSettings`).
    var openSettingsAction: (() -> Void)?
    private(set) var menuBar: MenuBarController?
    private(set) var quickAddBar: QuickAddPanelController?
    private var summary: DailySummaryScheduler?
    private var hotKeyID: UInt32?
    /// Work for a window that isn't there yet (a link, notification or Shortcut that launched
    /// Taskeni): runs on the first window's router once it has registered and restored.
    private var pendingWindowActions: [@MainActor (Router) -> Void] = []
    /// A window was asked for on behalf of `pendingWindowActions` and hasn't appeared yet.
    private var awaitingWindow = false
    private var sheetObservers: [NSObjectProtocol] = []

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
        _ = UpdaterModel.shared
        letSheetsQuit()
        // Services › New Taskeni Task (Info.plist NSServices): selected text in any app.
        NSApp.servicesProvider = self
        updateServicesOnce()

        menuBar = MenuBarController(state: state)
        quickAddBar = QuickAddPanelController(state: state)
        _ = registerHotKey()
        summary = DailySummaryScheduler(state: state)
        summary?.reschedule()

        #if DEBUG
        // Sample-data runs (tests, screenshots) come to the front, so selections draw as active.
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--demo-data") { NSApp.activate() }
        // `--open-url <url>` (Debug): a link that arrives before any window exists, as when a
        // link, notification or Shortcut launches Taskeni (tests).
        if let i = args.firstIndex(of: "--open-url"), i + 1 < args.count, let url = URL(string: args[i + 1]) { handle(url) }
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
        if let w = WindowRestoration.shared.frontmost()?.window ?? mainWindows.first(where: { $0.isVisible || $0.isMiniaturized }) {
            if w.isMiniaturized { w.deminiaturize(nil) }
            w.makeKeyAndOrderFront(nil)
        } else {
            openWindowAction?(WindowPlace())
        }
    }

    /// Runs `action` against the front Taskeni window's router, bringing that window forward. With
    /// no window yet (Taskeni launched by a link, a notification or a Shortcut, or all windows
    /// closed), the action waits for the first window to register and restore, then runs there.
    func inFrontWindow(_ action: @escaping @MainActor (Router) -> Void) {
        if let front = WindowRestoration.shared.frontmost() {
            NSApp.activate()
            if front.window.isMiniaturized { front.window.deminiaturize(nil) }
            front.window.makeKeyAndOrderFront(nil)
            state.router = front.router
            action(front.router)
            return
        }
        pendingWindowActions.append(action)
        NSApp.activate()
        guard !awaitingWindow else { return }
        awaitingWindow = true
        // At launch SwiftUI opens the first window itself (`openWindowAction` isn't set yet);
        // later, with every window closed, ask for one.
        openWindowAction?(WindowPlace())
        Task { @MainActor [weak self] in
            // If no window came (it was refused or closed at once), let the next request ask again.
            try? await Task.sleep(for: .seconds(5))
            self?.awaitingWindow = false
        }
    }

    /// Whether a link or notification is waiting for a window (it then keeps the restored page out
    /// of the first window).
    var hasPendingWindowActions: Bool { !pendingWindowActions.isEmpty }

    /// A main window has registered (and the first one restored the others): run what was waiting.
    func windowIsReady(_ router: Router) {
        awaitingWindow = false
        guard !pendingWindowActions.isEmpty else { return }
        let actions = pendingWindowActions
        pendingWindowActions = []
        state.router = router
        actions.forEach { $0(router) }
    }

    // MARK: quitting

    /// Sheets and alert sheets never stop Quit, logout, a restart or Sparkle's relaunch: nothing in
    /// them is worth refusing to quit for (Quick Add keeps its draft).
    private func letSheetsQuit() {
        let center = NotificationCenter.default
        sheetObservers = [
            center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { note in
                guard let window = note.object as? NSWindow else { return }
                MainActor.assumeIsolated {
                    if window.isSheet { window.preventsApplicationTerminationWhenModal = false }
                }
            },
            center.addObserver(forName: NSWindow.willBeginSheetNotification, object: nil, queue: .main) { [weak self] note in
                guard let parent = note.object as? NSWindow else { return }
                MainActor.assumeIsolated {
                    self?.sheetParents.append(parent)
                    // The sheet is attached once this notification returns.
                    DispatchQueue.main.async { [weak self] in
                        MainActor.assumeIsolated { self?.releaseSheets() }
                    }
                }
            },
        ]
    }

    private var sheetParents: [NSWindow] = []

    private func releaseSheets() {
        for parent in sheetParents {
            var sheet = parent.attachedSheet
            while let s = sheet {
                s.preventsApplicationTerminationWhenModal = false
                sheet = s.attachedSheet
            }
        }
        sheetParents = []
    }

    // MARK: Services

    /// Services › New Taskeni Task: the selected text opens the floating quick-add bar, prefilled
    /// (without bringing Taskeni forward). Signed out, the main window opens instead.
    @objc func newTaskFromSelection(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        let text = Self.serviceText(pboard.string(forType: .string) ?? "")
        guard !text.isEmpty else {
            error.pointee = String(localized: "Select some text to make a task from.") as NSString
            return
        }
        guard state.isLinked, let bar = quickAddBar else { showMainWindow(); return }
        bar.composer.text = text
        bar.show()
    }

    /// Selected text as a task title: one line, spaces collapsed, at most 300 characters.
    static func serviceText(_ raw: String) -> String {
        let words = raw.split(whereSeparator: { $0.isWhitespace || $0.isNewline })
        return String(words.joined(separator: " ").prefix(300))
    }

    /// Registers the Services menu item with the system once per build, so it shows without a
    /// logout after an install or update.
    private func updateServicesOnce() {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        let key = "servicesRegisteredBuild"
        guard UserDefaults.standard.string(forKey: key) != build else { return }
        NSUpdateDynamicServices()
        UserDefaults.standard.set(build, forKey: key)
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

    /// Handoff (`app.taskeni.task.view`, `app.taskeni.page.view`): a task by its key, else the
    /// task or page by its web address.
    func continueActivity(_ activity: NSUserActivity) {
        if activity.activityType == "app.taskeni.task.view", let key = activity.userInfo?["key"] as? String, !key.isEmpty {
            handle(DeepLink.openTask(key).url)
        } else if let url = activity.webpageURL {
            handle(url)
        }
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
