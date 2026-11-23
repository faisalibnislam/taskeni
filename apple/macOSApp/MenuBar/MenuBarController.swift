import AppKit
import Sparkle
import SwiftUI
import TaskeniKit

/// The menu bar item: the Taskeni mark as a template image. A click (or the panel's own shortcut)
/// toggles the popover with the panel; a right-click (or Control-click) shows a short menu. While
/// a timer runs the item reads "TSK-12 0:42", ticking each second. Settings › General can hide the
/// item (`visibleKey`, on by default).
@MainActor
final class MenuBarController: NSObject, NSPopoverDelegate, NSMenuDelegate {
    /// UserDefaults key for Settings › General › Show in Menu Bar (on by default).
    static let visibleKey = "showMenuBarItem"

    let state: AppState
    let model: MenuBarModel
    let composer = MenuQuickAddComposer()
    private let item: NSStatusItem
    private let popover = NSPopover()
    /// Ticks the timer title once a second, only while a timer runs.
    private var ticker: Timer?
    /// Reloads the lists every minute while the popover is open.
    private var refresher: Timer?
    private var defaultsObserver: NSObjectProtocol?

    init(state: AppState) {
        self.state = state
        model = MenuBarModel(state: state)
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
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
            button.target = self
            button.action = #selector(clicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        let host = NSHostingController(rootView: MenuBarPanel(model: model, composer: composer, close: { [weak self] in
            self?.popover.performClose(nil)
        }))
        host.sizingOptions = [] // a fixed size: the popover never resizes while lists load
        popover.contentViewController = host
        popover.contentSize = MenuBarPanel.size

        applyVisibility()
        defaultsObserver = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.applyVisibility() }
        }
        observeTimer()

        #if DEBUG
        model.applyDebugArguments()
        if ProcessInfo.processInfo.arguments.contains("--menubar-panel") {
            Task { @MainActor [weak self] in
                // After the first window, so the popover isn't closed by it becoming key.
                try? await Task.sleep(for: .milliseconds(1500))
                self?.showPopover(focusQuickAdd: false)
            }
        }
        #endif
    }

    // MARK: visibility

    var isVisible: Bool { UserDefaults.standard.object(forKey: Self.visibleKey) as? Bool ?? true }

    private func applyVisibility() {
        let visible = isVisible
        if item.isVisible != visible {
            item.isVisible = visible
            if !visible, popover.isShown { popover.performClose(nil) }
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

    // MARK: popover

    @objc private func clicked(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp || NSApp.currentEvent?.modifierFlags.contains(.control) == true {
            showMenu()
        } else {
            toggle()
        }
    }

    /// Opens or closes the panel (a click on the item).
    func toggle() {
        if popover.isShown { popover.performClose(nil) } else { showPopover(focusQuickAdd: true) }
    }

    func showPopover(focusQuickAdd: Bool) {
        guard let button = item.button else { return }
        NSApp.activate()
        if !popover.isShown {
            if let frame = button.window?.frame, frame.height > 0, item.isVisible {
                popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            } else {
                // The item is hidden (turned off in Settings, or the system had no room for it):
                // the panel opens under the menu bar's trailing end instead.
                let anchor = fallbackAnchor()
                popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minY)
            }
        }
        popover.contentViewController?.view.window?.makeKey()
        // After the window is key, or the text field can't take focus.
        if focusQuickAdd { DispatchQueue.main.async { self.model.requestFocus() } }
        Task { await model.refresh() }
    }

    var isShown: Bool { popover.isShown }

    /// A clear one-point window under the menu bar's trailing end, for the panel to point at
    /// when the item itself isn't on screen.
    private var anchorWindow: NSWindow?

    private func fallbackAnchor() -> NSView {
        let screen = NSScreen.main ?? NSScreen.screens.first
        let frame = screen?.frame ?? .zero
        let visible = screen?.visibleFrame ?? .zero
        let rect = NSRect(x: frame.maxX - 220, y: visible.maxY - 2, width: 24, height: 2)
        let window = anchorWindow ?? {
            let w = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
            w.isOpaque = false
            w.backgroundColor = .clear
            w.level = .statusBar
            w.ignoresMouseEvents = true
            w.isReleasedWhenClosed = false
            w.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
            return w
        }()
        window.setFrame(rect, display: false)
        window.orderFrontRegardless()
        anchorWindow = window
        return window.contentView ?? NSView()
    }

    func popoverDidShow(_ notification: Notification) {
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

    func popoverDidClose(_ notification: Notification) {
        refresher?.invalidate()
        refresher = nil
        anchorWindow?.orderOut(nil)
    }

    /// Dragging the panel away from the menu bar keeps it open as its own window.
    func popoverShouldDetach(_ popover: NSPopover) -> Bool { true }

    // MARK: right-click menu

    private func showMenu() {
        if popover.isShown { popover.performClose(nil) }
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
        if let updater = MacAppDelegate.shared?.updater {
            let check = NSMenuItem(title: String(localized: "Check for Updates…"), action: #selector(SPUStandardUpdaterController.checkForUpdates(_:)), keyEquivalent: "")
            check.target = updater
            menu.addItem(check)
        }
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: String(localized: "Quit Taskeni"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        // Attached for this click only; a left-click keeps opening the panel.
        item.menu = menu
        item.button?.performClick(nil)
    }

    func menuDidClose(_ menu: NSMenu) {
        item.menu = nil
    }

    // MARK: settings

    /// Opens the Settings window the way Taskeni › Settings… does (the SwiftUI Settings scene).
    static func openSettings() {
        NSApp.activate()
        let appMenu = NSApp.mainMenu?.items.first?.submenu
        if let menu = appMenu, let index = menu.items.firstIndex(where: { $0.keyEquivalent == "," && $0.keyEquivalentModifierMask == .command }) {
            menu.performActionForItem(at: index)
        } else {
            NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        }
    }
}
