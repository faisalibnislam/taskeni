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

/** `boards`: the boards I can see in the workspace (by id). */
export async function inboxRows(ctx: QueryCtx, userId: string, wsId: string, boards: Map<string, Doc<"boards">>, take = 600): Promise<InboxRow[]> {
  const cutoff = Date.now() - HELD;
  const user = await ctx.db.get(userId as Id<"users">);
  const notify = prefsOf(user).notify ?? {};
  const rows = await ctx.db.query("notifications").withIndex("by_user", (q) => q.eq("userId", userId)).order("desc").take(take);
  const tasks = new Map<string, Doc<"tasks"> | null>();
  const out: InboxRow[] = [];
  for (const n of rows) {
    if (n.wsId && n.wsId !== wsId) continue;
    const key = OFF_KEY[n.kind];
    if (key && notify[key] === false) continue;
    if (!n.taskId) {
      if (n.kind === "system" || n.kind === "team") out.push({ n, task: null });
      continue;
    }
    if (!tasks.has(n.taskId)) tasks.set(n.taskId, await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", n.taskId!)).unique());
    const t = tasks.get(n.taskId);
    if (!t || t.deletedAt || t.archived || !boards.has(t.boardId)) continue;
    if (t.settledAt !== undefined && t.settledAt < cutoff) continue; // finished long ago: not in the web app either
    out.push({ n, task: t });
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
  return (await inboxRows(ctx, userId, wsId, boards)).filter(isUnread).length;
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
