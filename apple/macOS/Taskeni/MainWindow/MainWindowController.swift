import AppKit
import TaskeniKit
import WebKit

/// One Taskeni window (or native tab): the web app in a WKWebView filling the whole window, with
/// a transparent title bar, no title text and no toolbar. The window buttons sit inside the web
/// app's sidebar card (`WindowButtons`); the page tells the app where the empty top areas are by
/// posting `windowDrag` / `titlebarDoubleClick` from them (`src/app-view/features/MacShell.jsx`).
///
/// Until a page from this server has said it lays itself out around the buttons (`shell`), and
/// while the window shows a tab bar, the window uses a normal (transparent) title bar above the
/// page instead.
@MainActor
final class MainWindowController: NSWindowController, NSWindowDelegate, NSMenuItemValidation {
    let webView: TaskeniWebView
    private let model: AppModel
    private weak var manager: WindowManager?
    private let browser: BrowserDelegate
    private var observations: [NSKeyValueObservation] = []
    private var tabBarObservation: NSKeyValueObservation?
    private weak var observedTabGroup: NSWindowTabGroup?
    private var loadedServerRevision: Int
    private var buttons: WindowButtons!

    /// The boards in this window's workspace, as the web app lists them (Go menu, Dock menu).
    private(set) var boards: [BoardRef] = []
    /// The current page posted `shell`: it handles `navigate`, `newTask`, `toggleSidebar`, ….
    private(set) var pageSupportsShell = false
    /// Buttons over the page (full-size content) rather than in a title bar above it.
    private var inset: Bool?
    private(set) var isFullScreen = false
    private var pageGeneration = 0
    /// Created hidden (restored at login) and not shown yet.
    var awaitingFirstShow = false

    static let boardViews = ["board", "list", "table", "calendar", "timeline"]

