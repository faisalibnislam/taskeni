#if DEBUG
import Foundation
import TaskeniKit

/// Sample Settings content for `--demo-data`: an account, workspaces, members, invitations and
/// the integration and developer pages' data, so every page can be seen without an account.
/// Used only when `AppState.shared.isDemo` is true; nothing is sent anywhere.
@MainActor
enum SettingsFixtures {
    private static let now = Date().timeIntervalSince1970 * 1000
    private static let hour = 3_600_000.0
    private static let day = 86_400_000.0

    static func loadAccount() {
        typealias P = AccountStore.Profile
        let people: [P] = [
            P(id: "u_priya", name: "Priya Shah", email: "priya@example.com", title: "Marketing lead", color: "teal", timezone: "Europe/London"),
            P(id: "u_marco", name: "Marco Ruiz", email: "marco@example.com", title: "Product designer", color: "blue", timezone: "Europe/Madrid"),
            P(id: "u_dana", name: "Dana Fisk", email: "dana@example.com", title: "Operations", color: "orange", timezone: "America/New_York"),
            P(id: "u_jun", name: "Jun Wei", email: "jun@example.com", title: "Engineer", color: "amber", timezone: "Asia/Singapore"),
            P(id: "u_amara", name: "Amara Cole", email: "amara@example.com", title: "Freelance writer", color: "lavender", timezone: "Africa/Lagos"),
        ]
        let users = Dictionary(uniqueKeysWithValues: people.map { ($0.id, $0) })
        let ws = AccountStore.Workspace(
            id: "ws_demo", name: "Taskeni Team", icon: "T", timezone: "Europe/London", defaultVisibility: "workspace", ownerId: "u_priya", plan: "pro",
            roles: ["u_priya": "owner", "u_marco": "admin", "u_dana": "member", "u_jun": "member", "u_amara": "guest"],
            memberIds: people.map(\.id))
        let side = AccountStore.Workspace(
            id: "ws_side", name: "Northlight Studio", icon: "N", timezone: "Europe/London", defaultVisibility: "workspace", ownerId: "u_marco", plan: "free",
            roles: ["u_marco": "owner", "u_priya": "member"], memberIds: ["u_marco", "u_priya"])
        let invited = AccountStore.Workspace(id: "ws_acme", name: "Acme Partners", icon: "A", ownerId: "u_dana", roles: [:], memberIds: ["u_dana"], invitedOnly: true)
        let invitations = [
            AccountStore.Invitation(id: "inv1", wsId: "ws_demo", email: "sam@northlight.co", role: "member", status: "pending", invitedBy: "u_priya", sentAt: now - 2 * hour, expiresAt: now + 6 * day, emailStatus: "sent", token: "demo-sam"),
            AccountStore.Invitation(id: "inv2", wsId: "ws_demo", email: "lee@agency.io", role: "guest", status: "pending", invitedBy: "u_marco", sentAt: now - 3 * day, expiresAt: now + 4 * day, emailStatus: "failed", token: "demo-lee"),
        ]
        let mine = [AccountStore.Invitation(id: "inv3", wsId: "ws_acme", email: "priya@example.com", role: "member", status: "pending", invitedBy: "u_dana", sentAt: now - 5 * hour)]
        let billing: JSONValue = [
            "plan": "pro", "planName": "Pro", "members": 5,
            "subscription": ["currentPeriodEnd": .number(now + 18 * day), "cancelAtPeriodEnd": false],
        ]
        let ai: JSONValue = ["configured": true, "enabled": true, "used": 340, "allowance": 1000, "topup": 0, "exhausted": false]
        AccountStore.shared.loadDemo(
            me: people[0], users: users, workspaces: [invited, side, ws], myInvitations: mine,
            account: .init(email: "priya@example.com", verified: true, tfa: .init(enabled: true, backupLeft: 8), sessionStartedAt: now - 4 * day, hasPassword: true),
            prefs: ["theme": .string(AccountStore.shared.appearance.rawValue), "notify": ["assigned": true, "mentions": true, "comments": false, "deadlines": true]],
            invitations: invitations, boardCount: 3, privateBoardCount: 1, billing: billing, ai: ai)
    }

