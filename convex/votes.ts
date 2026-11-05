import { v } from "convex/values";
import { internalMutation } from "./_generated/server";
import { dropVotes, moveVotes } from "./lib/votes";

/* Continuations for vote cascades too big for one transaction (lib/votes.ts). */

export const dropRest = internalMutation({
  args: { by: v.union(v.literal("task"), v.literal("board"), v.literal("ws")), id: v.string() },
  handler: async (ctx, scope) => {
    await dropVotes(ctx, scope);
    return null;
  },
});

export const moveRest = internalMutation({
  args: { taskId: v.string(), boardId: v.string(), cursor: v.string() },
  handler: async (ctx, { taskId, boardId, cursor }) => {
    await moveVotes(ctx, taskId, boardId, cursor);
    return null;
  },
});