    /// - Parameters:
    ///   - configuration: from `WindowManager.makeConfiguration()`, or the one WebKit passes for `window.open`.
    ///   - url: page to load; nil when WebKit loads it (window.open).
    init(model: AppModel, manager: WindowManager, configuration: WKWebViewConfiguration, url: URL?, frame: NSRect?) {
        self.model = model
        self.manager = manager
        loadedServerRevision = model.serverRevision

        webView = TaskeniWebView(frame: .zero, configuration: configuration)
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsMagnification = true
        webView.underPageBackgroundColor = MacTheme.background
        #if DEBUG
        webView.isInspectable = true
        #endif

        browser = BrowserDelegate(model: model)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 820),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: false)
        window.title = "Taskeni"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.backgroundColor = MacTheme.background
        window.minSize = NSSize(width: 800, height: 520)
        window.isReleasedWhenClosed = false
        window.isRestorable = false // WindowManager saves and restores windows and tabs itself
        window.tabbingIdentifier = "TaskeniMain"
        window.tabbingMode = .automatic
        window.collectionBehavior.insert(.fullScreenPrimary)
        window.contentView = webView
        if let frame { window.setFrame(frame, display: false) }

        super.init(window: window)
        window.delegate = self
        buttons = WindowButtons(window: window)

        webView.navigationDelegate = browser
        webView.uiDelegate = browser
        browser.webView = webView
        browser.onCommit = { [weak self] in self?.pageCommitted() }
        browser.onFinish = { [weak self] in self?.pageFinished() }
        browser.openNewTab = { [weak self] configuration in
            guard let self, let manager = self.manager else { return nil }
            return manager.newTab(in: self, url: nil, configuration: configuration).webView
        }

        observations = [
            webView.observe(\.title) { [weak self] wv, _ in
                MainActor.assumeIsolated {
                    let t = wv.title ?? ""
                    self?.window?.title = t.isEmpty ? "Taskeni" : t.replacingOccurrences(of: " · Taskeni", with: "").replacingOccurrences(of: " — Taskeni", with: "")
                }
            },
            webView.observe(\.url) { [weak self] wv, _ in
                MainActor.assumeIsolated {
                    guard let self, let url = wv.url, self.model.server.isInternal(url), url.scheme?.hasPrefix("http") == true else { return }
                    self.model.prefs.lastURL = url.absoluteString
                    self.manager?.saveSoon()
                }
            },
        ]

        updateTitlebar()
        if let url { webView.load(URLRequest(url: url)) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// The page to remember for this window (restored after quit / restart).
    var currentURL: URL? {
        guard let url = webView.url, model.server.isInternal(url), url.scheme?.hasPrefix("http") == true else { return nil }
        return url
    }

    // MARK: bridge

    func send(_ event: NativeBridge.Event) {
        webView.evaluateJavaScript(NativeBridge.eventScript(event), completionHandler: nil)
    }

    /// Sends an event and reports whether the page handled it (`detail.handled`).
    private func send(_ event: NativeBridge.Event, fallback: @escaping @MainActor () -> Void) {
        guard pageSupportsShell else { fallback(); return }
        webView.evaluateJavaScript(NativeBridge.handledEventScript(event)) { result, _ in
            let handled = (result as? Bool) == true
            MainActor.assumeIsolated { if !handled { fallback() } }
        }
    }

    /// Asks the web app to (re)link this Mac — it shows its "Allow" prompt.
    @objc func requestLink(_ sender: Any?) {
        showWindow(nil)
        send(.requestLink)
    }

    func pageHandlesShell(version: Int) {
        pageSupportsShell = true
        manager?.setInsetSupported(true)
        updateTitlebar()
        send(.fullscreen(isFullScreen))
        sendTitlebar()
    }

    func pageListedBoards(_ list: [BoardRef]) {
        guard list != boards else { return }
        boards = list
        manager?.boardsChanged(in: self)
    }

    func pageWantsWindowDrag() {
        if webView.pendingClickCount == 2 {
            pageWantsDoubleClickAction()
        } else {
            webView.performWindowDrag()
        }
    }

    func pageWantsDoubleClickAction() {
        webView.forgetMouseDown()
        buttons.performDoubleClickAction()
    }

    private func pageCommitted() {
        pageGeneration += 1
        pageSupportsShell = false
    }

    /// A page from this server that never says it handles the inset layout (e.g. an older web
    /// app) goes back to a normal title bar, so the window can always be moved.
    private func pageFinished() {
        #if DEBUG
        // Debug builds: `--debug-js <file>` runs a script in every finished app page (testing).
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "--debug-js"), args.indices.contains(i + 1),
           let js = try? String(contentsOfFile: args[i + 1], encoding: .utf8),
           let url = webView.url, model.server.isAppOrigin(url) {
            webView.evaluateJavaScript(js, completionHandler: nil)
        }
        #endif
        guard manager?.insetSupported == true, let url = webView.url, model.server.isAppOrigin(url) else { return }
        let generation = pageGeneration
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.pageGeneration == generation, !self.pageSupportsShell,
                      let now = self.webView.url, self.model.server.isAppOrigin(now) else { return }
                self.manager?.setInsetSupported(false)
            }
        }
    }

    // MARK: title bar

    /// Buttons in the sidebar (full-size content) unless the page can't host them or a tab bar
    /// is showing; re-applies the button position.
    func updateTitlebar() {
        guard let window else { return }
        observeTabGroup()
        let tabBar = window.tabGroup?.isTabBarVisible ?? false
        let want = (manager?.insetSupported ?? false) && !tabBar
        var changed = false
        if inset != want, !isFullScreen {
            changed = true
            inset = want
            // Keep the window's frame: AppKit keeps the content size instead, which would grow or
            // shrink the window by the title bar's height on every switch.
            let frame = window.frame
            if want { window.styleMask.insert(.fullSizeContentView) } else { window.styleMask.remove(.fullSizeContentView) }
            if window.frame != frame { window.setFrame(frame, display: true) }
        }
        let onPage = inset == true && !isFullScreen
        buttons.scale = webView.pageZoom
        webView.firstMouseBand = onPage ? WindowButtons.band * webView.pageZoom : 0
        if onPage { buttons.apply() } else { buttons.restore() }
        if changed || buttons.scale != sentScale { sendTitlebar() }
    }

    private var sentScale: CGFloat = 0

    /// Tells the page whether the buttons are over it and where they end (CSS px).
    private func sendTitlebar() {
        guard pageSupportsShell else { return }
        sentScale = buttons.scale
        let right = buttons.buttonsRight.map { Double($0 / max(webView.pageZoom, 0.1)) }
        send(.titlebar(inset: inset ?? false, buttonsRight: right))
    }

    private func observeTabGroup() {
        guard let group = window?.tabGroup else { return }
        if group === observedTabGroup { return }
        observedTabGroup = group
        tabBarObservation = group.observe(\.isTabBarVisible, options: [.new]) { [weak self] _, _ in
            MainActor.assumeIsolated {
                // Let AppKit finish adding or removing the tab bar first.
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.updateTitlebar() } }
            }
        }
    }

    // MARK: loading

    /// Reloads the web app when the server changes (Settings › Server).
    func loadHomeIfNeeded() {
        guard loadedServerRevision != model.serverRevision else { return }
        loadedServerRevision = model.serverRevision
        webView.load(URLRequest(url: model.server.appURL))
    }

    func open(_ url: URL) {
        showWindow(nil)
        navigate(to: url)
    }

    func open(path: String) {
        open(model.server.appURL(path: path))
    }

    /// In-app routing when the page is the web app (no reload), otherwise a page load.
    func navigate(to url: URL) {
        guard model.server.isInternal(url), url.scheme?.hasPrefix("http") == true else {
            NSWorkspace.shared.open(url)
            return
        }
        guard let current = webView.url, model.server.isAppOrigin(current), model.server.isAppOrigin(url), !webView.isLoading,
              let comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            webView.load(URLRequest(url: url))
            return
        }
        var path = comps.percentEncodedPath.isEmpty ? "/" : comps.percentEncodedPath
        if let q = comps.percentEncodedQuery, !q.isEmpty { path += "?" + q }
        send(.navigate(path: path)) { [weak self] in self?.webView.load(URLRequest(url: url)) }
    }

    override func showWindow(_ sender: Any?) {
        awaitingFirstShow = false
        loadHomeIfNeeded()
        super.showWindow(sender)
        window?.makeKeyAndOrderFront(sender)
        NSApp.activate()
    }

    // MARK: actions (main menu, through the responder chain to the key window)

    @objc func goBack(_ sender: Any?) { webView.goBack() }
    @objc func goForward(_ sender: Any?) { webView.goForward() }
    @objc func reloadPage(_ sender: Any?) {
        if webView.url == nil { webView.load(URLRequest(url: model.server.appURL)) } else { webView.reload() }
    }
    @objc func reloadFromOrigin(_ sender: Any?) { webView.reloadFromOrigin() }
    @objc func goHome(_ sender: Any?) { open(path: "/home") }
    @objc func goMyTasks(_ sender: Any?) { open(path: "/my") }
    @objc func goBoards(_ sender: Any?) { open(path: "/boards") }
    @objc func goInbox(_ sender: Any?) { open(path: "/inbox") }
    @objc func goSearch(_ sender: Any?) { open(path: "/search") }
    @objc func zoomIn(_ sender: Any?) { setPageZoom(webView.pageZoom + 0.1) }
    @objc func zoomOut(_ sender: Any?) { setPageZoom(webView.pageZoom - 0.1) }
    @objc func actualSize(_ sender: Any?) { setPageZoom(1) }

    private func setPageZoom(_ z: CGFloat) {
        webView.pageZoom = min(max((z * 10).rounded() / 10, 0.5), 3)
        updateTitlebar() // the page's button strip scales with the zoom
    }

    /// Go › a board (representedObject: board id).
    @objc func openBoard(_ sender: Any?) {
        guard let id = (sender as? NSMenuItem)?.representedObject as? String else { return }
        open(path: "/b/" + id)
    }

    /// File › New Task (⌘N): the web app's own new-task dialog; the menu bar quick add if the
    /// page can't show it (signed out, or an older web app).
    @objc func newTask(_ sender: Any?) {
        showWindow(nil)
        send(.newTask) { (NSApp.delegate as? AppDelegate)?.showQuickAdd() }
    }

    /// ⌘T: a new native tab next to this one.
    override func newWindowForTab(_ sender: Any?) {
        manager?.newTab(in: self, url: nil)
    }

    /// View › Toggle Sidebar (⌃⌘S).
    @objc func toggleTaskeniSidebar(_ sender: Any?) {
        send(.toggleSidebar)
    }

    /// The board in this window's address (/b/<id>…), if any.
    var currentBoardID: String? {
        guard let url = currentURL else { return nil }
        let parts = url.path.split(separator: "/").map(String.init)
        return parts.count >= 2 && parts[0] == "b" ? parts[1] : nil
    }

    private var currentBoardView: String {
        guard let url = currentURL, let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return "board" }
        return q.first { $0.name == "view" }?.value ?? "board"
    }

    /// View › Board / List / Table / Calendar / Timeline (menu item tag = index in `boardViews`).
    @objc func setBoardView(_ sender: Any?) {
        guard let tag = (sender as? NSMenuItem)?.tag, Self.boardViews.indices.contains(tag), let id = currentBoardID else { return }
        let view = Self.boardViews[tag]
        var comps = URLComponents(url: model.server.appURL(path: "/b/" + id), resolvingAgainstBaseURL: false)
        if view != "board" { comps?.queryItems = [URLQueryItem(name: "view", value: view)] }
        if let url = comps?.url { open(url) }
    }

    /// ⌘F: focus the web app's own search field (top bar), or fall back to its "/" shortcut.
    @objc func focusWebSearch(_ sender: Any?) {
        showWindow(nil)
        window?.makeFirstResponder(webView)
        let js = """
        (() => {
          const el = document.querySelector('header input[type="search"]') || document.querySelector('input[type="search"]');
          if (el) { el.focus(); if (el.select) el.select(); return true; }
          const ev = new KeyboardEvent('keydown', { key: '/', code: 'Slash', bubbles: true, cancelable: true });
          (document.activeElement || document.body).dispatchEvent(ev);
          return false;
        })()
        """
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    /// Help › Keyboard Shortcuts: the web app's own "?" sheet.
    @objc func openShortcutsSheet(_ sender: Any?) {
        showWindow(nil)
        webView.evaluateJavaScript("document.body.dispatchEvent(new KeyboardEvent('keydown', { key: '?', bubbles: true }))", completionHandler: nil)
    }

    @objc func copyPageLink(_ sender: Any?) {
        guard let url = webView.url else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
    }

    @objc func openInBrowser(_ sender: Any?) {
        if let url = webView.url { NSWorkspace.shared.open(url) }
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(goBack(_:)): return webView.canGoBack
        case #selector(goForward(_:)): return webView.canGoForward
        case #selector(copyPageLink(_:)), #selector(openInBrowser(_:)): return webView.url != nil
        case #selector(setBoardView(_:)):
            let onBoard = currentBoardID != nil
            item.state = onBoard && Self.boardViews.indices.contains(item.tag) && Self.boardViews[item.tag] == currentBoardView ? .on : .off
            return onBoard
        case #selector(toggleTaskeniSidebar(_:)): return pageSupportsShell
        default: return true
        }
    }

    // MARK: NSWindowDelegate

    func windowDidBecomeKey(_ notification: Notification) {
        manager?.didActivate(self)
        updateTitlebar()
    }

    func windowDidResignKey(_ notification: Notification) { updateTitlebar() }
    func windowDidResize(_ notification: Notification) { updateTitlebar() }
    func windowDidEndLiveResize(_ notification: Notification) { manager?.saveSoon() }
    func windowDidMove(_ notification: Notification) { manager?.saveSoon() }
    func windowDidChangeBackingProperties(_ notification: Notification) { updateTitlebar() }
    func windowDidDeminiaturize(_ notification: Notification) { updateTitlebar() }

    func windowWillEnterFullScreen(_ notification: Notification) {
        isFullScreen = true
        buttons.restore()
        webView.firstMouseBand = 0
        send(.fullscreen(true))
    }

    func windowDidEnterFullScreen(_ notification: Notification) { manager?.saveSoon() }

    func windowWillExitFullScreen(_ notification: Notification) {
        send(.fullscreen(false))
    }

    func windowDidExitFullScreen(_ notification: Notification) {
        isFullScreen = false
        updateTitlebar()
        manager?.saveSoon()
    }

    func windowDidFailToEnterFullScreen(_ window: NSWindow) {
        isFullScreen = false
        send(.fullscreen(false))
        updateTitlebar()
    }

    func windowWillClose(_ notification: Notification) {
        manager?.windowWillClose(self)
    }
}

