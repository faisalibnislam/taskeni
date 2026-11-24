import Observation
import SwiftUI
import TaskeniKit

// Board settings on the Mac read the workspace as the web app stores it (app.workspaceCore: boards
// with every field, lists, categories, invitations) and write it the way the web app does
// (sync.apply ops). Copied from the iPhone/iPad app's BoardSettingsModel and widened to the web's
// full board record: custom fields, list totals, task templates, guide, votes, categories.

// MARK: - Records

/// A custom field (boards.fields; src/shared/numbers.ts).
struct BoardField: Identifiable, Hashable {
    var id: String
    var name: String
    var type: String
    var options: [String] = []
    var expr: String?

    static let types: [(value: String, label: String, icon: String)] = [
        ("text", String(localized: "Text"), "pencil"), ("number", String(localized: "Number"), "calculator"),
        ("select", String(localized: "Dropdown"), "list"), ("date", String(localized: "Date"), "calendar"),
        ("checkbox", String(localized: "Checkbox"), "circle-check"), ("url", String(localized: "Link"), "link"),
        ("formula", String(localized: "Formula"), "sigma"),
    ]

    static func label(_ type: String) -> String { types.first { $0.value == type }?.label ?? type }
    static func icon(_ type: String) -> String { types.first { $0.value == type }?.icon ?? "pencil" }

    init(id: String, name: String, type: String, options: [String] = [], expr: String? = nil) {
        self.id = id
        self.name = name
        self.type = type
        self.options = options
        self.expr = expr
    }

    init?(_ v: JSONValue) {
        guard let id = v["id"].string else { return nil }
        self.init(id: id, name: v["name"].string ?? "Field", type: v["type"].string ?? "text",
                  options: v["options"].array.compactMap(\.string), expr: v["expr"].string)
    }

    var json: JSONValue {
        var o: [String: JSONValue] = ["id": .string(id), "name": .string(name), "type": .string(type), "options": .array(options.map { .string($0) })]
        if type == "formula" { o["expr"] = .string(expr ?? "") }
        return .object(o)
    }

    var isNumeric: Bool { type == "number" || type == "formula" }

    /// Other formulas that use this field by name ("{Hours} * {Rate}").
    func usedBy(_ all: [BoardField]) -> [BoardField] {
        let n = name.trimmingCharacters(in: .whitespaces).lowercased()
        return all.filter { f in
            guard f.type == "formula", f.id != id, let e = f.expr?.lowercased() else { return false }
            return e.replacingOccurrences(of: " ", with: "").contains("{\(n.replacingOccurrences(of: " ", with: ""))}")
        }
    }
}

/// A task template (boards.templates; the web's saveTemplate / useTemplate).
struct BoardTemplate: Identifiable, Hashable {
    struct Checklist: Hashable {
        var title: String
        var items: [String]
    }

    var id: String
    var name: String
    var title: String
    var description = ""
    var priority = "none"
    var labelIds: [String] = []
    var estimate: Int?
    var custom: [String: JSONValue] = [:]
    var checklists: [Checklist] = []
    var subtasks: [String] = []

    @MainActor init(id: String = AccountStore.uid("tt"), name: String = "", title: String = "") {
        self.id = id
        self.name = name
        self.title = title
    }

    init?(_ v: JSONValue) {
        guard let id = v["id"].string else { return nil }
        self.id = id
        name = v["name"].string ?? v["title"].string ?? "Template"
        title = v["title"].string ?? name
        description = v["description"].string ?? ""
        priority = v["priority"].string ?? "none"
        labelIds = v["labelIds"].array.compactMap(\.string)
        estimate = v["estimate"].int
        custom = v["custom"].object
        checklists = v["checklists"].array.map { Checklist(title: $0["title"].string ?? "", items: $0["items"].array.compactMap(\.string)) }
        subtasks = v["subtasks"].array.compactMap(\.string)
    }

