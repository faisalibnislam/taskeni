import Foundation
import TaskeniKit

/// One audit log entry (`audit:list` / `audit:exportRows`), and how it reads: a port of
/// `src/shared/audit.ts` so the Mac shows and exports the same sentences as the web app.
struct AuditEntry: Identifiable, Hashable {
    let id: String
    let at: Double
    let action: String
    let area: String
    let source: String
    let actorId: String?
    let targetId: String?
    let targetName: String?
    let meta: JSONValue
    let names: [String: String]

    init?(_ v: JSONValue) {
        guard let id = v["id"].string else { return nil }
        self.id = id
        at = v["at"].double ?? 0
        action = v["action"].string ?? ""
        area = v["area"].string ?? ""
        source = v["source"].string ?? "app"
        actorId = v["actorId"].string
        targetId = v["targetId"].string
        targetName = v["targetName"].string
        meta = v["meta"]
        names = v["names"].object.compactMapValues(\.string)
    }

    var date: Date { Date(ms: at) }

    /// "Priya Shah", or "Taskeni" / "Billing" when the system did it.
    var actor: String {
        guard let actorId else { return source == "billing" ? "Billing" : "Taskeni" }
        return names[actorId] ?? "Someone"
    }

    var areaLabel: String { WorkspaceAudit.areaLabels[area] ?? area }
    var sourceLabel: String { WorkspaceAudit.sourceLabels[source] ?? source }
    /// "via Slack", unless it happened in the app.
    var via: String? { source == "app" ? nil : sourceLabel }

    /// What happened, as the rest of a sentence that starts with the actor's name.
    var sentence: String { WorkspaceAudit.describe(self) }
}

enum WorkspaceAudit {
    static let areas = ["members", "workspace", "boards", "tasks", "integrations", "billing"]

    static let areaLabels: [String: String] = [
        "members": "People and invitations",
        "workspace": "Workspace settings",
        "boards": "Boards, sharing and rules",
        "tasks": "Deleted tasks",
        "integrations": "Integrations and API",
        "billing": "Plan",
    ]

    static let areaIcons: [String: String] = [
        "members": "users", "workspace": "settings", "boards": "columns-3", "tasks": "trash", "integrations": "link", "billing": "star",
    ]

    static let sourceLabels: [String: String] = [
        "app": "Taskeni app", "api": "REST API", "mcp": "AI assistant (MCP)", "slack": "Slack", "github": "GitHub",
        "form": "Request form", "email": "Email", "billing": "Billing", "operator": "Taskeni support",
    ]

    private static let roles = ["owner": "Owner", "admin": "Admin", "member": "Member", "guest": "Guest"]
    private static let visibility = ["workspace": "the whole workspace", "private": "only invited people"]
    private static let plans = ["free": "Free", "pro": "Pro", "business": "Business"]
    private static let fields = ["name": "name", "icon": "icon", "avatar": "picture", "timezone": "time zone", "defaultVisibility": "default board visibility"]

    private static func text(_ v: JSONValue) -> String {
        if let s = v.string { return s }
        if let d = v.double { return d == d.rounded() ? String(Int(d)) : String(d) }
        if let b = v.bool { return b ? "true" : "false" }
        return ""
    }

    private static func q(_ v: JSONValue) -> String { "“\(text(v))”" }
    private static func q(_ s: String?) -> String { "“\(s ?? "")”" }
    private static func role(_ v: JSONValue) -> String { roles[text(v)] ?? text(v) }

    static func list(_ xs: [String]) -> String {
        xs.count <= 1 ? xs.joined() : xs.dropLast().joined(separator: ", ") + " and " + xs.last!
    }

