import Foundation

/// APNs payloads sent by the server:
/// `{ aps: { alert: { title, body }, sound, badge?, category: "TASK", "thread-id": key }, path, taskKey }`.
public enum PushPayload {
    public static let taskCategory = "TASK"
    public static let doneAction = "DONE"

    /// Web app path to open, e.g. /b/<boardId>/t/<taskId>. Only same-origin paths are accepted.
    public static func path(from userInfo: [AnyHashable: Any]) -> String? {
        guard let p = userInfo["path"] as? String, p.hasPrefix("/"), !p.hasPrefix("//") else { return nil }
        return p
    }

    public static func taskKey(from userInfo: [AnyHashable: Any]) -> String? {
        guard let k = userInfo["taskKey"] as? String, !k.isEmpty else { return nil }
        return k
    }
}

#if os(iOS) && canImport(ActivityKit)
import ActivityKit

/// Live Activity for the web app's time-tracking timer (Lock Screen + Dynamic Island).
public struct TimerActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        public var startedAt: Date
        public init(startedAt: Date) { self.startedAt = startedAt }
    }

    public var taskKey: String
    public var taskTitle: String
    public var boardName: String?

    public init(taskKey: String, taskTitle: String, boardName: String?) {
        self.taskKey = taskKey
        self.taskTitle = taskTitle
        self.boardName = boardName
    }
}
#endif
