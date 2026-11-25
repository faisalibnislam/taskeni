import { v } from "convex/values";
import { env, internalMutation, internalQuery, mutation, query } from "./_generated/server";
import type { Id } from "./_generated/dataModel";
import { requireViewer } from "./lib/viewer";
import { prefsOf } from "./lib/notify";
import { inboxUnread } from "./lib/inbox";

/* Web Push subscriptions. Sending lives in ./pushNode.ts (Node runtime, for the web-push library). */

export const config = query({
  args: {},
  handler: async () => ({ publicKey: env.VAPID_PUBLIC_KEY ?? null }),
});

export const subscribe = mutation({
  args: { endpoint: v.string(), p256dh: v.string(), auth: v.string() },
  handler: async (ctx, a) => {
    const me = await requireViewer(ctx);
    if (!/^https:\/\//.test(a.endpoint)) return null;
    const existing = await ctx.db.query("pushSubscriptions").withIndex("by_endpoint", (q) => q.eq("endpoint", a.endpoint)).unique();
    if (existing) {
      // A browser re-subscribing (or a new person on the same browser) takes the row over.
      await ctx.db.patch(existing._id, { userId: me.userId, p256dh: a.p256dh, auth: a.auth });
      return null;
    }
    const mine = await ctx.db.query("pushSubscriptions").withIndex("by_user", (q) => q.eq("userId", me.userId)).take(21);
    if (mine.length >= 20) await ctx.db.delete(mine[0]._id);
    await ctx.db.insert("pushSubscriptions", { userId: me.userId, ...a, createdAt: Date.now() });
    return null;
  },
});

export const unsubscribe = mutation({
  args: { endpoint: v.string() },
  handler: async (ctx, { endpoint }) => {
    const me = await requireViewer(ctx);
    const row = await ctx.db.query("pushSubscriptions").withIndex("by_endpoint", (q) => q.eq("endpoint", endpoint)).unique();
    if (row && row.userId === me.userId) await ctx.db.delete(row._id);
    return null;
  },
});

/** The notification as a push payload plus the person's browsers; null when it shouldn't be pushed. */
export const payloadFor = internalQuery({
  args: { cid: v.string() },
  handler: async (ctx, { cid }) => {
    const n = await ctx.db.query("notifications").withIndex("by_cid", (q) => q.eq("cid", cid)).unique();
    if (!n || n.read) return null;
    const user = await ctx.db.get(n.userId as Id<"users">);
    if (!user || (await prefsOf(ctx, user)).push === false) return null;
    const subs = await ctx.db.query("pushSubscriptions").withIndex("by_user", (q) => q.eq("userId", user._id)).take(20);
    // Native apps: APNs (Apple) goes out directly, FCM (Android) through the web app's relay (convex/pushNode.ts).
    const devices = await ctx.db.query("apnsDevices").withIndex("by_user", (q) => q.eq("userId", user._id)).take(20);
    const apple = devices.filter((d) => (d.provider ?? "apns") === "apns");
    const fcm = devices.filter((d) => d.provider === "fcm");
    if (!subs.length && !devices.length) return null;
    const actor = n.actorId ? await ctx.db.get(n.actorId as Id<"users">) : null;
    const task = n.taskId ? await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", n.taskId!)).unique() : null;
    // The Inbox's own count (lib/inbox.ts), so the app icon matches the Inbox badge.
    const unread = n.wsId ? await inboxUnread(ctx, user._id, n.wsId) : 0;
    return {
      subs: subs.map((s) => ({ id: s._id, endpoint: s.endpoint, keys: { p256dh: s.p256dh, auth: s.auth } })),
      apple: apple.map((d) => ({ token: d.token, environment: d.environment, bundleId: d.bundleId })),
      fcm: fcm.map((d) => d.token),
      taskKey: task?.key ?? null,
      payload: {
        title: task ? `${task.key} ${task.title}` : "Taskeni",
        // Team alerts read on their own ("Web app is at risk: …"); a high-load alert names its person.
        body: actor ? `${actor.name} ${n.text}` : n.kind === "team" ? n.text : `Taskeni ${n.text}`,
        url: task ? `/b/${task.boardId}/t/${task.cid}` : n.kind === "team" ? (n.actorId ? `/team/${n.actorId}` : "/team") : "/inbox",
        tag: n.cid,
        badge: unread,
      },
    };
  },
});

export const dropSubscription = internalMutation({
  args: { id: v.id("pushSubscriptions") },
  handler: async (ctx, { id }) => {
    if (await ctx.db.get(id)) await ctx.db.delete(id);
    return null;
  },
});
