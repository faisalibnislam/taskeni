import type { MutationCtx, QueryCtx } from "../_generated/server";
import type { Doc } from "../_generated/dataModel";
import { internal } from "../_generated/api";
import { sha256Hex } from "./random";
import { voteEmail, type TaskVotes } from "../../src/shared/votes";

/*
 * Votes on tasks (the `votes` table). People who can see a board vote through the normal write
 * path (the "votes" collection in lib/service.ts); visitors vote on the request page (forms.vote).
 *
 * Every vote added or removed here also updates the task's row in `voteTallies` (who in the
 * workspace voted, how many visitors did). The read side loads tallies, one per voted task, so a
 * popular request with thousands of visitor votes is still one small read. Only writes go through
 * these helpers; never insert or delete `votes` rows anywhere else.
 */

/** Tallies read for one board, and for a whole workspace (the app, Keni AI). */
export const MAX_TALLIES_PER_BOARD = 2000;
export const MAX_TALLIES = 4000;
const MAX_NOTIFY = 500;
const BATCH = 500;

type NewVote = Omit<Doc<"votes">, "_id" | "_creationTime">;

const tallyOf = (ctx: QueryCtx, taskId: string) => ctx.db.query("voteTallies").withIndex("by_task", (q) => q.eq("taskId", taskId)).unique();

/** One board's votes, one entry per task: { id, ids (people), pub (visitors) }. */
export async function boardVotes(ctx: QueryCtx, boardId: string, limit = MAX_TALLIES_PER_BOARD): Promise<Record<string, TaskVotes>> {
  const out: Record<string, TaskVotes> = {};
  if (limit <= 0) return out;
  for (const t of await ctx.db.query("voteTallies").withIndex("by_board", (q) => q.eq("boardId", boardId)).take(limit)) {
    out[t.taskId] = { id: t.taskId, ids: t.ids, pub: t.pub };
  }
  return out;
}

/** Votes on several boards within one read budget (MAX_TALLIES tallies in all). */
export async function boardsVotes(ctx: QueryCtx, boardIds: string[], budget = MAX_TALLIES): Promise<Record<string, TaskVotes>> {
  const out: Record<string, TaskVotes> = {};
  let left = budget;
  for (const id of boardIds) {
    if (left <= 0) break;
    const got = await boardVotes(ctx, id, Math.min(left, MAX_TALLIES_PER_BOARD));
    left -= Object.keys(got).length;
    Object.assign(out, got);
  }
  return out;
}

/** A visitor's voter id: the sha-256 of their email, so the same address can't vote twice. */
export const visitorId = (email: string) => sha256Hex("vote:" + voteEmail(email));

/** Adds a vote unless this voter already voted for the task. Returns whether it was new. */
export async function addVote(ctx: MutationCtx, row: NewVote): Promise<boolean> {
  const existing = await ctx.db.query("votes").withIndex("by_task_and_voter", (q) => q.eq("taskId", row.taskId).eq("voterId", row.voterId)).unique();
  if (existing) return false;
  await ctx.db.insert("votes", row);
  const member = row.voterKind === "member";
  const t = await tallyOf(ctx, row.taskId);
  if (!t) await ctx.db.insert("voteTallies", { wsId: row.wsId, boardId: row.boardId, taskId: row.taskId, ids: member ? [row.voterId] : [], pub: member ? 0 : 1 });
  else if (member) { if (!t.ids.includes(row.voterId)) await ctx.db.patch(t._id, { ids: [...t.ids, row.voterId] }); }
  else await ctx.db.patch(t._id, { pub: t.pub + 1 });
  return true;
}

/** Takes one vote back. */
export async function removeVote(ctx: MutationCtx, row: Doc<"votes">) {
  await ctx.db.delete(row._id);
  const t = await tallyOf(ctx, row.taskId);
  if (!t) return;
  const ids = row.voterKind === "member" ? t.ids.filter((x) => x !== row.voterId) : t.ids;
  const pub = row.voterKind === "public" ? Math.max(0, t.pub - 1) : t.pub;
  if (!ids.length && !pub) await ctx.db.delete(t._id);
  else await ctx.db.patch(t._id, { ids, pub });
}

export type VoteScope = { by: "task" | "board" | "ws"; id: string };

/**
 * Deletes a task's, board's or workspace's votes and tallies, a batch at a time: what's left after
 * this transaction's batch is deleted by internal.votes.dropRest, so a request with thousands of
 * visitor votes still goes with its task or board.
 */
export async function dropVotes(ctx: MutationCtx, scope: VoteScope) {
  const votes = scope.by === "task"
    ? ctx.db.query("votes").withIndex("by_task_and_voter", (q) => q.eq("taskId", scope.id))
    : scope.by === "board"
      ? ctx.db.query("votes").withIndex("by_board", (q) => q.eq("boardId", scope.id))
      : ctx.db.query("votes").withIndex("by_ws", (q) => q.eq("wsId", scope.id));
  const tallies = scope.by === "task"
    ? ctx.db.query("voteTallies").withIndex("by_task", (q) => q.eq("taskId", scope.id))
    : scope.by === "board"
      ? ctx.db.query("voteTallies").withIndex("by_board", (q) => q.eq("boardId", scope.id))
      : ctx.db.query("voteTallies").withIndex("by_ws", (q) => q.eq("wsId", scope.id));
  const rows = await votes.take(BATCH);
  const sums = await tallies.take(BATCH);
  for (const r of rows) await ctx.db.delete(r._id);
  for (const r of sums) await ctx.db.delete(r._id);
  if (rows.length === BATCH || sums.length === BATCH) await ctx.scheduler.runAfter(0, internal.votes.dropRest, scope);
}

/** A task moved to another board: its votes (read per board) go with it, a page at a time. */
export async function moveVotes(ctx: MutationCtx, taskId: string, boardId: string, cursor: string | null = null) {
  if (cursor === null) {
    const t = await tallyOf(ctx, taskId);
    if (t && t.boardId !== boardId) await ctx.db.patch(t._id, { boardId });
  }
  const page = await ctx.db.query("votes").withIndex("by_task_and_voter", (q) => q.eq("taskId", taskId)).paginate({ numItems: BATCH, cursor });
  for (const r of page.page) if (r.boardId !== boardId) await ctx.db.patch(r._id, { boardId });
  if (!page.isDone) await ctx.scheduler.runAfter(0, internal.votes.moveRest, { taskId, boardId, cursor: page.continueCursor });
}

/**
 * A request is done: each visitor who voted gets one email (the forms "done" email). Their email
 * address leaves the row once it's queued, so reopening and finishing again sends nothing more.
 * The person who sent the request already hears from forms.sendDone, so they're skipped.
 */
export async function notifyVoters(ctx: MutationCtx, t: Doc<"tasks">, form: Doc<"forms">, requester: string | null) {
  const rows = await ctx.db.query("votes").withIndex("by_task_and_voter", (q) => q.eq("taskId", t.cid)).take(4000);
  const skip = requester ? await visitorId(requester) : null;
  let sent = 0;
  for (const r of rows) {
    if (r.voterKind !== "public" || !r.email || r.notifiedAt) continue;
    if (r.voterId !== skip && sent < MAX_NOTIFY) {
      await ctx.scheduler.runAfter(0, internal.forms.sendVoteDone, { to: r.email, title: t.title, key: t.key, formTitle: form.title });
      sent++;
    }
    await ctx.db.patch(r._id, { notifiedAt: Date.now(), email: undefined });
  }
  return sent;
}
