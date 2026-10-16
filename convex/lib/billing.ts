import { internal } from "../_generated/api";
import type { MutationCtx } from "../_generated/server";
import { PAID_STATUSES } from "./polar";

/*
 * Hooks for code that changes who's in a workspace. Billing follows the members: the Polar
 * subscription's seat count is brought in line shortly after any join, leave or guest↔member
 * change (batched, so inviting five people makes one change, not five).
 */

const SEAT_SYNC_DELAY = 30_000;

/** Call after a non-guest member joins or leaves, or someone moves between guest and member. */
export async function scheduleSeatSync(ctx: MutationCtx, wsId: string) {
  const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", wsId)).unique();
  const b = ws?.billing;
  if (!ws || !b?.subscriptionId || !PAID_STATUSES.has(b.status ?? "")) return;
  if (b.seatSyncAt && b.seatSyncAt > Date.now()) return; // one is already on its way
  const at = Date.now() + SEAT_SYNC_DELAY;
  await ctx.db.patch(ws._id, { billing: { ...b, seatSyncAt: at } });
  await ctx.scheduler.runAt(at, internal.billing.syncSeats, { wsId });
}

/** Call before a workspace is deleted: its subscription ends now, without another charge. */
export async function cancelBillingForDeletedWorkspace(ctx: MutationCtx, wsId: string) {
  const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", wsId)).unique();
  const b = ws?.billing;
  if (!b?.subscriptionId || !PAID_STATUSES.has(b.status ?? "")) return;
  await ctx.scheduler.runAfter(0, internal.billing.revoke, { subscriptionId: b.subscriptionId });
}
