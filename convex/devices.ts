import { dropTokenWebhooks } from "./lib/webhookAccess";
import { ConvexError, v } from "convex/values";
import { internalMutation, internalQuery, mutation } from "./_generated/server";
import type { MutationCtx } from "./_generated/server";
import type { Id } from "./_generated/dataModel";
import { getAuthSessionId } from "@convex-dev/auth/server";
import { getViewer, requireRole, requireViewer } from "./lib/viewer";
import { randomToken, sha256Hex } from "./lib/random";

/*
 * The native apps (Mac, iPhone/iPad, Android, Windows, Linux; docs/CROSS_PLATFORM.md). People sign
 * in inside the app's web view as usual; the web app then hands the app a device token over the
 * native bridge (src/app-view/features/NativeBridge.jsx). The token is an ordinary write-scope API
 * token marked with the device id, so it shows up (and can be revoked) in Settings → API tokens, and
 * widgets, share extensions and shortcuts use the REST API with it. One live token per device:
 * linking again (another workspace, or after a reinstall) revokes the previous one.
 */

export const platformValidator = v.union(v.literal("macos"), v.literal("ios"), v.literal("android"), v.literal("windows"), v.literal("linux"));

const PLATFORM_NAMES: Record<string, string> = {
  ios: "iPhone/iPad app", macos: "Mac app", android: "Android app", windows: "Windows app", linux: "Linux app",
};

export const link = mutation({
  args: { wsId: v.string(), deviceId: v.string(), deviceName: v.string(), platform: platformValidator },
  handler: async (ctx, { wsId, deviceId, deviceName, platform }) => {
    const me = await requireViewer(ctx);
    await requireRole(ctx, wsId, me.userId);
    const id = deviceId.trim().slice(0, 80);
    if (!/^[A-Za-z0-9-]{8,80}$/.test(id)) throw new ConvexError("That device id isn't valid.");
    const now = Date.now();
    for await (const old of ctx.db.query("apiTokens").withIndex("by_user", (q) => q.eq("userId", me.userId))) {
      if (old.deviceId === id && !old.revokedAt) await revokeWithDevices(ctx, old._id, now);
    }
    const token = "tk_" + randomToken() + randomToken().slice(0, 8);
    const name = `${deviceName.trim().slice(0, 50) || "Device"} · ${PLATFORM_NAMES[platform]}`;
    await ctx.db.insert("apiTokens", {
      userId: me.userId, wsId, name, hash: await sha256Hex(token), prefix: token.slice(0, 9), scope: "write",
      createdAt: now, deviceId: id, platform,
    });
    const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", wsId)).unique();
    return { token, workspaceName: ws?.name ?? "" };
  },
});

/** Revokes one token with everything that hangs on it: its push registrations and the app sessions it opened. */
export async function revokeWithDevices(ctx: MutationCtx, tokenId: Id<"apiTokens">, at: number) {
  await ctx.db.patch(tokenId, { revokedAt: at });
  await dropTokenWebhooks(ctx, await ctx.db.get(tokenId));
  for (const d of await ctx.db.query("apnsDevices").withIndex("by_api_token", (q) => q.eq("apiTokenId", tokenId)).take(20)) await ctx.db.delete(d._id);
  // The app's own sign-in sessions end with its token: every one, since each sign-in adds a row and
  // the live one is the newest.
  for await (const ds of ctx.db.query("deviceSessions").withIndex("by_api_token", (q) => q.eq("apiTokenId", tokenId))) {
    const session = await ctx.db.get(ds.sessionId);
    if (session) {
      for (const t of await ctx.db.query("authRefreshTokens").withIndex("sessionId", (q) => q.eq("sessionId", ds.sessionId)).take(500)) await ctx.db.delete(t._id);
      await ctx.db.delete(ds.sessionId);
    }
    await ctx.db.delete(ds._id);
  }
}

/**
 * Disconnects a person's linked devices, for a password change or reset and "Sign out everywhere"
 * (theirs or an admin's). Returns how many.
 * Ending sessions isn't enough: an app trades its device token for a new one. The device whose app
 * session is `keepSession`, and the one named `keepDeviceId`, stay linked. Personal API tokens (no
 * deviceId) are never touched.
 */
