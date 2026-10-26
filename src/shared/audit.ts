/*
 * Workspace audit log: the actions it records and how each one reads. Shared by the server
 * (convex/lib/audit.ts writes rows) and the app (Settings → Audit log, and its CSV export).
 */

export const AUDIT_AREAS = ["members", "workspace", "boards", "tasks", "integrations", "billing"] as const;
export type AuditArea = (typeof AUDIT_AREAS)[number];

export const AUDIT_AREA_LABELS: Record<AuditArea, string> = {
  members: "People and invitations",
  workspace: "Workspace settings",
  boards: "Boards, sharing and rules",
  tasks: "Deleted tasks",
  integrations: "Integrations and API",
  billing: "Plan",
};

export const AUDIT_ACTIONS = {
  "member.joined": "members",
  "member.left": "members",
  "member.removed": "members",
  "member.role_changed": "members",
  "invitation.sent": "members",
  "invitation.resent": "members",
  "invitation.revoked": "members",
  "invitation.deleted": "members",
  "invitation.role_changed": "members",
  "workspace.created": "workspace",
  "workspace.settings_changed": "workspace",
  "workspace.ownership_transferred": "workspace",
  "board.created": "boards",
  "board.deleted": "boards",
  "board.renamed": "boards",
  "board.archived": "boards",
  "board.restored": "boards",
  "board.visibility_changed": "boards",
  "board.access_changed": "boards",
  "share_link.created": "boards",
  "share_link.revoked": "boards",
  "form.created": "boards",
  "form.enabled": "boards",
  "form.disabled": "boards",
  "form.link_rotated": "boards",
  "automation.created": "boards",
  "automation.updated": "boards",
  "automation.enabled": "boards",
  "automation.disabled": "boards",
  "automation.deleted": "boards",
  "task.trashed": "tasks",
  "task.restored": "tasks",
  "task.deleted_forever": "tasks",
  "api_token.created": "integrations",
  "api_token.revoked": "integrations",
  "webhook.created": "integrations",
  "webhook.updated": "integrations",
  "webhook.deleted": "integrations",
  "slack.connected": "integrations",
  "slack.updated": "integrations",
  "slack.disconnected": "integrations",
  "github.connected": "integrations",
  "github.updated": "integrations",
  "github.disconnected": "integrations",
  "plan.changed": "billing",
} as const satisfies Record<string, AuditArea>;

export type AuditAction = keyof typeof AUDIT_ACTIONS;

export const AUDIT_SOURCE_LABELS: Record<string, string> = {
  app: "Taskeni app",
  api: "REST API",
  mcp: "AI assistant (MCP)",
  slack: "Slack",
  github: "GitHub",
  form: "Request form",
  email: "Email",
  billing: "Billing",
  operator: "Taskeni support",
};

export type AuditRow = {
  action: string;
  targetId?: string | null;
  targetName?: string | null;
  meta?: Record<string, unknown> | null;
};

const ROLE: Record<string, string> = { owner: "Owner", admin: "Admin", member: "Member", guest: "Guest" };
const VISIBILITY: Record<string, string> = { workspace: "the whole workspace", private: "only invited people" };
const PLAN: Record<string, string> = { free: "Free", pro: "Pro", business: "Business" };
const FIELD: Record<string, string> = { name: "name", icon: "icon", avatar: "picture", timezone: "time zone", defaultVisibility: "default board visibility" };

const q = (s: unknown) => `“${String(s ?? "")}”`;
const role = (r: unknown) => ROLE[String(r)] || String(r ?? "");
const list = (xs: string[]) => (xs.length <= 1 ? xs.join("") : xs.slice(0, -1).join(", ") + " and " + xs[xs.length - 1]);

/**
 * What happened, as the rest of a sentence that starts with the actor's name: "changed Ava's role
 * from Member to Admin". `person` names a user id (actors and people targets are named at read time).
 */
