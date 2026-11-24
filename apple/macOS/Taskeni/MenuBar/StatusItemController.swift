import AppKit
import Sparkle
import SwiftUI
import TaskeniKit

/// The menu bar extra: the Taskeni mark as a template image; click (or the global hotkey) opens
/// the menu bar popover. Right-click shows a small menu. While the web app's timer runs, the
/// mark gets "TSK-12 0:12" next to it.
@MainActor
final class StatusItemController: NSObject, NSPopoverDelegate, NSMenuDelegate {
    private let item: NSStatusItem
    private let popover = NSPopover()
    private let model: AppModel
    let focus = QuickAddFocus()
    /// Ticks the timer title once a second, only while a timer runs.
    private var ticker: Timer?
    /// Reloads the lists every minute while the popover is open.
    private var refresher: Timer?

    init(model: AppModel) {
        self.model = model
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()

        if let button = item.button {
            let image = NSImage(named: "Mark") ?? NSImage(systemSymbolName: "checkmark.square", accessibilityDescription: "Taskeni")
            image?.isTemplate = true
            image?.size = NSSize(width: 18, height: 18)
            button.image = image
            button.imagePosition = .imageLeading
            button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
            button.toolTip = "Taskeni"
            button.setAccessibilityLabel("Taskeni")
            button.target = self
            button.action = #selector(clicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        let host = NSHostingController(rootView: MenuBarPanel(model: model, focus: focus, close: { [weak self] in
            self?.popover.performClose(nil)
        }))
        host.sizingOptions = [] // a fixed size: the popover never resizes while lists load
        popover.contentViewController = host
        popover.contentSize = MenuBarPanel.size

        observeTimer()
    }

    // MARK: timer title

    /// Starts or stops the ticker whenever `model.timer` changes.
    private func observeTimer() {
        withObservationTracking {
            _ = model.timer
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeTimer() }
        }
        if model.timer != nil, ticker == nil {
            let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateTimerTitle() }
            }
            // A seconds counter: a tenth of a second of slack lets the system coalesce wake-ups.
            t.tolerance = 0.1
            RunLoop.main.add(t, forMode: .common)
            ticker = t
        } else if model.timer == nil {
            ticker?.invalidate()
            ticker = nil
        }
        updateTimerTitle()
    }

    private func updateTimerTitle() {
        guard let button = item.button else { return }
        if let timer = model.timer {
            let elapsed = max(0, Int(Date().timeIntervalSince(timer.startedAt)))
            let h = elapsed / 3600, m = (elapsed % 3600) / 60, s = elapsed % 60
            let clock = h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
            let title = " \(timer.taskKey) \(clock)"
            if button.title != title {
                item.length = NSStatusItem.variableLength
                button.title = title
                button.toolTip = "Timer running on \(timer.taskKey): \(timer.taskTitle)"
            }
        } else if !button.title.isEmpty {
            button.title = ""
            item.length = NSStatusItem.squareLength
            button.toolTip = "Taskeni"
        }
    }

    func stopTimer() {
        guard let key = model.timer?.taskKey else { return }
        (NSApp.delegate as? AppDelegate)?.windows.sendToFront(.stopTimer(taskKey: key))
    }

    // MARK: popover

    @objc private func clicked(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp || NSApp.currentEvent?.modifierFlags.contains(.control) == true {
            showMenu()
        } else {
            togglePopover()
        }
    }

    func togglePopover() {
        if popover.isShown { popover.performClose(nil) } else { showPopover(focusQuickAdd: true) }
    }

    func showPopover(focusQuickAdd: Bool) {
        guard let button = item.button else { return }
        NSApp.activate()
        if !popover.isShown {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
        popover.contentViewController?.view.window?.makeKey()
        // After the window is key, or the text field can't take focus.
        if focusQuickAdd { DispatchQueue.main.async { self.focus.request() } }
        Task { await model.refreshAll() }
    }

    func popoverDidShow(_ notification: Notification) {
        refresher?.invalidate()
        let t = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                Task { await self.model.refreshAll() }
            }
        }
        t.tolerance = 5
        RunLoop.main.add(t, forMode: .common)
        refresher = t
    }

    func popoverDidClose(_ notification: Notification) {
        refresher?.invalidate()
        refresher = nil
    }

    // MARK: right-click menu

    private func showMenu() {
        if popover.isShown { popover.performClose(nil) }
        let app = NSApp.delegate as? AppDelegate
        let menu = NSMenu()
        menu.delegate = self
        if let timer = model.timer {
            menu.addItem(item("Stop Timer on \(timer.taskKey)", #selector(menuStopTimer)))
            menu.addItem(.separator())
        }
        let quickAdd = item("Quick Add…", #selector(menuQuickAdd))
        if let shortcut = MainMenu.quickAddItem {
            quickAdd.keyEquivalent = shortcut.keyEquivalent
            quickAdd.keyEquivalentModifierMask = shortcut.keyEquivalentModifierMask
        }
        menu.addItem(quickAdd)
        menu.addItem(item("Open Taskeni", #selector(menuOpen)))
        menu.addItem(.separator())
        menu.addItem(item("Settings…", #selector(menuSettings)))
        if let updater = app?.updater {
            let check = NSMenuItem(title: "Check for Updates…", action: #selector(SPUStandardUpdaterController.checkForUpdates(_:)), keyEquivalent: "")
            check.target = updater
            menu.addItem(check)
        }
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Taskeni", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        // Attach for this click only; left-click keeps opening the popover.
        item.menu = menu
        item.button?.performClick(nil)
    }

    func menuDidClose(_ menu: NSMenu) {
        item.menu = nil
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: "")
        i.target = self
        return i
    }

    @objc private func menuStopTimer() { stopTimer() }
    @objc private func menuQuickAdd() { showPopover(focusQuickAdd: true) }
    @objc private func menuOpen() { (NSApp.delegate as? AppDelegate)?.showMainWindow() }
    @objc private func menuSettings() { (NSApp.delegate as? AppDelegate)?.showSettings() }
}

/// Lets AppKit ask the SwiftUI text field to take focus when the popover opens.
@MainActor
@Observable
final class QuickAddFocus {
    private(set) var generation = 0
    func request() { generation += 1 }
}
