import Foundation

// Shapes for the app endpoints in convex/mobile.ts (GET /home, /boards/:id, /people,
// /notifications, /tasks/:id/detail). snake_case on the wire, decoded with convertFromSnakeCase.

/// Someone in the workspace. `color` is a label tone name (see `Tone`); `avatar` is a data URL or nil.
public struct Person: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var color: String
    public var avatar: String?
    public var role: String?
    public var email: String?

    public init(id: String, name: String, color: String = "gray", avatar: String? = nil, role: String? = nil, email: String? = nil) {
        self.id = id
        self.name = name
        self.color = color
        self.avatar = avatar
        self.role = role
        self.email = email
    }

    public var firstName: String { name.split(separator: " ").first.map(String.init) ?? name }
    public var initials: String {
        let parts = name.split(separator: " ").prefix(2)
        let s = parts.compactMap(\.first).map(String.init).joined()
        return s.isEmpty ? "?" : s.uppercased()
    }
}

public struct HomeData: Codable, Sendable, Equatable {
    public struct Workspace: Codable, Sendable, Equatable {
        public var id: String
        public var name: String
        public var role: String
        public var plan: String
        /// The workspace picture (a JPEG data URL), when one was uploaded.
        public var avatar: String?
        public init(id: String, name: String, role: String, plan: String, avatar: String? = nil) {
            self.id = id
            self.name = name
            self.role = role
            self.plan = plan
            self.avatar = avatar
        }
    }
    public struct Counts: Codable, Sendable, Equatable {
        public var overdue: Int
        public var today: Int
        public var upcoming: Int
        public var later: Int
        public var doneToday: Int
        /// Home's "Assigned to you" gauge: my tasks (open and recently done), and how many are done.
        /// Older servers don't send them.
        public var assigned: Int?
        public var assignedDone: Int?
        public init(overdue: Int, today: Int, upcoming: Int, later: Int, doneToday: Int, assigned: Int? = nil, assignedDone: Int? = nil) {
            self.overdue = overdue
            self.today = today
            self.upcoming = upcoming
            self.later = later
            self.doneToday = doneToday
            self.assigned = assigned
            self.assignedDone = assignedDone
        }
    }
    public struct BoardGlance: Codable, Sendable, Equatable, Hashable, Identifiable {
        public var id: String
        public var name: String
        public var icon: String
        public var `private`: Bool
        public var starred: Bool
        public var open: Int
        public var done: Int
        public var overdue: Int
        /// The board's tile colour ("#RRGGBB", `color_hex` on the wire); older servers don't send it.
        public var colorHex: String?
        /// The web sidebar's grouping: the board's category, its shared sidebar place, my star order.
        public var categoryId: String?
        public var sidebarOrder: Double?
        public var starOrder: Double?
        /// The board's description (first 200 characters) and its category's name.
        public var description: String?
        public var category: String?

        public init(id: String, name: String, icon: String = "columns-3", private isPrivate: Bool = false, starred: Bool = false, open: Int = 0, done: Int = 0, overdue: Int = 0, colorHex: String? = nil,
                    categoryId: String? = nil, sidebarOrder: Double? = nil, starOrder: Double? = nil, description: String? = nil, category: String? = nil) {
            self.id = id
            self.name = name
            self.icon = icon
            self.private = isPrivate
            self.starred = starred
            self.open = open
            self.done = done
            self.overdue = overdue
            self.colorHex = colorHex
            self.categoryId = categoryId
            self.sidebarOrder = sidebarOrder
            self.starOrder = starOrder
            self.description = description
            self.category = category
        }

        /// 0…1, share of the board's recent tasks that are done.
        public var progress: Double { open + done == 0 ? 0 : Double(done) / Double(open + done) }
    }
    public struct Me: Codable, Sendable, Equatable {
        public var id: String
        public var name: String
        public var color: String
        public var avatar: String?
        public var email: String
        public init(id: String, name: String, color: String, avatar: String?, email: String) {
            self.id = id
            self.name = name
            self.color = color
            self.avatar = avatar
            self.email = email
        }
    }