export async function revokeLinkedDevices(ctx: MutationCtx, userId: Id<"users">, { keepSession, keepDeviceId }: { keepSession?: Id<"authSessions">; keepDeviceId?: string } = {}) {
  const own = keepSession ? await ctx.db.query("deviceSessions").withIndex("by_session", (q) => q.eq("sessionId", keepSession)).unique() : null;
  const now = Date.now();
  let n = 0;
  // Every row, not the first few hundred: each link adds one, and the live ones are the newest.
  for await (const token of ctx.db.query("apiTokens").withIndex("by_user", (q) => q.eq("userId", userId))) {
    if (!token.deviceId || token.revokedAt || token._id === own?.apiTokenId || token.deviceId === keepDeviceId) continue;
    await revokeWithDevices(ctx, token._id, now);
    n++;
  }
  return n;
}

/** Every live token of a person, linked devices and personal API tokens alike. Returns how many. */
export async function revokeAllTokens(ctx: MutationCtx, userId: Id<"users">) {
  const now = Date.now();
  let n = 0;
  for await (const token of ctx.db.query("apiTokens").withIndex("by_user", (q) => q.eq("userId", userId))) {
    if (token.revokedAt) continue;
    await revokeWithDevices(ctx, token._id, now);
    n++;
  }
  return n;
}

/** revokeLinkedDevices for the actions in convex/account.ts. */
export const revokeLinked = internalMutation({
  args: { userId: v.id("users"), keepSession: v.optional(v.id("authSessions")), keepDeviceId: v.optional(v.string()) },
  handler: async (ctx, { userId, ...keep }) => {
    await revokeLinkedDevices(ctx, userId, keep);
    return null;
  },
});

/* ───────── the apps' own session ─────────
 * The apps call the same Convex functions as the web app. They trade their device token for an
 * ordinary Convex Auth session (the "device" provider in convex/auth.ts), then confirm it here.
 */

/** The person a live device token belongs to (only tokens made by linking a device, not API tokens). */
export const userForDeviceToken = internalMutation({
  args: { hash: v.string() },
  handler: async (ctx, { hash }) => {
    const row = await ctx.db.query("apiTokens").withIndex("by_hash", (q) => q.eq("hash", hash)).unique();
    if (!row || row.revokedAt || !row.deviceId) return null;
    const user = await ctx.db.get(row.userId);
    if (!user || user.deleted || user.suspendedAt) return null;
    await ctx.db.patch(row._id, { lastUsedAt: Date.now() });
    return row.userId;
  },
});

/**
 * Right after the app signs in with its device token: ties the new session to the token (so
 * unlinking ends it) and counts the account's second step as passed, since the token was only
 * handed out by a session that had passed it.
 */
export const confirmDeviceSession = mutation({
  args: { token: v.string() },
  handler: async (ctx, { token }) => {
    const viewer = await getViewer(ctx);
    const sessionId = await getAuthSessionId(ctx);
    if (!viewer || !sessionId) throw new ConvexError("Sign in to continue.");
    const hash = await sha256Hex(token);
    const row = await ctx.db.query("apiTokens").withIndex("by_hash", (q) => q.eq("hash", hash)).unique();
    if (!row || row.revokedAt || !row.deviceId || row.userId !== viewer.userId) throw new ConvexError("This device isn't linked anymore. Sign in again.");
    if (!(await ctx.db.query("deviceSessions").withIndex("by_session", (q) => q.eq("sessionId", sessionId)).unique())) {
      await ctx.db.insert("deviceSessions", { sessionId, apiTokenId: row._id, createdAt: Date.now() });
    }
    if (!(await ctx.db.query("sessionMfa").withIndex("by_session", (q) => q.eq("sessionId", sessionId)).unique())) {
      await ctx.db.insert("sessionMfa", { sessionId, verifiedAt: Date.now() });
    }
    return { ok: true };
  },
});

/* ───────── called by the REST API (convex/rest.ts) with the device's token ───────── */

