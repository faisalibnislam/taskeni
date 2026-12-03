import AuthenticationServices
import CryptoKit
import TaskeniKit
import UIKit

/// Google sign-in in the system's sign-in sheet: Taskeni's `/oauth/start` page sends the sheet to
/// Google, and `/oauth/done?app=ios` sends it back to `taskeni://auth-callback?code=…`.
@MainActor
enum OAuthSheet {
    static func run(url: URL) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: url, callback: .customScheme("taskeni")) { callback, error in
                if let callback { continuation.resume(returning: callback); return }
                if let e = error as? ASWebAuthenticationSessionError, e.code == .canceledLogin {
                    continuation.resume(throwing: NativeAuth.Failure.cancelled)
                } else {
                    continuation.resume(throwing: NativeAuth.Failure.message("Sign-in didn't finish. Try again."))
                }
            }
            session.presentationContextProvider = PresentationAnchor.shared
            session.prefersEphemeralWebBrowserSession = false
            if !session.start() {
                continuation.resume(throwing: NativeAuth.Failure.message("Couldn't open the sign-in sheet. Try again."))
            }
        }
    }
}

/// Sign in with Apple's own sheet. Convex Auth's "apple-native" provider checks the identity token
/// against Apple's keys and the nonce (its SHA-256 goes to Apple; the raw nonce to Convex).
@MainActor
enum AppleSignIn {
    struct Result: Sendable {
        let identityToken: String
        let nonce: String
        let name: String?
    }

    static func run() async throws -> Result {
        let nonce = randomNonce()
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        request.nonce = SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined()
        let delegate = Delegate()
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = delegate
        controller.presentationContextProvider = PresentationAnchor.shared
        let credential: ASAuthorizationAppleIDCredential = try await withCheckedThrowingContinuation { continuation in
            delegate.continuation = continuation
            controller.performRequests()
        }
        _ = delegate
        guard let data = credential.identityToken, let token = String(data: data, encoding: .utf8) else {
            throw NativeAuth.Failure.message("Apple didn't sign you in. Try again.")
        }
        let name = credential.fullName.map { PersonNameComponentsFormatter().string(from: $0) }.flatMap { $0.isEmpty ? nil : $0 }
        return Result(identityToken: token, nonce: nonce, name: name)
    }

    private static func randomNonce() -> String {
        let chars = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        return String((0..<32).map { _ in chars[Int.random(in: 0..<chars.count)] })
    }

    private final class Delegate: NSObject, ASAuthorizationControllerDelegate {
        var continuation: CheckedContinuation<ASAuthorizationAppleIDCredential, Error>?

        func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
            if let c = authorization.credential as? ASAuthorizationAppleIDCredential { continuation?.resume(returning: c) }
            else { continuation?.resume(throwing: NativeAuth.Failure.message("Apple didn't sign you in. Try again.")) }
            continuation = nil
        }

        func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
            if (error as? ASAuthorizationError)?.code == .canceled { continuation?.resume(throwing: NativeAuth.Failure.cancelled) }
            else { continuation?.resume(throwing: NativeAuth.Failure.message("Apple didn't sign you in. Try again.")) }
            continuation = nil
        }
    }
}

/// The window the system sign-in sheets present over.
final class PresentationAnchor: NSObject, ASWebAuthenticationPresentationContextProviding, ASAuthorizationControllerPresentationContextProviding {
    static let shared = PresentationAnchor()

    @MainActor private var window: ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.flatMap(\.windows).first { $0.isKeyWindow } ?? ASPresentationAnchor()
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated { window }
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        MainActor.assumeIsolated { window }
    }
}
