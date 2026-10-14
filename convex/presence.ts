import { ConvexError, v } from "convex/values";
import { mutation, query } from "./_generated/server";
import type { MutationCtx } from "./_generated/server";
import { components } from "./_generated/api";
import { Presence } from "@convex-dev/presence";
import { requireBoard, requireViewer } from "./lib/viewer";

/*
 * Who's looking at a board or task right now (avatars in the header).
 * Rooms are "board:<cid>" or "task:<cid>"; joining one needs access to its board, and people can
 * only heartbeat as themselves. Presence clears ~30 s after a tab closes (or at once via
 * sendBeacon on unload).
 */
export const presence = new Presence(components.presence);

async function checkRoom(ctx: MutationCtx, roomId: string, userId: string) {
  const [kind, cid] = roomId.split(":");
  if (kind === "board") return await requireBoard(ctx, cid, userId as never);
  if (kind === "task") {
    const t = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", cid)).unique();
    if (!t || t.deletedAt) throw new ConvexError("That task no longer exists.");
    return await requireBoard(ctx, t.boardId, userId as never);
  }
  throw new ConvexError("Unknown room.");
}

export const heartbeat = mutation({
  args: { roomId: v.string(), userId: v.string(), sessionId: v.string(), interval: v.number() },
  handler: async (ctx, { roomId, userId, sessionId, interval }) => {
    const me = await requireViewer(ctx);
    if (userId !== me.userId) throw new ConvexError("You can only be present as yourself.");
    await checkRoom(ctx, roomId, me.userId);
    return await presence.heartbeat(ctx, roomId, userId, sessionId, Math.max(5000, Math.min(60000, interval)));
  },
});

export const list = query({
  args: { roomToken: v.string() },
  handler: async (ctx, { roomToken }) => await presence.list(ctx, roomToken),
});

export const disconnect = mutation({
  args: { sessionToken: v.string() },
  handler: async (ctx, { sessionToken }) => await presence.disconnect(ctx, sessionToken),
});
