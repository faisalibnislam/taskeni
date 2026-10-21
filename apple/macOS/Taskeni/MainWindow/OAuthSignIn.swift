import AppKit
import TaskeniKit
import WebKit

/// "Continue with Google" for the Mac app. Google refuses sign-in inside web views, so when the
/// web app starts an OAuth sign-in (a main-frame navigation to the backend's
/// `/api/auth/signin/<provider>`), the app opens it in the person's default browser instead, via
/// Taskeni's own start page (`/oauth/start`, which forwards only to the backend). After Google,
/// the browser lands on `/oauth/done`, which opens `taskeni://auth-callback?path=<page>&code=<code>`;
/// the app loads that page again with `?code=` and the web app finishes the sign-in with the
/// verifier it kept for this window (the code alone is useless).
@MainActor
enum OAuthSignIn {
    static let callbackScheme = "taskeni"
    static let callbackHost = "auth-callback"

    /// The window that started the sign-in (the code goes back to it).
    private static weak var waiting: WKWebView?

    /// True for the backend URL that starts an OAuth sign-in.
    static func isOAuthStart(_ url: URL) -> Bool {
        url.path.hasPrefix("/api/auth/signin/")
    }

    static func start(_ backendURL: URL, in webView: WKWebView, appURL: URL) {
        waiting = webView
        var start = URLComponents(url: appURL, resolvingAgainstBaseURL: false)
        start?.path = "/oauth/start"
        // Encoded strictly (& = ? / :), so the whole backend address stays one parameter.
        start?.percentEncodedQuery = "u=" + (backendURL.absoluteString.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")
        NSWorkspace.shared.open(start?.url ?? backendURL)
    }

    /// `taskeni://auth-callback…` from the browser. Returns false if it wasn't a sign-in callback.
    @discardableResult
    static func handleCallback(_ url: URL, fallback: WKWebView?, appURL: URL) -> Bool {
        guard url.scheme == callbackScheme, url.host == callbackHost else { return false }
        guard let webView = waiting ?? fallback,
              let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let code = comps.queryItems?.first(where: { $0.name == "code" })?.value, !code.isEmpty else { return true }
        waiting = nil
        // Back to the page that started it (same origin only), with the code for the web app.
        var path = comps.queryItems?.first(where: { $0.name == "path" })?.value ?? "/signin"
        if !path.hasPrefix("/") || path.hasPrefix("//") { path = "/signin" }
        guard var target = URLComponents(url: appURL, resolvingAgainstBaseURL: false), let page = URLComponents(string: path) else { return true }
        target.path = page.path
        target.queryItems = (page.queryItems ?? []).filter { $0.name != "code" } + [URLQueryItem(name: "code", value: code)]
        if let target = target.url { webView.load(URLRequest(url: target)) }
        webView.window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
        return true
    }
}
