import Foundation
import TaskeniKit

/// How each audit log entry reads (src/shared/audit.ts).
enum AuditWords {
    static let areas: [(value: String, label: String)] = [
        ("members", "People and invitations"), ("workspace", "Workspace settings"), ("boards", "Boards, sharing and rules"),
        ("tasks", "Deleted tasks"), ("integrations", "Integrations and API"), ("billing", "Plan"),
    ]
    static let icons = ["members": "users", "workspace": "settings", "boards": "columns-3", "tasks": "trash", "integrations": "link", "billing": "star"]
    static let sources = ["app": "Taskeni app", "api": "REST API", "mcp": "AI assistant (MCP)", "slack": "Slack", "github": "GitHub", "form": "Request form",
                          "email": "Email", "billing": "Billing", "operator": "Taskeni support"]

    static func area(_ r: Doc) -> String { areas.first { $0.value == r.string("area") }?.label ?? r.string("area") }

    static func actor(_ r: Doc) -> String {
        guard let id = r.str("actorId") else { return r.str("source") == "billing" ? "Billing" : "Taskeni" }
        return r.doc("names").str(id) ?? "Someone"
    }

    private static func text(_ v: JSONValue?) -> String {
        switch v {
        case .string(let s): s
        case .number(let n): n == n.rounded() ? "\(Int(n))" : "\(n)"
        case .bool(let b): b ? "true" : "false"
        default: ""
        }
    }

    private static func list(_ xs: [String]) -> String {
        xs.count <= 1 ? xs.joined() : xs.dropLast().joined(separator: ", ") + " and " + (xs.last ?? "")
    }

