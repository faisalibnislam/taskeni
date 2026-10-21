import type { MutationCtx } from "../_generated/server";
import type { Id } from "../_generated/dataModel";
import { internal } from "../_generated/api";

/*
 * Keni AI chats are private to one person in one workspace. When that person leaves the
 * workspace (or is removed), the workspace is deleted, or their account is deleted, their chats
 * go too: one batch now, the rest in scheduled follow-ups (convex/assistant.ts `purge`).
 */

const BATCH = 400;

export type PurgeScope = { userId?: Id<"users">; wsId?: string };

/** Deletes one batch of chats in scope. Returns true when more are left. */
export async function purgeBatch(ctx: MutationCtx, by: PurgeScope): Promise<boolean> {
  const { userId, wsId } = by;
  if (!userId && !wsId) return false;
  const messages = wsId
    ? await ctx.db.query("assistantMessages").withIndex("by_ws_and_user", (q) => (userId ? q.eq("wsId", wsId).eq("userId", userId) : q.eq("wsId", wsId))).take(BATCH)
    : await ctx.db.query("assistantMessages").withIndex("by_user", (q) => q.eq("userId", userId!)).take(BATCH);
  for (const m of messages) await ctx.db.delete(m._id);
  const threads = wsId
    ? await ctx.db.query("assistantThreads").withIndex("by_ws_and_user_and_updatedAt", (q) => (userId ? q.eq("wsId", wsId).eq("userId", userId) : q.eq("wsId", wsId))).take(100)
    : await ctx.db.query("assistantThreads").withIndex("by_user", (q) => q.eq("userId", userId!)).take(100);
  // Threads go once their messages are gone, so a half-done purge never leaves orphans behind.
  if (messages.length < BATCH) for (const t of threads) await ctx.db.delete(t._id);
  return messages.length === BATCH || threads.length === 100;
}

/** Removes the chats in scope: a batch now, the rest scheduled. */
export async function purgeAssistant(ctx: MutationCtx, by: PurgeScope) {
  if (await purgeBatch(ctx, by)) await ctx.scheduler.runAfter(0, internal.assistant.purge, by);
}
