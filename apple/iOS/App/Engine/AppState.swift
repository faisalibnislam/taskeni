import Foundation
import TaskeniKit

/// The web app's store `S` (src/app-view/sync.js `buildState`) as a value: everything the screens
/// read. Comments and history, which the web keeps on each task, are kept per task id here.
struct AppState: Equatable, Sendable {
    var userId = ""
    var sessionStartedAt: Double = 0
    var onboarding: JSONValue = .null
    var users: [String: Doc] = [:]
    var workspaces: [String: Doc] = [:]
    var currentWorkspaceId: String?
    var boards: [String: Doc] = [:]
    var categories: [String: Doc] = [:]
    /// My starred boards: board id → order.
    var stars: [String: Double] = [:]
    /// Votes: task id → { id, ids: [userId], pub }.
    var votes: [String: Doc] = [:]
    var placements: [String: Doc] = [:]
    var lists: [String: Doc] = [:]
    var series: [String: Doc] = [:]
    var tasks: [String: Doc] = [:]
    /// The server's order of tasks (the web store's insertion order), for stable sorts.
    var taskOrder: [String: Int] = [:]
    /// Comments per task, oldest first.
    var comments: [String: [Doc]] = [:]
    /// History per task, oldest first.
    var activity: [String: [Doc]] = [:]
    /// The workspace's invitations, plus those addressed to me (`mine: true`).
    var invitations: [Doc] = []
    /// My inbox, newest first.
    var notifications: [Doc] = []
    var prefs: Doc = [:]
    var account: Doc = [:]

    var me: Doc { users[userId] ?? [:] }
    var workspace: Doc? { currentWorkspaceId.flatMap { workspaces[$0] } }
}

/// What the live queries returned (AppRoot.jsx `data`).
struct ServerParts: Codable, Equatable, Sendable {
    var boot: JSONValue?
    var prefs: JSONValue?
    var core: JSONValue?
    var tasks: JSONValue?
    var comments: JSONValue?
    var activity: JSONValue?
    var notes: JSONValue?
    var votes: JSONValue?
    var placements: JSONValue?
    var wsId: String?

    /// Enough has arrived to show the workspace (or the signed-in person has none yet).
    var isComplete: Bool {
        guard let boot, boot["signedIn"].bool == true, boot["mfaRequired"].bool != true, prefs != nil, notes != nil else { return false }
        if wsId == nil { return true }
        return core != nil && tasks != nil && comments != nil && activity != nil
    }
}

enum Sync {
    static let profileFields = ["name", "title", "color", "avatar", "timezone"]
    static let workspaceFields = ["name", "icon", "avatar", "timezone", "defaultVisibility", "ownerId"]
    static let collections = ["categories", "boards", "lists", "series", "tasks"]
    static let serverOwned: [String: Set<String>] = [
        "tasks": ["id", "key", "comments", "activity", "wsId", "createdAt", "createdBy", "updatedAt", "startedAt", "settledAt",
                  "listEnteredAt", "listTime", "idleFiredFor", "snoozedBy", "homeHidden"],
        "boards": ["id", "creatorId", "createdAt", "starred", "stub"],
        "categories": ["id", "wsId", "createdBy", "createdAt"],
        "lists": ["id", "wsId"],
        "series": ["id", "wsId", "createdAt", "createdBy"],
    ]

    // MARK: 1. server snapshot → store

    static func buildState(_ p: ServerParts) -> AppState {
        var s = AppState()
        let boot = p.boot?.object ?? [:]
        s.userId = boot.string("userId")
        let account = boot.doc("account")
        s.account = account
        s.sessionStartedAt = account.num("sessionStartedAt") ?? Clock.nowMs
        s.onboarding = boot["onboarding"] ?? .null
        s.users = boot.doc("users").mapValues(\.object)
        s.workspaces = boot.doc("workspaces").mapValues(\.object)
        s.currentWorkspaceId = p.wsId ?? boot.str("currentWorkspaceId")
        let core = p.core?.object ?? [:]
        s.boards = byId(core.docs("boards"))
        s.categories = byId(core.docs("categories"))
        for star in core.docs("stars") { s.stars[star.id] = star.num("order") ?? 0 }
        s.votes = byId((p.votes?.array ?? []).map(\.object))
        s.placements = byId((p.placements?.array ?? []).map(\.object))
        s.lists = byId(core.docs("lists"))
        s.series = byId(core.docs("series"))
        s.invitations = core.docs("invitations") + boot.docs("myInvitations").map { var i = $0; i["mine"] = .bool(true); return i }
        s.notifications = (p.notes?.array ?? []).map(\.object)
        var prefs: Doc = ["sidebarCollapsed": false, "notify": ["assigned": true, "mentions": true, "comments": true, "deadlines": true]]
        for (k, v) in (p.prefs?.object ?? boot.doc("prefs")) { prefs[k] = v }
        s.prefs = prefs
        for (i, t) in (p.tasks?.array ?? []).map(\.object).enumerated() {
            s.tasks[t.id] = t
            s.taskOrder[t.id] = i
            // A task placed on a board I can see whose home board I can't: a local stand-in board.
            let b = t.string("boardId")
            if s.boards[b] == nil { s.boards[b] = stubBoard(b, wsId: t.str("wsId") ?? s.currentWorkspaceId ?? "") }
        }
        for c in (p.comments?.array ?? []).map(\.object) {
            let tid = c.string("taskId")
            guard s.tasks[tid] != nil else { continue }
            s.comments[tid, default: []].append([
                "id": c["id"] ?? .null, "authorId": c["authorId"] ?? .null, "body": c["body"] ?? "", "createdAt": c["createdAt"] ?? 0,
                "editedAt": c["editedAt"] ?? .null, "reactions": c["reactions"] ?? .object([:]), "pin": c["pin"] ?? .null,
            ])
        }
        for a in (p.activity?.array ?? []).map(\.object) {
            let tid = a.string("taskId")
            guard s.tasks[tid] != nil else { continue }
            s.activity[tid, default: []].append(["id": a["id"] ?? .null, "userId": a["userId"] ?? .null, "text": a["text"] ?? "", "at": a["at"] ?? 0])
        }
        for k in s.comments.keys { s.comments[k]?.sort { ($0.num("createdAt") ?? 0) < ($1.num("createdAt") ?? 0) } }
        for k in s.activity.keys { s.activity[k]?.sort { ($0.num("at") ?? 0) < ($1.num("at") ?? 0) } }
        return s
    }

    static func stubBoard(_ id: String, wsId: String) -> Doc {
        ["id": .string(id), "wsId": .string(wsId), "stub": true, "name": "A private board", "description": "", "visibility": "private",
         "memberIds": .array([]), "labels": .array([]), "listOrder": .array([]), "fields": .array([]), "savedFilters": .array([]),
         "templates": .array([]), "archived": false, "completionListId": .null, "icon": "lock"]
    }

    static func byId(_ rows: [Doc]) -> [String: Doc] {
        var out: [String: Doc] = [:]
        for r in rows { out[r.id] = r }
        return out
    }
}