    public var today: String
    public var workspace: Workspace
    public var me: Me
    public var counts: Counts
    public var overdue: [TaskSummary]
    public var dueToday: [TaskSummary]
    public var upcoming: [TaskSummary]
    public var later: [TaskSummary]
    public var boards: [BoardGlance]
    /// Sidebar categories (shared groups of boards), in order; older servers don't send them.
    public var categories: [Category]?
    public var unread: Int

    public struct Category: Codable, Sendable, Equatable, Hashable, Identifiable {
        public var id: String
        public var name: String
        public init(id: String, name: String) {
            self.id = id
            self.name = name
        }
    }

    public init(today: String, workspace: Workspace, me: Me, counts: Counts, overdue: [TaskSummary], dueToday: [TaskSummary],
                upcoming: [TaskSummary], later: [TaskSummary], boards: [BoardGlance], categories: [Category]? = nil, unread: Int) {
        self.today = today
        self.workspace = workspace
        self.me = me
        self.counts = counts
        self.overdue = overdue
        self.dueToday = dueToday
        self.upcoming = upcoming
        self.later = later
        self.boards = boards
        self.categories = categories
        self.unread = unread
    }
}

public struct LabelTag: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var tone: String
    public init(id: String, name: String, tone: String) {
        self.id = id
        self.name = name
        self.tone = tone
    }
}

public struct BoardDetail: Codable, Sendable, Equatable, Identifiable {
    public struct List: Codable, Sendable, Equatable, Hashable, Identifiable {
        public var id: String
        public var name: String
        public var open: Int
        public var total: Int
        public var wipLimit: Int?
        public init(id: String, name: String, open: Int = 0, total: Int = 0, wipLimit: Int? = nil) {
            self.id = id
            self.name = name
            self.open = open
            self.total = total
            self.wipLimit = wipLimit
        }
    }
    public var id: String
    public var name: String
    public var description: String
    public var icon: String
    /// The board's tile colour ("#RRGGBB"); older servers don't send it.
    public var colorHex: String?
    public var `private`: Bool
    public var completionListId: String?
    public var lists: [List]
    public var labels: [LabelTag]
    public var people: [Person]
    public var open: Int
    public var done: Int
    public var overdue: Int
    public var url: String?
    /// Every task, in list order (only when asked for with `boardDetail(_:tasks: true)`).
    public var tasks: [BoardTask]?
}

/// A task as the board views show it (GET /boards/:board?tasks=1).
public struct BoardTask: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: String
    public var key: String
    public var title: String
    public var listId: String
    public var order: Double
    public var done: Bool
    public var priority: String
    public var dueDate: String?
    public var dueTime: String?
    public var startDate: String?
    public var assigneeIds: [String]
    public var labelIds: [String]
    public var checklistDone: Int
    public var checklistTotal: Int
    public var subtasksDone: Int
    public var subtasksTotal: Int
    public var parentId: String?
    public var files: Int
    public var coverUrl: String?
    public var createdAt: Double
    public var completedAt: Double?

    public init(id: String, key: String, title: String, listId: String, order: Double = 0, done: Bool = false, priority: String = "none",
                dueDate: String? = nil, dueTime: String? = nil, startDate: String? = nil, assigneeIds: [String] = [], labelIds: [String] = [],
                checklistDone: Int = 0, checklistTotal: Int = 0, subtasksDone: Int = 0, subtasksTotal: Int = 0, parentId: String? = nil,
                files: Int = 0, coverUrl: String? = nil, createdAt: Double = 0, completedAt: Double? = nil) {
        self.id = id
        self.key = key
        self.title = title
        self.listId = listId
        self.order = order
        self.done = done
        self.priority = priority
        self.dueDate = dueDate
        self.dueTime = dueTime
        self.startDate = startDate
        self.assigneeIds = assigneeIds
        self.labelIds = labelIds
        self.checklistDone = checklistDone
        self.checklistTotal = checklistTotal
        self.subtasksDone = subtasksDone
        self.subtasksTotal = subtasksTotal
        self.parentId = parentId
        self.files = files
        self.coverUrl = coverUrl
        self.createdAt = createdAt
        self.completedAt = completedAt
    }
}

public struct ChecklistItemRef: Codable, Sendable, Equatable {
    public var id: String
    public var checklist: String
}

