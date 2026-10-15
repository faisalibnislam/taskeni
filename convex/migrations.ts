import { v } from "convex/values";
import { internalMutation } from "./_generated/server";
import { internal } from "./_generated/api";
import { settledAtOf } from "./lib/settled";

/*
 * One-off data backfills. Run with `npx convex run migrations:<name>` after deploying; each
 * processes a page and schedules the next one, so it's safe on any table size and can rerun.
 */

/** Stores `settledAt` on tasks written before it existed (see convex/lib/settled.ts). */
export const backfillSettledAt = internalMutation({
  args: { cursor: v.optional(v.union(v.string(), v.null())) },
  handler: async (ctx, { cursor }) => {
    const page = await ctx.db.query("tasks").paginate({ cursor: cursor ?? null, numItems: 200 });
    let fixed = 0;
    for (const t of page.page) {
      const settledAt = settledAtOf(t);
      if (t.settledAt !== settledAt) {
        await ctx.db.patch(t._id, { settledAt });
        fixed += 1;
      }
    }
    if (!page.isDone) await ctx.scheduler.runAfter(0, internal.migrations.backfillSettledAt, { cursor: page.continueCursor });
    return { fixed, done: page.isDone };
  },
});

/** Merges duplicate userSecrets rows per person (an old digest bug inserted a second row). */
export const mergeUserSecrets = internalMutation({
  args: { cursor: v.optional(v.union(v.string(), v.null())) },
  handler: async (ctx, { cursor }) => {
    const page = await ctx.db.query("users").paginate({ cursor: cursor ?? null, numItems: 100 });
    let merged = 0;
    for (const u of page.page) {
      const rows = await ctx.db.query("userSecrets").withIndex("by_user", (q) => q.eq("userId", u._id)).take(20);
      if (rows.length < 2) continue;
      const [keep, ...rest] = rows;
      const fields: Record<string, unknown> = {};
      for (const r of rest) {
        for (const [k, val] of Object.entries(r)) {
          if (k.startsWith("_") || k === "userId" || val === undefined) continue;
          if ((keep as Record<string, unknown>)[k] === undefined && fields[k] === undefined) fields[k] = val;
        }
        await ctx.db.delete(r._id);
      }
      if (Object.keys(fields).length) await ctx.db.patch(keep._id, fields);
      merged += rest.length;
    }
    if (!page.isDone) await ctx.scheduler.runAfter(0, internal.migrations.mergeUserSecrets, { cursor: page.continueCursor });
    return { merged, done: page.isDone };
  },
});