    static let integrations: JSONValue = [
        "slackAvailable": true,
        "slack": ["teamName": "Taskeni HQ", "channelName": "#launches", "connectedAt": .number(now - 12 * day),
                  "events": ["task.created", "task.completed", "comment.created"], "boardIds": [], "defaultBoardId": "b_marketing"],
        "slackEvents": ["task.created", "task.moved", "task.completed", "comment.created"],
        "github": ["connectedAt": .number(now - 40 * day), "autoComplete": true, "webhookUrl": "https://intent-heron-742.convex.site/github/hook/ws_demo"],
        "siteUrl": "https://intent-heron-742.convex.site/",
    ]

    static let ical: JSONValue = ["enabled": true]

    static let boards: [(id: String, name: String, isPrivate: Bool)] = [
        ("b_marketing", "Marketing", false), ("b_operations", "Operations", true), ("b_website", "Website", false),
    ]

    static let connections: [JSONValue] = [
        ["id": "c1", "name": "Claude", "kind": "oauth", "lastUsedAt": .number(now - 20 * 60_000), "scopes": ["tasks:read", "tasks:write"]],
        ["id": "c2", "name": "Claude Code on my laptop", "kind": "apiKey", "lastUsedAt": .number(now - 2 * day), "scopes": ["tasks:read"]],
    ]

    static let tokens: [JSONValue] = [
        ["id": "t1", "name": "Weekly report script", "wsId": "ws_demo", "prefix": "tk_9f3a2b", "scope": "read", "lastUsedAt": .number(now - 3 * hour), "createdAt": .number(now - 30 * day), "device": false],
        ["id": "t2", "name": "Zapier", "wsId": "ws_demo", "prefix": "tk_51c7de", "scope": "write", "lastUsedAt": .number(now - 6 * day), "createdAt": .number(now - 60 * day), "device": false],
        ["id": "t3", "name": "Priya's iPhone · iPhone/iPad app", "wsId": "ws_demo", "prefix": "tk_demo00", "scope": "write", "lastUsedAt": .number(now - 60_000), "createdAt": .number(now - 4 * day), "device": true],
        ["id": "t4", "name": "MacBook Pro · Mac app", "wsId": "ws_demo", "prefix": "tk_7e21aa", "scope": "write", "lastUsedAt": .number(now - 9 * hour), "createdAt": .number(now - 20 * day), "device": true],
    ]

    static let webhooks: JSONValue = [
        "events": ["task.created", "task.updated", "task.completed", "task.deleted", "comment.created"],
        "hooks": [
            ["id": "h1", "url": "https://hooks.northlight.co/taskeni/incoming", "active": true, "events": ["task.created", "task.completed"], "secretHint": "whsec_…8f2c",
             "deliveries": [
                ["id": "d1", "status": "ok", "event": "task.completed", "responseCode": 200, "attempts": 1, "at": .number(now - 40 * 60_000)],
                ["id": "d2", "status": "failed", "event": "task.created", "responseCode": 502, "attempts": 3, "at": .number(now - 5 * hour), "lastError": "Bad gateway from hooks.northlight.co"],
             ]],
            ["id": "h2", "url": "https://example.com/taskeni", "active": false, "events": ["comment.created"], "secretHint": "whsec_…19ab", "deliveries": []],
        ],
    ]

    static let trash: [TrashItem] = [
        TrashItem(id: "x1", key: "TSK-41", title: "Old launch checklist", board: "Marketing", deletedAt: now - 2 * day, deletedBy: "Priya Shah", purgeAt: now + 28 * day, files: 1),
        TrashItem(id: "x2", key: "TSK-38", title: "Duplicate: venue shortlist", board: "Operations", deletedAt: now - 6 * day, deletedBy: "Dana Fisk", purgeAt: now + 24 * day, files: 0),
        TrashItem(id: "x3", key: "TSK-33", title: "Homepage hero, first round", board: "Website", deletedAt: now - 19 * day, deletedBy: "", purgeAt: now + 11 * day, files: 3),
    ]
}
#endif
