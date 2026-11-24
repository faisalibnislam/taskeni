import AppKit
import AuthenticationServices
import TaskeniKit
import WebKit

/// "Continue with Google" and "Continue with Apple" for the Mac app: the sign-in runs in the
/// system sign-in sheet over the window (as on iPhone and iPad), straight to Google's or Apple's
/// page, whatever the default browser is (a browser picker could open something else). The sheet
/// closes on `taskeni://auth-callback` and the code goes back to the window that started it (see
/// `OAuthHandoff`). If the sheet can't start, the default browser is used instead.
@MainActor
enum OAuthSignIn {
    /// The window that started the sign-in (the code goes back to it).
    private static weak var waiting: WKWebView?
    private static var session: ASWebAuthenticationSession?
    private static let anchor = Anchor()

    /// True for the backend URL that starts an OAuth sign-in.
    static func isOAuthStart(_ url: URL) -> Bool { OAuthHandoff.isStart(url) }

    static func start(_ backendURL: URL, in webView: WKWebView, appURL: URL) {
        waiting = webView
        session?.cancel()
        let start = OAuthHandoff.startURL(for: backendURL, appURL: appURL)
        // macOS calls this on a background queue: the closure is @Sendable (no main-thread check
        // on entry) and hops to the main thread before touching the window.
        let s = ASWebAuthenticationSession(url: start, callback: .customScheme(OAuthHandoff.callbackScheme)) { @Sendable callback, _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    session = nil
                    if let callback { handleCallback(callback, fallback: webView, appURL: appURL) }
                }
            }
        }
        anchor.window = webView.window ?? NSApp.keyWindow
        s.presentationContextProvider = anchor
        // Shares the person's browser sign-in, so a Google account they're already in is offered.
        s.prefersEphemeralWebBrowserSession = false
        session = s
        if !s.start() {
            session = nil
            NSWorkspace.shared.open(start)
        }
    }

    /// `taskeni://auth-callback…` from the sheet (or a browser). Returns false if it wasn't a sign-in callback.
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

    /// The window the sheet attaches to. Set on the main thread before the sheet starts; macOS may
    /// ask for it from another thread, so it's read without touching the main actor.
    private final class Anchor: NSObject, ASWebAuthenticationPresentationContextProviding, @unchecked Sendable {
        nonisolated(unsafe) weak var window: NSWindow?
        nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
            window ?? ASPresentationAnchor()
        }
    }
}
