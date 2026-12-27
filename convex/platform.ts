import { ConvexError, v } from "convex/values";
import { httpAction, internalMutation, internalQuery, mutation, query } from "./_generated/server";
import type { MutationCtx } from "./_generated/server";
import { internal } from "./_generated/api";
import type { Doc, Id } from "./_generated/dataModel";
import { requireViewer, roleIn, workspaceByCid } from "./lib/viewer";
import { randomToken, sha256Hex } from "./lib/random";
import { scopeFor, searchTasks, taskSummary } from "./lib/reads";
import { appUrl } from "./lib/email";
import { dropTaskEmbeddings, requeueTask } from "./lib/embed";
import { audit } from "./lib/audit";
import { deletePlacements, placementsOfTask } from "./lib/placements";
import { dropVotes } from "./lib/votes";
import { storageIdsIn, uploadOf } from "./lib/uploads";
import { dropVersion, timeChanges } from "./lib/timeEntries";
import { dispatchEvents } from "./lib/outbox";
import { publicSiteUrl } from "./lib/site";
import { buildCalendar, type CalendarEvent } from "../src/shared/ical";
import { addDays, canSeeBoardWith, todayInZone, type Role } from "../src/shared/core";

/* ───────── calendar subscription feed (iCal) ───────── */

const siteUrl = publicSiteUrl;

export const icalStatus = query({
  args: {},
  handler: async (ctx) => {
    const me = await requireViewer(ctx);
    const row = await ctx.db.query("userSecrets").withIndex("by_user", (q) => q.eq("userId", me.userId)).first();
    return { enabled: !!row?.icalTokenHash };
  },
});

/** Creates (or replaces) my secret feed URL. The URL is shown once; only its hash is stored. */
export const createIcalFeed = mutation({
  args: {},
  handler: async (ctx) => {
    const me = await requireViewer(ctx);
    const token = randomToken() + randomToken();
    const hash = await sha256Hex(token);
    const row = await ctx.db.query("userSecrets").withIndex("by_user", (q) => q.eq("userId", me.userId)).first();
    if (row) await ctx.db.patch(row._id, { icalTokenHash: hash });
    else await ctx.db.insert("userSecrets", { userId: me.userId, icalTokenHash: hash });
    return { url: `${siteUrl()}/ical/${token}.ics` };
  },
});

export const revokeIcalFeed = mutation({
  args: {},
  handler: async (ctx) => {
    const me = await requireViewer(ctx);
    const row = await ctx.db.query("userSecrets").withIndex("by_user", (q) => q.eq("userId", me.userId)).first();
    if (row) await ctx.db.patch(row._id, { icalTokenHash: undefined });
    return null;
  },
});

export const icalEvents = internalQuery({
  args: { hash: v.string(), board: v.optional(v.string()), now: v.number() },
  handler: async (ctx, { hash, board, now }) => {
    const row = await ctx.db.query("userSecrets").withIndex("by_ical", (q) => q.eq("icalTokenHash", hash)).first();
    if (!row) return null;
    const user = await ctx.db.get(row.userId);
    if (!user || user.deleted) return null;
    const events: CalendarEvent[] = [];
    const memberships = await ctx.db.query("members").withIndex("by_user", (q) => q.eq("userId", user._id)).take(50);
    for (const m of memberships) {
      const ws = await workspaceByCid(ctx, m.wsId);
      const boards = new Map((await ctx.db.query("boards").withIndex("by_ws", (q) => q.eq("wsId", m.wsId)).take(500))
        .filter((b) => !b.archived && canSeeBoardWith(b, m.role as Role, user._id) && (!board || b.cid === board))
        .map((b) => [b.cid, b]));
      // Assigned to me, due from 60 days ago onwards (open or done, so calendars show completed work too).
      const from = addDays(todayInZone(ws?.timezone, now), -60);
      const tasks = await ctx.db.query("tasks").withIndex("by_ws", (q) => q.eq("wsId", m.wsId)).take(8000);
      for (const t of tasks) {
        if (!t.dueDate || t.dueDate < from || t.deletedAt || t.archived || !t.assigneeIds.includes(user._id)) continue;
        const b = boards.get(t.boardId);
        if (!b) continue;
        events.push({
          uid: `${t.cid}@taskeni.app`,
          title: `${t.key} ${t.title}`,
          description: `${b.name}${t.description ? "\n\n" + t.description.slice(0, 2000) : ""}`,
          url: appUrl(`/b/${t.boardId}/t/${t.cid}`),
          date: t.dueDate,
          time: t.dueTime ?? undefined,
          timeZone: ws?.timezone ?? undefined,
          durationMinutes: typeof t.estimate === "number" && t.estimate > 0 ? Math.min(480, t.estimate) : 30,
          done: t.done,
          updatedAt: t.updatedAt,
        });
      }
    }
    return { name: `Taskeni — ${user.name || "my tasks"}`, events };
  },
});

