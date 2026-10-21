import AppKit
import TaskeniKit
import WebKit

/// All Taskeni windows and tabs. They share one website data store (one sign-in) and one user
/// content controller (the bridge script and message handler), so linking from any window updates
/// every window's next page load.
///
/// Windows, their tabs, frames and pages are saved as they change and reopened at launch (Taskeni
/// does this itself rather than through AppKit's state restoration, which macOS skips after Quit
/// when "Close windows when quitting an application" is on, the default).
@MainActor
final class WindowManager: NSObject {
    private let model: AppModel
    let userContentController = WKUserContentController()
    private let bridge: WebBridge
    private(set) var controllers: [MainWindowController] = []
    private weak var lastActive: MainWindowController?
    private var saveScheduled = false
    private var restoring = false

    /// The front window's boards changed (Go menu).
    var onBoardsChanged: (() -> Void)?

    init(model: AppModel) {
        self.model = model
        bridge = WebBridge(model: model)
        super.init()
        bridge.windows = self
        userContentController.add(WeakScriptHandler(bridge), name: NativeBridge.handlerName)
        installUserScripts()
    }

    // MARK: web views

    func makeConfiguration() -> WKWebViewConfiguration {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default() // persistent: sign-in survives restarts, shared by all windows
        config.userContentController = userContentController
        config.applicationNameForUserAgent = NativeBridge.userAgentSuffix(.macos).trimmingCharacters(in: .whitespaces)
        config.preferences.isElementFullscreenEnabled = true
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        return config
    }

