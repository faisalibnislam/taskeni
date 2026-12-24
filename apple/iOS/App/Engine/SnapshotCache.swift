import Foundation
import TaskeniKit

/// The last server snapshot of the open workspace, saved on this device (Application Support), so
/// the app opens at once with the last data and works offline (the web's `offline.saveSnapshot`).
@MainActor
final class SnapshotCache {
    private let file: URL
    private var pending: Task<Void, Never>?

    init(directory: URL) {
        file = directory.appendingPathComponent("snapshot.json")
    }

    func load() -> ServerParts? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(ServerParts.self, from: data)
    }

    /// Saves a moment after the data settles (like the web's 2 s delay), off the main thread.
    func saveSoon(_ parts: ServerParts) {
        pending?.cancel()
        let file = file
        pending = Task {
            try? await Task.sleep(for: .seconds(2))
            if Task.isCancelled { return }
            await Task.detached(priority: .utility) {
                try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                if let data = try? JSONEncoder().encode(parts) {
                    try? data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                }
            }.value
        }
    }

    /// Saves at once (the app is leaving the screen).
    func save(_ parts: ServerParts) {
        pending?.cancel()
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(parts) {
            try? data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    func clear() {
        pending?.cancel()
        try? FileManager.default.removeItem(at: file)
    }
}
