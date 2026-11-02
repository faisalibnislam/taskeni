import Observation
import SwiftUI
import TaskeniKit

extension Notification.Name {
    /// A board's settings, lists or labels changed in the app: open board screens reload.
    static let taskeniBoardChanged = Notification.Name("app.taskeni.boardChanged")
}

/// Creating and setting up boards: the workspace's boards and lists as the web app stores them
/// (app.workspaceCore), changed through sync.apply like the web app does.
@MainActor
@Observable
final class BoardAdmin {
    static let shared = BoardAdmin()

    struct Label: Codable, Identifiable, Hashable {
        var id: String
        var name: String
        var tone: String
    }

    struct Board: Codable, Identifiable, Hashable {
        var id: String
        var wsId: String
        var name: String
        var description: String?
        var visibility: String?
        var memberIds: [String]
        var archived: Bool?
        var icon: String?
        var color: String?
        var labels: [Label]
        var completionListId: String?
        var listOrder: [String]?
        var creatorId: String?
    }

    struct List: Codable, Identifiable, Hashable {
        var id: String
        var boardId: String
        var name: String
        var order: Double
        var archived: Bool?
        var wipLimit: Double?
    }

    private(set) var boards: [Board] = []
    private(set) var lists: [List] = []
    private(set) var starred: Set<String> = []
    private(set) var loaded = false

    /// The web app's label colours (LABEL_TONES in src/shared/core.ts).
    static let labelTones: [(key: String, name: String)] = [
        ("blue", "Blue"), ("teal", "Green"), ("lavender", "Lavender"), ("amber", "Yellow"), ("orange", "Orange"), ("danger", "Red"), ("gray", "Gray"),
    ]

    /// Names a label can't take: they are fields of every task already (a "Priority" label next to
    /// the Priority field only confuses). Same list as the web (RESERVED_LABEL_NAMES).
    static let reservedLabelNames: Set<String> = ["priority", "due", "due date", "start", "start date", "assignee", "assignees", "list", "status", "done"]

    /// Why a label name won't do (nil when it's fine): empty, a task field's name, or taken on this board.
    static func labelProblem(_ name: String, others: [String]) -> String? {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if n.isEmpty { return nil }
        if reservedLabelNames.contains(n) { return "“\(name.trimmingCharacters(in: .whitespaces))” is already a task field" }
        if others.contains(where: { $0.lowercased() == n }) { return "This board has that label" }
        return nil
    }

    /// A colour for a new label: the first one the board isn't using yet.
    static func nextTone(after used: [String]) -> String {
        labelTones.map(\.key).first { !used.contains($0) } ?? "blue"
    }

    /// Board templates (BOARD_TEMPLATES in src/shared/core.ts).
    struct Template: Identifiable {
        let id: String, name: String, detail: String, icon: String
        let lists: [String]
        let labels: [(String, String)]
        let tasks: [(Int, String)]
    }

    static let templates: [Template] = [
        Template(id: "blank", name: "Blank board", detail: "Three empty lists.", icon: "columns-3",
                 lists: ["To do", "In progress", "Done"], labels: [("Follow-up", "gray")], tasks: []),
        Template(id: "sprint", name: "Development sprint", detail: "Backlog through release, with a review step.", icon: "columns-3",
                 lists: ["Backlog", "To do", "In progress", "In review", "Done"],
                 labels: [("Frontend", "blue"), ("Backend", "teal"), ("Bug", "danger"), ("Chore", "gray")],
                 tasks: [(1, "Set the sprint goal"), (1, "Break down the top backlog item"), (0, "Collect bugs from last release")]),
        Template(id: "design", name: "Design workflow", detail: "Ideas through handoff, with a review gate.", icon: "layout-grid",
                 lists: ["Ideas", "In design", "Review", "Shipped"],
                 labels: [("UX", "lavender"), ("Visual", "orange"), ("Research", "teal"), ("Handoff", "blue")],
                 tasks: [(0, "Collect reference screens"), (1, "Draft the first flow"), (2, "Book a critique")]),
        Template(id: "campaign", name: "Marketing campaign", detail: "Planning through published, with an approval step.", icon: "folder",
                 lists: ["Planning", "In progress", "Needs review", "Published"],
                 labels: [("Email", "amber"), ("Social", "blue"), ("Content", "teal"), ("Launch", "orange")],
                 tasks: [(0, "Write the campaign brief"), (0, "Pick the launch date"), (1, "Draft the announcement email")]),
        Template(id: "general", name: "General team project", detail: "A simple three-stage board for any team.", icon: "list",
                 lists: ["To do", "Doing", "Done"], labels: [("Urgent", "danger"), ("Waiting", "amber"), ("Nice to have", "gray")],
                 tasks: [(0, "Agree on the goal"), (0, "List the first three steps"), (1, "Pick an owner")]),
    ]

    /// Lucide names the web app uses for board icons (BOARD_ICONS), in its order.
    static let icons = ["columns-3", "layout-grid", "list", "table-2", "calendar", "calendar-days", "clock", "repeat", "star", "flag",
                        "folder", "inbox", "tag", "users", "user", "house", "settings", "sliders-horizontal", "message-square", "paperclip",
                        "link", "lock", "eye", "bell", "search", "pencil", "copy", "upload", "download", "circle-check",
                        "palette", "calculator", "megaphone", "briefcase", "code", "rocket", "shopping-cart", "headphones", "graduation-cap", "chart-column"]

