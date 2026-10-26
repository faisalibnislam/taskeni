import type { MutationCtx } from "../_generated/server";
import type { Id } from "../_generated/dataModel";
import { internal } from "../_generated/api";
import { AUDIT_ACTIONS, type AuditAction } from "../../src/shared/audit";

/*
 * Workspace audit log writes (Settings → Audit log). Every plan records, so a workspace that moves
 * to Business sees its history; only Business can read it (convex/audit.ts). Rows are append-only
 * and pruned after AUDIT_RETENTION_DAYS.
 */

export const AUDIT_RETENTION_DAYS = 365;

export type AuditEntry = {
  wsId: string;
  /** Who did it; null when Taskeni did (a billing webhook, the operator). */
  actorId: Id<"users"> | null;
  action: AuditAction;
  source?: string;
  targetId?: string | null;
  targetName?: string | null;
  meta?: Record<string, unknown>;
};

export async function audit(ctx: MutationCtx, e: AuditEntry) {
  if (!e.wsId) return;
  await ctx.db.insert("auditLog", {
    wsId: e.wsId,
    at: Date.now(),
    actorId: e.actorId,
    action: e.action,
    area: AUDIT_ACTIONS[e.action],
    source: e.source ?? "app",
    targetId: e.targetId ?? undefined,
    targetName: e.targetName ? e.targetName.slice(0, 200) : undefined,
    meta: e.meta,
  });
}

/** Removes a deleted workspace's log, a batch at a time; a big log finishes in a scheduled job. */
export async function dropAuditLog(ctx: MutationCtx, wsId: string) {
  const rows = await ctx.db.query("auditLog").withIndex("by_ws_and_at", (q) => q.eq("wsId", wsId)).take(1000);
  for (const r of rows) await ctx.db.delete(r._id);
  if (rows.length === 1000) await ctx.scheduler.runAfter(0, internal.audit.dropWorkspace, { wsId });
}
