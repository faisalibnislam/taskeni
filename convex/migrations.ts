import { v } from "convex/values";
import { internalMutation } from "./_generated/server";
import { internal } from "./_generated/api";
import { settledAtOf } from "./lib/settled";
import { pickBoardColor } from "../src/shared/boardColors";
import { canSeeBoardWith } from "../src/shared/core";
import { recordUpload, uploadOf } from "./lib/uploads";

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

/**
 * Gives every board without a tile colour one (src/shared/boardColors.ts), keeping its icon.
 * Works a workspace at a time so colours don't repeat within a workspace until all 20 are used;
 * boards are coloured oldest first. Boards that already have a colour are left alone, so it can rerun.
 *   npx convex run migrations:backfillBoardColors
 */
export const backfillBoardColors = internalMutation({
  args: { cursor: v.optional(v.union(v.string(), v.null())) },
  handler: async (ctx, { cursor }) => {
    const page = await ctx.db.query("workspaces").paginate({ cursor: cursor ?? null, numItems: 25 });
    let colored = 0;
    for (const ws of page.page) {
      const boards = await ctx.db.query("boards").withIndex("by_ws", (q) => q.eq("wsId", ws.cid)).take(2000);
      const done = boards.filter((b) => b.color);
      for (const b of boards) {
        if (b.color) continue;
        const color = pickBoardColor(done);
        await ctx.db.patch(b._id, { color });
        done.push({ ...b, color });
        colored += 1;
      }
    }
    if (!page.isDone) await ctx.scheduler.runAfter(0, internal.migrations.backfillBoardColors, { cursor: page.continueCursor });
    return { colored, done: page.isDone };
  },
});

/**
 * Stars became personal (boardStars). A board that was starred for the whole workspace becomes
 * starred for every member who can see it, once; then the old flag is cleared from every board
 * (starred or not), so a rerun finds nothing to do and never re-stars a board someone unstarred.
 *   npx convex run migrations:migrateBoardStars
 */
export const migrateBoardStars = internalMutation({
  args: { cursor: v.optional(v.union(v.string(), v.null())) },
  handler: async (ctx, { cursor }) => {
    const page = await ctx.db.query("boards").paginate({ cursor: cursor ?? null, numItems: 50 });
    let starred = 0;
    let cleared = 0;
    for (const b of page.page) {
      if (b.starred === undefined) continue;
      if (b.starred) {
        const people = await ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", b.wsId)).take(2000);
        for (const m of people) {
          if (!canSeeBoardWith(b, m.role, m.userId)) continue;
          const has = await ctx.db.query("boardStars").withIndex("by_user_and_board", (q) => q.eq("userId", m.userId).eq("boardId", b.cid)).unique();
          if (has) continue;
          await ctx.db.insert("boardStars", { wsId: b.wsId, userId: m.userId, boardId: b.cid, order: b.createdAt ?? b._creationTime });
          starred += 1;
        }
      }
      await ctx.db.patch(b._id, { starred: undefined });
      cleared += 1;
    }
    if (!page.isDone) await ctx.scheduler.runAfter(0, internal.migrations.migrateBoardStars, { cursor: page.continueCursor });
    return { starred, cleared, done: page.isDone };
  },
});

/**
 * Records which workspace owns each file already attached to a task (convex/lib/uploads.ts), so
 * copies of older files (duplicate, templates, copy to a board) keep working. Run once after the
 * deploy that adds `uploads`. A file found in two workspaces stays with the first one seen.
 */
export const backfillUploads = internalMutation({
  args: { cursor: v.optional(v.union(v.string(), v.null())) },
  handler: async (ctx, { cursor }) => {
    const page = await ctx.db.query("tasks").paginate({ cursor: cursor ?? null, numItems: 200 });
    let recorded = 0;
    for (const t of page.page) {
      for (const a of t.attachments) {
        if (!a.storageId || (await uploadOf(ctx, a.storageId))) continue;
        await recordUpload(ctx, a.storageId, t.wsId, a.uploaderId);
        recorded += 1;
      }
    }
    if (!page.isDone) await ctx.scheduler.runAfter(0, internal.migrations.backfillUploads, { cursor: page.continueCursor });
    return { recorded, done: page.isDone };
  },
});
