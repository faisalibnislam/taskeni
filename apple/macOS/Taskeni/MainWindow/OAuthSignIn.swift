import AppKit
import AuthenticationServices
import TaskeniKit
import WebKit

/// "Continue with Google" for the Mac app. Google refuses sign-in inside web views, so when the
/// web app starts an OAuth sign-in (a main-frame navigation to the backend's
/// `/api/auth/signin/<provider>`), the sign-in runs in a system sheet (ASWebAuthenticationSession,
/// which shares Safari's Google session) instead. The backend sends it back to
/// `taskeni://auth-callback?path=<page>&code=<code>`; the page is loaded again with `?code=`, and
/// the web app finishes the sign-in with the verifier it kept for this window.
@MainActor
final class OAuthSignIn: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let callbackScheme = "taskeni"
    static let callbackHost = "auth-callback"

    /// The sign-in in progress (one at a time; a new one replaces it).
    private static var current: OAuthSignIn?

    private weak var webView: WKWebView?
    private let appURL: URL
    private var session: ASWebAuthenticationSession?

    private init(webView: WKWebView, appURL: URL) {
        self.webView = webView
        self.appURL = appURL
    }

    /// True for the backend URL that starts an OAuth sign-in.
    static func isOAuthStart(_ url: URL) -> Bool {
        url.path.hasPrefix("/api/auth/signin/")
    }

    static func start(_ url: URL, in webView: WKWebView, appURL: URL) {
        current?.session?.cancel()
        let flow = OAuthSignIn(webView: webView, appURL: appURL)
        current = flow
        flow.begin(url)
    }

    private func begin(_ backendURL: URL) {
        // Open on Taskeni's own site (it forwards to the backend), so macOS's prompt names
        // app.taskeni.app rather than the backend's address. See src/app/(app)/oauth/start.
        var start = URLComponents(url: appURL, resolvingAgainstBaseURL: false)
        start?.path = "/oauth/start"
        // Encoded strictly (& = ? / :), so the whole backend address stays one parameter.
        let encoded = backendURL.absoluteString.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        start?.percentEncodedQuery = "u=" + encoded
        let url = start?.url ?? backendURL
        // AuthenticationServices calls back on its own queue, so the handler is @Sendable (not
        // main-actor isolated) and hops to the main actor itself.
        let session = ASWebAuthenticationSession(url: url, callbackURLScheme: Self.callbackScheme) { @Sendable [weak self] callback, error in
            let failed = error != nil
            Task { @MainActor in self?.finish(callback, failed: failed) }
        }
        session.presentationContextProvider = self
        session.prefersEphemeralWebBrowserSession = false // reuse the Google account already signed in to Safari
        self.session = session
        if !session.start() { finish(nil, failed: true) }
    }

    /// The callback arrived as a link instead (macOS can finish the sheet in the default browser,
    /// which then opens taskeni://auth-callback through Launch Services).
    /// Returns false if it wasn't a sign-in callback.
    @discardableResult
    static func handleCallback(_ url: URL, fallback webView: WKWebView?, appURL: URL) -> Bool {
        guard url.scheme == callbackScheme, url.host == callbackHost else { return false }
        if let flow = current {
            flow.session?.cancel()
            flow.finish(url, failed: false)
        } else if let webView {
            let flow = OAuthSignIn(webView: webView, appURL: appURL)
            flow.finish(url, failed: false)
        }
        return true
    }

    private var finished = false

    private func finish(_ callback: URL?, failed: Bool) {
        guard !finished else { return }
        finished = true
        defer { if Self.current === self { Self.current = nil } }
        guard let webView else { return }
        guard !failed, let callback, callback.host == Self.callbackHost,
              let comps = URLComponents(url: callback, resolvingAgainstBaseURL: false),
              let code = comps.queryItems?.first(where: { $0.name == "code" })?.value, !code.isEmpty else {
            // Cancelled or refused: show the page again so its button is usable.
            webView.reload()
            return
        }
        // Back to the page that started it (same origin only), with the code for the web app.
        var path = comps.queryItems?.first(where: { $0.name == "path" })?.value ?? "/signin"
        if !path.hasPrefix("/") || path.hasPrefix("//") { path = "/signin" }
        guard var target = URLComponents(url: appURL.appendingPathComponent(""), resolvingAgainstBaseURL: false),
              let page = URLComponents(string: path) else { return }
        target.path = page.path
        target.queryItems = (page.queryItems ?? []).filter { $0.name != "code" } + [URLQueryItem(name: "code", value: code)]
        if let url = target.url { webView.load(URLRequest(url: url)) }
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        webView?.window ?? NSApp.keyWindow ?? NSWindow()
    }
}
