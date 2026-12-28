import type { MutationCtx, QueryCtx } from "../_generated/server";
import type { Id } from "../_generated/dataModel";
import { components } from "../_generated/api";

/*
 * Access a person gave another service with "Connect, Allow" (convex/connectApps.ts). It lives in the
 * @convex-dev/mcp component as a grant, whose scopes hold the one workspace it is for.
 */

/** What the Allow page says each scope lets the service do. */
export const API_SCOPES = {
  "tasks:read": "Read what you can see in this workspace: boards, tasks, comments, files' names, logged time and the team view",
  "tasks:write": "Create boards and tasks, change tasks and post comments as you, and set up webhooks if you're an owner or admin",
};

const PREFIX = "workspace:";
export const workspaceScope = (wsId: string) => PREFIX + wsId;

/** The workspace and access in a grant's scopes; null for anything that isn't API access to one workspace. */
export function grantAccess(scopes: string[]): { wsId: string; scope: "read" | "write" } | null {
  const ws = scopes.filter((s) => s.startsWith(PREFIX));
  if (ws.length !== 1 || !scopes.includes("tasks:read")) return null;
  return { wsId: ws[0].slice(PREFIX.length), scope: scopes.includes("tasks:write") ? "write" : "read" };
}

/** A person's live connection by id, or null once it was removed (here, by the service, or with their access). */
export async function liveGrant(ctx: QueryCtx | MutationCtx, userId: Id<"users">, grantId: string) {
  const g = (await ctx.runQuery(components.mcp.grants.list, { userId })).find((x) => x._id === grantId);
  const access = g && grantAccess(g.scopes);
  return g && access ? { name: g.name, ...access } : null;
}