export const icalFeed = httpAction(async (ctx, req) => {
  const url = new URL(req.url);
  const m = /^\/ical\/([A-Za-z0-9_-]{20,})\.ics$/.exec(url.pathname);
  if (!m) return new Response("Not found", { status: 404 });
  const data = await ctx.runQuery(internal.platform.icalEvents, { hash: await sha256Hex(m[1]), board: url.searchParams.get("board") ?? undefined, now: Date.now() });
  if (!data) return new Response("Not found", { status: 404 });
  return new Response(buildCalendar({ name: data.name, events: data.events, now: Date.now() }), {
    headers: { "Content-Type": "text/calendar; charset=utf-8", "Cache-Control": "private, max-age=300", "Content-Disposition": 'inline; filename="taskeni.ics"' },
  });
});

/* ───────── Trash (soft-deleted tasks, kept 30 days) ───────── */

const TRASH_DAYS = 30;

export const trash = query({
  args: { wsId: v.string() },
  handler: async (ctx, { wsId }) => {
    const me = await requireViewer(ctx);
    const s = await scopeFor(ctx, me.userId, wsId);
    const rows = await ctx.db.query("tasks").withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(8000);
    // A subtask names its parent (even one that's in Trash too) instead of its key, like the app does.
    const titleOf = new Map(rows.map((t) => [t.cid, t.title]));
    const out = [];
    for (const t of rows) {
      if (!t.deletedAt || !s.boards.has(t.boardId)) continue;
      const by = t.deletedBy ? await ctx.db.get(t.deletedBy as Id<"users">) : null;
      const parentTitle = t.parentId ? titleOf.get(t.parentId) : undefined;
      out.push({ id: t.cid, key: t.key, title: t.title, parentId: parentTitle !== undefined ? t.parentId! : null, parentTitle: parentTitle ?? null, board: s.boards.get(t.boardId)!.name, deletedAt: t.deletedAt, deletedBy: by?.name ?? "", purgeAt: t.deletedAt + TRASH_DAYS * 86400e3, files: t.attachments.length });
    }
    return out.sort((a, b) => b.deletedAt - a.deletedAt).slice(0, 300);
  },
});

export const restore = mutation({
  args: { taskId: v.string() },
  handler: async (ctx, { taskId }) => {
    const me = await requireViewer(ctx);
    const t = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", taskId)).unique();
    if (!t || !t.deletedAt) return null;
    const s = await scopeFor(ctx, me.userId, t.wsId);
    if (!s.boards.has(t.boardId)) throw new ConvexError("You don't have access to this board.");
    // If its list was deleted meanwhile, it comes back to the board's first list.
    const list = await ctx.db.query("lists").withIndex("by_cid", (q) => q.eq("cid", t.listId)).unique();
    const board = s.boards.get(t.boardId)!;
    await ctx.db.patch(t._id, { deletedAt: null, deletedBy: null, ...(list ? {} : { listId: board.listOrder[0] ?? t.listId, listEnteredAt: Date.now() }) });
    await ctx.db.insert("activity", { cid: "a_" + randomToken().slice(0, 12), wsId: t.wsId, boardId: t.boardId, taskId: t.cid, userId: me.userId, text: "restored this from Trash", at: Date.now() });
    await audit(ctx, { wsId: t.wsId, actorId: me.userId, action: "task.restored", targetId: t.cid, targetName: t.title, meta: { key: t.key, board: board.name } });
    await requeueTask(ctx, t.wsId, t.cid);
    const changes = await timeChanges(ctx, t.wsId, t, null, { logs: t.timeLogs, board });
    if (changes.length) await dispatchEvents(ctx, [{ type: "time.changed", wsId: t.wsId, boardId: t.boardId, taskId: t.cid, actorId: me.userId, at: Date.now(), data: { changes } }]);
    return null;
  },
});

async function purgeTask(ctx: MutationCtx, t: Doc<"tasks">) {
  for (const table of ["comments", "activity"] as const) {
    const rows = await ctx.db.query(table).withIndex("by_task", (q) => q.eq("taskId", t.cid)).take(4000);
    for (const r of rows) await ctx.db.delete(r._id);
  }
  const notes = await ctx.db.query("notifications").withIndex("by_task", (q) => q.eq("taskId", t.cid)).take(4000);
  for (const n of notes) await ctx.db.delete(n._id);
  for (const a of t.attachments) if (a.storageId) await ctx.db.insert("storageGc", { storageId: a.storageId, wsId: t.wsId, at: Date.now() - TRASH_DAYS * 86400e3 });
  await dropVotes(ctx, { by: "task", id: t.cid });
  await dropTaskEmbeddings(ctx, t.cid);
  // The other boards it showed on (placements) let go of it with it.
  await deletePlacements(ctx, await placementsOfTask(ctx, t.cid));
  await dropVersion(ctx, t.cid);
  await ctx.db.delete(t._id);
}

