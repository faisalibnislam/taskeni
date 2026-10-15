import AppKit
import SwiftUI
import TaskeniKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel.shared
    private(set) var mainWindow: MainWindowController!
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
        mainWindow = MainWindowController(model: model)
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

        // Opened at login or by a link/intent in the background: stay in the menu bar only.
        let launchedAsLoginItem = NSAppleEventManager.shared().currentAppleEvent?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        if !launchedAsLoginItem { mainWindow.showWindow(nil) }

        if model.hasToken {
            Task {
                await model.refreshAll()
                await PushRegistrar.shared.registerIfPossible()
            }
        }
    }

    func application(_ application: NSApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        PushRegistrar.shared.didRegister(deviceToken)
    }

    func application(_ application: NSApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        // Expected without the aps-environment entitlement (no paid account). The app works without push.
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { showMainWindow() }
        return true
    }

    /// Closing the window keeps Taskeni in the menu bar.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    // MARK: windows

    @objc func showMainWindow() {
        mainWindow.showWindow(nil)
    }

    func open(_ url: URL) {
        mainWindow.open(url)
    }

    @objc func showSettings() {
        if settingsWindow == nil {
            let host = NSHostingController(rootView: SettingsView(model: model))
            host.sizingOptions = [.preferredContentSize]
            let w = NSWindow(contentViewController: host)
            w.title = "Taskeni Settings"
            w.styleMask = [.titled, .closable, .miniaturizable]
            w.isReleasedWhenClosed = false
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
        mainWindow.loadHomeIfNeeded()
        summary?.reschedule()
        Task { await model.refreshAll() }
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
        guard let link = DeepLink(url: url) else { return }
        switch link {
        case .quickAdd:
            showQuickAdd()
        case .openPath(let path):
            mainWindow.open(path: path)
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
        if let w = mainWindow.window, w.isVisible { alert.beginSheetModal(for: w) } else { alert.runModal() }
    }
}
