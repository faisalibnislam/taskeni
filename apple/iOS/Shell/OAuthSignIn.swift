import AuthenticationServices
import TaskeniKit
import UIKit

/// "Continue with Google" on iPhone and iPad: the sign-in runs in the system sign-in sheet
/// (ASWebAuthenticationSession, Safari's engine and its saved Google sign-in), which ends on
/// `taskeni://auth-callback`; the web view that started it then loads its page with the code
/// (see `OAuthHandoff`) while the app shows that it's signing in.
@MainActor
final class OAuthSignIn: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = OAuthSignIn()

    private var session: ASWebAuthenticationSession?
    /// The web view that started the sign-in (the code goes back to it).
    private weak var waiting: WebController?
    /// Where the page that started the sign-in lives (the bundled app, or the server in dev): the
    /// code comes back to it.
    private var returnBase: URL?

    /// Starts the sign-in for `backendURL` (the backend's `/api/auth/signin/<provider>`) through the
    /// web app's start page on `startBase` (the server). `onCancel` runs when the person closes the
    /// sheet, so the page can reset its button.
    func start(_ backendURL: URL, from controller: WebController, startBase: URL, returnBase: URL, onCancel: @escaping @MainActor () -> Void) {
        session?.cancel()
        waiting = controller
        self.returnBase = returnBase
        // The completion runs off the main thread; hop back before touching anything.
        let completion: @Sendable (URL?, (any Error)?) -> Void = { url, error in
            Task { @MainActor in
                OAuthSignIn.shared.session = nil
                // Closed, failed, or no usable code: the page resets its button.
                if let url, error == nil, OAuthSignIn.shared.handleCallback(url) { return }
                onCancel()
            }
        }
        let session = ASWebAuthenticationSession(url: OAuthHandoff.startURL(for: backendURL, appURL: startBase),
                                                 callback: .customScheme(OAuthHandoff.callbackScheme),
                                                 completionHandler: completion)
        session.presentationContextProvider = self
        // Shares Safari's cookies, so a Google account already signed in there is offered.
        session.prefersEphemeralWebBrowserSession = false
        self.session = session
        if !session.start() { self.session = nil; onCancel() }
    }

    /// `taskeni://auth-callback…`: loads the page that started the sign-in with the code.
    /// Returns false if the URL wasn't a usable sign-in callback.
    @discardableResult
    func handleCallback(_ url: URL) -> Bool {
        guard OAuthHandoff.isCallback(url), let controller = waiting, let returnBase,
              let target = OAuthHandoff.returnURL(from: url, appURL: returnBase) else { return false }
        waiting = nil
        controller.finishSignIn(loading: target)
        return true
    }

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            if let window = waiting?.webView.window { return window }
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            if let key = scenes.flatMap(\.windows).first(where: \.isKeyWindow) { return key }
            // The sheet is started from a tap, so there is always a scene.
            guard let scene = scenes.first else { preconditionFailure("No window scene for the sign-in sheet") }
            return UIWindow(windowScene: scene)
        }
    }
}
