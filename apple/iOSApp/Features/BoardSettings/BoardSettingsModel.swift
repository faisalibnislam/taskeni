import Observation
import SwiftUI
import TaskeniKit

/// What board settings read and write: `BoardAdmin` (app.workspaceCore and sync.apply) in a real
/// workspace; with `--demo-data` (Debug), the same calls change local sample records, so every
/// settings screen can be tried without a server.
@MainActor
@Observable
final class BoardSettingsModel {
    static let shared = BoardSettingsModel()

    private var admin: BoardAdmin { .shared }
    private var account: AccountStore { .shared }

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

    var loaded: Bool {
        #if DEBUG
        if demo != nil { return true }
        #endif
        return admin.loaded
    }

    func board(_ id: String) -> BoardAdmin.Board? {
        #if DEBUG
        if let demo { return demo.boards.first { $0.id == id } }
        #endif
        return admin.board(id)
    }

    func lists(of id: String) -> [BoardAdmin.List] {
        #if DEBUG
        if let demo { return demo.lists.filter { $0.boardId == id && $0.archived != true }.sorted { $0.order < $1.order } }
        #endif
        return admin.lists(of: id)
    }

    func archivedLists(of id: String) -> [BoardAdmin.List] {
        #if DEBUG
        if let demo { return demo.lists.filter { $0.boardId == id && $0.archived == true } }
        #endif
        return admin.archivedLists(of: id)
    }

    func isStarred(_ id: String) -> Bool {
        let home = AppState.shared.home?.boards.first { $0.id == id }?.starred
        return BoardsStars.shared.isStarred(id, default: home ?? admin.starred.contains(id))
    }

    /// The workspace's people, owners first.
    var members: [AccountStore.Profile] {
        #if DEBUG
        if let demo { return demo.members }
        #endif
        return account.members
    }

    func personName(_ id: String?) -> String? {
        guard let id else { return nil }
        return members.first { $0.id == id }?.name ?? account.users[id]?.name
    }

    var me: String { account.me?.id ?? AppState.shared.home?.me.id ?? "" }
    var isGuest: Bool { account.myRole == "guest" }

    func canDelete(_ b: BoardAdmin.Board) -> Bool {
        if isDemo { return true }
        return admin.canDelete(b)
    }

    /// The board's lists, labels and custom fields as the rules and the request form use them.
    func facts(_ boardId: String) async throws -> BoardFacts {
        #if DEBUG
        if let demo, let b = board(boardId) {
            return BoardFacts(name: b.name, lists: lists(of: boardId).map { .init(id: $0.id, name: $0.name) },
                              labels: b.labels.map { .init(id: $0.id, name: $0.name) }, fields: demo.fields, isPrivate: b.visibility == "private")
        }
        #endif
        return try await BoardFacts.load(boardId)
    }

    func load() async {
        if isDemo { return }
        await admin.load()
    }

    // MARK: writing

    func update(_ boardId: String, _ fields: [String: JSONValue]) async throws {
        #if DEBUG
        if let demo { demo.update(boardId, fields); return }
        #endif
        try await admin.update(boardId, fields)
    }

    func setArchived(_ boardId: String, _ on: Bool) async throws {
        try await update(boardId, ["archived": .bool(on)])
    }

    func delete(_ boardId: String) async throws {
        #if DEBUG
        if demo != nil { return }
        #endif
        try await admin.delete(boardId)
    }

    func addList(_ boardId: String, name: String) async throws {
        #if DEBUG
        if let demo { demo.addList(boardId, name: name); return }
        #endif
        try await admin.addList(boardId, name: name)
    }

    func updateList(_ list: BoardAdmin.List, _ fields: [String: JSONValue]) async throws {
        #if DEBUG
        if let demo { demo.updateList(list.id, fields); return }
        #endif
        try await admin.updateList(list, fields)
    }

    func reorderLists(_ boardId: String, _ ids: [String]) async throws {
        #if DEBUG
        if let demo { demo.reorder(ids); return }
        #endif
        try await admin.reorderLists(boardId, ids)
    }

    func setLabels(_ boardId: String, _ labels: [BoardAdmin.Label]) async throws {
        try await update(boardId, ["labels": .array(labels.map { ["id": .string($0.id), "name": .string($0.name), "tone": .string($0.tone)] })])
    }

    func setMembers(_ boardId: String, _ ids: [String]) async throws {
        try await update(boardId, ["memberIds": .array(ids.map { .string($0) })])
    }

    // MARK: Convex functions (automations, share links, request form)

    private func client() throws -> ConvexClient {
        guard let c = AppState.shared.session.convex() else { throw ConvexClient.Failure.signedOut }
        return c
    }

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
}

/// What the board-level screens need to know about a board: its open lists in order, labels,
/// custom fields and whether it's private (from app.workspaceCore, as the web app reads it).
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

    @MainActor
    static func load(_ boardId: String) async throws -> BoardFacts {
        guard let client = AppState.shared.session.convex(), let wsId = AccountStore.shared.wsId else { throw ConvexClient.Failure.signedOut }
        let core = try await client.query("app:workspaceCore", ["wsId": .string(wsId)])
        guard let board = core["boards"].array.first(where: { $0["id"].string == boardId }) else {
            throw ConvexClient.Failure.function(String(localized: "That board no longer exists."))
        }
        let open = Dictionary(core["lists"].array
            .filter { $0["boardId"].string == boardId && $0["archived"].bool != true }
            .compactMap { l in l["id"].string.map { ($0, l["name"].string ?? "List") } }, uniquingKeysWith: { a, _ in a })
        var facts = BoardFacts()
        facts.name = board["name"].string ?? "Board"
        facts.isPrivate = board["visibility"].string == "private"
        facts.lists = board["listOrder"].array.compactMap(\.string).compactMap { id in open[id].map { Item(id: id, name: $0) } }
        facts.labels = board["labels"].array.compactMap { l in l["id"].string.map { Item(id: $0, name: l["name"].string ?? "Label") } }
        facts.fields = board["fields"].array.compactMap { f in f["id"].string.map { Item(id: $0, name: f["name"].string ?? "Field") } }
        return facts
    }

    func listName(_ id: String?) -> String { lists.first { $0.id == id }?.name ?? String(localized: "a list") }
    func labelName(_ id: String?) -> String { labels.first { $0.id == id }?.name ?? String(localized: "a label") }
}

/// Plan-limit errors read as a plain statement (no upgrade prompts in the app).
func boardSettingsPlanError(_ error: Error, feature: String) -> String {
    let text = errorText(error)
    return text.contains("part of the Pro plan") ? String(localized: "\(feature) aren't included in this workspace's plan.") : text
}

extension View {
    /// An alert for a failed save, from an optional message.
    func boardSettingsError(_ message: Binding<String?>, title: LocalizedStringKey = "Couldn't Save") -> some View {
        alert(title, isPresented: Binding(get: { message.wrappedValue != nil }, set: { if !$0 { message.wrappedValue = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message.wrappedValue ?? "")
        }
    }
}