    var json: JSONValue {
        [
            "id": .string(id), "name": .string(name), "title": .string(title), "description": .string(description),
            "priority": .string(priority), "labelIds": .array(labelIds.map { .string($0) }), "estimate": estimate.map { .number(Double($0)) } ?? .null,
            "custom": .object(custom),
            "checklists": .array(checklists.map { ["title": .string($0.title), "items": .array($0.items.map { .string($0) })] }),
            "subtasks": .array(subtasks.map { .string($0) }),
        ]
    }

    /// "2 checklists · 3 subtasks · 1h 30m estimate", or "Title and description".
    var summary: String {
        var parts: [String] = []
        if !checklists.isEmpty { parts.append(checklists.count == 1 ? String(localized: "1 checklist") : String(localized: "\(checklists.count) checklists")) }
        if !subtasks.isEmpty { parts.append(subtasks.count == 1 ? String(localized: "1 subtask") : String(localized: "\(subtasks.count) subtasks")) }
        if let e = estimate, e > 0 { parts.append(String(localized: "\(BoardSettingsModel.minutes(e)) estimate")) }
        return parts.isEmpty ? String(localized: "Title and description") : parts.joined(separator: " · ")
    }
}

/// A board with every field the web app keeps on it.
struct BoardRecord: Identifiable, Hashable {
    var id: String
    var wsId: String
    var name: String
    var description: String
    var visibility: String
    var memberIds: [String]
    var archived: Bool
    var icon: String?
    var color: String?
    var labels: [BoardAdmin.Label]
    var completionListId: String?
    var listOrder: [String]
    var creatorId: String?
    var categoryId: String?
    var fields: [BoardField]
    var totalsSource: String?
    var totalsOp: String
    var templates: [BoardTemplate]
    var guide: String
    var votes: Bool
    var publicVotes: Bool

    init?(_ v: JSONValue) {
        guard let id = v["id"].string else { return nil }
        self.id = id
        wsId = v["wsId"].string ?? ""
        name = v["name"].string ?? "Board"
        description = v["description"].string ?? ""
        visibility = v["visibility"].string ?? "workspace"
        memberIds = v["memberIds"].array.compactMap(\.string)
        archived = v["archived"].bool ?? false
        icon = v["icon"].string
        color = v["color"].string
        labels = v["labels"].array.compactMap { l in l["id"].string.map { BoardAdmin.Label(id: $0, name: l["name"].string ?? "", tone: l["tone"].string ?? "gray") } }
        completionListId = v["completionListId"].string
        listOrder = v["listOrder"].array.compactMap(\.string)
        creatorId = v["creatorId"].string
        categoryId = v["categoryId"].string
        fields = v["fields"].array.compactMap(BoardField.init)
        totalsSource = v["listTotals"]["source"].string
        totalsOp = v["listTotals"]["op"].string ?? "sum"
        templates = v["templates"].array.compactMap(BoardTemplate.init)
        guide = v["guide"].string ?? ""
        votes = v["votes"].bool ?? false
        publicVotes = v["publicVotes"].bool ?? false
    }

    var isPrivate: Bool { visibility == "private" }
}

/// A list with the fields board settings edit.
struct ListRecord: Identifiable, Hashable {
    var id: String
    var boardId: String
    var name: String
    var order: Double
    var archived: Bool
    var wipLimit: Int?
    var staleDays: Int?

    init?(_ v: JSONValue) {
        guard let id = v["id"].string else { return nil }
        self.id = id
        boardId = v["boardId"].string ?? ""
        name = v["name"].string ?? "List"
        order = v["order"].double ?? 0
        archived = v["archived"].bool ?? false
        wipLimit = v["wipLimit"].int
        staleDays = v["staleDays"].int
    }
}

/// A sidebar category (boardCategories).
struct BoardCategory: Identifiable, Hashable {
    var id: String
    var name: String
    var order: Double
}

/// A pending invitation to a board (guests invited by email).
struct BoardInvite: Identifiable, Hashable {
    var id: String
    var email: String
    var role: String
    var status: String
    var boardId: String?
    var token: String?
    var expiresAt: Double?
}

