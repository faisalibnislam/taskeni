import type { MutationCtx, QueryCtx } from "../_generated/server";
import type { Doc } from "../_generated/dataModel";
import { internal } from "../_generated/api";
import { sha256Hex } from "./random";
import { voteEmail, votesByTask, type TaskVotes } from "../../src/shared/votes";

/*
 * Votes on tasks (the `votes` table). People who can see a board vote through the normal write
 * path (the "votes" collection in lib/service.ts); visitors vote on the request page (forms.vote).
 * Rows are read per board, so a board's counts are one index range, never one read per task.
 */

export const MAX_VOTES_PER_BOARD = 8000;
const MAX_NOTIFY = 500;

export async function boardVotes(ctx: QueryCtx, boardId: string): Promise<Record<string, TaskVotes>> {
  const rows = await ctx.db.query("votes").withIndex("by_board", (q) => q.eq("boardId", boardId)).take(MAX_VOTES_PER_BOARD);
  return votesByTask(rows);
}

/** A visitor's voter id: the sha-256 of their email, so the same address can't vote twice. */
export const visitorId = (email: string) => sha256Hex("vote:" + voteEmail(email));

export async function dropVotes(ctx: MutationCtx, rows: Doc<"votes">[]) {
  for (const r of rows) await ctx.db.delete(r._id);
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
