import { v } from "convex/values";
import { mutation } from "./_generated/server";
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

export const apply = mutation({
  args: { ops: v.array(op) },
  handler: async (ctx, { ops }) => {
    const me = await requireViewer(ctx);
    const { generated } = await applyOps(ctx, me, ops as Op[], { source: "app" });
    return { generated };
  },
});