    /// What happened, as the rest of a sentence that starts with the actor's name.
    static func sentence(_ r: Doc) -> String {
        let m = r.doc("meta")
        let person = { (id: String?) in id.flatMap { r.doc("names").str($0) } ?? "someone" }
        let q = { (v: JSONValue?) in "“\(text(v))”" }
        let role = { (k: String) in Engine.roleLabel(text(m[k])) }
        let visible = { (v: JSONValue?) in ["workspace": "the whole workspace", "private": "only invited people"][text(v)] ?? text(v) }
        let target = r.string("targetName")
        let name = target.isEmpty ? "" : "“\(target)”"
        let who = person(r.str("targetId"))
        let key = m.string("key").isEmpty ? "" : m.string("key") + " "
        switch r.string("action") {
        case "member.joined": return "joined the workspace as \(role("role"))" + (m.str("invitedBy").map { " (invited by \(person($0)))" } ?? "")
        case "member.left": return "left the workspace"
        case "member.removed": return "removed \(who) from the workspace"
        case "member.role_changed": return "changed \(who)’s role from \(role("from")) to \(role("to"))"
        case "invitation.sent": return "invited \(target) as \(role("role"))" + (m.str("board").map { " to “\($0)”" } ?? "")
        case "invitation.resent": return "resent the invitation to \(target)"
        case "invitation.revoked": return "revoked the invitation to \(target)"
        case "invitation.deleted": return "deleted the invitation to \(target)"
        case "invitation.role_changed": return "changed the invitation to \(target) from \(role("from")) to \(role("to"))"
        case "workspace.created": return "created the workspace \(name)"
        case "workspace.settings_changed":
            let parts = m.docs("changes").map { c -> String in
                switch c.string("field") {
                case "name": "renamed the workspace from \(q(c["from"])) to \(q(c["to"]))"
                case "defaultVisibility": "set new boards to be visible to \(visible(c["to"]))"
                case "timezone": "changed the time zone from \(text(c["from"])) to \(text(c["to"]))"
                case "avatar": "changed the workspace picture"
                default: "changed the workspace \(c.string("field"))"
                }
            }
            return parts.isEmpty ? "changed workspace settings" : list(parts)
        case "workspace.ownership_transferred": return "transferred ownership of the workspace to \(who)"
        case "board.created": return "created the board \(name)"
        case "board.deleted":
            let n = m.int("tasks") ?? 0
            return "deleted the board \(name)" + (n > 0 ? " and its \(n) \(n == 1 ? "task" : "tasks")" : "")
        case "board.renamed": return "renamed the board \(q(m["from"])) to \(q(m["to"]))"
        case "board.archived": return "archived the board \(name)"
        case "board.restored": return "restored the board \(name) from the archive"
        case "board.visibility_changed": return "made the board \(name) visible to \(visible(m["to"]))"
        case "board.access_changed":
            let added = m.strings("added").map { person($0) }, removed = m.strings("removed").map { person($0) }
            let parts = [added.isEmpty ? "" : "gave \(list(added)) access to", removed.isEmpty ? "" : "removed \(list(removed)) from"].filter { !$0.isEmpty }
            return parts.joined(separator: " and ") + " the private board \(name)"
        case "share_link.created":
            return "created a read-only share link for \(name)" + (m.int("expiresInDays").map { $0 > 0 ? ", expiring in \($0) days" : ", with no expiry" } ?? ", with no expiry")
        case "share_link.revoked": return "revoked a share link for \(name)"
        case "form.created": return "set up a request form on \(name)" + (m.bool("enabled") ? "" : " (turned off)")
        case "form.enabled": return "turned on the request form on \(name)"
        case "form.disabled": return "turned off the request form on \(name)"
        case "form.link_rotated": return "replaced the request form link on \(name)"
        case "automation.created": return "created the rule \(q(m["rule"])) on \(name)"
        case "automation.updated": return "edited the rule \(q(m["rule"])) on \(name)"
        case "automation.enabled": return "turned on the rule \(q(m["rule"])) on \(name)"
        case "automation.disabled": return "turned off the rule \(q(m["rule"])) on \(name)"
        case "automation.deleted": return "deleted the rule \(q(m["rule"])) on \(name)"
        case "task.trashed": return "moved \(key)\(name) to Trash" + (m.str("board").map { " (\($0))" } ?? "")
        case "task.restored": return "restored \(key)\(name) from Trash"
        case "task.deleted_forever": return "deleted \(key)\(name) forever"
        case "api_token.created": return "created the \(m.str("scope") == "write" ? "read and write" : "read-only") API token \(name)"
        case "api_token.revoked": return "revoked the API token \(name)"
        case "webhook.created": return "added a webhook to \(target)"
        case "webhook.updated":
            return switch m["active"]?.bool { case false: "paused the webhook to \(target)"; case true: "resumed the webhook to \(target)"; default: "changed the events sent to \(target)" }
        case "webhook.deleted": return "deleted the webhook to \(target)"
        case "slack.connected": return "connected Slack" + (target.isEmpty ? "" : " (\(target))")
        case "slack.updated": return "changed the Slack settings"
        case "slack.disconnected": return "disconnected Slack"
        case "github.connected": return "connected GitHub"
        case "github.updated": return (m.bool("autoComplete") ? "turned on" : "turned off") + " completing tasks when pull requests merge"
        case "github.disconnected": return "disconnected GitHub"
        case "plan.changed": return "changed the plan from \(Engine.planNames[text(m["from"])] ?? text(m["from"])) to \(Engine.planNames[text(m["to"])] ?? text(m["to"]))"
        default: return r.string("action")
        }
    }

    static func csv(_ rows: [Doc]) -> String {
        TaskSheet.csv([["When (UTC)", "Who", "What happened", "Action", "Area", "Via"]] + rows.map { r in
            let at = Date(timeIntervalSince1970: (r.num("at") ?? 0) / 1000).ISO8601Format().replacing("T", with: " ").prefix(19)
            return [String(at), actor(r), sentence(r), r.string("action"), area(r), sources[r.string("source")] ?? r.string("source")]
        })
    }
}
