import Observation
import TaskeniKit
import UIKit
import WebKit

/// Owns the shell's WKWebView: the Taskeni web app with the `taskeni` bridge, navigation policy
/// (taskeni.app in the app, other sites in Safari, Google/Apple sign-in in the system sheet),
/// downloads, JavaScript panels and the first-load state.
@MainActor
@Observable
final class WebController: NSObject, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate, WKScriptMessageHandler {
    @ObservationIgnored let webView: WKWebView
    @ObservationIgnored private unowned let model: ShellModel
    @ObservationIgnored private var observations: [NSKeyValueObservation] = []
    @ObservationIgnored private var downloadTargets: [ObjectIdentifier: URL] = [:]
    @ObservationIgnored private var pendingStopTimer: String?
    /// Work that needs the page (events, in-app navigation) waiting for the first load.
    @ObservationIgnored private var afterLoad: [@MainActor () -> Void] = []

    /// True once a page of the web app has finished loading.
    var hasLoadedOnce = false
    /// Why the page couldn't load (shown natively with a Retry button), if it couldn't.
    var loadError: String?
    /// The page lays itself out under the status bar and around the hinge with
    /// `viewport-fit=cover` and `env(safe-area-inset-*)`. Until it does, the web view stays inside
    /// the safe area.
    var coversSafeArea = false
    /// The page's background, drawn behind the status bar and home indicator when the web view stays
    /// inside the safe area.
    var pageBackground: UIColor?
    /// External link to show in SFSafariViewController.
    var safariURL: URL?
    /// Finished download to offer in the share sheet ("Save to Files").
    var shareURL: URL?

    /// "Continue with Google / Apple": waiting for the system sheet, then finishing (the page signs
    /// in and links the app). The shell shows progress and errors from this.
    enum SignInPhase: Equatable { case idle, waiting, finishing }
    var signInPhase: SignInPhase = .idle
    var signInError: String?
    @ObservationIgnored private var finishingTimeout: Task<Void, Never>?