    private var app: AppState { AppState.shared }
    private var account: AccountStore { AccountStore.shared }

    private func client() throws -> ConvexClient {
        guard let c = app.session.convex() else { throw ConvexClient.Failure.signedOut }
        return c
    }

    func board(_ id: String) -> Board? { boards.first { $0.id == id } }

    func lists(of boardId: String) -> [List] {
        lists.filter { $0.boardId == boardId && $0.archived != true }.sorted { $0.order < $1.order }
    }

    func archivedLists(of boardId: String) -> [List] {
        lists.filter { $0.boardId == boardId && $0.archived == true }
    }

    var archivedBoards: [Board] { boards.filter { $0.archived == true } }

    func canDelete(_ b: Board) -> Bool { account.canManage || b.creatorId == account.me?.id }

    func load() async {
        guard let wsId = account.wsId, let core = try? await client().query("app:workspaceCore", ["wsId": .string(wsId)]) else { return }
        boards = (try? core["boards"].decode([Board].self)) ?? []
        lists = (try? core["lists"].decode([List].self)) ?? []
        starred = Set(core["stars"].array.compactMap { $0["id"].string })
        loaded = true
    }

    /// Applies ops, then refreshes this store, Home and the board lists, and any open board.
    private func apply(_ ops: [JSONValue], board: String?) async throws {
        try await client().apply(ops)
        await load()
        await app.refreshAll()
        if let board { NotificationCenter.default.post(name: .taskeniBoardChanged, object: board) }
    }

    // MARK: boards

    /// Makes a board from a template and returns its id. Sample tasks go in through the REST API.
    func createBoard(name: String, template: Template, color: String, icon: String, visibility: String) async throws -> String {
        guard let wsId = account.wsId, let me = account.me else { throw ConvexClient.Failure.signedOut }
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { throw ConvexClient.Failure.function("Give the board a name.") }
        let id = AccountStore.uid("b")
        let listIds = template.lists.map { _ in AccountStore.uid("l") }
        let labels: [JSONValue] = template.labels.map { ["id": .string(AccountStore.uid("lb")), "name": .string($0.0), "tone": .string($0.1)] }
        var ops: [JSONValue] = [ConvexClient.op("boards", id, [
            "wsId": .string(wsId), "name": .string(n), "description": .string(template.id == "blank" ? "" : template.detail),
            "visibility": .string(visibility), "memberIds": [.string(me.id)], "icon": .string(icon), "color": .string(color),
            "labels": .array(labels), "listOrder": .array(listIds.map { .string($0) }), "completionListId": .from(listIds.last),
        ])]
        for (i, lid) in listIds.enumerated() {
            ops.append(ConvexClient.op("lists", lid, ["boardId": .string(id), "name": .string(template.lists[i]), "order": .number(Double(i))]))
        }
        try await client().apply(ops)
        if let api = app.session.api() {
            for (li, title) in template.tasks {
                _ = try? await api.createTask(NewTask(board: id, list: listIds[min(li, listIds.count - 1)], title: title))
            }
        }
        await load()
        await app.refreshAll()
        return id
    }

    func update(_ boardId: String, _ fields: [String: JSONValue]) async throws {
        try await apply([ConvexClient.op("boards", boardId, fields)], board: boardId)
    }

    func setArchived(_ boardId: String, _ archived: Bool) async throws {
        try await update(boardId, ["archived": .bool(archived)])
    }

    func delete(_ boardId: String) async throws {
        try await apply([ConvexClient.deleteOp("boards", boardId)], board: nil)
    }

    func setStarred(_ boardId: String, _ on: Bool) async throws {
        try await apply([on ? ConvexClient.op("stars", boardId, ["order": .number(Date().timeIntervalSince1970 * 1000)]) : ConvexClient.deleteOp("stars", boardId)], board: nil)
    }

    // MARK: lists

    func addList(_ boardId: String, name: String) async throws {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, let b = board(boardId) else { return }
        let id = AccountStore.uid("l")
        let order = (lists(of: boardId).map(\.order).max() ?? -1) + 1
        try await apply([
            ConvexClient.op("lists", id, ["boardId": .string(boardId), "name": .string(n), "order": .number(order)]),
            ConvexClient.op("boards", boardId, ["listOrder": .array(((b.listOrder ?? []) + [id]).map { .string($0) })]),
        ], board: boardId)
    }

    func updateList(_ list: List, _ fields: [String: JSONValue]) async throws {
        try await apply([ConvexClient.op("lists", list.id, fields)], board: list.boardId)
    }

    /// New order for the board's open lists.
    func reorderLists(_ boardId: String, _ ids: [String]) async throws {
        var ops = ids.enumerated().map { ConvexClient.op("lists", $1, ["order": .number(Double($0))]) }
        let archived = archivedLists(of: boardId).map(\.id)
        ops.append(ConvexClient.op("boards", boardId, ["listOrder": .array((ids + archived).map { .string($0) })]))
        try await apply(ops, board: boardId)
    }

    // MARK: labels and people

    func setLabels(_ boardId: String, _ labels: [Label]) async throws {
        try await update(boardId, ["labels": .array(labels.map { ["id": .string($0.id), "name": .string($0.name), "tone": .string($0.tone)] })])
    }

    func setMembers(_ boardId: String, _ ids: [String]) async throws {
        try await update(boardId, ["memberIds": .array(ids.map { .string($0) })])
    }
}
