import Observation
import SwiftUI
import TaskeniKit
import UIKit
import UserNotifications
import WebKit

/// Owns one WKWebView of the Taskeni web app: navigation policy, downloads, JS panels,
/// pull-to-refresh and the `taskeni` bridge.
///
/// - `embed`: boards and the sign-in sheet. The page is marked so the web app hides its own
///   navigation; the native app provides it. Navigating between boards is instant (pushState).
/// - full: the whole web app in a sheet, for settings, members and anything without a native screen.
@MainActor
@Observable
final class WebController: NSObject, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate, WKScriptMessageHandler {
    @ObservationIgnored let webView: WKWebView
    @ObservationIgnored private let state: AppState
    @ObservationIgnored let embed: Bool
    @ObservationIgnored private var observations: [NSKeyValueObservation] = []
    @ObservationIgnored private var downloadTargets: [ObjectIdentifier: URL] = [:]
    @ObservationIgnored private var loadedRevision = -1
    @ObservationIgnored private var pendingStopTimer: String?
    @ObservationIgnored private var tokens: [NSObjectProtocol] = []

    var progress: Double = 0
    var isLoading = false
    var hasLoadedOnce = false
    var canGoBack = false
    var loadError: String?
    var title = ""
    /// External link to show in SFSafariViewController.
    var safariURL: URL?
    /// Finished download to offer in the share sheet ("Save to Files").
    var shareURL: URL?

    /// "Continue with Google / Apple" started from this web view: waiting for Google's or Apple's
    /// sheet, then finishing (the page signs in and links the app). Native screens show progress and
    /// errors from this, so the page itself can stay out of sight.
    enum SignInPhase: Equatable { case idle, waiting, finishing }
    var signInPhase: SignInPhase = .idle
    /// Why the last sign-in didn't finish (shown natively), if it didn't.
    var signInError: String?
    @ObservationIgnored private var finishingTimeout: Task<Void, Never>?