export const deleteForever = mutation({
  args: { taskId: v.string() },
  handler: async (ctx, { taskId }) => {
    const me = await requireViewer(ctx);
    const t = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", taskId)).unique();
    if (!t || !t.deletedAt) return null;
    const role = await roleIn(ctx, t.wsId, me.userId);
    if (role !== "owner" && role !== "admin" && t.deletedBy !== me.userId) throw new ConvexError("Only an owner, an admin, or the person who deleted it can delete it forever.");
    await purgeTask(ctx, t);
    await audit(ctx, { wsId: t.wsId, actorId: me.userId, action: "task.deleted_forever", targetId: t.cid, targetName: t.title, meta: { key: t.key } });
    return null;
  },
});

const GC_SCAN = 8000;

/**
 * Every file a workspace still points at: task attachments (Trash included), plus board templates
 * and recurring schedules, which keep attachments of their own. Null when the workspace has more
 * tasks than one scan can read: then nothing is deleted (a file kept too long beats a lost one).
 */
async function filesInUse(ctx: MutationCtx, wsId: string): Promise<Set<string> | null> {
  const tasks = await ctx.db.query("tasks").withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(GC_SCAN + 1);
  if (tasks.length > GC_SCAN) return null;
  const ids = new Set<string>();
  for (const t of tasks) for (const a of t.attachments) if (a.storageId) ids.add(a.storageId);
  for (const b of await ctx.db.query("boards").withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(1000)) storageIdsIn(b.templates, ids);
  for (const s of await ctx.db.query("series").withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(4000)) storageIdsIn(s.template, ids);
  return ids;
}

/** Daily: tasks in Trash for 30 days are purged; then files no task references leave storage. */
export const purge = internalMutation({
  args: {},
  handler: async (ctx) => {
    const cutoff = Date.now() - TRASH_DAYS * 86400e3;
    const old = await ctx.db.query("tasks").withIndex("by_deleted", (q) => q.gt("deletedAt", 0).lt("deletedAt", cutoff)).take(200);
    for (const t of old) await purgeTask(ctx, t);
    // Files dropped from tasks: deleted once they've waited out the Trash window and nothing points at them.
    const candidates = await ctx.db.query("storageGc").withIndex("by_at", (q) => q.lt("at", cutoff)).take(200);
    const referenced = new Map<string, Set<string> | null>();
    for (const c of candidates) {
      if (!referenced.has(c.wsId)) referenced.set(c.wsId, await filesInUse(ctx, c.wsId));
      // A file is only ever attached within its own workspace (lib/uploads.ts), so that's where to look.
      const inUse = referenced.get(c.wsId)!;
      if (inUse && !inUse.has(c.storageId)) {
        if (await ctx.db.system.get("_storage", c.storageId)) await ctx.storage.delete(c.storageId);
        const up = await uploadOf(ctx, c.storageId);
        if (up) await ctx.db.delete(up._id);
      }
      await ctx.db.delete(c._id);
    }
    if (old.length === 200 || candidates.length === 200) await ctx.scheduler.runAfter(0, internal.platform.purge, {});
    return null;
  },
});

/* ───────── server full-text search (tasks and comments) ───────── */

export const search = query({
  args: { wsId: v.string(), q: v.string() },
  handler: async (ctx, { wsId, q }) => {
    const me = await requireViewer(ctx);
    const s = await scopeFor(ctx, me.userId, wsId);
    const hits = await searchTasks(ctx, s, q, 30);
    return await Promise.all(hits.map(async (h) => ({ ...(await taskSummary(ctx, s, h.task)), match: h.match, snippet: h.snippet, commentId: h.commentId ?? null })));
  },
});

/** Which workspace a board belongs to, so links to another workspace's task can switch to it. */
export const locateBoard = query({
  args: { boardId: v.string() },
  handler: async (ctx, { boardId }) => {
    const me = await requireViewer(ctx);
    const b = await ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", boardId)).unique();
    if (!b) return null;
    const role = await roleIn(ctx, b.wsId, me.userId);
    return role && canSeeBoardWith(b, role, me.userId) ? { wsId: b.wsId } : null;
  },
});