public struct ListRef: Codable, Sendable, Equatable {
    public var id: String
    public var name: String
}

public struct PeopleResponse: Codable, Sendable, Equatable {
    public var people: [Person]
}

public struct NotificationItem: Codable, Sendable, Equatable, Identifiable, Hashable {
    public struct TaskRef: Codable, Sendable, Equatable, Hashable {
        public var id: String
        public var key: String
        public var title: String
        public var boardId: String
        public var board: String
        public var done: Bool
        public var boardIcon: String?
        public var boardColorHex: String?
        public var list: String?
        public var dueDate: String?
        public var dueTime: String?
        public var assignees: [Person]?
        /// Assigned to me (the card's Mark done).
        public var mine: Bool?
        public init(id: String, key: String, title: String, boardId: String, board: String, done: Bool,
                    boardIcon: String? = nil, boardColorHex: String? = nil, list: String? = nil, dueDate: String? = nil, dueTime: String? = nil,
                    assignees: [Person]? = nil, mine: Bool? = nil) {
            self.id = id
            self.key = key
            self.title = title
            self.boardId = boardId
            self.board = board
            self.done = done
            self.boardIcon = boardIcon
            self.boardColorHex = boardColorHex
            self.list = list
            self.dueDate = dueDate
            self.dueTime = dueTime
            self.assignees = assignees
            self.mine = mine
        }
    }
    /// The comment a comment or mention is about (the actor's comment closest in time), with its likes.
    public struct CommentRef: Codable, Sendable, Equatable, Hashable {
        public var id: String
        public var body: String
        public var likes: Int
        public var liked: Bool
        public var likedBy: [String]?
        public init(id: String, body: String, likes: Int = 0, liked: Bool = false, likedBy: [String]? = nil) {
            self.id = id
            self.body = body
            self.likes = likes
            self.liked = liked
            self.likedBy = likedBy
        }
    }
    public var id: String
    public var kind: String
    public var text: String
    public var at: Double
    public var read: Bool
    public var archived: Bool?
    public var bookmarked: Bool?
    public var boardId: String?
    public var actor: Person?
    public var task: TaskRef?
    public var comment: CommentRef?

    public init(id: String, kind: String, text: String, at: Double, read: Bool, actor: Person?, task: TaskRef?,
                archived: Bool = false, bookmarked: Bool = false, boardId: String? = nil, comment: CommentRef? = nil) {
        self.id = id
        self.kind = kind
        self.text = text
        self.at = at
        self.read = read
        self.actor = actor
        self.task = task
        self.archived = archived
        self.bookmarked = bookmarked
        self.boardId = boardId
        self.comment = comment
    }

    public var date: Date { Date(timeIntervalSince1970: at / 1000) }
    public var isArchived: Bool { archived ?? false }
    public var isBookmarked: Bool { bookmarked ?? false }
}

/// A pending "Remind me" on a task (convex/inbox.ts).
public struct InboxReminder: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: String
    public var taskId: String
    public var at: Double
    public init(id: String, taskId: String, at: Double) {
        self.id = id
        self.taskId = taskId
        self.at = at
    }
    public var date: Date { Date(timeIntervalSince1970: at / 1000) }
}

public struct NotificationsResponse: Codable, Sendable, Equatable {
    public var unread: Int
    public var items: [NotificationItem]
    public var reminders: [InboxReminder]?
    /// The cursor for the page after this one (pass it as `before`), nil at the end of the Inbox or
    /// from a server without paging.
    public var next: Double?
    public init(unread: Int, items: [NotificationItem], reminders: [InboxReminder]? = nil, next: Double? = nil) {
        self.unread = unread
        self.items = items
        self.reminders = reminders
        self.next = next
    }
}

public struct LikeResponse: Codable, Sendable, Equatable {
    public var liked: Bool
    public var likes: Int
}

public struct ChangedResponse: Codable, Sendable, Equatable {
    public var changed: Int
    /// The ids the server changed (Inbox flags; nil from servers before it was sent), so a change
    /// that reached rows the app hadn't loaded can be undone in full.
    public var ids: [String]?
}