export function describeAudit(row: AuditRow, person: (id: string | null | undefined) => string): string {
  const m = (row.meta || {}) as Record<string, unknown>;
  const name = row.targetName ? q(row.targetName) : "";
  const who = person(row.targetId);
  switch (row.action as AuditAction) {
    case "member.joined": return `joined the workspace as ${role(m.role)}` + (m.invitedBy ? ` (invited by ${person(m.invitedBy as string)})` : "");
    case "member.left": return "left the workspace";
    case "member.removed": return `removed ${who} from the workspace`;
    case "member.role_changed": return `changed ${who}’s role from ${role(m.from)} to ${role(m.to)}`;
    case "invitation.sent": return `invited ${row.targetName} as ${role(m.role)}` + (m.board ? ` to ${q(m.board)}` : "");
    case "invitation.resent": return `resent the invitation to ${row.targetName}`;
    case "invitation.revoked": return `revoked the invitation to ${row.targetName}`;
    case "invitation.deleted": return `deleted the invitation to ${row.targetName}`;
    case "invitation.role_changed": return `changed the invitation to ${row.targetName} from ${role(m.from)} to ${role(m.to)}`;
    case "workspace.created": return `created the workspace ${name}`;
    case "workspace.settings_changed": {
      const changes = (m.changes as { field: string; from?: unknown; to?: unknown }[] | undefined) || [];
      const parts = changes.map((c) =>
        c.field === "name" ? `renamed the workspace from ${q(c.from)} to ${q(c.to)}`
          : c.field === "defaultVisibility" ? `set new boards to be visible to ${VISIBILITY[String(c.to)] || c.to}`
            : c.field === "timezone" ? `changed the time zone from ${c.from} to ${c.to}`
              : `changed the workspace ${FIELD[c.field] || c.field}`);
      return parts.length ? list(parts) : "changed workspace settings";
    }
    case "workspace.ownership_transferred": return `transferred ownership of the workspace to ${who}`;
    case "board.created": return `created the board ${name}`;
    case "board.deleted": return `deleted the board ${name}` + (typeof m.tasks === "number" && m.tasks ? ` and its ${m.tasks} ${m.tasks === 1 ? "task" : "tasks"}` : "");
    case "board.renamed": return `renamed the board ${q(m.from)} to ${q(m.to)}`;
    case "board.archived": return `archived the board ${name}`;
    case "board.restored": return `restored the board ${name} from the archive`;
    case "board.visibility_changed": return `made the board ${name} visible to ${VISIBILITY[String(m.to)] || m.to}`;
    case "board.access_changed": {
      const added = ((m.added as string[]) || []).map(person);
      const removed = ((m.removed as string[]) || []).map(person);
      const parts = [added.length ? `gave ${list(added)} access to` : "", removed.length ? `removed ${list(removed)} from` : ""].filter(Boolean);
      return `${parts.join(" and ")} the private board ${name}`;
    }
    case "share_link.created": return `created a read-only share link for ${name}` + (m.expiresInDays ? `, expiring in ${m.expiresInDays} days` : ", with no expiry");
    case "share_link.revoked": return `revoked a share link for ${name}`;
    case "form.created": return `set up a request form on ${name}` + (m.enabled ? "" : " (turned off)");
    case "form.enabled": return `turned on the request form on ${name}`;
    case "form.disabled": return `turned off the request form on ${name}`;
    case "form.link_rotated": return `replaced the request form link on ${name}`;
    case "automation.created": return `created the rule ${q(m.rule)} on ${name}`;
    case "automation.updated": return `edited the rule ${q(m.rule)} on ${name}`;
    case "automation.enabled": return `turned on the rule ${q(m.rule)} on ${name}`;
    case "automation.disabled": return `turned off the rule ${q(m.rule)} on ${name}`;
    case "automation.deleted": return `deleted the rule ${q(m.rule)} on ${name}`;
    case "task.trashed": return `moved ${m.key ? m.key + " " : ""}${name} to Trash` + (m.board ? ` (${m.board})` : "");
    case "task.restored": return `restored ${m.key ? m.key + " " : ""}${name} from Trash`;
    case "task.deleted_forever": return `deleted ${m.key ? m.key + " " : ""}${name} forever`;
    case "api_token.created": return `created the ${m.scope === "write" ? "read and write" : "read-only"} API token ${name}`;
    case "api_token.revoked": return `revoked the API token ${name}`;
    case "webhook.created": return `added a webhook to ${row.targetName}`;
    case "webhook.updated": return m.active === false ? `paused the webhook to ${row.targetName}` : m.active === true ? `resumed the webhook to ${row.targetName}` : `changed the events sent to ${row.targetName}`;
    case "webhook.deleted": return `deleted the webhook to ${row.targetName}`;
    case "slack.connected": return "connected Slack" + (row.targetName ? ` (${row.targetName})` : "");
    case "slack.updated": return "changed the Slack settings";
    case "slack.disconnected": return "disconnected Slack";
    case "github.connected": return "connected GitHub";
    case "github.updated": return m.autoComplete ? "turned on completing tasks when pull requests merge" : "turned off completing tasks when pull requests merge";
    case "github.disconnected": return "disconnected GitHub";
    case "plan.changed": return `changed the plan from ${PLAN[String(m.from)] || m.from} to ${PLAN[String(m.to)] || m.to}`;
    default: return row.action;
  }
}
