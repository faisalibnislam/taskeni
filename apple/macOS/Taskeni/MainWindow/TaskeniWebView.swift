import AppKit
import WebKit

/// The main window's web view. Remembers the last mouse-down so the web app's `windowDrag`
/// message (posted from its mousedown handler on an empty top area) can start a native window drag.
@MainActor
final class TaskeniWebView: WKWebView {
    private var lastMouseDown: NSEvent?

    /// Height of the top band (window title bar area) where a click on an inactive window goes
    /// straight to the page, so the window can be dragged by its sidebar header or top bar without
    /// clicking it first. 0 while the page sits below a normal title bar.
    var firstMouseBand: CGFloat = 0

    override func mouseDown(with event: NSEvent) {
        lastMouseDown = event
        super.mouseDown(with: event)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        if let event, firstMouseBand > 0, event.type == .leftMouseDown {
            let p = convert(event.locationInWindow, from: nil)
            let fromTop = isFlipped ? p.y : bounds.height - p.y
            if fromTop >= 0, fromTop <= firstMouseBand { return true }
        }
        return super.acceptsFirstMouse(for: event)
    }

    /// The mouse-down that made the page post `windowDrag`/`titlebarDoubleClick`, if it is recent
    /// and the button is still held (a quick click may be over before the message arrives).
    func pendingMouseDown(requireButtonDown: Bool) -> NSEvent? {
        guard let down = lastMouseDown, down.type == .leftMouseDown,
              ProcessInfo.processInfo.systemUptime - down.timestamp < 1.5 else { return nil }
        if requireButtonDown, NSEvent.pressedMouseButtons & 1 == 0 { return nil }
        return down
    }

    /// Moves the window with the mouse, starting from the remembered mouse-down.
    func performWindowDrag() {
        guard let window, let down = pendingMouseDown(requireButtonDown: true) else { return }
        lastMouseDown = nil
        window.performDrag(with: down)
        // The drag consumes the mouse-up, which WebKit would otherwise still be waiting for (it
        // would treat the next mouse moves as a held button). Hand it one at the starting point.
        if let up = NSEvent.mouseEvent(
            with: .leftMouseUp, location: down.locationInWindow, modifierFlags: down.modifierFlags,
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
            eventNumber: down.eventNumber, clickCount: down.clickCount, pressure: 0) {
            super.mouseUp(with: up)
        }
    }

    /// Click count of the remembered mouse-down (2 for a double click).
    var pendingClickCount: Int { pendingMouseDown(requireButtonDown: false)?.clickCount ?? 0 }

    func forgetMouseDown() { lastMouseDown = nil }
}
