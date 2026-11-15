import Foundation

// Response and request shapes for the Taskeni REST API v1 (see convex/rest.ts and convex/agent.ts).
// Keys are snake_case on the wire; decoding uses `.convertFromSnakeCase`.

public struct Me: Decodable, Sendable, Equatable {
    public struct Workspace: Decodable, Sendable, Equatable {
        public var id: String
        public var name: String
    }
    public var id: String
    public var name: String
    public var email: String
    public var workspace: Workspace?
}

public struct BoardList: Codable, Sendable, Equatable, Hashable {
    public var id: String
    public var name: String
}

public struct Board: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var `private`: Bool
    public var lists: [BoardList]
    /// The board's tile colour ("#RRGGBB", `color_hex` on the wire); older servers don't send it.
    public var colorHex: String?
    /// The board's icon (a web app icon name, see `BoardStyle.symbol`).
    public var icon: String?
    public init(id: String, name: String, private isPrivate: Bool = false, lists: [BoardList] = [], colorHex: String? = nil, icon: String? = nil) {
        self.id = id
        self.name = name
        self.private = isPrivate
        self.lists = lists
        self.colorHex = colorHex
        self.icon = icon
    }
}

public struct BoardsResponse: Decodable, Sendable, Equatable {
    public struct Workspace: Decodable, Sendable, Equatable {
        public var id: String
        public var name: String
        public var role: String?
    }
    public var workspace: Workspace
    public var workspaces: [Workspace]
    public var boards: [Board]
}

public struct TaskSummary: Codable, Sendable, Equatable, Identifiable, Hashable {
    public var id: String
    public var key: String
    public var title: String
    public var board: String
    public var boardId: String
    public var list: String
    public var listId: String
    public var assignees: [String]
    public var priority: String
    public var labels: [String]
    public var dueDate: String?
    public var dueTime: String?
    public var done: Bool
    public var url: String?
    /// Only on GET /tasks/:task.
    public var description: String?
    /// Labels with their colors (newer servers).
    public var labelTags: [LabelTag]?
    /// For a subtask, its parent task (newer servers). Subtasks show the parent's name, not a key.
    public var parent: TaskDetail.Ref?

    public init(id: String, key: String, title: String, board: String = "", boardId: String, list: String = "", listId: String = "",
                assignees: [String] = [], priority: String = "none", labels: [String] = [], dueDate: String? = nil,
                dueTime: String? = nil, done: Bool = false, url: String? = nil, description: String? = nil) {
        self.id = id
        self.key = key
        self.title = title
        self.board = board
        self.boardId = boardId
        self.list = list
        self.listId = listId
        self.assignees = assignees
        self.priority = priority
        self.labels = labels
        self.dueDate = dueDate
        self.dueTime = dueTime
        self.done = done
        self.url = url
        self.description = description
    }
}

public struct TasksResponse: Decodable, Sendable, Equatable {
    public var today: String?
    public var tasks: [TaskSummary]
}

public struct SearchResponse: Decodable, Sendable, Equatable {
    public var results: [TaskSummary]
}

public struct CommentResponse: Decodable, Sendable, Equatable {
    public var task: String
    public var commentId: String
    public var posted: Bool
}

public struct BoardSummary: Decodable, Sendable, Equatable {
    public struct ListCount: Decodable, Sendable, Equatable {
        public var id: String
        public var name: String
        public var open: Int
        public var total: Int
    }
    public var board: String
    public var boardId: String
    public var lists: [ListCount]
    public var open: Int
    public var done: Int
    public var overdue: Int
    public var dueThisWeek: Int
}

/// Body for POST /api/v1/tasks. Optional fields are left out of the JSON when nil.
public struct NewTask: Codable, Sendable, Equatable {
    public var board: String
    public var list: String?
    public var title: String
    public var description: String?
    public var assignees: [String]?
    public var dueDate: String?
    public var dueTime: String?
    public var priority: String?
    public var labels: [String]?
    /// Picked once per task and resent on every retry of it: the server answers a repeat with the
    /// task it already created (a create whose response was lost never makes a second task).
    public var clientKey: String?

    public init(board: String, list: String? = nil, title: String, description: String? = nil, assignees: [String]? = nil,
                dueDate: String? = nil, dueTime: String? = nil, priority: String? = nil, labels: [String]? = nil,
                clientKey: String? = nil) {
        self.clientKey = clientKey
        self.board = board
        self.list = list
        self.title = title
        self.description = description
        self.assignees = assignees
        self.dueDate = dueDate
        self.dueTime = dueTime
        self.priority = priority
        self.labels = labels
    }

    enum CodingKeys: String, CodingKey {
        case board, list, title, description, assignees, priority, labels
        case dueDate = "due_date"
        case dueTime = "due_time"
        case clientKey = "client_key"
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(board, forKey: .board)
        try c.encodeIfPresent(list, forKey: .list)
        try c.encode(title, forKey: .title)
        try c.encodeIfPresent(description, forKey: .description)
        if let assignees, !assignees.isEmpty { try c.encode(assignees, forKey: .assignees) }
        try c.encodeIfPresent(dueDate, forKey: .dueDate)
        try c.encodeIfPresent(dueTime, forKey: .dueTime)
        if let priority, priority != "none" { try c.encode(priority, forKey: .priority) }
        if let labels, !labels.isEmpty { try c.encode(labels, forKey: .labels) }
        try c.encodeIfPresent(clientKey, forKey: .clientKey)
    }
}

/// Body for PATCH /api/v1/tasks/:task. Only set fields are sent.
public struct TaskPatch: Encodable, Sendable, Equatable {
    public var title: String?
    public var description: String?
    public var priority: String?
    public var done: Bool?
    public var list: String?

    public init(title: String? = nil, description: String? = nil, priority: String? = nil, done: Bool? = nil, list: String? = nil) {
        self.title = title
        self.description = description
        self.priority = priority
        self.done = done
        self.list = list
    }
}

public enum DueFilter: String, Sendable, CaseIterable {
    case today, week, overdue
}

/// Body for POST /api/v1/devices/push.
public struct PushRegistration: Codable, Sendable, Equatable {
    public enum Environment: String, Codable, Sendable { case sandbox, production }
    public var platform: String
    public var token: String
    public var environment: Environment
    public var bundleId: String

    public init(platform: NativeBridge.Platform, token: String, environment: Environment, bundleId: String) {
        self.platform = platform.rawValue
        self.token = token
        self.environment = environment
        self.bundleId = bundleId
    }

    /// APNs device token bytes → lowercase hex.
    public static func hex(_ deviceToken: Data) -> String {
        deviceToken.map { String(format: "%02x", $0) }.joined()
    }
}

/// `{ ok: true }` responses.
public struct OKResponse: Decodable, Sendable, Equatable {
    public var ok: Bool?
}