    /// `window.TaskeniNative` for the next page load in every window (re-run after linking changes).
    func installUserScripts() {
        userContentController.removeAllUserScripts()
        let script = NativeBridge.bootstrapScript(
            platform: .macos,
            deviceId: DeviceIdentity.id(),
            deviceName: Host.current().localizedName ?? "Mac",
            linkedWorkspaceId: model.linkInfo?.workspaceId)
        userContentController.addUserScript(WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: true))
    }

    func controller(for webView: WKWebView?) -> MainWindowController? {
        guard let webView else { return nil }
        return controllers.first { $0.webView === webView }
    }

    // MARK: the inset title bar

    private var insetKey: String { "macShellInset|" + ServerConfig.origin(of: model.server.appURL) }

    /// The web app on this server lays itself out around the window buttons (it said `shell`).
    var insetSupported: Bool { model.prefs.defaults.bool(forKey: insetKey) }

    func setInsetSupported(_ on: Bool) {
        guard on != insetSupported else { return }
        model.prefs.defaults.set(on, forKey: insetKey)
        for c in controllers { c.updateTitlebar() }
    }

    // MARK: which window

    /// The window menu actions, links and notifications go to: the key window, else the most
    /// recently active one, else any visible one.
    var front: MainWindowController? {
        if let key = NSApp.keyWindow, let c = controllers.first(where: { $0.window === key }) { return c }
        if let main = NSApp.mainWindow, let c = controllers.first(where: { $0.window === main }) { return c }
        if let last = lastActive, last.window?.isVisible == true { return last }
        for w in NSApp.orderedWindows {
            if let c = controllers.first(where: { $0.window === w }) { return c }
        }
        return controllers.first { $0.window?.isVisible == true } ?? lastActive ?? controllers.first
    }

    /// `front`, creating the first window if there is none. Not shown.
    func frontOrNew() -> MainWindowController {
        if let f = front { return f }
        return makeController(url: startURL(), frame: initialFrame())
    }

    var hasVisibleWindow: Bool { controllers.contains { $0.window?.isVisible == true || $0.window?.isMiniaturized == true } }

    func didActivate(_ c: MainWindowController) {
        let changed = lastActive !== c
        lastActive = c
        if changed { onBoardsChanged?() }
        saveSoon()
    }

    func boardsChanged(in c: MainWindowController) {
        if c === front { onBoardsChanged?() }
    }

    /// Brings Taskeni's windows back: restored ones that haven't been shown yet, else the front one.
    func showWindows() {
        if !pendingGroups.isEmpty {
            presentPending()
            NSApp.activate()
            return
        }
        if let f = front { f.showWindow(nil) } else { frontOrNew().showWindow(nil) }
    }

    // MARK: creating

    @discardableResult
    private func makeController(url: URL?, frame: NSRect?, configuration: WKWebViewConfiguration? = nil) -> MainWindowController {
        let c = MainWindowController(model: model, manager: self, configuration: configuration ?? makeConfiguration(), url: url, frame: frame)
        controllers.append(c)
        return c
    }

    /// ⇧⌘N / Dock › New Window: a new window, cascaded from the front one.
    @discardableResult
    func newWindow(url: URL? = nil) -> MainWindowController {
        var frame: NSRect?
        let from = front?.window
        if let from { frame = from.frame }
        let c = makeController(url: url ?? model.server.appURL, frame: frame ?? initialFrame())
        if let from, let w = c.window {
            let next = w.cascadeTopLeft(from: NSPoint(x: from.frame.minX, y: from.frame.maxY))
            w.cascadeTopLeft(from: next)
        }
        c.showWindow(nil)
        saveSoon()
        return c
    }

    /// ⌘T, "Open in new tab" (target=_blank / window.open): a native tab in `host`'s window.
    @discardableResult
    func newTab(in host: MainWindowController, url: URL?, configuration: WKWebViewConfiguration? = nil, select: Bool = true) -> MainWindowController {
        let start = configuration == nil ? (url ?? model.server.appURL) : nil
        let c = makeController(url: start, frame: host.window?.frame, configuration: configuration)
        if let hostWindow = host.window, let w = c.window {
            if hostWindow.isVisible || hostWindow.isMiniaturized {
                hostWindow.addTabbedWindow(w, ordered: .above)
            }
            if select {
                c.awaitingFirstShow = false
                w.makeKeyAndOrderFront(nil)
                NSApp.activate()
            }
        }
        c.updateTitlebar()
        host.updateTitlebar()
        saveSoon()
        return c
    }

    func windowWillClose(_ c: MainWindowController) {
        model.prefs.defaults.set(c.window.map { NSStringFromRect($0.frame) }, forKey: Keys.lastFrame)
        if let url = c.currentURL { model.prefs.lastURL = url.absoluteString }
        // The last window stays alive while hidden: its page keeps the Dock badge and menu bar
        // timer up to date, and it comes back as it was.
        if controllers.count > 1 {
            DispatchQueue.main.async { [weak self, weak c] in
                MainActor.assumeIsolated {
                    guard let self, let c else { return }
                    self.controllers.removeAll { $0 === c }
                    if self.lastActive === c { self.lastActive = nil }
                    self.onBoardsChanged?()
                    for other in self.controllers { other.updateTitlebar() } // a tab bar may have gone
                }
            }
        }
        saveSoon()
    }

    // MARK: broadcasting

    /// Sends an event to exactly one window (so e.g. "stop timer" is logged once).
    func sendToFront(_ event: NativeBridge.Event) {
        frontOrNew().send(event)
    }

    func loadHomeIfNeeded() {
        for c in controllers { c.loadHomeIfNeeded() }
    }

    // MARK: saving and restoring

    private enum Keys {
        static let state = "macWindowState"
        static let lastFrame = "macLastWindowFrame"
        static let legacyAutosave = "TaskeniMainWindow"
    }

    private struct SavedState: Codable {
        struct Group: Codable {
            var frame: String
            var tabs: [String]
            var selected: Int
            var miniaturized: Bool?
        }
        var groups: [Group] // front-most first
    }

    func saveSoon() {
        guard !restoring, !saveScheduled else { return }
        saveScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            MainActor.assumeIsolated {
                self?.saveScheduled = false
                self?.saveNow()
            }
        }
    }

    func saveNow() {
        guard !restoring else { return }
        var seen = Set<ObjectIdentifier>()
        var groups: [SavedState.Group] = []
        let ordered = NSApp.orderedWindows + controllers.compactMap(\.window)
        for w in ordered {
            guard let c = controllers.first(where: { $0.window === w }), w.isVisible || w.isMiniaturized else { continue }
            let tabs = (w.tabbedWindows ?? [w]).filter { tw in controllers.contains { $0.window === tw } }
            let ids = tabs.map { ObjectIdentifier($0) }
            guard !ids.contains(where: seen.contains) else { continue }
            ids.forEach { seen.insert($0) }
            let urls = tabs.compactMap { tw in controllers.first { $0.window === tw }?.currentURL?.absoluteString ?? model.server.appURL.absoluteString }
            let selectedWindow = w.tabGroup?.selectedWindow ?? w
            let frame = (c.isFullScreen ? nil : NSStringFromRect(selectedWindow.frame)) ?? model.prefs.defaults.string(forKey: Keys.lastFrame) ?? NSStringFromRect(w.frame)
            groups.append(.init(frame: frame, tabs: urls, selected: max(0, tabs.firstIndex(of: selectedWindow) ?? 0), miniaturized: w.isMiniaturized ? true : nil))
        }
        if let data = try? JSONEncoder().encode(SavedState(groups: groups)) {
            model.prefs.defaults.set(data, forKey: Keys.state)
        }
    }

    /// Restored windows not shown yet (opened at login), back-most group first.
    private var pendingGroups: [(members: [MainWindowController], selected: Int, miniaturized: Bool)] = []

    /// Reopens the saved windows and tabs (or one window on first launch). Their pages load right
    /// away; they're shown now, or with `show` false (opened at login) when Taskeni is next opened.
    func restore(show: Bool) {
        restoring = true
        defer {
            restoring = false
            saveSoon()
        }
        let state = model.prefs.defaults.data(forKey: Keys.state).flatMap { try? JSONDecoder().decode(SavedState.self, from: $0) }
        let groups = (state?.groups ?? []).filter { !$0.tabs.isEmpty }
        if groups.isEmpty {
            let c = makeController(url: startURL(), frame: nil)
            if let w = c.window {
                // The single window of earlier versions saved its frame under this name.
                if !(w.setFrameUsingName(Keys.legacyAutosave) && Self.onScreen(w.frame)) { w.setFrame(initialFrame(), display: false) }
            }
            pendingGroups = [([c], 0, false)]
        } else {
            pendingGroups = groups.reversed().map { g in
                let rect = NSRectFromString(g.frame)
                let frame = Self.onScreen(rect) && rect.width >= 400 ? rect : initialFrame()
                let members = g.tabs.map { makeController(url: safeURL($0), frame: frame) }
                return (members, members.indices.contains(g.selected) ? g.selected : 0, g.miniaturized == true)
            }
        }
        for g in pendingGroups { for c in g.members { c.awaitingFirstShow = true } }
        if show { presentPending() }
    }

    /// Shows restored windows, re-forming their tab groups; the front-most group ends up key.
    private func presentPending() {
        let groups = pendingGroups
        pendingGroups = []
        restoring = true
        defer { restoring = false }
        var front: MainWindowController?
        for g in groups {
            guard let first = g.members.first, let fw = first.window else { continue }
            first.showWindow(nil)
            for c in g.members.dropFirst() {
                guard let w = c.window else { continue }
                c.awaitingFirstShow = false
                fw.addTabbedWindow(w, ordered: .above)
            }
            let selected = g.members[g.selected]
            if let sel = selected.window, sel !== fw { fw.tabGroup?.selectedWindow = sel }
            if g.miniaturized { fw.miniaturize(nil) } else { front = selected }
        }
        if let front { front.window?.makeKeyAndOrderFront(nil) }
        for c in controllers { c.updateTitlebar() }
    }

    /// A saved page on the current server, else the web app's start.
    private func safeURL(_ s: String) -> URL {
        if let u = URL(string: s), model.server.isAppOrigin(u) { return u }
        return model.server.appURL
    }

    private func startURL() -> URL {
        if let last = model.prefs.lastURL.flatMap(URL.init(string:)), model.server.isAppOrigin(last) { return last }
        return model.server.appURL
    }

    /// First launch: centred on the main screen at a size that suits it.
    private func initialFrame() -> NSRect {
        if let s = model.prefs.defaults.string(forKey: Keys.lastFrame) {
            let r = NSRectFromString(s)
            if Self.onScreen(r), r.width >= 400 { return r }
        }
        let visible = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let size = NSSize(width: min(1320, visible.width - 80), height: min(880, visible.height - 60))
        return NSRect(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2, width: size.width, height: size.height).integral
    }

    private static func onScreen(_ r: NSRect) -> Bool {
        NSScreen.screens.contains { $0.visibleFrame.intersection(r).width >= 120 && $0.visibleFrame.intersection(r).height >= 80 }
    }
}
