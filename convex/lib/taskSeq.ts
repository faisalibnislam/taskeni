import type { Doc } from "../_generated/dataModel";
import type { MutationCtx, QueryCtx } from "../_generated/server";

/*
 * Task keys (TSK-<n>) count up per workspace. The counter used to live on the workspace document,
 * so every new task rewrote that document and re-ran every query that reads it (bootstrap, for
 * every member, re-sending every member's profile). It lives in its own row now. Workspaces whose
 * counter hasn't moved since still read `workspaces.taskSeq`, which stays as the starting value.
 */
export async function currentTaskSeq(ctx: QueryCtx, ws: Doc<"workspaces">): Promise<number> {
  const row = await ctx.db.query("taskCounters").withIndex("by_ws", (q) => q.eq("wsId", ws.cid)).unique();
  return row ? row.seq : ws.taskSeq;
}

export async function setTaskSeq(ctx: MutationCtx, ws: Doc<"workspaces">, seq: number): Promise<void> {
  const row = await ctx.db.query("taskCounters").withIndex("by_ws", (q) => q.eq("wsId", ws.cid)).unique();
  if (row) await ctx.db.patch(row._id, { seq });
  else await ctx.db.insert("taskCounters", { wsId: ws.cid, seq });
}

/** The next key number for one new task in `ws`. */
export async function nextTaskSeq(ctx: MutationCtx, ws: Doc<"workspaces">): Promise<number> {
  const seq = (await currentTaskSeq(ctx, ws)) + 1;
  await setTaskSeq(ctx, ws, seq);
  return seq;
}
