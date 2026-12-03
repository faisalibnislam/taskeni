import ConvexMobile
import Foundation
import TaskeniKit

/// Signs the live connection (convex-swift's WebSocket) in with this device's session: the same
/// device-token session `KitClient` keeps for HTTP calls (convex/auth.ts "device"
/// provider), so there is one session per device, revoked when the device is unlinked. A fresh
/// token is handed over a minute before the current one expires.
final class DeviceAuthProvider: AuthProvider, @unchecked Sendable {
    typealias T = String

    private let http: KitClient
    private var refresher: Task<Void, Never>?

    init(http: KitClient) {
        self.http = http
    }

    func login(onIdToken: @Sendable @escaping (String?) -> Void) async throws -> String {
        try await loginFromCache(onIdToken: onIdToken)
    }

    func loginFromCache(onIdToken: @Sendable @escaping (String?) -> Void) async throws -> String {
        let (token, expires) = try await http.sessionToken()
        scheduleRefresh(at: expires, onIdToken: onIdToken)
        return token
    }

    func logout() async throws {
        refresher?.cancel()
        refresher = nil
    }

    func extractIdToken(from authResult: String) -> String { authResult }

    private func scheduleRefresh(at expires: Date, onIdToken: @Sendable @escaping (String?) -> Void) {
        refresher?.cancel()
        let http = http
        refresher = Task { [weak self] in
            var next = expires
            while !Task.isCancelled {
                let wait = max(5, next.timeIntervalSinceNow - 60)
                try? await Task.sleep(for: .seconds(wait))
                if Task.isCancelled { return }
                do {
                    let (token, expiry) = try await http.sessionToken()
                    next = expiry
                    onIdToken(token)
                } catch let e as KitClient.Failure where e == .signedOut {
                    onIdToken(nil)
                    return
                } catch {
                    // Offline: try again shortly; the connection keeps its last token meanwhile.
                    next = Date().addingTimeInterval(90)
                }
                if self == nil { return }
            }
        }
    }
}

/// TaskeniKit's HTTP client (convex-swift also has a `ConvexClient`).
typealias KitClient = TaskeniKit.ConvexClient