// MARK: - Model

/// What board settings read and write. In a real workspace: app.workspaceCore and sync.apply; with
/// `--demo-data` (Debug), the same calls change local sample records (`BoardSettingsDemo`).
@MainActor
@Observable
final class BoardSettingsModel {
    static let shared = BoardSettingsModel()

    private var account: AccountStore { .shared }

    private(set) var boards: [String: JSONValue] = [:]
    private(set) var lists: [String: JSONValue] = [:]
    private(set) var categoriesRaw: [String: JSONValue] = [:]
    private(set) var invitationsRaw: [String: JSONValue] = [:]
    private(set) var loaded = false
    private(set) var loadError: String?
    /// The current board's tasks (archived ones too), for Archived items and CSV export.
    private(set) var tasks: [JSONValue] = []
    private(set) var tasksBoard: String?

    #if DEBUG
    private var demo: BoardSettingsDemo? { AppState.shared.isDemo ? BoardSettingsDemo.shared : nil }
    #endif

    var isDemo: Bool {
        #if DEBUG
        return demo != nil
        #else
        return false
        #endif
    }

    // MARK: reading

    func board(_ id: String) -> BoardRecord? { boards[id].flatMap(BoardRecord.init) }

    func allLists(of boardId: String) -> [ListRecord] {
        lists.values.compactMap(ListRecord.init).filter { $0.boardId == boardId }
    }

    /// Open lists, in the board's order.
    func lists(of boardId: String) -> [ListRecord] {
        let order = board(boardId)?.listOrder ?? []
        return allLists(of: boardId).filter { !$0.archived }.sorted {
            let a = order.firstIndex(of: $0.id) ?? Int.max, b = order.firstIndex(of: $1.id) ?? Int.max
            return a == b ? $0.order < $1.order : a < b
        }
    }

