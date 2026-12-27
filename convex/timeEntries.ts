import { ConvexError, v } from "convex/values";
import { internalQuery } from "./_generated/server";
import type { Doc } from "./_generated/dataModel";
import { scopeFor } from "./lib/reads";
import { entriesOf, namer, publicEntry, timeVersion } from "./lib/timeEntries";

/*
 * GET /api/v1/time-entries: the time logged on the boards the key's person can see.
 *
 * Without `since` it reads every task in the workspace, a page of tasks at a time. With `since` (the
 * highest `version` the caller has seen) it reads only tasks whose time changed after that. Each page
 * names its tasks in `tasks`, and holds every entry those tasks have, so a caller can drop entries it
 * still holds for them that are no longer there.
 */

const OVERLAP_MS = 10_000; // a change can commit a moment after a later one, so `since` looks back a little

export const list = internalQuery({
  args: { userId: v.id("users"), tokenWs: v.string(), cursor: v.union(v.string(), v.null()), limit: v.number(), since: v.optional(v.number()) },
  handler: async (ctx, a) => {
    const s = await scopeFor(ctx, a.userId, a.tokenWs);
    // Guests are often clients: they never get the team's hours.
    if (s.role === "guest") throw new ConvexError({ status: 403, message: "Guests can't read time entries." });
    const opts = { numItems: Math.min(200, Math.max(1, Math.floor(a.limit))), cursor: a.cursor, maximumBytesRead: 4_000_000 };
    let docs: (Doc<"tasks"> | null)[];
    let page: { isDone: boolean; continueCursor: string };
    try {
      if (a.since === undefined) {
        const r = await ctx.db.query("tasks").withIndex("by_ws", (q) => q.eq("wsId", s.wsId)).paginate(opts);
        page = r;
        docs = r.page;
      } else {
        const r = await ctx.db.query("taskVersions").withIndex("by_wsId_and_timeN", (q) => q.eq("wsId", s.wsId).gt("timeN", a.since! - OVERLAP_MS)).paginate(opts);
        page = r;
        docs = await Promise.all(r.page.map((x) => ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", x.taskId)).unique()));
      }
    } catch (e) {
      if (a.cursor === null) throw e;
      throw new ConvexError("That cursor isn't valid here. Start again without one.");
    }
    const nameOf = namer(ctx);
    const tasks: { id: string; version: number }[] = [];
    const entries: Awaited<ReturnType<typeof publicEntry>>[] = [];
    for (const t of docs) {
      const board = t && s.boards.get(t.boardId);
      if (!t || !board) continue;
      const logs = t.deletedAt ? new Map() as ReturnType<typeof entriesOf> : entriesOf(t.cid, t.timeLogs);
      if (!logs.size && a.since === undefined) continue;
      const version = await timeVersion(ctx, t);
      tasks.push({ id: t.cid, version });
      for (const [key, log] of logs) entries.push(await publicEntry(nameOf, { key, log, board, version, task: { id: t.cid, key: t.key, title: t.title } }));
    }
    return { entries, tasks, next_cursor: page.isDone ? null : page.continueCursor };
  },
});
