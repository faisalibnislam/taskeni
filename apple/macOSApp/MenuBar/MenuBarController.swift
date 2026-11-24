import AppKit
import SwiftUI
import TaskeniKit

/// The menu bar item: the Taskeni mark as a template image. A click toggles the panel; a
/// right-click (or Control-click) shows a short menu. While a timer runs the item reads
/// "TSK-12 0:42", ticking each second. Settings › General can hide the item (`visibleKey`, on by
/// default).
///
/// The panel is a non-activating `NSPanel` on Liquid Glass (like the floating quick-add bar), not
/// an `NSPopover`: it takes the keyboard without activating Taskeni, so the Taskeni window never
/// comes forward over the app you're in. Dragging it away from the menu bar keeps it open as its
/// own window. On macOS 27 the item can use the status-item expanded-interface session, so the panel
/// joins the menu bar's keyboard navigation and menu tracking.
@MainActor
final class MenuBarController: NSObject, NSWindowDelegate, NSMenuDelegate {
    /// UserDefaults key for Settings › General › Show in Menu Bar (on by default).
    static let visibleKey = "showMenuBarItem"
    static let cornerRadius: CGFloat = 16

    let state: AppState
    let model: MenuBarModel
    let composer = MenuQuickAddComposer()
    private let item: NSStatusItem
    private let panel: MenuBarWindow
    /// Ticks the timer title once a second, only while a timer runs.
    private var ticker: Timer?
    /// Reloads the lists every minute while the panel is open.
    private var refresher: Timer?
    private var defaultsObserver: NSObjectProtocol?
    /// Dragged away from the menu bar: stays open (as its own window) until closed.
    private var detached = false
    /// True while the panel is placed in code (its moves then aren't the person's drags).
    private var positioning = false
    /// When the panel last closed by losing the keyboard: a click on the item that caused it
    /// closes it rather than reopening it.
    private var closedAt = Date.distantPast
    /// The macOS 27 expanded-interface delegate (`StatusItemSession`), kept alive here.
    private var session: AnyObject?