    func archivedLists(of boardId: String) -> [ListRecord] {
        allLists(of: boardId).filter(\.archived).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var categories: [BoardCategory] {
        categoriesRaw.values.compactMap { c in c["id"].string.map { BoardCategory(id: $0, name: c["name"].string ?? "Category", order: c["order"].double ?? 0) } }
            .sorted { $0.order < $1.order }
    }

    func invitations(for boardId: String) -> [BoardInvite] {
        invitationsRaw.values.compactMap { i -> BoardInvite? in
            guard let id = i["id"].string, i["boardId"].string == boardId, i["status"].string == "pending" else { return nil }
            return BoardInvite(id: id, email: i["email"].string ?? "", role: i["role"].string ?? "guest", status: "pending",
                               boardId: boardId, token: i["token"].string, expiresAt: i["expiresAt"].double)
        }.sorted { $0.email < $1.email }
    }

    func isStarred(_ id: String) -> Bool {
        let home = AppState.shared.home?.boards.first { $0.id == id }?.starred
        return BoardsStars.shared.isStarred(id, default: home ?? BoardAdmin.shared.starred.contains(id))
    }

    /// The workspace's people.
    var members: [AccountStore.Profile] {
        #if DEBUG
        if let demo { return demo.members }
        #endif
        return account.members
    }

    func person(_ id: String?) -> AccountStore.Profile? {
        guard let id else { return nil }
        return members.first { $0.id == id } ?? account.users[id]
    }

    func personName(_ id: String?) -> String? { person(id)?.name }

    func role(of id: String) -> String {
        #if DEBUG
        if let demo { return demo.roles[id] ?? "member" }
        #endif
        return account.role(of: id)
    }

    var me: String {
        #if DEBUG
        if demo != nil { return "u_priya" }
        #endif
        return account.me?.id ?? AppState.shared.home?.me.id ?? ""
    }

    var isGuest: Bool { role(of: me) == "guest" }
    var canManageWorkspace: Bool { ["owner", "admin"].contains(role(of: me)) }

    func canDelete(_ b: BoardRecord) -> Bool { isDemo || canManageWorkspace || b.creatorId == me }

    /// Whoever manages the workspace, made the board or is on it can change its people.
    func canManagePeople(_ b: BoardRecord) -> Bool { canManageWorkspace || b.creatorId == me || b.memberIds.contains(me) }

    /// The board's lists, labels and custom fields as rules and the request form use them.
    func facts(_ boardId: String) -> BoardFacts {
        guard let b = board(boardId) else { return BoardFacts() }
        var f = BoardFacts()
        f.name = b.name
        f.isPrivate = b.isPrivate
        f.lists = lists(of: boardId).map { .init(id: $0.id, name: $0.name) }
        f.labels = b.labels.map { .init(id: $0.id, name: $0.name) }
        f.fields = b.fields.map { .init(id: $0.id, name: $0.name) }
        return f
    }

    // MARK: loading

    private func client() throws -> ConvexClient {
        guard let c = AppState.shared.session.convex() else { throw ConvexClient.Failure.signedOut }
        return c
    }

    func load() async {
        #if DEBUG
        if let demo {
            ingest(demo.core)
            return
        }
        #endif
        guard let wsId = account.wsId else {
            loadError = String(localized: "You're not signed in to a workspace.")
            loaded = true
            return
        }
        do {
            ingest(try await client().query("app:workspaceCore", ["wsId": .string(wsId)]))
            loadError = nil
        } catch {
            loadError = errorText(error)
            loaded = true
        }
    }

    private func ingest(_ core: JSONValue) {
        func byId(_ key: String) -> [String: JSONValue] {
            Dictionary(core[key].array.compactMap { v in v["id"].string.map { ($0, v) } }, uniquingKeysWith: { a, _ in a })
        }
        boards = byId("boards")
        lists = byId("lists")
        categoriesRaw = byId("categories")
        invitationsRaw = byId("invitations")
        loaded = true
    }

    /// The board's tasks, archived ones included (app.workspaceTasks without a cutoff).
    func loadTasks(_ boardId: String) async throws {
        #if DEBUG
        if let demo {
            tasks = demo.tasks.filter { $0["boardId"].string == boardId }
            tasksBoard = boardId
            return
        }
        #endif
        guard let wsId = account.wsId else { throw ConvexClient.Failure.signedOut }
        let all = try await client().query("app:workspaceTasks", ["wsId": .string(wsId)])
        tasks = all.array.filter { $0["boardId"].string == boardId }
        tasksBoard = boardId
    }

    // MARK: writing

    /// A change to one document: put (merge fields) or delete.
    struct Change {
        var collection: String
        var id: String
        var fields: [String: JSONValue]?

        static func put(_ c: String, _ id: String, _ f: [String: JSONValue]) -> Change { Change(collection: c, id: id, fields: f) }
        static func delete(_ c: String, _ id: String) -> Change { Change(collection: c, id: id, fields: nil) }
    }

    /// Applies changes here at once (so the page answers straight away), then sends them through
    /// sync.apply and reloads the workspace. A refused change comes back as the thrown error, and
    /// the reload puts the server's state back.
    func apply(_ changes: [Change], board: String?) async throws {
        for c in changes { merge(c) }
        #if DEBUG
        if let demo {
            demo.remember(changes)
            return
        }
        #endif
        let ops = changes.map { c in c.fields.map { ConvexClient.op(c.collection, c.id, $0) } ?? ConvexClient.deleteOp(c.collection, c.id) }
        do {
            try await client().apply(ops)
        } catch {
            await load()
            throw error
        }
        await load()
        await BoardAdmin.shared.load()
        await AppState.shared.refreshAll()
        if let board { NotificationCenter.default.post(name: .taskeniBoardChanged, object: board) }
    }

    private func merge(_ c: Change) {
        func put(_ dict: inout [String: JSONValue]) {
            guard let f = c.fields else { dict[c.id] = nil; return }
            var o = dict[c.id]?.object ?? ["id": .string(c.id)]
            for (k, v) in f { o[k] = v }
            dict[c.id] = .object(o)
        }
        switch c.collection {
        case "boards": put(&boards)
        case "lists": put(&lists)
        case "categories": put(&categoriesRaw)
        case "invitations": put(&invitationsRaw)
        case "tasks":
            if let i = tasks.firstIndex(where: { $0["id"].string == c.id }) {
                if let f = c.fields {
                    var o = tasks[i].object
                    for (k, v) in f { o[k] = v }
                    tasks[i] = .object(o)
                } else {
                    tasks.remove(at: i)
                }
            } else if let f = c.fields, f["boardId"]?.string == tasksBoard {
                var o = f
                o["id"] = .string(c.id)
                tasks.append(.object(o))
            }
        default: break
        }
    }

    func update(_ boardId: String, _ fields: [String: JSONValue]) async throws {
        try await apply([.put("boards", boardId, fields)], board: boardId)
    }

    func setLabels(_ boardId: String, _ labels: [BoardAdmin.Label]) async throws {
        try await update(boardId, ["labels": .array(labels.map { ["id": .string($0.id), "name": .string($0.name), "tone": .string($0.tone)] })])
    }

    func setFields(_ boardId: String, _ fields: [BoardField]) async throws {
        try await update(boardId, ["fields": .array(fields.map(\.json))])
    }

    func setTemplates(_ boardId: String, _ templates: [BoardTemplate]) async throws {
        try await update(boardId, ["templates": .array(templates.map(\.json))])
    }

    func addList(_ boardId: String, name: String) async throws {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, let b = board(boardId) else { return }
        let id = AccountStore.uid("l")
        let order = (allLists(of: boardId).map(\.order).max() ?? -1) + 1
        try await apply([
            .put("lists", id, ["boardId": .string(boardId), "name": .string(n), "order": .number(order)]),
            .put("boards", boardId, ["listOrder": .array((b.listOrder + [id]).map { .string($0) })]),
        ], board: boardId)
    }

    func updateList(_ list: ListRecord, _ fields: [String: JSONValue]) async throws {
        try await apply([.put("lists", list.id, fields)], board: list.boardId)
    }

    /// New order for the board's open lists (archived ones stay at the end of listOrder).
    func reorderLists(_ boardId: String, _ ids: [String]) async throws {
        var changes = ids.enumerated().map { Change.put("lists", $1, ["order": .number(Double($0))]) }
        let rest = (board(boardId)?.listOrder ?? []).filter { !ids.contains($0) }
        changes.append(.put("boards", boardId, ["listOrder": .array((ids + rest).map { .string($0) })]))
        try await apply(changes, board: boardId)
    }

    /// Archives a list with its tasks (they come back with it), as the web does.
    func archiveList(_ list: ListRecord) async throws {
        guard let b = board(list.boardId) else { return }
        try? await loadTasks(list.boardId)
        var changes: [Change] = [
            .put("lists", list.id, ["archived": true]),
            .put("boards", b.id, ["listOrder": .array(b.listOrder.filter { $0 != list.id }.map { .string($0) })]),
        ]
        for t in tasks where t["listId"].string == list.id && t["archived"].bool != true {
            if let id = t["id"].string { changes.append(.put("tasks", id, ["archived": true, "archivedWithList": .string(list.id)])) }
        }
        try await apply(changes, board: b.id)
    }

    /// Restores a list and the tasks archived with it, at the end of the board.
    func restoreList(_ list: ListRecord) async throws {
        guard let b = board(list.boardId) else { return }
        try? await loadTasks(list.boardId)
        var changes: [Change] = [
            .put("lists", list.id, ["archived": false]),
            .put("boards", b.id, ["listOrder": .array((b.listOrder.filter { $0 != list.id } + [list.id]).map { .string($0) })]),
        ]
        for t in tasks where t["archivedWithList"].string == list.id {
            if let id = t["id"].string { changes.append(.put("tasks", id, ["archived": false, "archivedWithList": .null])) }
        }
        try await apply(changes, board: b.id)
    }

    // MARK: Convex functions (automations, share links, request form, email, export)

    func query(_ name: String, _ args: [String: JSONValue]) async throws -> JSONValue {
        #if DEBUG
        if let demo { return demo.query(name, args) }
        #endif
        return try await client().query(name, args)
    }

    @discardableResult
    func mutation(_ name: String, _ args: [String: JSONValue]) async throws -> JSONValue {
        #if DEBUG
        if let demo { return demo.mutation(name, args) }
        #endif
        return try await client().mutation(name, args)
    }

    func action(_ name: String, _ args: [String: JSONValue]) async throws -> JSONValue {
        #if DEBUG
        if let demo { return demo.action(name, args) }
        #endif
        return try await client().action(name, args)
    }

    // MARK: formatting

    /// 90 → "1h 30m", 45 → "45m".
    nonisolated static func minutes(_ m: Int) -> String {
        m >= 60 ? (m % 60 == 0 ? "\(m / 60)h" : "\(m / 60)h \(m % 60)m") : "\(m)m"
    }

    /// "1h 30m", "90m", "1.5h", "2h", "45" → minutes.
    nonisolated static func parseMinutes(_ s: String) -> Int? {
        let t = s.lowercased().replacingOccurrences(of: " ", with: "")
        if t.isEmpty { return nil }
        if let n = Int(t) { return n > 0 ? n : nil }
        var total = 0.0
        var number = ""
        var matched = false
        for ch in t {
            if ch.isNumber || ch == "." { number.append(ch); continue }
            guard let v = Double(number) else { return nil }
            if ch == "h" { total += v * 60 } else if ch == "m" { total += v } else { return nil }
            number = ""
            matched = true
        }
        if !number.isEmpty { return nil }
        return matched && total > 0 ? Int(total.rounded()) : nil
    }
}

/// What the board-level pages need to know about a board: its open lists in order, labels, custom
/// fields and whether it's private.
struct BoardFacts {
    struct Item: Identifiable, Hashable {
        let id: String
        let name: String
    }

