import Synchronization
import AuthenticationServices
import CryptoKit
import Observation
import SwiftUI
import TaskeniKit

/// Signing in, natively: email and password, Google and Apple, the two-step code, then choosing
/// (or creating) the workspace this device opens on. No web page is involved; `NativeAuth` talks
/// to the backend, and linking the device hands the app its device token.
@MainActor
@Observable
final class SignInFlow {
    enum Step: Equatable {
        case start
        case secondStep(email: String)
        case chooseWorkspace([NativeAuth.WorkspaceChoice], current: String?)
        case createWorkspace(name: String)
        case finishing
    }

    private(set) var step: Step = .start
    private(set) var busy = false
    /// "Continuing with Google" while its sheet is up.
    private(set) var provider: String?
    var error: String?

    private var auth: NativeAuth
    private var app: AppState { AppState.shared }

    init() {
        auth = NativeAuth(server: AppState.shared.server)
    }

    /// Back to the first screen (after cancelling, or switching server).
    func reset() {
        auth = NativeAuth(server: app.server)
        step = .start
        busy = false
        provider = nil
    }

    // MARK: ways in

    func signIn(email: String, password: String) async {
        await run { try await self.auth.signIn(email: email.trimmingCharacters(in: .whitespaces), password: password) }
    }

    func signUp(name: String, email: String, password: String) async {
        await run { try await self.auth.signUp(name: name.trimmingCharacters(in: .whitespaces), email: email.trimmingCharacters(in: .whitespaces), password: password) }
    }

    func requestReset(email: String) async -> Bool {
        busy = true
        defer { busy = false }
        do {
            try await auth.requestReset(email: email.trimmingCharacters(in: .whitespaces))
            return true
        } catch {
            self.error = errorText(error)
            return false
        }
    }

    func reset(email: String, code: String, newPassword: String) async {
        await run { try await self.auth.reset(email: email.trimmingCharacters(in: .whitespaces), code: code.trimmingCharacters(in: .whitespaces), newPassword: newPassword) }
    }

    /// Google, or Apple on the Mac: the system sign-in sheet, then back here with a code.
    func oauth(_ provider: String) async {
        self.provider = provider
        defer { self.provider = nil }
        await run {
            let (url, verifier) = try await self.auth.oauthStart(provider)
            guard let callback = await SystemSignInSheet.shared.run(url) else { throw NativeAuth.Failure.cancelled }
            return try await self.auth.oauthFinish(callback: callback, verifier: verifier)
        }
    }

    /// The raw nonce for the request Apple's button is sending (its hash goes in the request).
    private var appleNonce: String?

    /// Apple's own button (iOS) is about to show Apple's sheet: asks for the name and email and
    /// signs the request with a fresh nonce.
    func prepareApple(_ request: ASAuthorizationAppleIDRequest) {
        let raw = Self.nonce()
        appleNonce = raw
        request.requestedScopes = [.fullName, .email]
        request.nonce = Self.sha256(raw)
        provider = "apple"
    }

    /// Apple's sheet closed: signs in with its identity token, or does nothing if it was cancelled.
    func completeApple(_ credential: AppleIDSheet.Credential?) async {
        let raw = appleNonce
        appleNonce = nil
        defer { provider = nil }
        guard let raw else { return }
        await run {
            guard let credential else { throw NativeAuth.Failure.cancelled }
            return try await self.auth.appleNative(identityToken: credential.token, rawNonce: raw, name: credential.name)
        }
    }

    /// Apple's own sheet (Face ID, Hide My Email), opened from a custom control.
    func apple() async {
        provider = "apple"
        defer { provider = nil }
        await run {
            let raw = Self.nonce()
            guard let credential = await AppleIDSheet.shared.run(hashedNonce: Self.sha256(raw)) else { throw NativeAuth.Failure.cancelled }
            return try await self.auth.appleNative(identityToken: credential.token, rawNonce: raw, name: credential.name)
        }
    }

    // MARK: after signing in

    func verify(_ code: String) async {
        await run { try await self.auth.verifySecondStep(code) }
    }

    func choose(_ workspace: NativeAuth.WorkspaceChoice) async {
        await finish(workspace.id, name: workspace.name)
    }

    func createWorkspace(name: String, timezone: String) async {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { error = "Give the workspace a name."; return }
        busy = true
        let id = AccountStore.uid("ws")
        do {
            try await auth.createWorkspace(id: id, name: n, timezone: timezone)
            busy = false
            await finish(id, name: n, isNew: true)
        } catch {
            busy = false
            self.error = errorText(error)
        }
    }

    // MARK: internals

    private func run(_ work: @escaping () async throws -> NativeAuth.Stage) async {
        busy = true
        error = nil
        do {
            let stage = try await work()
            busy = false
            await advance(stage)
        } catch NativeAuth.Failure.cancelled {
            busy = false
        } catch {
            busy = false
            self.error = errorText(error)
        }
    }