    init(state: AppState) {
        self.state = state
        model = MenuBarModel(state: state)
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        panel = MenuBarWindow(contentRect: NSRect(origin: .zero, size: MenuBarPanel.size),
                              styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        super.init()
        #if DEBUG
        // Created once at launch by the app delegate: the place for the Settings area's Debug
        // launch screens that the shell doesn't open (the signed-out welcome page).
        WelcomePreview.showIfAsked()
        #endif

        item.autosaveName = "TaskeniStatusItem"
        if let button = item.button {
            let image = NSImage(named: "Mark")?.copy() as? NSImage
            image?.isTemplate = true
            image?.size = NSSize(width: 18, height: 18)
            button.image = image
            button.imagePosition = .imageLeading
            button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
            button.toolTip = "Taskeni"
            button.setAccessibilityLabel("Taskeni")
            button.setAccessibilityIdentifier("menubar.item")
        }
        if #available(macOS 27, *), Self.usesExpandedInterfaceSession {
            let s = StatusItemSession(self)
            item.expandedInterfaceDelegate = s
            session = s
        } else if let button = item.button {
            // On mouse-down, like the system's menu bar items; which button is read from the
            // current mouse state, not from `NSApp.currentEvent`.
            button.target = self
            button.action = #selector(clicked(_:))
            button.sendAction(on: [.leftMouseDown, .rightMouseDown])
        }

        makePanel()
        applyVisibility()
        defaultsObserver = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.applyVisibility() }
        }
        observeTimer()

        #if DEBUG
        model.applyDebugArguments()
        if ProcessInfo.processInfo.arguments.contains("--menubar-panel") {
            Task { @MainActor [weak self] in
                // After the first window, so the panel isn't closed by it becoming key.
                try? await Task.sleep(for: .milliseconds(1500))
                self?.showPanel(focusQuickAdd: false)
            }
        }
        #endif
    }

    /// macOS 27's status-item sessions (`expandedInterfaceDelegate`). Off: the click toggles the
    /// panel from the button's action, as on macOS 26. Off until it has been checked by hand on
    /// macOS 27 (the item can't be clicked from UI tests): click, right-click, Control-click,
    /// and the menu bar's keyboard navigation must open the panel or the menu exactly once.
    static let usesExpandedInterfaceSession = false

    private func makePanel() {
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .utilityWindow
        panel.delegate = self
        panel.title = "Taskeni"
        panel.setAccessibilityIdentifier("menubar.window")
        panel.onCancel = { [weak self] in self?.closePanel() }

        let host = NSHostingView(rootView: MenuBarPanel(model: model, composer: composer, close: { [weak self] in
            self?.closePanel()
        }))
        host.sizingOptions = [] // a fixed size: the panel never resizes while lists load
        host.frame = NSRect(origin: .zero, size: MenuBarPanel.size)
        host.wantsLayer = true
        host.layer?.cornerRadius = Self.cornerRadius
        host.layer?.cornerCurve = .continuous
        host.layer?.masksToBounds = true
        // The system's Liquid Glass under the panel, as the popover had.
        let glass = NSGlassEffectView(frame: host.frame)
        glass.cornerRadius = Self.cornerRadius
        glass.contentView = host
        panel.contentView = glass
        panel.setContentSize(MenuBarPanel.size)
    }

    // MARK: visibility

    var isVisible: Bool { UserDefaults.standard.object(forKey: Self.visibleKey) as? Bool ?? true }

    private func applyVisibility() {
        let visible = isVisible
        if item.isVisible != visible {
            item.isVisible = visible
            if !visible, isShown { closePanel() }
        }
    }

    // MARK: timer title

    /// Starts or stops the ticker whenever the running timer changes.
    private func observeTimer() {
        let running = withObservationTracking {
            model.timer
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeTimer() }
        }
        if running != nil, ticker == nil {
            let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateTimerTitle() }
            }
            // A seconds counter: a tenth of a second of slack lets the system coalesce wake-ups.
            t.tolerance = 0.1
            RunLoop.main.add(t, forMode: .common)
            ticker = t
        } else if running == nil {
            ticker?.invalidate()
            ticker = nil
        }
        updateTimerTitle()
    }

    private func updateTimerTitle() {
        guard let button = item.button else { return }
        if let timer = model.timer {
            let title = " " + MenuBarModel.timerTitle(key: timer.key, elapsed: Date().timeIntervalSince(timer.startedAt))
            if button.title != title {
                item.length = NSStatusItem.variableLength
                button.title = title
                button.toolTip = String(localized: "Timer running on \(timer.key): \(timer.title)")
                button.setAccessibilityLabel(String(localized: "Taskeni, timer running on \(timer.key)"))
            }
        } else if !button.title.isEmpty {
            button.title = ""
            item.length = NSStatusItem.squareLength
            button.toolTip = "Taskeni"
            button.setAccessibilityLabel("Taskeni")
        }
    }

    /// The status item's title, for tests.
    var title: String { item.button?.title ?? "" }

    // MARK: clicks

    /// A secondary click: the right button, or Control with the left one (current state, read on
    /// mouse-down while the button is still pressed).
    private static var isSecondaryClick: Bool {
        NSEvent.pressedMouseButtons & 0b10 != 0 || NSEvent.modifierFlags.contains(.control)
    }

    @objc private func clicked(_ sender: NSStatusBarButton) {
        if Self.isSecondaryClick { showMenu() } else { toggle() }
    }

    /// The macOS 27 session began (a click on the item, or keyboard navigation in the menu bar).
    fileprivate func sessionBegan(cancel: @escaping () -> Void) {
        if Self.isSecondaryClick {
            cancel()
            showMenu()
        } else {
            showPanel(focusQuickAdd: true)
        }
    }

    // MARK: panel

    var isShown: Bool { panel.isVisible }

    /// Opens or closes the panel (a click on the item).
    func toggle() {
        if isShown {
            closePanel()
        } else if Date().timeIntervalSince(closedAt) > 0.3 {
            showPanel(focusQuickAdd: true)
        }
    }

    /// Shows the panel under the item without activating Taskeni.
    func showPanel(focusQuickAdd: Bool) {
        if !isShown {
            detached = false
            place()
            panel.alphaValue = 1
        }
        panel.makeKeyAndOrderFront(nil)
        // After the panel is key, or the text field can't take focus.
        if focusQuickAdd { DispatchQueue.main.async { self.model.requestFocus() } }
        startRefreshing()
        watchClicksElsewhere()
        Task { await model.refresh() }
    }

    /// Closes the panel (Esc, an action in it, a click elsewhere, the item again).
    func closePanel() {
        guard isShown else { return }
        closedAt = Date()
        panel.orderOut(nil)
        refresher?.invalidate()
        refresher = nil
        if let m = outsideClicks { NSEvent.removeMonitor(m) }
        outsideClicks = nil
        detached = false
        if #available(macOS 27, *) { item.expandedInterfaceSession?.cancel() }
    }

    /// Under the item, its trailing edge kept on screen; under the menu bar's trailing end when
    /// the item is hidden (turned off in Settings, or no room for it).
    private func place() {
        let size = MenuBarPanel.size
        let itemFrame = item.button?.window?.frame
        let screen = item.button?.window?.screen ?? NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? .zero
        var x: CGFloat
        let top: CGFloat
        if let f = itemFrame, f.height > 0, item.isVisible {
            x = f.midX - size.width / 2
            top = f.minY - 6
        } else {
            x = visible.maxX - size.width - 12
            top = visible.maxY - 6
        }
        x = min(max(x, visible.minX + 8), visible.maxX - size.width - 8)
        positioning = true
        panel.setFrame(NSRect(x: x, y: top - size.height, width: size.width, height: size.height), display: false)
        positioning = false
    }

    /// A click in another app closes the panel too (the panel never activated Taskeni, so that
    /// click may not take its key status away).
    private var outsideClicks: Any?

    private func watchClicksElsewhere() {
        guard outsideClicks == nil else { return }
        outsideClicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.detached else { return }
                self.closePanel()
            }
        }
    }

    private func startRefreshing() {
        refresher?.invalidate()
        let t = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                Task { await self.model.refresh() }
            }
        }
        t.tolerance = 5
        RunLoop.main.add(t, forMode: .common)
        refresher = t
    }

    // MARK: NSWindowDelegate

    /// A click elsewhere closes the panel, unless it was dragged off as its own window.
    func windowDidResignKey(_ notification: Notification) {
        guard !detached else { return }
        closePanel()
    }

    /// Dragging the panel away from the menu bar keeps it open as its own window.
    func windowDidMove(_ notification: Notification) {
        if !positioning, isShown { detached = true }
    }

    // MARK: right-click menu

    private func showMenu() {
        if isShown { closePanel() }
        let menu = NSMenu()
        menu.delegate = self
        if let timer = model.timer {
            menu.addItem(DockMenuItem(String(localized: "Stop Timer on \(timer.key)")) { [weak self] in
                Task { await self?.model.stopTimer() }
            })
            menu.addItem(.separator())
        }
        let quickAdd = DockMenuItem(String(localized: "Quick Add…")) { MacAppDelegate.shared?.showQuickAddBar() }
        menu.addItem(quickAdd)
        menu.addItem(DockMenuItem(String(localized: "Open Taskeni")) { MacAppDelegate.shared?.showMainWindow() })
        menu.addItem(.separator())
        menu.addItem(DockMenuItem(String(localized: "Settings…")) { Self.openSettings() })
        let updates = UpdaterModel.shared
        let check = DockMenuItem(String(localized: "Check for Updates…")) { updates.checkForUpdates() }
        check.isEnabled = updates.canCheckForUpdates
        menu.autoenablesItems = false
        menu.addItem(check)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: String(localized: "Quit Taskeni"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        guard let button = item.button else { return }
        // Under the item, like its own menu would be.
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 5), in: button)
    }

    // MARK: settings

    /// Opens the Settings window (the SwiftUI Settings scene's `openSettings`).
    static func openSettings() {
        NSApp.activate()
        if let open = MacAppDelegate.shared?.openSettingsAction {
            open()
        } else {
            // No window has appeared yet to hand over `openSettings`.
            NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        }
    }
}

/// The panel's window: borderless, takes the keyboard without activating Taskeni (like Spotlight).
final class MenuBarWindow: NSPanel {
    var onCancel: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { onCancel?() }
}

/// macOS 27: the status item's expanded-interface session shows and hides the panel.
@available(macOS 27, *)
@MainActor
private final class StatusItemSession: NSObject, @MainActor NSStatusItemExpandedInterfaceDelegate {
    private weak var controller: MenuBarController?

    init(_ controller: MenuBarController) {
        self.controller = controller
    }

    func statusItem(_ statusItem: NSStatusItem, didBegin expandedInterfaceSession: NSStatusItemExpandedInterfaceSession) {
        controller?.sessionBegan { expandedInterfaceSession.cancel() }
    }

    func statusItemDidEndExpandedInterfaceSession(_ statusItem: NSStatusItem, animated: Bool) {
        controller?.closePanel()
    }
}