    var name = ""
    var lists: [Item] = []
    var labels: [Item] = []
    var fields: [Item] = []
    var isPrivate = false

    func listName(_ id: String?) -> String { lists.first { $0.id == id }?.name ?? String(localized: "a list") }
    func labelName(_ id: String?) -> String { labels.first { $0.id == id }?.name ?? String(localized: "a label") }
}

/// Plan-limit errors read as a plain statement (no upgrade prompts in the app).
func boardSettingsPlanError(_ error: Error, feature: String) -> String {
    let text = errorText(error)
    return text.contains("part of the Pro plan") ? String(localized: "\(feature) aren't included in this workspace's plan.") : text
}

extension View {
    /// A failed save, shown inline in a bar under the page (HIG, alerts.md: no alert for an error
    /// the page can show itself), until it's dismissed or the next save clears it.
    func boardSettingsError(_ message: Binding<String?>, title: LocalizedStringKey = "Couldn't Save") -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            if let text = message.wrappedValue {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    BoardSettingsErrorText(title: title, message: text)
                    Spacer(minLength: 8)
                    Button { message.wrappedValue = nil } label: { Image(lucide: "x", size: 13) }
                        .buttonStyle(.icon)
                        .foregroundStyle(Palette.secondary)
                        .help("Dismiss")
                        .accessibilityLabel("Dismiss")
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(Palette.background)
                .overlay(alignment: .top) { Divider() }
                .accessibilityIdentifier("boardsettings.error")
            }
        }
    }
}

/// A failed save in red with its icon, for a sheet's button row or a page's error bar.
struct BoardSettingsErrorText: View {
    var title: LocalizedStringKey? = nil
    let message: String

    var body: some View {
        Label {
            if let title {
                Text("\(Text(title).fontWeight(.semibold)) \(message)")
            } else {
                Text(message)
            }
        } icon: {
            Icon("circle-alert", size: 13, relativeTo: .callout)
        }
        .font(.callout)
        .foregroundStyle(Palette.danger)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isStaticText)
    }
}
