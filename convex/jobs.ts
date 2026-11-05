import { v } from "convex/values";
import { internalMutation } from "./_generated/server";
import { internal } from "./_generated/api";
import { materializeSeries } from "./lib/scheduler";
import { uid } from "../src/shared/core";
import { insertNotification } from "./lib/notify";
import { requireBoard } from "./lib/viewer";
import type { Id } from "./_generated/dataModel";

/** Daily: top up every active recurring series to the look-ahead window. */
export const runSchedules = internalMutation({
  args: { cursor: v.optional(v.union(v.string(), v.null())) },
  handler: async (ctx, { cursor }) => {
    const page = await ctx.db.query("series").paginate({ numItems: 50, cursor: cursor ?? null });
    for (const s of page.page) await materializeSeries(ctx, s.cid);
    if (!page.isDone) await ctx.scheduler.runAfter(0, internal.jobs.runSchedules, { cursor: page.continueCursor });
    return null;
  },
});

/**
 * Fires one task reminder. Scheduled for the reminder's moment whenever a task's reminder,
 * due date, or due time changes; `tag` ("YYYY-MM-DD:days") makes stale jobs no-ops.
 */
export const fireReminder = internalMutation({
  args: { taskCid: v.string(), tag: v.string() },
  handler: async (ctx, { taskCid, tag }) => {
    const t = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", taskCid)).unique();
    if (!t || t.done || t.archived || !t.dueDate) return null;
    if (t.remindedFor === tag) return null;
    if (`${t.dueDate}:${t.reminder}` !== tag) return null;
    await ctx.db.patch(t._id, { remindedFor: tag });
    const who = Array.from(new Set(t.assigneeIds.length ? t.assigneeIds : t.followers));
    const d = Number(t.reminder);
    const text = d === 0 ? "is due today" : "is due " + (d === 1 ? "tomorrow" : "in " + d + " days");
    const now = Date.now();
    for (const userId of who) {
      const user = await ctx.db.get(userId as never);
      const pref = (user as { prefs?: { notify?: { deadlines?: boolean } } } | null)?.prefs?.notify;
      if (pref && pref.deadlines === false) continue;
      await insertNotification(ctx, {
        cid: uid("n"), userId, wsId: t.wsId, kind: "deadline", taskId: t.cid, boardId: t.boardId,
        actorId: null, text, at: now, read: false,
      });
    }
    return null;
  },
});

/**
 * A snoozed task's date has come (src/shared/snooze.ts): the snooze is cleared, so the task is
 * back in every view, and its assignees and whoever snoozed it get an Inbox note. `tag` is the
 * date the job was scheduled for; a snooze changed or cleared since makes it a no-op.
 */
export const wakeSnoozed = internalMutation({
  args: { taskCid: v.string(), tag: v.string() },
  handler: async (ctx, { taskCid, tag }) => {
    const t = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", taskCid)).unique();
    if (!t || t.snoozedUntil !== tag) return null;
    await ctx.db.patch(t._id, { snoozedUntil: null, snoozedBy: null });
    if (t.done || t.archived || t.deletedAt) return null;
    const who = new Set([...t.assigneeIds, ...(t.snoozedBy ? [t.snoozedBy] : [])]);
    const now = Date.now();
    for (const userId of who) {
      // Only people who can still see the board.
      try { await requireBoard(ctx, t.boardId, userId as Id<"users">); } catch { continue; }
      await insertNotification(ctx, {
        cid: uid("n"), userId, wsId: t.wsId, kind: "snooze", taskId: t.cid, boardId: t.boardId,
        actorId: null, text: "is back from snooze", at: now, read: false,
      });
    }
    return null;
  },
});
