import { v } from "convex/values";
import { paginationOptsValidator } from "convex/server";
import { internalMutation, query, type QueryCtx } from "./_generated/server";
import { internal } from "./_generated/api";
import type { Doc } from "./_generated/dataModel";
import { requireRole, requireViewer, workspaceByCid } from "./lib/viewer";
import { requireFeature } from "./lib/plan";
import { AUDIT_RETENTION_DAYS } from "./lib/audit";
import { AUDIT_AREAS } from "../src/shared/audit";

/*
 * Settings → Audit log: owners and admins on the Business plan read their workspace's log, newest
 * first, filtered by area or person, and export it as CSV. Rows are written in convex/lib/audit.ts.
 */

const areaArg = v.optional(v.union(...AUDIT_AREAS.map((a) => v.literal(a))));

async function gate(ctx: QueryCtx, wsId: string) {
  const me = await requireViewer(ctx);
  await requireRole(ctx, wsId, me.userId, ["owner", "admin"]);
  requireFeature(await workspaceByCid(ctx, wsId), "auditLog");
}

function scan(ctx: QueryCtx, wsId: string, area: string | undefined, actorId: string | undefined) {
  if (actorId) {
    const id = ctx.db.normalizeId("users", actorId);
    return ctx.db.query("auditLog").withIndex("by_ws_and_actorId_and_at", (q) => q.eq("wsId", wsId).eq("actorId", id)).order("desc");
  }
  if (area) return ctx.db.query("auditLog").withIndex("by_ws_and_area_and_at", (q) => q.eq("wsId", wsId).eq("area", area)).order("desc");
  return ctx.db.query("auditLog").withIndex("by_ws_and_at", (q) => q.eq("wsId", wsId)).order("desc");
}

/** The ids a row mentions (actor, person targets, invited-by, board access changes). */
function peopleIn(r: Doc<"auditLog">): string[] {
  const ids: string[] = [];
  if (r.actorId) ids.push(r.actorId);
  if (r.targetId && (r.action.startsWith("member.") || r.action === "workspace.ownership_transferred")) ids.push(r.targetId);
  const m = (r.meta || {}) as Record<string, unknown>;
  if (typeof m.invitedBy === "string") ids.push(m.invitedBy);
  for (const k of ["added", "removed"]) if (Array.isArray(m[k])) ids.push(...(m[k] as string[]));
  return ids;
}

/** Rows as the app shows them: people named now, so an erased account reads "Deleted user". */
async function present(ctx: QueryCtx, rows: Doc<"auditLog">[]) {
  const names = new Map<string, string>();
  for (const id of new Set(rows.flatMap(peopleIn))) {
    const uid = ctx.db.normalizeId("users", id);
    const u = uid ? await ctx.db.get(uid) : null;
    names.set(id, u ? (u.deleted ? "Deleted user" : u.name || u.email || "Someone") : "Someone");
  }
  return rows.map((r) => {
    const own = peopleIn(r);
    return {
      id: r._id, at: r.at, action: r.action, area: r.area, source: r.source ?? "app",
      actorId: r.actorId ?? null, targetId: r.targetId ?? null, targetName: r.targetName ?? null, meta: r.meta ?? null,
      names: Object.fromEntries(own.map((id) => [id, names.get(id)!])),
    };
  });
}

export const list = query({
  args: { wsId: v.string(), area: areaArg, actorId: v.optional(v.string()), paginationOpts: paginationOptsValidator },
  handler: async (ctx, { wsId, area, actorId, paginationOpts }) => {
    await gate(ctx, wsId);
    const res = await scan(ctx, wsId, area, actorId).paginate(paginationOpts);
    // Filtering by both person and area: the person index narrows, the area is checked per row.
    const page = area && actorId ? res.page.filter((r) => r.area === area) : res.page;
    return { ...res, page: await present(ctx, page) };
  },
});

/** Up to 5,000 of the newest matching rows, for the CSV download. */
export const exportRows = query({
  args: { wsId: v.string(), area: areaArg, actorId: v.optional(v.string()) },
  handler: async (ctx, { wsId, area, actorId }) => {
    await gate(ctx, wsId);
    const rows = await scan(ctx, wsId, area, actorId).take(5000);
    return await present(ctx, area && actorId ? rows.filter((r) => r.area === area) : rows);
  },
});

/** Daily: entries older than the retention period go, oldest first, in batches. */
export const prune = internalMutation({
  args: {},
  handler: async (ctx) => {
    const cutoff = Date.now() - AUDIT_RETENTION_DAYS * 86400e3;
    const rows = await ctx.db.query("auditLog").withIndex("by_at", (q) => q.lt("at", cutoff)).take(2000);
    for (const r of rows) await ctx.db.delete(r._id);
    if (rows.length === 2000) await ctx.scheduler.runAfter(0, internal.audit.prune, {});
    return null;
  },
});

/** Finishes removing a deleted workspace's log (started by dropAuditLog). */
export const dropWorkspace = internalMutation({
  args: { wsId: v.string() },
  handler: async (ctx, { wsId }) => {
    const rows = await ctx.db.query("auditLog").withIndex("by_ws_and_at", (q) => q.eq("wsId", wsId)).take(1000);
    for (const r of rows) await ctx.db.delete(r._id);
    if (rows.length === 1000) await ctx.scheduler.runAfter(0, internal.audit.dropWorkspace, { wsId });
    return null;
  },
});
