import AppKit
import TaskeniKit
import WebKit

/// "Continue with Google" for the Mac app: the sign-in runs in the person's default browser, which
/// hands the code back through `taskeni://auth-callback` (see `OAuthHandoff`).
@MainActor
enum OAuthSignIn {
    /// The window that started the sign-in (the code goes back to it).
    private static weak var waiting: WKWebView?

    /// True for the backend URL that starts an OAuth sign-in.
    static func isOAuthStart(_ url: URL) -> Bool { OAuthHandoff.isStart(url) }

    static func start(_ backendURL: URL, in webView: WKWebView, appURL: URL) {
        waiting = webView
        NSWorkspace.shared.open(OAuthHandoff.startURL(for: backendURL, appURL: appURL))
    }

    /// `taskeni://auth-callback…` from the browser. Returns false if it wasn't a sign-in callback.
    @discardableResult
    static func handleCallback(_ url: URL, fallback: WKWebView?, appURL: URL) -> Bool {
        guard OAuthHandoff.isCallback(url) else { return false }
        guard let webView = waiting ?? fallback, let target = OAuthHandoff.returnURL(from: url, appURL: appURL) else { return true }
        waiting = nil
        webView.load(URLRequest(url: target))
        webView.window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
        return true
    }
}
