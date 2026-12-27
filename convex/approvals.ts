import { ConvexError, v } from "convex/values";
import { internalMutation, internalQuery } from "./_generated/server";
import type { MutationCtx, QueryCtx } from "./_generated/server";
import type { Doc, Id } from "./_generated/dataModel";
import { actorFor, applyOps, type Op } from "./lib/service";
import { findTask, scopeFor, type Scope } from "./lib/reads";
import { publicApproval } from "./lib/approval";
import { namer } from "./lib/timeEntries";
import { uid } from "../src/shared/core";

/*
 * Client approvals by API (docs/API.md). Another service shows the request to the client and sends
 * the answer back, which is recorded on the task and posted as a comment. The rules for the state
 * itself are in convex/lib/approval.ts and run on every write.
 */

const base = { userId: v.id("users"), tokenWs: v.string() };

async function teamScope(ctx: QueryCtx, a: { userId: Id<"users">; tokenWs: string }) {
  const s = await scopeFor(ctx, a.userId, a.tokenWs);
  if (s.role === "guest") throw new ConvexError({ status: 403, message: "Guests can't use client approvals." });
  return s;
}

const shown = async (ctx: QueryCtx, s: Scope, t: Doc<"tasks">) =>
  t.clientApproval ? await publicApproval(namer(ctx), { task: t, board: s.boards.get(t.boardId)!, approval: t.clientApproval }) : null;

async function write(ctx: MutationCtx, userId: Id<"users">, ops: Op[]) {
  await applyOps(ctx, await actorFor(ctx, userId), ops, { source: "api" });
}
const did = (taskId: string, text: string): Op => ({ c: "activity", id: uid("a"), op: "put", f: { taskId, text } });

/** The requests waiting for a client, for a service catching up on events it missed. */
export const list = internalQuery({
  args: { ...base, cursor: v.union(v.string(), v.null()) },
  handler: async (ctx, a) => {
    const s = await teamScope(ctx, a);
    const q = ctx.db.query("tasks").withIndex("by_wsId_and_clientApproval_state", (q) => q.eq("wsId", s.wsId).eq("clientApproval.state", "waiting"));
    let r;
    try {
      r = await q.paginate({ numItems: 100, cursor: a.cursor, maximumBytesRead: 4_000_000 });
    } catch (e) {
      if (a.cursor === null) throw e;
      throw new ConvexError("That cursor isn't valid here. Start again without one.");
    }
    const approvals = [];
    for (const t of r.page) if (!t.deletedAt && s.boards.has(t.boardId)) approvals.push((await shown(ctx, s, t))!);
    return { approvals, next_cursor: r.isDone ? null : r.continueCursor };
  },
});

export const request = internalMutation({
  args: { ...base, task: v.string(), message: v.string() },
  handler: async (ctx, a) => {
    const s = await teamScope(ctx, a);
    const t = await findTask(ctx, s, a.task);
    if (t.clientApproval?.state === "waiting") throw new ConvexError({ status: 409, message: `${t.key} is already waiting for client approval.` });
    await write(ctx, a.userId, [
      { c: "tasks", id: t.cid, op: "put", f: { clientApproval: { state: "waiting", message: a.message } } },
      did(t.cid, "asked for client approval (via API)"),
    ]);
    return (await shown(ctx, s, (await ctx.db.get(t._id))!))!;
  },
});

export const withdraw = internalMutation({
  args: { ...base, task: v.string() },
  handler: async (ctx, a) => {
    const s = await teamScope(ctx, a);
    const t = await findTask(ctx, s, a.task);
    if (t.clientApproval?.state === "waiting") await write(ctx, a.userId, [{ c: "tasks", id: t.cid, op: "put", f: { clientApproval: null } }, did(t.cid, "withdrew the client approval request (via API)")]);
    return { ok: true };
  },
});

export const answer = internalMutation({
  args: { ...base, task: v.string(), approval: v.string(), answer: v.string(), name: v.string(), comment: v.string() },
  handler: async (ctx, a) => {
    const s = await teamScope(ctx, a);
    const t = await findTask(ctx, s, a.task);
    if (a.answer !== "approved" && a.answer !== "changes_requested") throw new ConvexError(`"answer" is approved or changes_requested.`);
    const cur = t.clientApproval;
    if (!cur || cur.id !== a.approval) throw new ConvexError({ status: 409, message: "That request was withdrawn or replaced by a newer one." });
    if (cur.state !== "waiting") {
      // The same answer sent again (a lost response) changes nothing and adds no second comment.
      if (cur.state === a.answer) return (await shown(ctx, s, t))!;
      throw new ConvexError({ status: 409, message: "That request already has a different answer." });
    }
    const name = a.name.replace(/\s+/g, " ").trim().slice(0, 100);
    const approved = a.answer === "approved";
    const line = `${name ? `${name} (client)` : "The client"} ${approved ? "approved this." : "asked for changes."}`;
    const comment = a.comment.trim().slice(0, 10000);
    const tell = [...new Set([cur.requestedBy, ...t.assigneeIds, ...t.followers])];
    await write(ctx, a.userId, [
      { c: "tasks", id: t.cid, op: "put", f: { clientApproval: { ...cur, state: a.answer, answeredBy: name } } },
      { c: "comments", id: uid("c"), op: "put", f: { taskId: t.cid, body: comment ? `${line}\n\n${comment}` : line } },
      did(t.cid, approved ? "passed on the client’s approval" : "passed on the client’s request for changes"),
      // Told even when they own the key that carried it: the news is the client's, not theirs.
      ...tell.map((userId): Op => ({ c: "notifications", id: uid("n"), op: "put", f: { userId, kind: "comment", taskId: t.cid, text: approved ? "passed on the client’s approval of" : "passed on the client’s request for changes to" } })),
    ]);
    return (await shown(ctx, s, (await ctx.db.get(t._id))!))!;
  },
});
