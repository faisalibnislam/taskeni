import type { QueryCtx } from "../_generated/server";
import type { Doc, Id } from "../_generated/dataModel";
import { canSeeBoardWith } from "../../src/shared/core";
import { roleIn } from "./viewer";
import { prefsOf } from "./notify";

/*
 * What the Inbox shows, the same rule as the web's myNotifications (InboxPage.jsx): my notifications
 * in the workspace, of kinds I haven't turned off, on tasks I can still see (not archived) that the
 * web app holds (open, or finished in the last 60 days: AppRoot's cutoff), plus the Team alerts and
 * system notes that have no task. The unread count on the apps' badges, Home and pushes is these
 * rows that are unread and not archived, so it always matches what the Inbox lists.
 */

const OFF_KEY: Record<string, string> = { assigned: "assigned", mention: "mentions", comment: "comments", deadline: "deadlines" };

export type InboxRow = { n: Doc<"notifications">; task: Doc<"tasks"> | null };

const HELD = 60 * 86400e3;

/**
 * Decides whether a notification shows in my Inbox (the rule above), looking each task up once.
 * `boards`: the boards I can see in the workspace (by id).
 */
async function inboxFilter(ctx: QueryCtx, userId: string, wsId: string, boards: Map<string, Doc<"boards">>) {
  const cutoff = Date.now() - HELD;
  const user = await ctx.db.get(userId as Id<"users">);
  const notify = (await prefsOf(ctx, user)).notify ?? {};
  const tasks = new Map<string, Doc<"tasks"> | null>();
  return async (n: Doc<"notifications">): Promise<InboxRow | null> => {
    if (n.wsId && n.wsId !== wsId) return null;
    const key = OFF_KEY[n.kind];
    if (key && notify[key] === false) return null;
    if (!n.taskId) return n.kind === "system" || n.kind === "team" ? { n, task: null } : null;
    if (!tasks.has(n.taskId)) tasks.set(n.taskId, await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", n.taskId!)).unique());
    const t = tasks.get(n.taskId);
    if (!t || t.deletedAt || t.archived || !boards.has(t.boardId)) return null;
    if (t.settledAt !== undefined && t.settledAt < cutoff) return null; // finished long ago: not in the web app either
    return { n, task: t };
  };
}

/** The Inbox's newest rows, from my newest `take` notifications. */
export async function inboxRows(ctx: QueryCtx, userId: string, wsId: string, boards: Map<string, Doc<"boards">>, take = 600): Promise<InboxRow[]> {
  const keep = await inboxFilter(ctx, userId, wsId, boards);
  const rows = await ctx.db.query("notifications").withIndex("by_user", (q) => q.eq("userId", userId)).order("desc").take(take);
  const out: InboxRow[] = [];
  for (const n of rows) {
    const r = await keep(n);
    if (r) out.push(r);
  }
  return out;
}

/** How many of my notifications one page may read before it returns short (with a cursor). */
const PAGE_READ_BUDGET = 1000;

/**
 * A page of the Inbox, newest first: up to `size` rows created before `before` (the last page's
 * `next`; undefined for the newest). It reads the index from the cursor down and stops as soon as
 * the page is full, so a page costs about its own rows, not the whole Inbox. `next` is the cursor for
 * the page after, or null at the end. A page can come back short, with a cursor, when most rows in a
 * stretch are hidden (another workspace, a muted kind, a task gone).
 */
export async function inboxPage(
  ctx: QueryCtx, userId: string, wsId: string, boards: Map<string, Doc<"boards">>, size: number, before?: number,
): Promise<{ rows: InboxRow[]; next: number | null }> {
  const keep = await inboxFilter(ctx, userId, wsId, boards);
  const q = ctx.db.query("notifications")
    .withIndex("by_user", (q) => (before === undefined ? q.eq("userId", userId) : q.eq("userId", userId).lt("_creationTime", before)))
    .order("desc");
  const rows: InboxRow[] = [];
  let read = 0;
  let last: number | null = null;
  for await (const n of q) {
    read++;
    last = n._creationTime;
    const r = await keep(n);
    if (r) rows.push(r);
    if (rows.length >= size || read >= PAGE_READ_BUDGET) return { rows, next: last };
  }
  return { rows, next: null };
}

/** How many unread notifications my Inbox shows (unread and not archived), read from the unread rows only. */
export async function inboxUnreadCount(ctx: QueryCtx, userId: string, wsId: string, boards: Map<string, Doc<"boards">>): Promise<number> {
  return (await inboxUnreadRows(ctx, userId, wsId, boards)).length;
}

/** My unread Inbox rows, newest first (at most the newest 600 unread notifications). */
export async function inboxUnreadRows(ctx: QueryCtx, userId: string, wsId: string, boards: Map<string, Doc<"boards">>): Promise<InboxRow[]> {
  const keep = await inboxFilter(ctx, userId, wsId, boards);
  const rows = await ctx.db.query("notifications")
    .withIndex("by_user_and_read", (q) => q.eq("userId", userId).eq("read", false))
    .order("desc")
    .take(600);
  const out: InboxRow[] = [];
  for (const n of rows) {
    if (n.archived) continue;
    const r = await keep(n);
    if (r) out.push(r);
  }
  return out;
}

export const isUnread = (r: InboxRow) => !r.n.read && !r.n.archived;

/** The badge count for a person in a workspace (pushes, where there's no request scope). */
export async function inboxUnread(ctx: QueryCtx, userId: string, wsId: string): Promise<number> {
  const role = await roleIn(ctx, wsId, userId as Id<"users">);
  if (!role) return 0;
  const all = await ctx.db.query("boards").withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(500);
  const boards = new Map(all.filter((b) => canSeeBoardWith(b, role, userId)).map((b) => [b.cid, b]));
  return inboxUnreadCount(ctx, userId, wsId, boards);
}

/** The comment a comment or mention notification is about: the actor's comment closest in time (as the web). */
export function commentFor(comments: Doc<"comments">[], n: Doc<"notifications">): Doc<"comments"> | null {
  if (n.kind !== "comment" && n.kind !== "mention") return null;
  let best: Doc<"comments"> | null = null;
  for (const c of comments) {
    if (c.authorId !== n.actorId) continue;
    // A mention is in the comment's text, so prefer comments that name someone.
    if (n.kind === "mention" && best && /@/.test(best.body) && !/@/.test(c.body)) continue;
    if (!best || Math.abs(c.createdAt - n.at) < Math.abs(best.createdAt - n.at) || (n.kind === "mention" && /@/.test(c.body) && !/@/.test(best.body))) best = c;
  }
  return best;
}