public struct TaskDetail: Codable, Sendable, Equatable, Identifiable {
    public struct Checklist: Codable, Sendable, Equatable, Identifiable, Hashable {
        public struct Item: Codable, Sendable, Equatable, Identifiable, Hashable {
            public var id: String
            public var text: String
            public var done: Bool
            public init(id: String, text: String, done: Bool) {
                self.id = id
                self.text = text
                self.done = done
            }
        }
        public var id: String
        public var title: String
        public var items: [Item]
        public init(id: String, title: String, items: [Item]) {
            self.id = id
            self.title = title
            self.items = items
        }
    }
    public struct Ref: Codable, Sendable, Equatable, Identifiable, Hashable {
        public var id: String
        public var key: String
        public var title: String
        public var done: Bool?
    }
    public struct File: Codable, Sendable, Equatable, Identifiable, Hashable {
        public var id: String
        public var name: String
        public var mime: String?
        public var size: Double?
        public var url: String?
    }
    public struct Comment: Codable, Sendable, Equatable, Identifiable, Hashable {
        public var id: String
        public var author: Person
        public var body: String
        public var at: Double
        public var edited: Bool
        public var mine: Bool
        public var date: Date { Date(timeIntervalSince1970: at / 1000) }
    }
    public struct Activity: Codable, Sendable, Equatable, Hashable {
        /// The entry's id (an update opened from Activities or Following scrolls to "a-<id>").
        public var id: String?
        public var who: String
        public var text: String
        public var at: Double
        public var date: Date { Date(timeIntervalSince1970: at / 1000) }
    }
    public struct Timer: Codable, Sendable, Equatable, Hashable {
        public var userId: String?
        public var startedAt: Double?
    }

    // TaskSummary fields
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

    // Detail
    public var description: String
    public var startDate: String?
    public var createdAt: Double?
    public var createdBy: String?
    public var people: [Person]
    public var labelTags: [LabelTag]
    public var checklists: [Checklist]
    public var subtasks: [Ref]
    public var blockedBy: [Ref]
    public var parent: Ref?
    public var estimateMinutes: Double?
    public var trackedMinutes: Double
    public var timer: Timer?
    public var files: [File]
    public var comments: [Comment]
    public var activity: [Activity]
    public var canEdit: Bool

    public var summary: TaskSummary {
        TaskSummary(id: id, key: key, title: title, board: board, boardId: boardId, list: list, listId: listId, assignees: assignees,
                    priority: priority, labels: labels, dueDate: dueDate, dueTime: dueTime, done: done, url: url, description: description)
    }
}

/// A field in a PATCH that can be left alone, set, or cleared (sent as JSON null).
public enum Patch<Value: Encodable & Sendable & Equatable>: Sendable, Equatable {
    case keep
    case set(Value)
    case clear
}

/// Body for PATCH /api/v1/tasks/:task from the task screen. Only changed fields are sent;
/// `.clear` sends null (e.g. removing a due date).
public struct TaskEdit: Encodable, Sendable, Equatable {
    public var title: Patch<String> = .keep
    public var description: Patch<String> = .keep
    public var priority: Patch<String> = .keep
    public var dueDate: Patch<String> = .keep
    public var dueTime: Patch<String> = .keep
    public var startDate: Patch<String> = .keep
    public var assignees: Patch<[String]> = .keep
    public var labels: Patch<[String]> = .keep
    public var list: Patch<String> = .keep
    public var done: Patch<Bool> = .keep

    public init() {}

    public var isEmpty: Bool { self == TaskEdit() }

    enum CodingKeys: String, CodingKey {
        case title, description, priority, assignees, labels, list, done
        case dueDate = "due_date"
        case dueTime = "due_time"
        case startDate = "start_date"
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        func put<T>(_ p: Patch<T>, _ key: CodingKeys) throws {
            switch p {
            case .keep: break
            case .set(let v): try c.encode(v, forKey: key)
            case .clear: try c.encodeNil(forKey: key)
            }
        }
        try put(title, .title)
        try put(description, .description)
        try put(priority, .priority)
        try put(dueDate, .dueDate)
        try put(dueTime, .dueTime)
        try put(startDate, .startDate)
        try put(assignees, .assignees)
        try put(labels, .labels)
        try put(list, .list)
        try put(done, .done)
    }
}

