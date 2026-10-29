import { v, ConvexError } from "convex/values";
import { internalMutation, mutation, query } from "./_generated/server";
import type { MutationCtx } from "./_generated/server";
import type { Id } from "./_generated/dataModel";
import { internal } from "./_generated/api";
import { getViewer, requireBoard, requireViewer } from "./lib/viewer";
import { insertNotification } from "./lib/notify";

/*
 * "Remind me" on an Inbox card. The card stays where it is; at the chosen time a reminder for the
 * task lands in the person's inbox (newest, so the card moves to the top) and on their devices.
 * One pending reminder per person per task: setting another replaces it.
 *
 * Read, archived and bookmarked live on the notifications themselves (sync → applyNotification).
 */

const MAX_AHEAD = 366 * 86400e3;

async function taskFor(ctx: MutationCtx, taskId: string, userId: Id<"users">) {
  const task = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", taskId)).unique();
  if (!task || task.deletedAt) throw new ConvexError("That task no longer exists.");
  await requireBoard(ctx, task.boardId, userId);
  return task;
}

/** My pending reminders, soonest first. */
export const reminders = query({
  args: {},
  handler: async (ctx) => {
    const me = await getViewer(ctx);
    if (!me || me.mfaLocked) return [];
    const rows = await ctx.db.query("inboxReminders").withIndex("by_user", (q) => q.eq("userId", me.userId)).take(200);
    return rows.map((r) => ({ id: r._id, taskId: r.taskId, at: r.at }));
  },
});

/** Sets (or replaces) my reminder on a task; also used by the apps (convex/mobile.ts). */
export async function setReminderFor(ctx: MutationCtx, userId: Id<"users">, taskId: string, at: number) {
  const now = Date.now();
  if (!(at > now - 60e3) || at > now + MAX_AHEAD) throw new ConvexError("Pick a time in the next year.");
  const task = await taskFor(ctx, taskId, userId);
  const old = await ctx.db.query("inboxReminders").withIndex("by_user_and_task", (q) => q.eq("userId", userId).eq("taskId", taskId)).unique();
  if (old) {
    if (old.jobId) await ctx.scheduler.cancel(old.jobId);
    await ctx.db.delete(old._id);
  }
  const id = await ctx.db.insert("inboxReminders", { userId, wsId: task.wsId, taskId, at });
  const jobId = await ctx.scheduler.runAt(Math.max(now, at), internal.inbox.fire, { id });
  await ctx.db.patch(id, { jobId });
  return id;
}

export async function clearReminderFor(ctx: MutationCtx, userId: string, id: Id<"inboxReminders">) {
  const r = await ctx.db.get(id);
  if (!r || r.userId !== userId) return;
  if (r.jobId) await ctx.scheduler.cancel(r.jobId);
  await ctx.db.delete(r._id);
}

export const setReminder = mutation({
  args: { taskId: v.string(), at: v.number() },
  handler: async (ctx, a) => {
    const me = await requireViewer(ctx);
    return await setReminderFor(ctx, me.userId, a.taskId, a.at);
  },
});

export const clearReminder = mutation({
  args: { id: v.id("inboxReminders") },
  handler: async (ctx, a) => {
    const me = await requireViewer(ctx);
    await clearReminderFor(ctx, me.userId, a.id);
    return null;
  },
});

/** The reminder's time has come: a notification for the task, if the person can still see it. */
export const fire = internalMutation({
  args: { id: v.id("inboxReminders") },
  handler: async (ctx, a) => {
    const r = await ctx.db.get(a.id);
    if (!r) return null;
    await ctx.db.delete(r._id);
    const task = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", r.taskId)).unique();
    if (!task || task.deletedAt) return null;
    try { await requireBoard(ctx, task.boardId, r.userId as Id<"users">); } catch { return null; }
    await insertNotification(ctx, {
      cid: "n_rem_" + r._id,
      userId: r.userId,
      wsId: task.wsId,
      kind: "reminder",
      taskId: task.cid,
      boardId: task.boardId,
      actorId: null,
      text: "reminded you about",
      at: Date.now(),
      read: false,
    });
    return null;
  },
});