    private func advance(_ stage: NativeAuth.Stage) async {
        switch stage {
        case .secondStep(let email):
            step = .secondStep(email: email)
        case .ready(let workspaces, let current, _, let name):
            if workspaces.isEmpty {
                step = .createWorkspace(name: name)
            } else if let ws = workspaces.first(where: { $0.id == current }) ?? (workspaces.count == 1 ? workspaces.first : nil) {
                await finish(ws.id, name: ws.name)
            } else {
                step = .chooseWorkspace(workspaces, current: current)
            }
        }
    }

    private func finish(_ workspace: String, name: String, isNew: Bool = false) async {
        step = .finishing
        busy = true
        do {
            let linked = try await auth.link(workspace: workspace, deviceId: DeviceIdentity.id(), deviceName: Platform.deviceName, platform: Platform.platform)
            try app.switchLink(token: linked.token, workspaceId: workspace, workspaceName: linked.workspaceName.isEmpty ? name : linked.workspaceName, userName: nil)
            if isNew { await Self.setUpNewWorkspace() }
            Haptics.success()
            busy = false
            reset()
        } catch {
            busy = false
            step = .start
            self.error = errorText(error)
        }
    }

    /// Someone new: a first board to put tasks on, and the web app's onboarding marked done.
    private static func setUpNewWorkspace() async {
        let account = AccountStore.shared
        await account.load()
        if let general = BoardAdmin.templates.first(where: { $0.id == "general" }) {
            _ = try? await BoardAdmin.shared.createBoard(name: "Getting started", template: general, color: BoardStyle.palette[8].key, icon: general.icon, visibility: "workspace")
        }
        if let me = account.me, let client = AppState.shared.session.convex() {
            try? await client.apply([ConvexClient.op("users", me.id, ["onboarding": .null])])
        }
        await AppState.shared.refreshAll()
    }

    private static func nonce() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    private static func sha256(_ s: String) -> String {
        SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

/// The system sign-in sheet (Safari's, sharing its cookies) for Google, Apple on the Mac, and
/// connecting Slack. Returns the `taskeni://…` address it finished on, or nil if cancelled.
@MainActor
final class SystemSignInSheet: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = SystemSignInSheet()
    private var session: ASWebAuthenticationSession?

    func run(_ url: URL) async -> URL? {
        session?.cancel()
        return await withCheckedContinuation { (done: CheckedContinuation<URL?, Never>) in
            // Resumed once: the completion and a failed start() can both report, and a second
            // resume traps.
            let once = ResumeOnce(done)
            let s = ASWebAuthenticationSession(url: url, callback: .customScheme(OAuthHandoff.callbackScheme)) { @Sendable callback, _ in
                once.resume(callback)
            }
            s.presentationContextProvider = self
            s.prefersEphemeralWebBrowserSession = false
            session = s
            if !s.start() {
                session = nil
                once.resume(nil)
            }
        }
    }

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated { Platform.keyWindow() }
    }
}

/// Sign in with Apple's own sheet. Gives back the identity token (and the name, which Apple only
/// shares the first time), or nil if cancelled.
@MainActor
final class AppleIDSheet: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    static let shared = AppleIDSheet()
    struct Credential {
        let token: String
        let name: String?

        /// The token and name from an authorization, or nil if it failed, was cancelled, or
        /// came without a token.
        init?(_ authorization: ASAuthorization?) {
            guard let credential = authorization?.credential as? ASAuthorizationAppleIDCredential,
                  let token = credential.identityToken.flatMap({ String(data: $0, encoding: .utf8) }) else { return nil }
            self.token = token
            self.name = credential.fullName.map { PersonNameComponentsFormatter.localizedString(from: $0, style: .default) }
        }

        init?(_ result: Result<ASAuthorization, any Error>) {
            guard case .success(let authorization) = result else { return nil }
            self.init(authorization)
        }
    }

    private var controller: ASAuthorizationController?
    private var done: CheckedContinuation<Credential?, Never>?

    func run(hashedNonce: String) async -> Credential? {
        done?.resume(returning: nil)
        return await withCheckedContinuation { (cont: CheckedContinuation<Credential?, Never>) in
            let request = ASAuthorizationAppleIDProvider().createRequest()
            request.requestedScopes = [.fullName, .email]
            request.nonce = hashedNonce
            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = self
            controller.presentationContextProvider = self
            self.controller = controller
            done = cont
            controller.performRequests()
        }
    }

    private func finish(_ c: Credential?) {
        done?.resume(returning: c)
        done = nil
        controller = nil
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        let credential = Credential(authorization)
        MainActor.assumeIsolated { finish(credential) }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: any Error) {
        MainActor.assumeIsolated { finish(nil) }
    }

    nonisolated func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        MainActor.assumeIsolated { Platform.keyWindow() }
    }
}

/// Resumes a continuation at most once, from any thread.
private final class ResumeOnce: Sendable {
    private let state: Mutex<CheckedContinuation<URL?, Never>?>
    init(_ c: CheckedContinuation<URL?, Never>) { state = Mutex(c) }
    func resume(_ value: URL?) {
        state.withLock { c in c.take() }?.resume(returning: value)
    }
}
