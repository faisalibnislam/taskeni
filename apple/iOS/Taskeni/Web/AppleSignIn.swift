import AuthenticationServices
import TaskeniKit
import UIKit

/// "Continue with Apple" on iPhone and iPad: Apple's own sheet (Face ID, Hide My Email), asked for
/// by the web page (`appleSignIn` with the SHA-256 of its one-time nonce). The identity token goes
/// back to the page that asked, which signs in with it (`apple-native` on the backend).
@MainActor
final class AppleSignIn: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    static let shared = AppleSignIn()

    private var controller: ASAuthorizationController?
    private var reply: ((NativeBridge.Event) -> Void)?
    private weak var anchor: UIWindow?

    func start(nonce: String, in window: UIWindow?, reply: @escaping (NativeBridge.Event) -> Void) {
        self.reply?(.appleCancelled)
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        request.nonce = nonce
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        self.controller = controller
        self.reply = reply
        anchor = window
        controller.performRequests()
    }

    private func finish(_ event: NativeBridge.Event) {
        reply?(event)
        reply = nil
        controller = nil
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        let credential = authorization.credential as? ASAuthorizationAppleIDCredential
        let token = credential?.identityToken.flatMap { String(data: $0, encoding: .utf8) }
        // Apple shares the name only the first time someone signs in to the app.
        let name = credential?.fullName.map { PersonNameComponentsFormatter.localizedString(from: $0, style: .default) } ?? ""
        MainActor.assumeIsolated {
            if let token { finish(.appleCredential(identityToken: token, name: name)) } else { finish(.appleCancelled) }
        }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: any Error) {
        MainActor.assumeIsolated { finish(.appleCancelled) }
    }

    nonisolated func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            if let anchor { return anchor }
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            if let key = scenes.flatMap(\.windows).first(where: \.isKeyWindow) { return key }
            // The sheet is started from a tap, so there is always a scene.
            guard let scene = scenes.first else { preconditionFailure("No window scene for the Apple sign-in sheet") }
            return UIWindow(windowScene: scene)
        }
    }
}
