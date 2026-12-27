import type { Id } from "../_generated/dataModel";
import type { MutationCtx, QueryCtx } from "../_generated/server";
import { deleteWorkspace, dropStars } from "./service";
import { scheduleSeatSync } from "./billing";
import { dropTokenWebhooks } from "./webhookAccess";
import { purgeAssistant } from "./assistantThreads";

/*
 * Deleting an account, shared by Settings → Your account (convex/account.ts, the person themselves)
 * and the admin panel (convex/admin/users.ts). An owner of a workspace with other people in it
 * has to hand it over first; a workspace where they're the last person goes with them (which
 * also ends its subscription, see deleteWorkspace).
 */

/** Workspaces this person owns that still have other people in them (these block deleting the account). */
export async function ownedSharedWorkspaces(ctx: QueryCtx, userId: Id<"users">) {
  const memberships = await ctx.db.query("members").withIndex("by_user", (q) => q.eq("userId", userId)).take(200);
  const out: { cid: string; name: string }[] = [];
  for (const m of memberships) {
    if (m.role !== "owner") continue;
    const people = await ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", m.wsId)).take(2);
    if (people.length > 1) {
      const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", m.wsId)).unique();
      out.push({ cid: m.wsId, name: ws?.name ?? "a workspace" });
    }
  }
  return out;
}

/** Every session of this person ends: sign-in sessions, their refresh tokens and second-step passes. Returns how many sessions. */
export async function endAllSessions(ctx: MutationCtx, userId: Id<"users">) {
  let n = 0;
  // Every one, not the first 200: the oldest come first, and the live ones are the newest.
  for await (const s of ctx.db.query("authSessions").withIndex("userId", (q) => q.eq("userId", userId))) {
    const tokens = await ctx.db.query("authRefreshTokens").withIndex("sessionId", (q) => q.eq("sessionId", s._id)).take(200);
    for (const t of tokens) await ctx.db.delete(t._id);
    const mfa = await ctx.db.query("sessionMfa").withIndex("by_session", (q) => q.eq("sessionId", s._id)).take(5);
    for (const r of mfa) await ctx.db.delete(r._id);
    await ctx.db.delete(s._id);
    n++;
  }
  return n;
}

/**
 * Removes the account. Call only after checking ownedSharedWorkspaces is empty. The user row
 * stays as "Deleted user" so old comments still have an author.
 */
export async function eraseAccount(ctx: MutationCtx, userId: Id<"users">) {
  const memberships = await ctx.db.query("members").withIndex("by_user", (q) => q.eq("userId", userId)).take(200);
  for (const m of memberships) {
    const people = await ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", m.wsId)).take(2);
    if (people.length === 1) {
      // Last person out: the workspace and everything in it goes too.
      await deleteWorkspace(ctx, m.wsId);
      const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", m.wsId)).unique();
      if (ws) await ctx.db.delete(ws._id);
    } else {
      await ctx.db.delete(m._id);
      if (m.role !== "guest") await scheduleSeatSync(ctx, m.wsId);
      const boards = await ctx.db.query("boards").withIndex("by_ws", (q) => q.eq("wsId", m.wsId)).take(500);
      for (const b of boards) {
        if (b.memberIds.includes(userId)) await ctx.db.patch(b._id, { memberIds: b.memberIds.filter((x) => x !== userId) });
      }
      const tasks = await ctx.db.query("tasks").withIndex("by_ws", (q) => q.eq("wsId", m.wsId)).take(8000);
      for (const t of tasks) {
        if (t.assigneeIds.includes(userId)) await ctx.db.patch(t._id, { assigneeIds: t.assigneeIds.filter((x) => x !== userId) });
      }
    }
  }
  // Keni AI chats and starred boards, in every workspace.
  await purgeAssistant(ctx, { userId });
  await dropStars(ctx, userId);
  const notes = await ctx.db.query("notifications").withIndex("by_user", (q) => q.eq("userId", userId)).take(4000);
  for (const n of notes) await ctx.db.delete(n._id);
  for (const r of await ctx.db.query("inboxReminders").withIndex("by_user", (q) => q.eq("userId", userId)).take(500)) await ctx.db.delete(r._id);
  // API and device tokens, browser push, and Apple push registrations.
  for (const t of await ctx.db.query("apiTokens").withIndex("by_user", (q) => q.eq("userId", userId)).take(200)) {
    await dropTokenWebhooks(ctx, t);
    await ctx.db.delete(t._id);
  }
  for (const p of await ctx.db.query("pushSubscriptions").withIndex("by_user", (q) => q.eq("userId", userId)).take(50)) await ctx.db.delete(p._id);
  for (const d of await ctx.db.query("apnsDevices").withIndex("by_user", (q) => q.eq("userId", userId)).take(50)) await ctx.db.delete(d._id);
  for (const b of await ctx.db.query("syncBatches").withIndex("by_userId_and_batchId", (q) => q.eq("userId", userId)).take(500)) await ctx.db.delete(b._id);
  const secrets = await ctx.db.query("userSecrets").withIndex("by_user", (q) => q.eq("userId", userId)).first();
  if (secrets) await ctx.db.delete(secrets._id);
  for (const p of await ctx.db.query("userPrefs").withIndex("by_user", (q) => q.eq("userId", userId)).take(5)) await ctx.db.delete(p._id);
  // Sign-in records go too.
  const accounts = await ctx.db.query("authAccounts").withIndex("userIdAndProvider", (q) => q.eq("userId", userId)).take(20);
  for (const a of accounts) await ctx.db.delete(a._id);
  await endAllSessions(ctx, userId);
  await ctx.db.replace(userId, { name: "Deleted user", deleted: true, color: "gray" });
}
