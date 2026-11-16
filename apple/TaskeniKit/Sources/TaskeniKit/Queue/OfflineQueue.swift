import Foundation

/// Stable across token renewal, distinct for each account, workspace and API deployment.
public struct QueueOwner: Codable, Sendable, Equatable {
    public let apiBase: URL
    public let userID: String
    public let workspaceID: String

    public init(apiBase: URL, userID: String, workspaceID: String) {
        self.apiBase = apiBase
        self.userID = userID
        self.workspaceID = workspaceID
    }
}

/// A task typed while offline (or while the server was unreachable), waiting to be sent.
public struct PendingTask: Codable, Sendable, Identifiable, Equatable {
    public var id: UUID
    /// What the person typed (shown in the pending list; re-parsed strictly if a person/label fails).
    public var line: String
    public var boardID: String
    public var boardName: String?
    /// "YYYY-MM-DD" when it was typed, so "tomorrow" keeps meaning the day after that.
    public var parsedOn: String
    public var createdAt: Date
    public var attempts: Int
    /// Set when the server refused it (not a connectivity problem); the item stays until removed.
    public var failure: String?
    /// Older app versions did not record an owner. Those drafts require explicit recovery.
    public var owner: QueueOwner?

    public init(id: UUID = UUID(), line: String, boardID: String, boardName: String?, parsedOn: String, createdAt: Date = Date(), owner: QueueOwner? = nil) {
        self.id = id
        self.line = line
        self.boardID = boardID
        self.boardName = boardName
        self.parsedOn = parsedOn
        self.createdAt = createdAt
        self.attempts = 0
        self.failure = nil
        self.owner = owner
    }

    public var title: String {
        QuickAdd.parse(line, context: QuickAddContext(today: parsedOn)).title
    }
}

/// Persistent FIFO of pending quick-add tasks. Flushed when connectivity returns or on demand.
public actor OfflineQueue {
    public struct FlushResult: Sendable, Equatable {
        public var created: [TaskSummary] = []
        public var failed: Int = 0
        public var remaining: Int = 0
        /// Stopped early because the network or auth isn't working.
        public var stoppedBy: APIError?
    }

    private let fileURL: URL
    private var items: [PendingTask]
    private var isFlushing = false

    public init(fileURL: URL = SharedStore.directory.appendingPathComponent("pending-tasks.json")) {
        self.fileURL = fileURL
        if let data = try? Data(contentsOf: fileURL), let decoded = try? JSONDecoder().decode([PendingTask].self, from: data) {
            items = decoded
        } else {
            items = []
        }
    }

    public func all() -> [PendingTask] { items }

    public func all(for owner: QueueOwner, includeLegacy: Bool = false) -> [PendingTask] {
        items.filter { $0.owner == owner || (includeLegacy && $0.owner == nil) }
    }

    @discardableResult
    /// `id` is also the task's client key: pass the key of a create that failed to reach the server,
    /// so if it did arrive after all, sending it again returns that task instead of making a second.
    public func enqueue(_ line: String, boardID: String, boardName: String?, owner: QueueOwner, today: String = QuickAdd.today(), id: UUID = UUID()) throws -> PendingTask {
        if let existing = items.first(where: { $0.id == id }) { return existing }
        let item = PendingTask(id: id, line: line, boardID: boardID, boardName: boardName, parsedOn: today, owner: owner)
        items.append(item)
        do { try persist() } catch {
            items.removeAll { $0.id == item.id }
            throw error
        }
        return item
    }

    public func remove(_ id: UUID) {
        items.removeAll { $0.id == id }
        save()
    }

    /// Clears a refused item's error so the next flush tries it again.
    public func retry(_ id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].failure = nil
        save()
    }

    /// Only called after the person confirms which account should send a legacy draft.
    public func recoverLegacy(_ id: UUID, for owner: QueueOwner) {
        guard let i = items.firstIndex(where: { $0.id == id }), items[i].owner == nil else { return }
        items[i].owner = owner
        items[i].failure = nil
        save()
    }

    /// Sends pending items in order. Connectivity/auth/rate-limit problems stop the flush and keep
    /// the rest; a refusal (400/403/404) marks that item failed and moves on.
    public func flush(using api: TaskeniAPI, owner: QueueOwner) async -> FlushResult {
        var result = FlushResult()
        guard api.baseURL == owner.apiBase else {
            result.stoppedBy = .invalidURL
            result.remaining = all(for: owner).count
            return result
        }
        // The actor is re-entered at every await: a second flush (coming online while the app
        // becomes active) would send the same item again. Only one flush runs; the one running
        // also picks up items added or retried meanwhile.
        guard !isFlushing else {
            result.remaining = all(for: owner).count
            result.failed = all(for: owner).filter { $0.failure != nil }.count
            return result
        }
        isFlushing = true
        defer { isFlushing = false }
        var tried: Set<UUID> = []
        while let item = items.first(where: { $0.owner == owner && $0.failure == nil && !tried.contains($0.id) }) {
            tried.insert(item.id)
            do {
                let outcome = try await QuickAddService.create(item.line, boardID: item.boardID, api: api, today: item.parsedOn,
                                                             clientKey: item.id.uuidString)
                result.created.append(outcome.task)
                items.removeAll { $0.id == item.id }
                // Written now, so a relaunch after a crash mid-flush never sends it again.
                save()
            } catch let error as APIError {
                if let i = items.firstIndex(where: { $0.id == item.id }) { items[i].attempts += 1 }
                switch error {
                case .offline, .timedOut, .rateLimited, .unauthorized, .missingToken, .server, .invalidResponse, .invalidURL:
                    result.stoppedBy = error
                    save()
                    result.remaining = all(for: owner).count
                    result.failed = all(for: owner).filter { $0.failure != nil }.count
                    return result
                case .badRequest, .forbidden, .notFound:
                    if let i = items.firstIndex(where: { $0.id == item.id }) { items[i].failure = error.localizedDescription }
                }
            } catch {
                result.stoppedBy = .offline
                break
            }
        }
        save()
        result.remaining = all(for: owner).count
        result.failed = all(for: owner).filter { $0.failure != nil }.count
        return result
    }

    private func save() {
        try? persist()
    }

    private func persist() throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(items).write(to: fileURL, options: [.atomic])
    }
}

public extension APIError {
    /// Errors where queueing for later makes sense.
    var isConnectivity: Bool {
        switch self {
        case .offline, .timedOut, .rateLimited: return true
        case .server(let status, _): return status >= 500
        default: return false
        }
    }
}