extension Endpoint {
    public static let home = Endpoint(method: "GET", path: ["home"], query: [], body: nil)
    public static let people = Endpoint(method: "GET", path: ["people"], query: [], body: nil)

    public static func notifications(limit: Int? = nil) -> Endpoint {
        Endpoint(method: "GET", path: ["notifications"], query: limit.map { [URLQueryItem(name: "limit", value: String($0))] } ?? [], body: nil)
    }

    /// A page of the Inbox: `pageSize` rows (the server allows 1...200) after the cursor `before`
    /// (the last page's `next`; nil for the first page).
    public static func notifications(pageSize: Int, before: Double?) -> Endpoint {
        var query = [URLQueryItem(name: "page_size", value: String(pageSize))]
        if let before { query.append(URLQueryItem(name: "before", value: String(before))) }
        return Endpoint(method: "GET", path: ["notifications"], query: query, body: nil)
    }

    public static func markRead(ids: [String]? = nil, all: Bool = false, read: Bool = true) throws -> Endpoint {
        struct Body: Encodable { var ids: [String]?; var all: Bool; var read: Bool }
        return Endpoint(method: "POST", path: ["notifications", "read"], query: [], body: try JSONCoding.encoder.encode(Body(ids: ids, all: all, read: read)))
    }

    /// The Inbox's flags: "archive" (archived, also marks read) or "bookmark" (bookmarked).
    public static func inboxFlag(_ which: String, ids: [String]?, all: Bool, value: Bool) throws -> Endpoint {
        struct Body: Encodable { var ids: [String]?; var all: Bool; var archived: Bool?; var bookmarked: Bool? }
        let body = Body(ids: ids, all: all, archived: which == "archive" ? value : nil, bookmarked: which == "bookmark" ? value : nil)
        return Endpoint(method: "POST", path: ["notifications", which], query: [], body: try JSONCoding.encoder.encode(body))
    }

    public static func setReminder(task: String, at: Double) throws -> Endpoint {
        struct Body: Encodable { var task: String; var at: Double }
        return Endpoint(method: "POST", path: ["inbox", "reminders"], query: [], body: try JSONCoding.encoder.encode(Body(task: task, at: at)))
    }

    public static func clearReminder(_ id: String) -> Endpoint {
        Endpoint(method: "DELETE", path: ["inbox", "reminders", id], query: [], body: nil)
    }

    public static func likeComment(_ id: String, liked: Bool) throws -> Endpoint {
        struct Body: Encodable { var liked: Bool }
        return Endpoint(method: "POST", path: ["comments", id, "like"], query: [], body: try JSONCoding.encoder.encode(Body(liked: liked)))
    }

    public static func myHome(today: String, offsetMinutes: Int) -> Endpoint {
        Endpoint(method: "GET", path: ["home", "mine"], query: [URLQueryItem(name: "today", value: today), URLQueryItem(name: "offset", value: String(offsetMinutes))], body: nil)
    }

    public static func boardDetail(_ board: String, tasks: Bool = false) -> Endpoint {
        Endpoint(method: "GET", path: ["boards", board], query: tasks ? [URLQueryItem(name: "tasks", value: "1")] : [], body: nil)
    }

    public static func moveTask(_ keyOrId: String, list: String, index: Int?) throws -> Endpoint {
        struct Body: Encodable { var list: String; var index: Int? }
        return Endpoint(method: "POST", path: ["tasks", keyOrId, "move"], query: [], body: try JSONCoding.encoder.encode(Body(list: list, index: index)))
    }

    public static func addChecklistItem(_ keyOrId: String, text: String, checklist: String?) throws -> Endpoint {
        struct Body: Encodable { var text: String; var checklist: String? }
        return Endpoint(method: "POST", path: ["tasks", keyOrId, "checklist-items"], query: [], body: try JSONCoding.encoder.encode(Body(text: text, checklist: checklist)))
    }

    public static func addList(board: String, name: String) throws -> Endpoint {
        struct Body: Encodable { var name: String }
        return Endpoint(method: "POST", path: ["boards", board, "lists"], query: [], body: try JSONCoding.encoder.encode(Body(name: name)))
    }

