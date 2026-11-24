import { ConvexError, v } from "convex/values";
import { internalMutation, mutation } from "./_generated/server";
import { requireViewer } from "./lib/viewer";
import { applyOps, type Op } from "./lib/service";

export { deleteWorkspace } from "./lib/service";

/*
 * Write side of the web app. The checks live in ./lib/service.ts, shared with MCP and the API.
 *
 * The client keeps a local copy of the workspace (same shape as the design prototype's store),
 * edits it directly, and on every save sends the field-level difference as a batch of ops.
 * This mutation applies them in order, inside one transaction, after checking each op:
 *   - the viewer must be a workspace member who can see the board the document belongs to;
 *   - only whitelisted fields are written, and identity fields (author, creator, key) are set here;
 *   - workspace settings and roles follow the owner/admin rules.
 * Concurrent edits merge per field (last write wins), and comments/activity are separate rows,
 * so two people commenting at once never overwrite each other.
 */

const op = v.object({
  c: v.union(
    v.literal("workspaces"),
    v.literal("members"),
    v.literal("users"),
    v.literal("boards"),
    v.literal("lists"),
    v.literal("series"),
    v.literal("tasks"),
    v.literal("comments"),
    v.literal("activity"),
    v.literal("notifications"),
    v.literal("invitations"),
    v.literal("categories"),
    v.literal("stars"),
    v.literal("votes"),
    v.literal("placements"),
  ),
  id: v.string(),
  op: v.union(v.literal("put"), v.literal("del")),
  f: v.optional(v.any()),
});

/**
 * `batchId` (optional) makes a batch safe to send twice: the web app keeps unsent edits on the
 * device (src/app-view/offline.js) and sends them again after a reload or when it comes back
 * online, which may repeat a batch whose first answer never arrived. A batch already applied for
 * this person is skipped.
 */
export const apply = mutation({
  args: { ops: v.array(op), batchId: v.optional(v.string()) },
  handler: async (ctx, { ops, batchId }) => {
    const me = await requireViewer(ctx);
    if (batchId !== undefined) {
      if (!/^[A-Za-z0-9_-]{8,80}$/.test(batchId)) throw new ConvexError("That batch id isn't valid.");
      const seen = await ctx.db.query("syncBatches").withIndex("by_userId_and_batchId", (q) => q.eq("userId", me.userId).eq("batchId", batchId)).unique();
      if (seen) return { generated: 0, duplicate: true };
    }
    const { generated } = await applyOps(ctx, me, ops as Op[], { source: "app" });
    if (batchId !== undefined) await ctx.db.insert("syncBatches", { userId: me.userId, batchId, at: Date.now() });
    return { generated };
  },
});

/** Batch ids only matter while a device may still resend; a month covers a long time offline. */
export const pruneSyncBatches = internalMutation({
  args: {},
  handler: async (ctx) => {
    const cutoff = Date.now() - 30 * 86400e3;
    const old = await ctx.db.query("syncBatches").withIndex("by_at", (q) => q.lt("at", cutoff)).take(1000);
    for (const b of old) await ctx.db.delete(b._id);
    return null;
  },
});