/**
 * A push registration from an app. provider "apns" (Apple: hex device token, sandbox or production,
 * the bundle id) or "fcm" (Firebase Cloud Messaging, Android: the registration token, the package
 * name as bundleId). FCM registrations are stored now so the Android app can register before the
 * server sends through FCM; convex/pushNode.ts only sends APNs so far.
 */
export const registerPush = internalMutation({
  args: { tokenId: v.string(), token: v.string(), environment: v.string(), bundleId: v.string(), platform: v.string(), provider: v.string() },
  handler: async (ctx, a) => {
    const tokenId = a.tokenId as Id<"apiTokens">;
    const row = await ctx.db.get(tokenId);
    if (!row || row.revokedAt) throw new ConvexError("That token was revoked.");
    if (a.provider !== "apns" && a.provider !== "fcm") throw new ConvexError("provider must be apns or fcm.");
    const provider = a.provider;
    if (provider === "apns" && !/^[0-9a-fA-F]{32,200}$/.test(a.token)) throw new ConvexError("Send the APNs device token as hex.");
    if (provider === "fcm" && !/^[A-Za-z0-9_:.-]{20,4096}$/.test(a.token)) throw new ConvexError("Send the FCM registration token.");
    if (!/^[A-Za-z0-9._-]{3,100}$/.test(a.bundleId)) throw new ConvexError("Send the app's bundle id.");
    const environment = a.environment === "production" ? "production" : "sandbox";
    const token = provider === "apns" ? a.token.toLowerCase() : a.token;
    const platform = PLATFORM_NAMES[a.platform] ? a.platform : provider === "fcm" ? "android" : "ios";
    // A device token belongs to one install: move it to this person if it was someone else's.
    for (const d of await ctx.db.query("apnsDevices").withIndex("by_token", (q) => q.eq("token", token)).take(10)) await ctx.db.delete(d._id);
    await ctx.db.insert("apnsDevices", {
      userId: row.userId, token, environment, bundleId: a.bundleId, platform, provider,
      apiTokenId: tokenId, createdAt: Date.now(),
    });
    return null;
  },
});

export const removePush = internalMutation({
  args: { tokenId: v.string(), token: v.string() },
  handler: async (ctx, a) => {
    const row = await ctx.db.get(a.tokenId as Id<"apiTokens">);
    for (const t of new Set([a.token, a.token.toLowerCase()])) {
      for (const d of await ctx.db.query("apnsDevices").withIndex("by_token", (q) => q.eq("token", t)).take(10)) {
        if (row && d.userId === row.userId) await ctx.db.delete(d._id);
      }
    }
    return null;
  },
});

/** "Unlink" in the app: the token revokes itself and its push registrations. */
export const revokeSelf = internalMutation({
  args: { tokenId: v.string() },
  handler: async (ctx, { tokenId }) => {
    const row = await ctx.db.get(tokenId as Id<"apiTokens">);
    if (row && !row.revokedAt) await revokeWithDevices(ctx, row._id, Date.now());
    return null;
  },
});

/* ───────── APNs plumbing for convex/pushNode.ts ───────── */

export const dropApns = internalMutation({
  args: { token: v.string() },
  handler: async (ctx, { token }) => {
    for (const d of await ctx.db.query("apnsDevices").withIndex("by_token", (q) => q.eq("token", token)).take(10)) await ctx.db.delete(d._id);
    return null;
  },
});

export const cached = internalQuery({
  args: { key: v.string() },
  handler: async (ctx, { key }) => {
    const row = await ctx.db.query("serverCache").withIndex("by_key", (q) => q.eq("key", key)).unique();
    return row ? { value: row.value, at: row.at } : null;
  },
});

export const putCached = internalMutation({
  args: { key: v.string(), value: v.string(), at: v.number() },
  handler: async (ctx, a) => {
    const row = await ctx.db.query("serverCache").withIndex("by_key", (q) => q.eq("key", a.key)).unique();
    if (row) await ctx.db.patch(row._id, { value: a.value, at: a.at });
    else await ctx.db.insert("serverCache", a);
    return null;
  },
});
