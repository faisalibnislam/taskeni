import AppKit
import SwiftUI
import TaskeniKit

/// The menu bar extra: the Taskeni mark as a template image; click (or the global hotkey) opens
/// the quick-add popover. Right-click shows a small menu.
@MainActor
final class StatusItemController: NSObject, NSPopoverDelegate {
    private let item: NSStatusItem
    private let popover = NSPopover()
    private let model: AppModel
    let focus = QuickAddFocus()
    private var ticker: Timer?

    init(model: AppModel) {
        self.model = model
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()

        if let button = item.button {
            let image = NSImage(named: "Mark") ?? NSImage(systemSymbolName: "checkmark.square", accessibilityDescription: "Taskeni")
            image?.isTemplate = true
            image?.size = NSSize(width: 18, height: 18)
            button.image = image
            button.toolTip = "Taskeni — quick add"
            button.setAccessibilityLabel("Taskeni")
            button.target = self
            button.action = #selector(clicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        popover.contentSize = NSSize(width: 380, height: 520)
        popover.contentViewController = NSHostingController(rootView: QuickAddPopover(model: model, focus: focus, close: { [weak self] in
            self?.popover.performClose(nil)
        }))

        // While your time-tracking timer runs, show "TSK-12 0:12" next to the mark.
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateTimerTitle() }
        }
        RunLoop.main.add(t, forMode: .common)
        ticker = t
    }

    private func updateTimerTitle() {
        guard let button = item.button else { return }
        if let timer = model.timer {
            let elapsed = Int(Date().timeIntervalSince(timer.startedAt))
            let h = elapsed / 3600, m = (elapsed % 3600) / 60, s = elapsed % 60
            let clock = h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
            let title = " \(timer.taskKey) \(clock)"
            if button.title != title {
                item.length = NSStatusItem.variableLength
                button.title = title
                button.imagePosition = .imageLeading
                button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
                button.toolTip = "Timer running on \(timer.taskKey): \(timer.taskTitle)"
            }
        } else if !button.title.isEmpty {
            button.title = ""
            item.length = NSStatusItem.squareLength
            button.toolTip = "Taskeni — quick add"
        }
    }

    func stopTimer() {
        guard model.timer != nil else { return }
        Task {
            if let minutes = try? await TimerStore.shared.stop() {
                Notifier.shared.post(.created, title: "Timer stopped", body: "\(TimerStore.format(minutes)) logged.")
            }
        }
    }

    @objc private func clicked(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp {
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
        if focusQuickAdd { focus.request() }
        Task { await model.refreshAll() }
    }

    private func showMenu() {
        let menu = NSMenu()
        if let timer = model.timer {
            menu.addItem(withTitle: "Stop Timer on \(timer.taskKey)", action: #selector(menuStopTimer), keyEquivalent: "").target = self
            menu.addItem(.separator())
        }
        menu.addItem(withTitle: "Quick Add…", action: #selector(menuQuickAdd), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Open Taskeni", action: #selector(menuOpen), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings…", action: #selector(menuSettings), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Quit Taskeni", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil // so left-click keeps opening the popover
    }

    @objc private func menuStopTimer() { stopTimer() }
    @objc private func menuQuickAdd() { showPopover(focusQuickAdd: true) }
    @objc private func menuOpen() { (NSApp.delegate as? AppDelegate)?.showMainWindow() }
    @objc private func menuSettings() { (NSApp.delegate as? AppDelegate)?.showSettings() }

    func popoverDidClose(_ notification: Notification) {
        focus.reset()
    }
}

/// Lets AppKit ask the SwiftUI text field to take focus when the popover opens.
@MainActor
@Observable
final class QuickAddFocus {
    private(set) var generation = 0
    func request() { generation += 1 }
    func reset() {}
}
