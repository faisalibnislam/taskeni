#if DEBUG
import Foundation
import TaskeniKit

/// `-demo -settings-samples` (Debug builds): made-up server answers, in the shapes of convex/*.ts, so the
/// server-only settings sections can be looked at without an account. Never part of a release build.
enum SettingsSamples {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-settings-samples") }

    /// `-sample-theme dark`: the sample workspace's theme preference, for screenshots.
    @MainActor static func applyTheme(_ engine: Engine) {
        let a = ProcessInfo.processInfo.arguments
        guard engine.isDemo, let i = a.firstIndex(of: "-sample-theme"), a.indices.contains(i + 1), engine.state.prefs.str("theme") != a[i + 1] else { return }
        engine.setPref("theme", .string(a[i + 1]))
    }

    static func answer(_ name: String, _ args: [String: JSONValue]) -> JSONValue? {
        let ago = { (hours: Double) in JSONValue.number(Clock.nowMs - hours * 3_600_000) }
        let ahead = { (days: Double) in JSONValue.number(Clock.nowMs + days * 86_400_000) }
        switch name {
        case "slack:status":
            return ["slackAvailable": true, "slackEvents": ["task.created", "task.moved", "task.completed", "comment.created"], "siteUrl": "https://mcp.taskeni.app",
                    "slack": ["teamName": "Northlight", "channelName": "#launch", "events": ["task.created", "task.completed"], "boardIds": [], "defaultBoardId": .null, "connectedAt": ago(72)],
                    "github": ["connectedAt": ago(200), "autoComplete": true, "webhookUrl": "https://mcp.taskeni.app/github/webhook?ws=ws_demo"]]
        case "platform:icalStatus": return ["enabled": false]
        case "platform:createIcalFeed": return ["url": "https://mcp.taskeni.app/ical/sample-link.ics"]
        case "mcp:listConnections":
            return [["id": "g1", "kind": "oauth", "name": "Claude", "scopes": ["tasks:read", "tasks:write"], "createdAt": ago(300), "lastUsedAt": ago(2)],
                    ["id": "g2", "kind": "apiKey", "name": "Laptop key", "scopes": ["tasks:read"], "createdAt": ago(40), "lastUsedAt": .null]]
        case "mcp:createApiKey": return ["apiKey": "sample-agent-key-not-real", "url": "https://mcp.taskeni.app/mcp"]
        case "rest:listTokens":
            return [["id": "k1", "name": "Weekly report script", "wsId": args["wsId"] ?? .null, "scope": "read", "prefix": "tk_sample", "createdAt": ago(500), "lastUsedAt": ago(20), "device": false],
                    ["id": "k2", "name": "iPhone · iPhone/iPad app", "wsId": .null, "scope": "write", "prefix": "tk_device", "createdAt": ago(9), "lastUsedAt": ago(0.01), "device": true]]
        case "rest:createToken": return ["token": "tk_sample-token-not-real"]
        case "webhooks:list":
            return ["events": ["task.created", "task.updated", "task.moved", "task.completed", "task.deleted", "comment.created"], "hooks": [[
                "id": "h1", "url": "https://example.com/taskeni", "events": ["task.created", "comment.created"], "active": true, "createdAt": ago(700), "secretHint": "whsec_…",
                "deliveries": [["id": "d1", "event": "task.created", "status": "ok", "attempts": 1, "responseCode": 200, "lastError": .null, "at": ago(1)],
                               ["id": "d2", "event": "comment.created", "status": "failed", "attempts": 6, "responseCode": 500, "lastError": "The endpoint answered with an error.", "at": ago(30)]],
            ]]]
        case "webhooks:create": return ["id": "h2", "secret": "whsec_sample-not-real"]
        case "billing:status":
            return ["configured": true, "canManage": true, "plan": "business", "planName": "Business", "members": 8, "complimentary": false, "topupCredits": 1200,
                    "subscription": ["plan": "business", "interval": "year", "status": "active", "seats": 8, "currentPeriodEnd": ahead(120), "cancelAtPeriodEnd": false,
                                     "trialEnd": .null, "pendingPlan": .null, "pendingInterval": .null]]
        case "account:startTotpSetup":
            return ["secret": "SAMPLESECRETNOTREAL234567", "otpauthUrl": "otpauth://totp/Taskeni:dana@example.com?secret=SAMPLESECRETNOTREAL234567&issuer=Taskeni"]
        case "account:confirmTotpSetup", "account:regenerateBackupCodes": return ["codes": ["AAAAA-11111", "BBBBB-22222", "CCCCC-33333", "DDDDD-44444"]]
        case "platform:trash":
            return [["id": "t1", "key": "TSK-91", "title": "Old launch checklist", "parentId": .null, "parentTitle": .null, "board": "Website launch", "deletedAt": ago(50), "deletedBy": "Dana Fisk", "purgeAt": ahead(28), "files": 0],
                    ["id": "t2", "key": "TSK-92", "title": "Pick a photo", "parentId": "t1", "parentTitle": "Old launch checklist", "board": "Website launch", "deletedAt": ago(50), "deletedBy": "Priya Nair", "purgeAt": ahead(28), "files": 1]]
        case "audit:list", "audit:exportRows":
            let names: JSONValue = ["u1": "Dana Fisk", "u2": "Priya Nair"]
            let rows: JSONValue = [
                ["id": "a1", "at": ago(1), "action": "member.role_changed", "area": "members", "source": "app", "actorId": "u1", "targetId": "u2", "targetName": .null, "meta": ["from": "member", "to": "admin"], "names": names],
                ["id": "a2", "at": ago(5), "action": "task.trashed", "area": "tasks", "source": "api", "actorId": "u2", "targetId": "t1", "targetName": "Old launch checklist", "meta": ["key": "TSK-91", "board": "Website launch"], "names": names],
                ["id": "a3", "at": ago(700), "action": "plan.changed", "area": "billing", "source": "billing", "actorId": .null, "targetId": .null, "targetName": .null, "meta": ["from": "pro", "to": "business"], "names": [:]],
            ]
            return name == "audit:list" ? ["page": rows, "isDone": true, "continueCursor": ""] : rows
        default: return nil
        }
    }
}
#endif
