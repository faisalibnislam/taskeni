import Foundation

/// Storage shared between an app and its extensions through the App Group (`group.app.taskeni`).
/// Without a paid account there is no App Group: everything falls back to per-process storage and
/// widgets/extensions show a "link in the app" placeholder.
public enum SharedStore {
    public static var groupID: String? { BuildInfo.appGroup }

    public static var defaults: UserDefaults {
        if let group = groupID, let d = UserDefaults(suiteName: group) { return d }
        return .standard
    }

    /// The App Group container, or Application Support for this process.
    public static var directory: URL {
        if let group = groupID, let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) {
            return url
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("Taskeni", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public static var isShared: Bool { groupID != nil }

    // MARK: widget snapshot

    private static let snapshotKey = "widgetSnapshot"

    public static func saveSnapshot(_ snapshot: WidgetSnapshot) {
        defaults.set(try? JSONEncoder().encode(snapshot), forKey: snapshotKey)
    }

    public static func loadSnapshot() -> WidgetSnapshot? {
        guard let data = defaults.data(forKey: snapshotKey) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    public static func clearSnapshot() {
        defaults.removeObject(forKey: snapshotKey)
    }
}

/// What the "Due today" widgets show: the app writes it after each refresh; widgets also fetch
/// directly when they can read the shared token.
public struct WidgetSnapshot: Codable, Sendable, Equatable {
    public var updatedAt: Date
    public var today: String
    public var tasks: [TaskSummary]
    public var appURL: URL

    public init(updatedAt: Date = Date(), today: String, tasks: [TaskSummary], appURL: URL) {
        self.updatedAt = updatedAt
        self.today = today
        self.tasks = tasks
        self.appURL = appURL
    }

    public var open: [TaskSummary] { tasks.filter { !$0.done } }
    public var overdueCount: Int { open.filter { ($0.dueDate ?? today) < today }.count }
    public var dueTodayCount: Int { open.filter { $0.dueDate == today }.count }
}
