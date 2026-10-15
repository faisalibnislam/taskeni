import AppKit
import TaskeniKit
import WebKit

/// The main window: the Taskeni web app in a WKWebView, with a unified cream/ink title bar.
@MainActor
final class MainWindowController: NSWindowController, NSWindowDelegate, NSToolbarDelegate, NSMenuItemValidation {
    let webView: WKWebView
    private let model: AppModel
    private let browser: BrowserDelegate
    private let bridge: WebBridge
    private var observations: [NSKeyValueObservation] = []
    private var loadedServerRevision = -1

    private enum Item {
        static let back = NSToolbarItem.Identifier("back")
        static let forward = NSToolbarItem.Identifier("forward")
        static let reload = NSToolbarItem.Identifier("reload")
        static let quickAdd = NSToolbarItem.Identifier("quickAdd")
    }

    init(model: AppModel) {
        self.model = model

        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default() // persistent: sign-in survives restarts
        config.applicationNameForUserAgent = NativeBridge.userAgentSuffix(.macos).trimmingCharacters(in: .whitespaces)
        config.preferences.isElementFullscreenEnabled = true
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        config.defaultWebpagePreferences.allowsContentJavaScript = true

        webView = WKWebView(frame: .zero, configuration: config)
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsMagnification = true
        webView.underPageBackgroundColor = Theme.background
        #if DEBUG
        webView.isInspectable = true
        #endif

        browser = BrowserDelegate(model: model)
        bridge = WebBridge(model: model)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 820),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: false)
        window.title = "Taskeni"
        window.minSize = NSSize(width: 720, height: 480)
        window.toolbarStyle = .unified
        window.titlebarAppearsTransparent = true // let the cream background show through the toolbar
        window.backgroundColor = Theme.background
        window.titleVisibility = .visible
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.setFrameAutosaveName("TaskeniMainWindow")
        window.contentView = webView
        if window.frame.origin == .zero { window.center() }

        super.init(window: window)
        window.delegate = self

        let toolbar = NSToolbar(identifier: "TaskeniMainToolbar")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        window.toolbar = toolbar

        webView.navigationDelegate = browser
        webView.uiDelegate = browser
        browser.webView = webView
        webView.configuration.userContentController.add(WeakScriptHandler(bridge), name: NativeBridge.handlerName)
        installUserScripts()

        observations = [
            webView.observe(\.canGoBack) { [weak self] _, _ in MainActor.assumeIsolated { self?.validateToolbar() } },
            webView.observe(\.canGoForward) { [weak self] _, _ in MainActor.assumeIsolated { self?.validateToolbar() } },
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
                }
            },
        ]

        loadHomeIfNeeded()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: bridge

    /// `window.TaskeniNative` for the next page load (re-run after linking changes).
    func installUserScripts() {
        let ucc = webView.configuration.userContentController
        ucc.removeAllUserScripts()
        let script = NativeBridge.bootstrapScript(
            platform: .macos,
            deviceId: DeviceIdentity.id(),
            deviceName: Host.current().localizedName ?? "Mac",
            linkedWorkspaceId: model.linkInfo?.workspaceId)
        ucc.addUserScript(WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: true))
    }

    func send(_ event: NativeBridge.Event) {
        webView.evaluateJavaScript(NativeBridge.eventScript(event), completionHandler: nil)
    }

    /// Asks the web app to (re)link this Mac — it shows its "Allow" prompt.
    @objc func requestLink(_ sender: Any?) {
        showWindow(nil)
        send(.requestLink)
    }

    // MARK: loading

    /// Loads the web app (or the last page) the first time and whenever the server changes.
    func loadHomeIfNeeded() {
        guard loadedServerRevision != model.serverRevision else { return }
        loadedServerRevision = model.serverRevision
        var start = model.server.appURL
        if let last = model.prefs.lastURL.flatMap(URL.init(string:)), model.server.isInternal(last), last.host == start.host, last.port == start.port {
            start = last
        }
        webView.load(URLRequest(url: start))
    }

    func open(_ url: URL) {
        showWindow(nil)
        if model.server.isInternal(url) {
            webView.load(URLRequest(url: url))
        } else {
            NSWorkspace.shared.open(url)
        }
    }

    func open(path: String) {
        open(model.server.appURL(path: path))
    }

    override func showWindow(_ sender: Any?) {
        loadHomeIfNeeded()
        super.showWindow(sender)
        window?.makeKeyAndOrderFront(sender)
        NSApp.activate()
    }

    // MARK: actions (also reached from the main menu via the responder chain)

    @objc func goBack(_ sender: Any?) { webView.goBack() }
    @objc func goForward(_ sender: Any?) { webView.goForward() }
    @objc func reloadPage(_ sender: Any?) {
        if webView.url == nil { loadedServerRevision = -1; loadHomeIfNeeded() } else { webView.reload() }
    }
    @objc func reloadFromOrigin(_ sender: Any?) { webView.reloadFromOrigin() }
    @objc func goHome(_ sender: Any?) { open(model.server.appURL) }
    @objc func goMyTasks(_ sender: Any?) { open(path: "/my") }
    @objc func goBoards(_ sender: Any?) { open(path: "/boards") }
    @objc func goInbox(_ sender: Any?) { open(path: "/inbox") }
    @objc func goSearch(_ sender: Any?) { open(path: "/search") }
    @objc func zoomIn(_ sender: Any?) { webView.pageZoom = min(webView.pageZoom + 0.1, 3) }
    @objc func zoomOut(_ sender: Any?) { webView.pageZoom = max(webView.pageZoom - 0.1, 0.5) }
    @objc func actualSize(_ sender: Any?) { webView.pageZoom = 1 }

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

    @objc func copyPageLink(_ sender: Any?) {
        guard let url = webView.url else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
    }

    @objc func openInBrowser(_ sender: Any?) {
        if let url = webView.url { NSWorkspace.shared.open(url) }
    }

    @objc func showQuickAdd(_ sender: Any?) {
        (NSApp.delegate as? AppDelegate)?.statusItem.showPopover(focusQuickAdd: true)
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(goBack(_:)): return webView.canGoBack
        case #selector(goForward(_:)): return webView.canGoForward
        case #selector(copyPageLink(_:)), #selector(openInBrowser(_:)): return webView.url != nil
        default: return true
        }
    }

    private func validateToolbar() {
        window?.toolbar?.validateVisibleItems()
        for item in window?.toolbar?.items ?? [] {
            switch item.itemIdentifier {
            case Item.back: item.isEnabled = webView.canGoBack
            case Item.forward: item.isEnabled = webView.canGoForward
            default: break
            }
        }
    }

    // MARK: NSToolbarDelegate

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [Item.back, Item.forward, Item.reload, .flexibleSpace, Item.quickAdd]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        let item = NSToolbarItem(itemIdentifier: id)
        item.isBordered = true
        item.target = self
        switch id {
        case Item.back:
            item.label = "Back"
            item.toolTip = "Back (⌘[)"
            item.image = NSImage(systemSymbolName: "chevron.left", accessibilityDescription: "Back")
            item.action = #selector(goBack(_:))
            item.autovalidates = false
            item.isEnabled = false
        case Item.forward:
            item.label = "Forward"
            item.toolTip = "Forward (⌘])"
            item.image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: "Forward")
            item.action = #selector(goForward(_:))
            item.autovalidates = false
            item.isEnabled = false
        case Item.reload:
            item.label = "Reload"
            item.toolTip = "Reload (⌘R)"
            item.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: "Reload")
            item.action = #selector(reloadPage(_:))
        case Item.quickAdd:
            item.label = "Quick Add"
            item.toolTip = "Quick add a task"
            item.image = NSImage(systemSymbolName: "plus", accessibilityDescription: "Quick add")
            item.action = #selector(showQuickAdd(_:))
        default:
            return nil
        }
        return item
    }

    // MARK: NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        // Keep the web view (and its session) alive; the app stays in the menu bar.
    }
}