    init(model: ShellModel) {
        self.model = model
        let config = WKWebViewConfiguration()
        // Persistent: the sign-in cookie, the service worker's cache and IndexedDB (offline reading
        // and the queued edits) survive relaunches.
        config.websiteDataStore = .default()
        config.applicationNameForUserAgent = "Mobile/15E148" + NativeBridge.userAgentSuffix(.ios)
        config.allowsInlineMediaPlayback = true
        config.dataDetectorTypes = [.link, .phoneNumber]
        // Mobile on iPad too: the page is responsive and sizes itself to the window. iPad's desktop mode
        // (.recommended) can lay it out at 980pt and scale it, which collapsed the sidebar and Keni AI.
        config.defaultWebpagePreferences.preferredContentMode = .mobile
        // The web app bundled in the app, at taskeni-app://app (docs/IOS_HYBRID_PLAN.md).
        if AppScheme.isAvailable { config.setURLSchemeHandler(AppScheme(), forURLScheme: AppScheme.scheme) }
        webView = WKWebView(frame: .zero, configuration: config)
        super.init()

        webView.navigationDelegate = self
        webView.uiDelegate = self
        // iPhone: the app's navigation bars and back gestures move between screens (the page keeps
        // one entry). iPad: the web app's own layout, with the swipe back through its pages.
        webView.allowsBackForwardNavigationGestures = !model.usesNativeFrame
        webView.allowsLinkPreview = false
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        // The shell places the web view (inside the safe area, or edge to edge when the page covers
        // it itself); the scroll view adds no insets of its own.
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.scrollView.keyboardDismissMode = .interactive
        webView.accessibilityIdentifier = "web"
        #if DEBUG
        webView.isInspectable = true
        #endif
        webView.configuration.userContentController.add(WeakScriptHandler(self), name: NativeBridge.handlerName)
        webView.configuration.userContentController.add(WeakScriptHandler(model.engine), name: Engine.handlerName)
        #if DEBUG
        webView.configuration.userContentController.add(PageLog(), name: "taskeniDebug")
        #endif
        model.engine.webView = webView

        observations = [
            webView.observe(\.url) { [weak self] wv, _ in MainActor.assumeIsolated { self?.remember(wv.url) } },
            webView.observe(\.themeColor) { [weak self] wv, _ in
                MainActor.assumeIsolated { self?.pageBackground = wv.themeColor ?? wv.underPageBackgroundColor }
            },
        ]

        let nc = NotificationCenter.default
        nc.addObserver(forName: .taskeniStopTimer, object: nil, queue: .main) { [weak self] note in
            let key = note.object as? String
            MainActor.assumeIsolated { self?.stopTimer(key) }
        }
        nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let key = self.pendingStopTimer else { return }
                self.pendingStopTimer = nil
                self.send(.stopTimer(taskKey: key))
            }
        }
    }

    // MARK: - loading

    /// The first page: a test's start page, the page open when the app was last closed, or Home.
    func start() {
        guard webView.url == nil else { return }
        if let url = ShellLaunch.startURL { load(url); return }
        // The page last open, on this build's page origin (an older build kept app.taskeni.app pages).
        if let last = model.session.prefs.lastURL.flatMap(URL.init(string:)), model.isPageOrigin(last) || model.server.isAppOrigin(last) {
            load(model.pageURL(path: ShellModel.pathAndQuery(of: last)))
        } else {
            load(model.pageURL(path: "/home"))
        }
    }

    func load(_ url: URL) {
        installUserScripts()
        loadError = nil
        webView.load(URLRequest(url: url))
    }

    /// Shows `path` of the web app: in-app (the web app routes on `navigate`, keeping its state)
    /// once a page is up, otherwise as a page load.
    func show(path: String) {
        let url = model.pageURL(path: path)
        guard hasLoadedOnce, let current = webView.url, model.isPageOrigin(current) else {
            if webView.isLoading && !hasLoadedOnce { afterLoad.append { [weak self] in self?.show(path: path) } } else { load(url) }
            return
        }
        webView.evaluateJavaScript(NativeBridge.handledEventScript(.navigate(path: path))) { [weak self] result, _ in
            MainActor.assumeIsolated {
                if (result as? Bool) != true { self?.load(url) }
            }
        }
    }

    /// The web app's new-task dialog; Home if this page doesn't offer one (signed out).
    func newTask() {
        guard hasLoadedOnce else { afterLoad.append { [weak self] in self?.newTask() }; return }
        webView.evaluateJavaScript(NativeBridge.handledEventScript(.newTask)) { [weak self] result, _ in
            MainActor.assumeIsolated {
                if (result as? Bool) != true { self?.show(path: "/home") }
            }
        }
    }

    func installUserScripts() {
        let ucc = webView.configuration.userContentController
        ucc.removeAllUserScripts()
        let script = NativeBridge.bootstrapScript(platform: .ios, deviceId: DeviceIdentity.id(), deviceName: UIDevice.current.name,
                                                  linkedWorkspaceId: model.session.linkInfo?.workspaceId,
                                                  shellVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
                                                  // Google/Apple sign-in in the system sheet, which closes itself on the
                                                  // redirect (oauthRedirect); Sign in with Apple natively (appleNative).
                                                  features: ["oauth", "oauthRedirect", "appleNative"],
                                                  // The native frame: the app draws the navigation and
                                                  // the lists (src/app-view/features/nativeEngine.js).
                                                  frame: model.usesNativeFrame)
        ucc.addUserScript(WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        #if DEBUG
        // The page's errors in the app's log (Console.app / `log stream`), for testing in the simulator.
        let errors = """
        (function(){var h=window.webkit&&window.webkit.messageHandlers&&window.webkit.messageHandlers.taskeniDebug;if(!h)return;
        var send=function(k,m){try{h.postMessage(k+': '+String(m).slice(0,600))}catch(e){}};
        window.addEventListener('error',function(e){send('error',(e.message||'')+' @ '+(e.filename||'')+':'+(e.lineno||''))});
        window.addEventListener('unhandledrejection',function(e){send('rejection',e.reason&&(e.reason.stack||e.reason.message)||e.reason)});
        var str=function(a){try{return a&&a.stack||(typeof a==='object'?JSON.stringify(a):String(a))}catch(e){return String(a)}};
        var sz=function(k){send(k,innerWidth+'x'+innerHeight)};sz('size0');addEventListener('resize',function(){sz('resize')});setTimeout(function(){sz('t1 vv'+(window.visualViewport?visualViewport.scale.toFixed(2):'?'));var m=document.querySelector('meta[name=viewport]');send('meta',m&&m.content);if(m&&innerWidth<1000){var c=m.content;m.setAttribute('content','width=device-width');m.setAttribute('content',c);setTimeout(function(){sz('after')},400)}},2500);
        var ce=console.error;console.error=function(){try{send('console.error',Array.prototype.map.call(arguments,str).join(' '))}catch(e){}return ce.apply(console,arguments)};})();
        """
        ucc.addUserScript(WKUserScript(source: errors, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        #endif
    }

    func reload() {
        loadError = nil
        if webView.url == nil { start() } else { webView.reload() }
    }

    func send(_ event: NativeBridge.Event) {
        webView.evaluateJavaScript(NativeBridge.eventScript(event), completionHandler: nil)
    }

    /// From the Live Activity's Stop button. If the app isn't active the page may be suspended, so
    /// the event is sent again when the app becomes active.
    private func stopTimer(_ key: String?) {
        guard let key else { return }
        send(.stopTimer(taskKey: key))
        if UIApplication.shared.applicationState != .active { pendingStopTimer = key }
    }

    /// Remembers the page so the next launch opens where the person left off (not sign-in pages).
    private func remember(_ url: URL?) {
        #if DEBUG
        ShellLog.shell.notice("Page URL: \(url?.absoluteString ?? "nil", privacy: .public)")
        #endif
        guard let url, model.isPageOrigin(url) else { return }
        let path = url.path
        if ["/signin", "/signup", "/oauth", "/verify", "/invite", "/connect"].contains(where: { path.hasPrefix($0) }) { return }
        model.session.prefs.lastURL = url.absoluteString
    }

    // MARK: - sign-in progress

    func beginSignIn() {
        finishingTimeout?.cancel()
        signInError = nil
        signInPhase = .waiting
    }

    /// Google or Apple said yes: the page now signs in (and links the app).
    func markFinishing() {
        signInPhase = .finishing
        finishingTimeout?.cancel()
        finishingTimeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(30))
            guard let self, !Task.isCancelled, self.signInPhase == .finishing else { return }
            self.endSignIn(error: String(localized: "Signing in is taking longer than usual. Check your connection and try again."))
        }
    }

    /// Loads the page that started a Google sign-in with its code (OAuthSignIn).
    /// Replaces the current history entry when a page is up, so Back never returns to the
    /// sign-in page the code came back to.
    func finishSignIn(loading url: URL) {
        markFinishing()
        guard hasLoadedOnce, let current = webView.url, model.isPageOrigin(current),
              let json = try? JSONSerialization.data(withJSONObject: [url.absoluteString]),
              let literal = String(data: json, encoding: .utf8) else {
            load(url)
            return
        }
        webView.evaluateJavaScript("location.replace(\(literal)[0])") { [weak self] _, error in
            MainActor.assumeIsolated { if error != nil { self?.load(url) } }
        }
    }

    func endSignIn(error: String? = nil) {
        finishingTimeout?.cancel()
        signInPhase = .idle
        if let error { signInError = error }
    }

    // MARK: - bridge

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == NativeBridge.handlerName, message.frameInfo.isMainFrame else { return }
        let origin = message.frameInfo.securityOrigin
        var comps = URLComponents()
        comps.scheme = origin.protocol
        comps.host = origin.host
        if origin.port != 0 { comps.port = origin.port }
        guard let pageURL = comps.url, model.isPageOrigin(pageURL), let msg = BridgeMessage(body: message.body) else { return }
        model.handle(msg, from: pageURL)
    }

    // MARK: - navigation

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, preferences: WKWebpagePreferences) async -> (WKNavigationActionPolicy, WKWebpagePreferences) {
        if action.shouldPerformDownload { return (.download, preferences) }
        guard let url = action.request.url else { return (.cancel, preferences) }
        let scheme = url.scheme?.lowercased() ?? ""
        if scheme == DeepLink.scheme {
            model.open(url)
            return (.cancel, preferences)
        }
        if scheme == AppScheme.scheme { return (model.usesBundle ? .allow : .cancel, preferences) }
        if !["http", "https", "about", "blob", "data", "javascript"].contains(scheme) {
            await UIApplication.shared.open(url) // mailto:, tel:, maps…
            return (.cancel, preferences)
        }
        let isMainFrame = action.targetFrame?.isMainFrame ?? true
        let server = model.server
        // "Continue with Google": Google refuses web views, so it runs in the system sign-in sheet.
        if isMainFrame && OAuthHandoff.isStart(url) && !server.isAppOrigin(url) {
            beginSignIn()
            OAuthSignIn.shared.start(url, from: self, startBase: server.appURL, returnBase: model.pageBase) { [weak self] in
                self?.endSignIn()
                self?.reload()
            }
            return (.cancel, preferences)
        }
        // With the bundled app, a link to an app.taskeni.app page opens that page in the app; the
        // pages that only the server has (sign-in hand-offs, shared boards and forms, admin) open in Safari.
        if isMainFrame && model.usesBundle && server.isAppOrigin(url) {
            let path = ShellModel.pathAndQuery(of: url)
            if ["/oauth", "/s/", "/f/", "/connect", "/admin", "/api/"].contains(where: { path.hasPrefix($0) }) {
                safariURL = url
            } else {
                model.show(path: path)
            }
            return (.cancel, preferences)
        }
        if isMainFrame && !server.isInternal(url) {
            safariURL = url
            return (.cancel, preferences)
        }
        return (.allow, preferences)
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        if !response.canShowMIMEType { return .download }
        if let http = response.response as? HTTPURLResponse,
           http.value(forHTTPHeaderField: "Content-Disposition")?.lowercased().hasPrefix("attachment") == true {
            return .download
        }
        return .allow
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) { download.delegate = self }
    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) { download.delegate = self }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loadError = nil
        hasLoadedOnce = true
        // The saved lists showed, but the page is asking to sign in: this session ended elsewhere.
        if let path = webView.url?.path, ["/signin", "/signup", "/verify", "/invite"].contains(where: { path.hasPrefix($0) }) {
            model.engine.pageIsSignedOut()
        }
        pageBackground = webView.themeColor ?? webView.underPageBackgroundColor
        let waiting = afterLoad
        afterLoad = []
        waiting.forEach { $0() }
        #if DEBUG
        // What the bundled page can use at its own origin (WebCrypto, IndexedDB, the Convex socket).
        let check = "JSON.stringify({origin: location.origin, secure: window.isSecureContext, subtle: !!(window.crypto && crypto.subtle), idb: !!window.indexedDB, ls: (()=>{try{localStorage.setItem('tk:probe','1');return true}catch(e){return false}})()})"
        webView.evaluateJavaScript(check) { result, _ in
            ShellLog.shell.notice("Page check: \(String(describing: result), privacy: .public)")
        }
        #endif
        // Edge to edge only when the page asks for it (viewport-fit=cover) and so places its
        // content with env(safe-area-inset-*) itself.
        let probe = "(document.querySelector('meta[name=viewport]')||{}).content||''"
        webView.evaluateJavaScript(probe) { [weak self] result, _ in
            MainActor.assumeIsolated {
                let content = (result as? String ?? "").replacingOccurrences(of: " ", with: "").lowercased()
                self?.coversSafeArea = content.contains("viewport-fit=cover")
            }
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let ns = error as NSError
        if ns.code == NSURLErrorCancelled || (ns.domain == "WebKitErrorDomain" && ns.code == 102) { return }
        if signInPhase == .finishing {
            endSignIn(error: String(localized: "Couldn't finish signing in. \(ns.localizedDescription)"))
        }
        // With the web app's offline cache a page normally opens with no connection; this is the
        // first launch, or the cache was cleared.
        loadError = ns.code == NSURLErrorNotConnectedToInternet
            ? String(localized: "You're offline. Taskeni opens without a connection once it has loaded here once.")
            : ns.localizedDescription
    }

    /// WebKit ended the page's process (memory pressure in the background): reload it. The engine
    /// says `ready` again and the native screens' lists come back; edits were already in IndexedDB.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        model.engine.pageReloading()
        webView.reload()
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = action.request.url {
            if model.server.isAppOrigin(url) && model.usesBundle { model.show(path: ShellModel.pathAndQuery(of: url)) }
            else if model.server.isInternal(url) && url.scheme?.hasPrefix("http") == true { webView.load(URLRequest(url: url)) }
            else { safariURL = url }
        }
        return nil
    }

    // MARK: - JavaScript panels

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: String(localized: "OK"), style: .default) { _ in c.resume() })
            present(alert, orElse: { c.resume() })
        }
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async -> Bool {
        await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: String(localized: "Cancel"), style: .cancel) { _ in c.resume(returning: false) })
            alert.addAction(UIAlertAction(title: String(localized: "OK"), style: .default) { _ in c.resume(returning: true) })
            present(alert, orElse: { c.resume(returning: false) })
        }
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo) async -> String? {
        await withCheckedContinuation { (c: CheckedContinuation<String?, Never>) in
            let alert = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
            alert.addTextField { $0.text = defaultText }
            alert.addAction(UIAlertAction(title: String(localized: "Cancel"), style: .cancel) { _ in c.resume(returning: nil) })
            alert.addAction(UIAlertAction(title: String(localized: "OK"), style: .default) { [weak alert] _ in c.resume(returning: alert?.textFields?.first?.text) })
            present(alert, orElse: { c.resume(returning: nil) })
        }
    }

    private func present(_ vc: UIViewController, orElse fallback: () -> Void) {
        guard var top = webView.window?.rootViewController else { fallback(); return }
        while let next = top.presentedViewController { top = next }
        if let pop = vc.popoverPresentationController {
            pop.sourceView = webView
            pop.sourceRect = CGRect(x: webView.bounds.midX, y: webView.bounds.midY, width: 0, height: 0)
        }
        top.present(vc, animated: true)
    }

    // MARK: - downloads (exports, attachments) → share sheet, so they can be saved to Files

    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String) async -> URL? {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Downloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let name = suggestedFilename.isEmpty ? "Taskeni download" : suggestedFilename.replacingOccurrences(of: "/", with: "-")
        let url = dir.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: url)
        downloadTargets[ObjectIdentifier(download)] = url
        return url
    }

    func downloadDidFinish(_ download: WKDownload) {
        shareURL = downloadTargets.removeValue(forKey: ObjectIdentifier(download))
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        downloadTargets.removeValue(forKey: ObjectIdentifier(download))
        model.notice = ShellModel.Notice(title: String(localized: "Download Failed"), message: error.localizedDescription)
    }
}

/// WKUserContentController retains its handlers; this breaks the cycle.
final class WeakScriptHandler: NSObject, WKScriptMessageHandler {
    weak var target: (any WKScriptMessageHandler)?
    init(_ target: any WKScriptMessageHandler) { self.target = target }
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(c, didReceive: message)
    }
}

#if DEBUG
/// Debug builds: the page's errors, in the app's log.
final class PageLog: NSObject, WKScriptMessageHandler {
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        ShellLog.shell.error("Page \(String(describing: message.body), privacy: .public)")
    }
}
#endif