    static func describe(_ r: AuditEntry) -> String {
        let m = r.meta
        let name = r.targetName.map { q($0) } ?? ""
        let target = r.targetName ?? ""
        func person(_ id: String?) -> String { id.flatMap { r.names[$0] } ?? "someone" }
        let who = person(r.targetId)
        let key = m["key"].string.map { $0 + " " } ?? ""
        switch r.action {
        case "member.joined": return "joined the workspace as \(role(m["role"]))" + (m["invitedBy"].string.map { " (invited by \(person($0)))" } ?? "")
        case "member.left": return "left the workspace"
        case "member.removed": return "removed \(who) from the workspace"
        case "member.role_changed": return "changed \(who)’s role from \(role(m["from"])) to \(role(m["to"]))"
        case "invitation.sent": return "invited \(target) as \(role(m["role"]))" + (m["board"].string.map { " to \(q($0))" } ?? "")
        case "invitation.resent": return "resent the invitation to \(target)"
        case "invitation.revoked": return "revoked the invitation to \(target)"
        case "invitation.deleted": return "deleted the invitation to \(target)"
        case "invitation.role_changed": return "changed the invitation to \(target) from \(role(m["from"])) to \(role(m["to"]))"
        case "workspace.created": return "created the workspace \(name)"
        case "workspace.settings_changed":
            let parts: [String] = m["changes"].array.map { c in
                switch c["field"].string {
                case "name": return "renamed the workspace from \(q(c["from"])) to \(q(c["to"]))"
                case "defaultVisibility": return "set new boards to be visible to \(visibility[text(c["to"])] ?? text(c["to"]))"
                case "timezone": return "changed the time zone from \(text(c["from"])) to \(text(c["to"]))"
                default:
                    let f = c["field"].string ?? ""
                    return "changed the workspace \(fields[f] ?? f)"
                }
            }
            return parts.isEmpty ? "changed workspace settings" : list(parts)
        case "workspace.ownership_transferred": return "transferred ownership of the workspace to \(who)"
        case "board.created": return "created the board \(name)"
        case "board.deleted":
            let n = m["tasks"].int ?? 0
            return "deleted the board \(name)" + (n > 0 ? " and its \(n) \(n == 1 ? "task" : "tasks")" : "")
        case "board.renamed": return "renamed the board \(q(m["from"])) to \(q(m["to"]))"
        case "board.archived": return "archived the board \(name)"
        case "board.restored": return "restored the board \(name) from the archive"
        case "board.visibility_changed": return "made the board \(name) visible to \(visibility[text(m["to"])] ?? text(m["to"]))"
        case "board.access_changed":
            let added = m["added"].array.compactMap(\.string).map(person)
            let removed = m["removed"].array.compactMap(\.string).map(person)
            let parts = [added.isEmpty ? "" : "gave \(list(added)) access to", removed.isEmpty ? "" : "removed \(list(removed)) from"].filter { !$0.isEmpty }
            return "\(parts.joined(separator: " and ")) the private board \(name)"
        case "share_link.created":
            return "created a read-only share link for \(name)" + ((m["expiresInDays"].int ?? 0) > 0 ? ", expiring in \(m["expiresInDays"].int!) days" : ", with no expiry")
        case "share_link.revoked": return "revoked a share link for \(name)"
        case "form.created": return "set up a request form on \(name)" + (m["enabled"].bool == true ? "" : " (turned off)")
        case "form.enabled": return "turned on the request form on \(name)"
        case "form.disabled": return "turned off the request form on \(name)"
        case "form.link_rotated": return "replaced the request form link on \(name)"
        case "automation.created": return "created the rule \(q(m["rule"])) on \(name)"
        case "automation.updated": return "edited the rule \(q(m["rule"])) on \(name)"
        case "automation.enabled": return "turned on the rule \(q(m["rule"])) on \(name)"
        case "automation.disabled": return "turned off the rule \(q(m["rule"])) on \(name)"
        case "automation.deleted": return "deleted the rule \(q(m["rule"])) on \(name)"
        case "task.trashed": return "moved \(key)\(name) to Trash" + (m["board"].string.map { " (\($0))" } ?? "")
        case "task.restored": return "restored \(key)\(name) from Trash"
        case "task.deleted_forever": return "deleted \(key)\(name) forever"
        case "api_token.created": return "created the \(m["scope"].string == "write" ? "read and write" : "read-only") API token \(name)"
        case "api_token.revoked": return "revoked the API token \(name)"
        case "webhook.created": return "added a webhook to \(target)"
        case "webhook.updated":
            if m["active"].bool == false { return "paused the webhook to \(target)" }
            if m["active"].bool == true { return "resumed the webhook to \(target)" }
            return "changed the events sent to \(target)"
        case "webhook.deleted": return "deleted the webhook to \(target)"
        case "slack.connected": return "connected Slack" + (r.targetName.map { " (\($0))" } ?? "")
        case "slack.updated": return "changed the Slack settings"
        case "slack.disconnected": return "disconnected Slack"
        case "github.connected": return "connected GitHub"
        case "github.updated": return m["autoComplete"].bool == true ? "turned on completing tasks when pull requests merge" : "turned off completing tasks when pull requests merge"
        case "github.disconnected": return "disconnected GitHub"
        case "plan.changed": return "changed the plan from \(plans[text(m["from"])] ?? text(m["from"])) to \(plans[text(m["to"])] ?? text(m["to"]))"
        default: return r.action
        }
    }

    /// The CSV the web app downloads: When (UTC), Who, What happened, Action, Area, Via.
    static func csv(_ rows: [AuditEntry]) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return WorkspaceCSV.toCsv([["When (UTC)", "Who", "What happened", "Action", "Area", "Via"]] + rows.map {
            [f.string(from: $0.date), $0.actor, $0.sentence, $0.action, $0.areaLabel, $0.sourceLabel]
        })
    }

    /// "audit-log-Taskeni-Team-2026-11-23.csv".
    static func fileName(workspace: String, today: String) -> String {
        ("audit-log-" + (workspace.isEmpty ? "workspace" : workspace) + "-" + today)
            .replacingOccurrences(of: #"[^\w.-]+"#, with: "-", options: .regularExpression) + ".csv"
    }
}