    public static func renameList(_ list: String, name: String) throws -> Endpoint {
        struct Body: Encodable { var name: String }
        return Endpoint(method: "PATCH", path: ["lists", list], query: [], body: try JSONCoding.encoder.encode(Body(name: name)))
    }

    public static func taskDetail(_ keyOrId: String) -> Endpoint {
        Endpoint(method: "GET", path: ["tasks", keyOrId, "detail"], query: [], body: nil)
    }

    public static func editTask(_ keyOrId: String, _ edit: TaskEdit) throws -> Endpoint {
        Endpoint(method: "PATCH", path: ["tasks", keyOrId], query: [], body: try JSONCoding.encoder.encode(edit))
    }

    public static func setChecklistItem(_ keyOrId: String, item: String, done: Bool? = nil, text: String? = nil, remove: Bool? = nil) throws -> Endpoint {
        struct Body: Encodable { var item: String; var done: Bool?; var text: String?; var remove: Bool? }
        return Endpoint(method: "POST", path: ["tasks", keyOrId, "checklist"], query: [], body: try JSONCoding.encoder.encode(Body(item: item, done: done, text: text, remove: remove)))
    }
}

extension TaskeniAPI {
    public func home() async throws -> HomeData { try await send(.home) }
    public func people() async throws -> [Person] { try await send(.people, as: PeopleResponse.self).people }
    public func notifications(limit: Int? = nil) async throws -> NotificationsResponse { try await send(.notifications(limit: limit)) }
    public func notifications(pageSize: Int, before: Double?) async throws -> NotificationsResponse { try await send(.notifications(pageSize: pageSize, before: before)) }
    @discardableResult
    public func markRead(ids: [String]? = nil, all: Bool = false, read: Bool = true) async throws -> ChangedResponse {
        try await send(try .markRead(ids: ids, all: all, read: read))
    }
    @discardableResult
    public func setInboxFlag(_ which: String, ids: [String]? = nil, all: Bool = false, value: Bool) async throws -> ChangedResponse {
        try await send(try .inboxFlag(which, ids: ids, all: all, value: value))
    }
    @discardableResult
    public func setReminder(task: String, at: Date) async throws -> InboxReminder {
        try await send(try .setReminder(task: task, at: (at.timeIntervalSince1970 * 1000).rounded()))
    }
    @discardableResult
    public func clearReminder(_ id: String) async throws -> OKResponse { try await send(.clearReminder(id)) }
    @discardableResult
    public func likeComment(_ id: String, liked: Bool) async throws -> LikeResponse { try await send(try .likeComment(id, liked: liked)) }
    public func myHome(today: String, offsetMinutes: Int) async throws -> MyHomeData { try await send(.myHome(today: today, offsetMinutes: offsetMinutes)) }
    public func boardDetail(_ board: String, tasks: Bool = false) async throws -> BoardDetail { try await send(.boardDetail(board, tasks: tasks)) }
    @discardableResult
    public func moveTask(_ keyOrId: String, list: String, index: Int?) async throws -> TaskSummary { try await send(try .moveTask(keyOrId, list: list, index: index)) }
    @discardableResult
    public func addChecklistItem(_ keyOrId: String, text: String, checklist: String? = nil) async throws -> ChecklistItemRef {
        try await send(try .addChecklistItem(keyOrId, text: text, checklist: checklist))
    }
    public func addList(board: String, name: String) async throws -> ListRef { try await send(try .addList(board: board, name: name)) }
    @discardableResult
    public func renameList(_ list: String, name: String) async throws -> ListRef { try await send(try .renameList(list, name: name)) }
    public func taskDetail(_ keyOrId: String) async throws -> TaskDetail { try await send(.taskDetail(keyOrId)) }
    @discardableResult
    public func editTask(_ keyOrId: String, _ edit: TaskEdit) async throws -> TaskSummary { try await send(try .editTask(keyOrId, edit)) }
    @discardableResult
    public func setChecklistItem(_ keyOrId: String, item: String, done: Bool? = nil, text: String? = nil, remove: Bool? = nil) async throws -> OKResponse {
        try await send(try .setChecklistItem(keyOrId, item: item, done: done, text: text, remove: remove))
    }
}
