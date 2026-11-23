#if DEBUG
import Foundation
import TaskeniKit

/// Sample content for Workspace Settings pages the shared fixtures don't cover (`--demo-data`):
/// the plan and billing status, the audit log, nightly backups and a board to import CSV into.
/// Used only when `AppState.shared.isDemo` is true; nothing is sent anywhere.
@MainActor
enum WorkspaceFixtures {
    private static let now = Date().timeIntervalSince1970 * 1000
    private static let minute = 60_000.0
    private static let hour = 3_600_000.0
    private static let day = 86_400_000.0

    /// A Business workspace on yearly billing, so every page (backups, the audit log) has content.
    static let billing: JSONValue = [
        "configured": true, "canManage": true, "plan": "business", "planName": "Business", "members": 5,
        "subscription": [
            "plan": "business", "interval": "year", "status": "active", "seats": 5,
            "currentPeriodEnd": .number(now + 212 * day), "cancelAtPeriodEnd": false, "trialEnd": .null,
            "pendingPlan": .null, "pendingInterval": .null,
        ],
        "complimentary": false, "trialAvailable": false, "trialDays": 14,
        "prices": ["pro": ["priceMonthly": 7.5, "priceYearly": 6, "trialDays": 14], "business": ["priceMonthly": 15, "priceYearly": 12, "trialDays": 0]],
        "hasCustomer": true, "topupCredits": 1200,
        "packs": [
            ["key": "credits_1000", "credits": 1000, "priceUsd": 4],
            ["key": "credits_5000", "credits": 5000, "priceUsd": 20],
            ["key": "credits_10000", "credits": 10000, "priceUsd": 40],
        ],
    ]

    static let ai: JSONValue = [
        "configured": true, "enabled": true, "canManage": true, "used": 3_420, "allowance": 5_000, "topup": 1_200,
        "exhausted": false, "planName": "Business",
    ]

    private static let names: JSONValue = [
        "u_priya": "Priya Shah", "u_marco": "Marco Ruiz", "u_dana": "Dana Fisk", "u_jun": "Jun Wei", "u_amara": "Amara Cole",
    ]

    private static func row(_ id: String, ago: Double, _ action: String, _ area: String, actor: String?, source: String = "app",
                            target: String? = nil, targetName: String? = nil, meta: JSONValue = .null) -> JSONValue {
        [
            "id": .string(id), "at": .number(now - ago), "action": .string(action), "area": .string(area), "source": .string(source),
            "actorId": actor.map { .string($0) } ?? .null, "targetId": target.map { .string($0) } ?? .null,
            "targetName": targetName.map { .string($0) } ?? .null, "meta": meta, "names": names,
        ]
    }

    static let audit: [JSONValue] = [
        row("a1", ago: 12 * minute, "member.role_changed", "members", actor: "u_priya", target: "u_marco", meta: ["from": "member", "to": "admin"]),
        row("a2", ago: 2 * hour, "invitation.sent", "members", actor: "u_marco", targetName: "sam@northlight.co", meta: ["role": "member"]),
        row("a3", ago: 5 * hour, "board.visibility_changed", "boards", actor: "u_priya", targetName: "Operations", meta: ["to": "private"]),
        row("a4", ago: 9 * hour, "api_token.created", "integrations", actor: "u_jun", source: "app", targetName: "Weekly report script", meta: ["scope": "read"]),
        row("a5", ago: 1 * day, "task.trashed", "tasks", actor: "u_dana", source: "api", targetName: "Duplicate: venue shortlist", meta: ["key": "TSK-38", "board": "Operations"]),
        row("a6", ago: 2 * day, "slack.connected", "integrations", actor: "u_priya", targetName: "Taskeni HQ"),
        row("a7", ago: 3 * day, "automation.created", "boards", actor: "u_marco", source: "mcp", targetName: "Marketing", meta: ["rule": "Move done tasks to Shipped"]),
        row("a8", ago: 6 * day, "workspace.settings_changed", "workspace", actor: "u_priya",
            meta: ["changes": [["field": "timezone", "from": "Europe/Paris", "to": "Europe/London"]]]),
        row("a9", ago: 9 * day, "plan.changed", "billing", actor: nil, source: "billing", meta: ["from": "pro", "to": "business"]),
        row("a10", ago: 14 * day, "member.joined", "members", actor: "u_amara", meta: ["role": "guest", "invitedBy": "u_priya"]),
        row("a11", ago: 21 * day, "share_link.created", "boards", actor: "u_dana", targetName: "Website", meta: ["expiresInDays": 30]),
        row("a12", ago: 30 * day, "github.connected", "integrations", actor: "u_jun", source: "github"),
    ]

    static let backups: JSONValue = [
        "business": true, "canManage": true,
        "rows": .array((0..<6).map { i -> JSONValue in
            let d = Double(i)
            return [
                "id": .string("bk\(i)"), "createdAt": .number(Self.startOfToday + 2 * hour - d * day),
                "boards": [["id": "b_marketing", "name": "Marketing"], ["id": "b_operations", "name": "Operations"], ["id": "b_website", "name": "Website"]],
                "counts": ["boards": 3, "tasks": .number(Double(48 - i)), "comments": .number(Double(130 - 3 * i))],
                "size": .number(Double(412_000 - i * 3_100)),
            ]
        }),
    ]

    private static var startOfToday: Double { Calendar.current.startOfDay(for: Date()).timeIntervalSince1970 * 1000 }

    /// Boards and lists to import a CSV into.
    static let csvBoards: [(id: String, name: String, lists: [WorkspaceCSV.List], labels: [WorkspaceCSV.Label])] = [
        ("b_marketing", "Marketing", [.init(id: "l_todo", name: "To do"), .init(id: "l_doing", name: "Doing"), .init(id: "l_done", name: "Done")],
         [.init(id: "lb_design", name: "Design"), .init(id: "lb_copy", name: "Copy")]),
        ("b_operations", "Operations", [.init(id: "l_backlog", name: "Backlog"), .init(id: "l_week", name: "This week")], []),
    ]
}
#endif
