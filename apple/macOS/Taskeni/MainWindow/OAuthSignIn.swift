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

    private func begin(_ url: URL) {
        let session = ASWebAuthenticationSession(url: url, callbackURLScheme: Self.callbackScheme) { [weak self] callback, error in
            let result = callback
            let failed = error != nil
            Task { @MainActor in self?.finish(result, failed: failed) }
        }
        session.presentationContextProvider = self
        session.prefersEphemeralWebBrowserSession = false // reuse the Google account already signed in to Safari
        self.session = session
        if !session.start() { finish(nil, failed: true) }
    }

    private func finish(_ callback: URL?, failed: Bool) {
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
