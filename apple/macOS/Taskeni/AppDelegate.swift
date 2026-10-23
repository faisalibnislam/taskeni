import AppKit
import Sparkle
import SwiftUI
import TaskeniKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    let model = AppModel.shared
    /// Sparkle: checks taskeni.app's appcast daily (and from Taskeni › Check for Updates…), shows
    /// what's new, then installs and relaunches. Debug builds don't check by themselves.
    #if DEBUG
    let updater = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil)
    #else
    let updater = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
    #endif
    private(set) var windows: WindowManager!
    private(set) var statusItem: StatusItemController!
    private(set) var summary: DailySummaryScheduler?
    private var settingsWindow: NSWindow?
    private var hotKeyID: UInt32?

    func applicationWillFinishLaunching(_ notification: Notification) {
        // taskeni:// links (share extension hand-off, notifications, Shortcuts).
        NSAppleEventManager.shared().setEventHandler(self, andSelector: #selector(handleURLEvent(_:reply:)),
                                                     forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        windows = WindowManager(model: model)
        windows.onBoardsChanged = { [weak self] in self?.refreshBoardMenus() }
        statusItem = StatusItemController(model: model)
        NSApp.mainMenu = MainMenu.build(app: self)

        Notifier.shared.activate()
        Notifier.shared.onOpenLink = { [weak self] target in
            switch target {
            case .file(let url): NSWorkspace.shared.activateFileViewerSelecting([url])
            case .url(let url): self?.handle(url)
            }
        }

        NotificationCenter.default.addObserver(forName: .taskeniOpenURL, object: nil, queue: .main) { [weak self] note in
            guard let url = note.object as? URL else { return }
            MainActor.assumeIsolated { self?.open(url) }
        }
        NotificationCenter.default.addObserver(forName: .taskeniShowQuickAdd, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.showQuickAdd() }
        }

        _ = registerHotKey()
        summary = DailySummaryScheduler(model: model)
        summary?.reschedule()

        // Opened at login or by a link/intent in the background: stay in the menu bar only (the
        // restored windows load, and appear when Taskeni is opened).
        let launchedAsLoginItem = NSAppleEventManager.shared().currentAppleEvent?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        windows.restore(show: !launchedAsLoginItem)

        if model.hasToken {
            Task {
                await model.refreshAll()
                refreshBoardMenus()
                await PushRegistrar.shared.registerIfPossible()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        windows?.saveNow()
    }

    func application(_ application: NSApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        PushRegistrar.shared.didRegister(deviceToken)
    }

    func application(_ application: NSApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        // Expected without the aps-environment entitlement (no paid account). The app works without push.
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag || !windows.hasVisibleWindow { showMainWindow() }
        return true
    }

    /// Closing the windows keeps Taskeni in the menu bar.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    // MARK: windows

    @objc func showMainWindow() {
        windows.showWindows()
    }

    /// Opens a link in the key (or front-most) window: in-app routing when the web app is loaded.
    func open(_ url: URL) {
        windows.showWindows()
        windows.frontOrNew().open(url)
    }

    func open(path: String) {
        open(model.server.appURL(path: path))
    }

    /// The window that gets menu actions when no Taskeni window is key (Settings in front, or all
    /// windows closed): shown first.
    private func frontWindow() -> MainWindowController {
        windows.showWindows()
        return windows.frontOrNew()
    }

    /// Settings › Link: ask the web app to show its "Allow" prompt.
    @objc func requestLink(_ sender: Any?) {
        frontWindow().requestLink(sender)
    }

    /// Re-run after the link changes so every window's next page load sees it.
    func installUserScripts() {
        windows.installUserScripts()
    }

    @objc func newWindow(_ sender: Any?) {
        windows.showWindows()
        windows.newWindow()
        NSApp.activate()
    }

    /// "Version 1.0.00", without the build number in brackets.
    @objc func showAbout() {
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(options: [.applicationVersion: BuildInfo.version, .version: ""])
    }

    @objc func showSettings() {
        if settingsWindow == nil {
            let host = NSHostingController(rootView: MacPreferencesView(model: model))
            host.sizingOptions = [.preferredContentSize]
            let w = NSWindow(contentViewController: host)
            w.title = "Taskeni Settings"
            w.styleMask = [.titled, .closable, .miniaturizable]
            w.isReleasedWhenClosed = false
            w.tabbingMode = .disallowed
            w.center()
            settingsWindow = w
        }
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    @objc func showQuickAdd() {
        statusItem.showPopover(focusQuickAdd: true)
    }

    func serverChanged() {
        windows.loadHomeIfNeeded()
        summary?.reschedule()
        Task {
            await model.refreshAll()
            refreshBoardMenus()
        }
    }

    // MARK: menu actions with no Taskeni window in front (forwarded to the front window)

    @objc func newTask(_ sender: Any?) { frontWindow().newTask(sender) }
    @objc func newWindowForTab(_ sender: Any?) {
        if let f = windows.front, f.window?.isVisible == true { windows.newTab(in: f, url: nil) } else { newWindow(sender) }
    }
    @objc func goBack(_ sender: Any?) { frontWindow().goBack(sender) }
    @objc func goForward(_ sender: Any?) { frontWindow().goForward(sender) }
    @objc func reloadPage(_ sender: Any?) { frontWindow().reloadPage(sender) }
    @objc func reloadFromOrigin(_ sender: Any?) { frontWindow().reloadFromOrigin(sender) }
    @objc func goHome(_ sender: Any?) { frontWindow().goHome(sender) }
    @objc func goMyTasks(_ sender: Any?) { frontWindow().goMyTasks(sender) }
    @objc func goBoards(_ sender: Any?) { frontWindow().goBoards(sender) }
    @objc func goInbox(_ sender: Any?) { frontWindow().goInbox(sender) }
    @objc func goSearch(_ sender: Any?) { frontWindow().goSearch(sender) }
    @objc func openBoard(_ sender: Any?) { frontWindow().openBoard(sender) }
    @objc func setBoardView(_ sender: Any?) { frontWindow().setBoardView(sender) }
    @objc func toggleTaskeniSidebar(_ sender: Any?) { frontWindow().toggleTaskeniSidebar(sender) }
    @objc func focusWebSearch(_ sender: Any?) { frontWindow().focusWebSearch(sender) }
    @objc func openShortcutsSheet(_ sender: Any?) { frontWindow().openShortcutsSheet(sender) }
    @objc func copyPageLink(_ sender: Any?) { windows.front?.copyPageLink(sender) }
    @objc func openInBrowser(_ sender: Any?) { windows.front?.openInBrowser(sender) }
    @objc func zoomIn(_ sender: Any?) { windows.front?.zoomIn(sender) }
    @objc func zoomOut(_ sender: Any?) { windows.front?.zoomOut(sender) }
    @objc func actualSize(_ sender: Any?) { windows.front?.actualSize(sender) }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(goBack(_:)), #selector(goForward(_:)), #selector(copyPageLink(_:)), #selector(openInBrowser(_:)),
             #selector(setBoardView(_:)), #selector(toggleTaskeniSidebar(_:)), #selector(zoomIn(_:)), #selector(zoomOut(_:)),
             #selector(actualSize(_:)):
            guard let f = windows.front else { item.state = .off; return false }
            return f.validateMenuItem(item)
        default:
            return true
        }
    }

    // MARK: boards (Go menu, Dock menu)

    /// The front window's boards as the web app lists them, else the API's list.
    var boardList: [BoardRef] {
        if let b = windows?.front?.boards, !b.isEmpty { return b }
        return model.boards.map { BoardRef(id: $0.id, name: $0.name, colorHex: $0.colorHex) }
    }

    func refreshBoardMenus() {
        MainMenu.setBoards(boardList)
    }

    // MARK: Dock menu

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        menu.addItem(MainMenu.item("New Task", #selector(newTask(_:)), "", [], target: self))
        menu.addItem(MainMenu.item("New Window", #selector(newWindow(_:)), "", [], target: self))

        if model.hasToken {
            menu.addItem(.separator())
            menu.addItem(NSMenuItem.sectionHeader(title: "Due Today"))
            let open = model.dueToday.filter { !$0.done }
            if open.isEmpty {
                let none = NSMenuItem(title: model.dueLoadedAt == nil ? "Loading…" : "Nothing due today", action: nil, keyEquivalent: "")
                none.isEnabled = false
                menu.addItem(none)
            }
            for task in open.prefix(12) {
                let i = MainMenu.item(task.key + "  " + task.title, #selector(openDueTask(_:)), "", [], target: self)
                i.representedObject = model.webURL(for: task)
                i.toolTip = task.board
                menu.addItem(i)
            }
            Task { await model.refreshDueToday() } // fresh for next time
        }

        let boards = boardList
        if !boards.isEmpty {
            menu.addItem(.separator())
            let holder = NSMenuItem(title: "Boards", action: nil, keyEquivalent: "")
            let sub = NSMenu(title: "Boards")
            for run in BoardRef.grouped(boards) {
                if let title = run.title { sub.addItem(NSMenuItem.sectionHeader(title: title)) }
                for b in run.boards {
                    let i = MainMenu.item(b.name, #selector(openBoard(_:)), "", [], target: self)
                    i.representedObject = b.id
                    i.image = MainMenu.boardSwatch(b.colorHex)
                    sub.addItem(i)
                }
            }
            holder.submenu = sub
            menu.addItem(holder)
        }
        return menu
    }

    @objc private func openDueTask(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        open(url)
    }

    // MARK: hotkey

    /// (Re)registers the global quick-add shortcut. Returns false if the combo is taken.
    @discardableResult
    func registerHotKey() -> Bool {
        unregisterHotKey()
        guard model.prefs.hotKeyEnabled else { return true }
        hotKeyID = HotKeyCenter.shared.register(keyCode: model.prefs.hotKeyCode, modifiers: model.prefs.hotKeyModifiers) { [weak self] in
            self?.statusItem.togglePopover()
        }
        MainMenu.updateQuickAddShortcut()
        return hotKeyID != nil
    }

    func unregisterHotKey() {
        if let id = hotKeyID { HotKeyCenter.shared.unregister(id) }
        hotKeyID = nil
    }

    // MARK: links

    @objc private func handleURLEvent(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let s = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue, let url = URL(string: s) else { return }
        handle(url)
    }

    func handle(_ url: URL) {
        if url.scheme == "http" || url.scheme == "https" {
            open(url)
            return
        }
        // Continue with Google finishing through a link (see OAuthSignIn).
        if OAuthSignIn.handleCallback(url, fallback: windows.front?.webView, appURL: model.server.appURL) {
            windows.front?.showWindow(nil)
            return
        }
        guard let link = DeepLink(url: url) else { return }
        switch link {
        case .quickAdd:
            showQuickAdd()
        case .openPath(let path):
            open(path: path)
        case .openTask(let key):
            Task { await openTask(key) }
        case .addTask(let title, let description):
            Task { await addSharedTask(title: title, description: description) }
        }
    }

    func openTask(_ key: String) async {
        do {
            let task = try await model.requireAPI().task(key)
            open(model.webURL(for: task))
        } catch {
            showMainWindow()
            presentError(error, title: "Couldn't open \(key)")
        }
    }

    /// Task hand-off from the share extension.
    private func addSharedTask(title: String, description: String?) async {
        do {
            let task = try await model.createTask(title: title, description: description)
            Notifier.shared.post(.created, title: "Added \(task.key)", body: "\(task.title) — \(task.board)", link: DeepLink.openTask(task.key).url)
            await model.refreshDueToday()
        } catch {
            Notifier.shared.post(.error, title: "Couldn't add the shared task", body: error.localizedDescription)
            if case APIError.missingToken = error { showSettings() }
        }
    }

    func presentError(_ error: Error, title: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = error.localizedDescription
        if let w = windows.front?.window, w.isVisible { alert.beginSheetModal(for: w) } else { alert.runModal() }
    }
}
