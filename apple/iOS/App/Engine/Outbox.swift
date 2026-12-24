import Foundation
import TaskeniKit

/// Edits waiting for the server, kept on disk so nothing is lost offline or on a crash, and sent
/// in order through `sync:apply` in batches of at most 400 ops with an idempotent batch id (a
/// batch sent twice is applied once). The same outbox as the web (src/app-view/offline.js).
@MainActor
final class Outbox {
    struct Batch: Codable, Equatable, Sendable {
        var id: String
        var ops: [SyncOp]
    }

    private(set) var batches: [Batch] = []
    private let file: URL?
    var onChange: (() -> Void)?

    init(file: URL?) {
        self.file = file
        if let file, let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode([Batch].self, from: data) {
            batches = saved
        }
    }

    /// Every op not confirmed yet, oldest first (replayed over each server snapshot).
    var pendingOps: [SyncOp] { batches.flatMap(\.ops) }
    var count: Int { batches.reduce(0) { $0 + $1.ops.count } }

    func enqueue(_ ops: [SyncOp]) {
        guard !ops.isEmpty else { return }
        var rest = ops[...]
        while !rest.isEmpty {
            let chunk = Array(rest.prefix(400))
            rest = rest.dropFirst(chunk.count)
            batches.append(Batch(id: "ios_" + UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(24), ops: chunk))
        }
        save()
        onChange?()
    }

    func confirm(_ id: String) {
        batches.removeAll { $0.id == id }
        save()
        onChange?()
    }

    /// A batch the server refused for good (a validation error): drop it so the rest can go.
    func discard(_ id: String) { confirm(id) }

    func clear() {
        batches = []
        save()
        onChange?()
    }

    private func save() {
        guard let file else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(batches).write(to: file, options: .atomic)
    }
}
