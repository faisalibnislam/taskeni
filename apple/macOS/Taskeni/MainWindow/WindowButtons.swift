import AppKit

/// Moves the standard close/minimise/zoom buttons into the top-left of the web app's sidebar card
/// (the window has a full-size content view, a transparent title bar and no toolbar).
///
/// AppKit lays the title bar out again on resize, key changes, full screen and tab changes, so the
/// position is re-applied after each of those (the controller calls `apply()`) and whenever the
/// title bar container or the buttons report a frame change.
///
/// How: the buttons live in `NSTitlebarView` inside `NSTitlebarContainerView`. The container is
/// made `2 × centerY` tall (so the buttons can sit lower than the default 28pt bar) and only as
/// wide as the buttons need, so it never covers the page's own top bar; the buttons are then
/// placed at `left` with their usual spacing, vertically centred on `centerY`.
@MainActor
final class WindowButtons {
    /// Where the buttons go, in points from the window's top-left: the close button's left edge,
    /// and the buttons' vertical centre. Matches `src/styles/mac-shell.css` (sidebar card at 12pt,
    /// a 52pt header strip → centre at 38pt; the card's 14pt inner padding → left at 26pt).
    static let left: CGFloat = 26
    static let centerY: CGFloat = 38
    /// The page's top band holding the buttons (sidebar header strip / top bar row).
    static let band: CGFloat = 76

    /// The web view's page zoom: the page's strip grows and shrinks with it, so the buttons follow.
    var scale: CGFloat = 1

    private weak var window: NSWindow?
    private var original: (container: NSRect, titlebar: NSRect, buttons: [NSRect])?
    private var applied = false
    private var applying = false
    nonisolated(unsafe) private var observers: [NSObjectProtocol] = []

    init(window: NSWindow) {
        self.window = window
    }

    deinit {
        for o in observers { NotificationCenter.default.removeObserver(o) }
    }

    private var buttons: [NSButton] {
        guard let window else { return [] }
        return [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap { window.standardWindowButton($0) }
    }

    private var titlebarView: NSView? { window?.standardWindowButton(.closeButton)?.superview }
    private var container: NSView? { titlebarView?.superview }

    /// Puts the buttons in the sidebar. No-op in full screen (AppKit shows them in its own bar).
    func apply() {
        guard !applying, let window, !window.styleMask.contains(.fullScreen) else { return }
        let bs = buttons
        guard bs.count == 3, let titlebar = titlebarView, let container, let frameView = container.superview else { return }
        applying = true
        defer { applying = false }
        if original == nil {
            original = (container.frame, titlebar.frame, bs.map(\.frame))
            watch([container, titlebar] + bs)
        }
        guard let original else { return }
        let size = original.buttons[0].size
        let gap = original.buttons[1].minX - original.buttons[0].maxX
        let left = (Self.left * scale).rounded()
        let height = max((Self.centerY * scale * 2).rounded(), size.height + 4)
        let width = left + 3 * size.width + 2 * gap + 16

        var c = container.frame
        c.size.height = height
        c.size.width = min(width, frameView.bounds.width)
        c.origin.x = 0
        c.origin.y = frameView.isFlipped ? 0 : frameView.bounds.height - height
        if container.frame != c { container.frame = c }
        let t = NSRect(origin: .zero, size: c.size)
        if titlebar.frame != t { titlebar.frame = t }
        for (i, b) in bs.enumerated() {
            let origin = NSPoint(x: left + CGFloat(i) * (size.width + gap), y: ((height - size.height) / 2).rounded())
            if b.frame.origin != origin { b.setFrameOrigin(origin) }
        }
        applied = true
    }

    /// Back to AppKit's own title bar layout (full screen, a visible tab bar, the fallback layout).
    func restore() {
        guard applied, let original, let titlebar = titlebarView, let container, let frameView = container.superview else { return }
        applying = true
        defer { applying = false }
        applied = false
        var c = original.container
        c.size.width = frameView.bounds.width
        c.origin.y = frameView.isFlipped ? 0 : frameView.bounds.height - c.height
        container.frame = c
        titlebar.frame = NSRect(origin: .zero, size: c.size)
        for (b, f) in zip(buttons, original.buttons) { b.setFrameOrigin(f.origin) }
        container.needsLayout = true
        titlebar.needsLayout = true
    }

    var isApplied: Bool { applied }

    /// Right edge of the zoom button in points from the window's left, once placed.
    var buttonsRight: CGFloat? {
        guard applied, let zoom = window?.standardWindowButton(.zoomButton) else { return nil }
        return zoom.frame.maxX
    }

    /// Re-applies after AppKit moves things back (title bar relayout), on the next run loop turn.
    private func watch(_ views: [NSView]) {
        for v in views {
            v.postsFrameChangedNotifications = true
            observers.append(NotificationCenter.default.addObserver(forName: NSView.frameDidChangeNotification, object: v, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.applied, !self.applying else { return }
                    DispatchQueue.main.async { MainActor.assumeIsolated { if self.applied { self.apply() } } }
                }
            })
        }
    }

    // MARK: double click

    /// What System Settings › Desktop & Dock › "Double-click a window's title bar to" says.
    enum DoubleClickAction: Equatable { case zoom, fill, minimize, none }

    static func doubleClickAction(_ defaults: UserDefaults = .standard) -> DoubleClickAction {
        switch defaults.string(forKey: "AppleActionOnDoubleClick") {
        case "Minimize": return .minimize
        case "None": return .none
        case "Fill": return .fill
        case "Maximize": return .zoom
        default:
            // Older setting (before the menu had more than two choices).
            return defaults.bool(forKey: "AppleMiniaturizeOnDoubleClick") ? .minimize : .zoom
        }
    }

    private var frameBeforeFill: NSRect?

    func performDoubleClickAction() {
        guard let window else { return }
        switch Self.doubleClickAction() {
        case .minimize: window.performMiniaturize(nil)
        case .zoom: window.performZoom(nil)
        case .none: break
        case .fill:
            guard let screen = window.screen ?? NSScreen.main else { return }
            let target = screen.visibleFrame
            // AppKit's resize animation is ours to skip with Reduce Motion (the system's own zoom
            // already does).
            let animate = !MacTheme.Motion.reduceMotion
            if window.frame.equalTo(target), let previous = frameBeforeFill {
                window.setFrame(previous, display: true, animate: animate)
                frameBeforeFill = nil
            } else {
                frameBeforeFill = window.frame
                window.setFrame(target, display: true, animate: animate)
            }
        }
    }
}