    init(state: AppState, embed: Bool) {
        self.state = state
        self.embed = embed
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default() // persistent and shared: one sign-in for every web view
        config.applicationNameForUserAgent = "Mobile/15E148" + NativeBridge.userAgentSuffix(.ios)
        config.allowsInlineMediaPlayback = true
        config.dataDetectorTypes = [.link]
        config.defaultWebpagePreferences.preferredContentMode = .mobile
        webView = WKWebView(frame: .zero, configuration: config)
        super.init()

        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = !embed
        webView.allowsLinkPreview = false
        webView.isOpaque = false
        webView.backgroundColor = Theme.backgroundUI
        webView.underPageBackgroundColor = Theme.backgroundUI
        webView.scrollView.contentInsetAdjustmentBehavior = .automatic
        webView.scrollView.keyboardDismissMode = .interactive
        #if DEBUG
        webView.isInspectable = true
        #endif
        let refresh = UIRefreshControl()
        refresh.addAction(UIAction { [weak self] action in
            self?.webView.reload()
            (action.sender as? UIRefreshControl)?.endRefreshing()
        }, for: .valueChanged)
        webView.scrollView.refreshControl = refresh
        webView.configuration.userContentController.add(WeakHandler(self), name: NativeBridge.handlerName)

        observations = [
            webView.observe(\.estimatedProgress) { [weak self] wv, _ in MainActor.assumeIsolated { self?.progress = wv.estimatedProgress } },
            webView.observe(\.isLoading) { [weak self] wv, _ in MainActor.assumeIsolated { self?.isLoading = wv.isLoading } },
            webView.observe(\.canGoBack) { [weak self] wv, _ in MainActor.assumeIsolated { self?.canGoBack = wv.canGoBack } },
            webView.observe(\.title) { [weak self] wv, _ in
                MainActor.assumeIsolated { self?.title = (wv.title ?? "").replacingOccurrences(of: " · Taskeni", with: "") }
            },
        ]

        let nc = NotificationCenter.default
        tokens = [
            nc.addObserver(forName: .taskeniStopTimer, object: nil, queue: .main) { [weak self] note in
                let key = note.object as? String
                MainActor.assumeIsolated { self?.stopTimer(key) }
            },
            nc.addObserver(forName: .taskeniRequestLink, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.send(.requestLink) }
            },
            nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, let key = self.pendingStopTimer else { return }
                    self.pendingStopTimer = nil
                    self.send(.stopTimer(taskKey: key))
                }
            },
        ]
    }

    // MARK: loading

    /// Shows `path` on the app origin. The first time (or after the server/link changed) this is a
    /// page load; afterwards an in-app navigation, which keeps the app's state and is instant.
    func show(path: String) {
        if loadedRevision != state.webRevision || webView.url == nil || !(webView.url.map(state.server.isAppOrigin) ?? false) {
            loadedRevision = state.webRevision
            installUserScripts()
            webView.load(URLRequest(url: state.server.appURL(path: path)))
            return
        }
        if isLoading && !hasLoadedOnce {
            // Still on the first load: load the right page instead.
            webView.load(URLRequest(url: state.server.appURL(path: path)))
            return
        }
        webView.evaluateJavaScript(NativeBridge.navigateScript(path: path), completionHandler: nil)
    }

    func load(_ url: URL) {
        loadedRevision = state.webRevision
        installUserScripts()
        webView.load(URLRequest(url: url))
    }

    func installUserScripts() {
        let ucc = webView.configuration.userContentController
        ucc.removeAllUserScripts()
        let script = NativeBridge.bootstrapScript(platform: .ios, deviceId: DeviceIdentity.id(), deviceName: UIDevice.current.name,
                                                  linkedWorkspaceId: state.linkInfo?.workspaceId, embed: embed)
        ucc.addUserScript(WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: true))
    }

    func reload() {
        loadError = nil
        if webView.url == nil { show(path: "/home") } else { webView.reload() }
    }

    func goBack() { webView.goBack() }

    func send(_ event: NativeBridge.Event) {
        webView.evaluateJavaScript(NativeBridge.eventScript(event), completionHandler: nil)
    }

    /// From the Live Activity's Stop button. If the app isn't active the web view may be suspended,
    /// so the event is re-sent when the app becomes active.
    private func stopTimer(_ key: String?) {
        guard let key else { return }
        send(.stopTimer(taskKey: key))
        if UIApplication.shared.applicationState != .active { pendingStopTimer = key }
    }

    // MARK: sign-in progress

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
            self.endSignIn(error: "Signing in is taking longer than usual. Check your connection and try again.")
        }
    }

    /// Loads the page that started a Google sign-in with its code (OAuthSignIn).
    func finishSignIn(loading url: URL) {
        markFinishing()
        webView.load(URLRequest(url: url))
    }

    func endSignIn(error: String? = nil) {
        finishingTimeout?.cancel()
        signInPhase = .idle
        if let error { signInError = error }
    }

    // MARK: bridge

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame else { return }
        let origin = message.frameInfo.securityOrigin
        var comps = URLComponents()
        comps.scheme = origin.protocol
        comps.host = origin.host
        if origin.port != 0 { comps.port = origin.port }
        guard let pageURL = comps.url, state.server.isAppOrigin(pageURL), let msg = BridgeMessage(body: message.body) else { return }
        switch msg {
        case .authError(let message):
            endSignIn(error: message)
        case .link(let link):
            endSignIn()
            state.link(link, from: pageURL)
            installUserScripts()
            loadedRevision = state.webRevision
        case .unlinked:
            Task { await state.webSignedOut() }
        case .timerStarted(let info):
            Task { await TimerActivityController.shared.start(info) }
        case .timerStopped(let key):
            Task { await TimerActivityController.shared.stop(taskKey: key) }
        case .badge(let count):
            Task { await AppBadge.set(count) }
        case .appleSignIn(let nonce):
            beginSignIn()
            AppleSignIn.shared.start(nonce: nonce, in: webView.window) { [weak self] event in
                guard let self else { return }
                if case .appleCredential = event { self.markFinishing() } else { self.endSignIn() }
                self.send(event)
            }
        case .boards, .shell, .windowDrag, .titlebarDoubleClick:
            break // Mac window chrome; the web app only sends these in the Mac app.
        }
    }

    // MARK: navigation

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, preferences: WKWebpagePreferences) async -> (WKNavigationActionPolicy, WKWebpagePreferences) {
        if action.shouldPerformDownload { return (.download, preferences) }
        guard let url = action.request.url else { return (.cancel, preferences) }
        let scheme = url.scheme?.lowercased() ?? ""
        if scheme == DeepLink.scheme {
            state.open(url)
            return (.cancel, preferences)
        }
        if !["http", "https", "about", "blob", "data", "javascript"].contains(scheme) {
            await UIApplication.shared.open(url) // mailto:, tel:, maps…
            return (.cancel, preferences)
        }
        let isMainFrame = action.targetFrame?.isMainFrame ?? true
        // "Continue with Google": Google refuses web views, so it runs in the system sign-in sheet.
        if isMainFrame && OAuthHandoff.isStart(url) && !state.server.isAppOrigin(url) {
            beginSignIn()
            OAuthSignIn.shared.start(url, from: self, appURL: state.server.appURL) { [weak self] in
                self?.endSignIn()
                self?.reload()
            }
            return (.cancel, preferences)
        }
        if isMainFrame && !state.server.isInternal(url) {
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
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let ns = error as NSError
        if ns.code == NSURLErrorCancelled || (ns.domain == "WebKitErrorDomain" && ns.code == 102) { return }
        if signInPhase == .finishing { endSignIn(error: "Couldn't finish signing in. \(ns.localizedDescription)") }
        loadError = ns.code == NSURLErrorNotConnectedToInternet
            ? "You're offline. Home and Quick add still work; new tasks are sent when you're back."
            : "Couldn't open Taskeni. \(ns.localizedDescription)"
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { webView.reload() }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = action.request.url {
            if state.server.isInternal(url) && url.scheme?.hasPrefix("http") == true { webView.load(URLRequest(url: url)) } else { safariURL = url }
        }
        return nil
    }

    // MARK: JS panels

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in c.resume() })
            present(alert, orElse: { c.resume() })
        }
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async -> Bool {
        await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in c.resume(returning: false) })
            alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in c.resume(returning: true) })
            present(alert, orElse: { c.resume(returning: false) })
        }
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo) async -> String? {
        await withCheckedContinuation { (c: CheckedContinuation<String?, Never>) in
            let alert = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
            alert.addTextField { $0.text = defaultText }
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in c.resume(returning: nil) })
            alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak alert] _ in c.resume(returning: alert?.textFields?.first?.text) })
            present(alert, orElse: { c.resume(returning: nil) })
        }
    }

    private func present(_ vc: UIViewController, orElse fallback: () -> Void) {
        guard var top = webView.window?.rootViewController else { fallback(); return }
        while let next = top.presentedViewController { top = next }
        top.present(vc, animated: true)
    }

    // MARK: downloads (CSV / exports / attachments) → share sheet, so they can be saved to Files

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
        loadError = "Download failed: \(error.localizedDescription)"
    }
}

/// WKUserContentController retains its handlers; this breaks the cycle.
final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var target: (any WKScriptMessageHandler)?
    init(_ target: any WKScriptMessageHandler) { self.target = target }
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(c, didReceive: message)
    }
}
