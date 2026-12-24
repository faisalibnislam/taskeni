import { ConvexError, v } from "convex/values";
import { paginationOptsValidator } from "convex/server";
import { mutation, query, type MutationCtx, type QueryCtx } from "../_generated/server";
import type { Doc, Id } from "../_generated/dataModel";
import { revokeLinkedDevices } from "../devices";
import { audit, requireAdmin } from "../lib/admin";
import { endAllSessions, eraseAccount, ownedSharedWorkspaces } from "../lib/accountDeletion";
import { planOf } from "../../src/shared/plans";

/*
 * Admin → Users. Metadata only: profile, memberships, devices and sessions. Never task titles,
 * descriptions, comments, files or any secret (2FA secrets, token hashes, push tokens).
 * Every change is audit-logged; an admin can't suspend or delete themselves. No impersonation.
 */

const filterArg = v.union(v.literal("all"), v.literal("suspended"), v.literal("unverified"), v.literal("twoFactor"));

type Status = "active" | "suspended" | "deleted";
const statusOf = (u: Doc<"users">): Status => (u.deleted ? "deleted" : u.suspendedAt ? "suspended" : "active");

/** One row of the users list. */
async function row(ctx: QueryCtx, u: Doc<"users">) {
  const memberships = await ctx.db.query("members").withIndex("by_user", (q) => q.eq("userId", u._id)).take(101);
  const secrets = await ctx.db.query("userSecrets").withIndex("by_user", (q) => q.eq("userId", u._id)).first();
  return {
    id: u._id,
    name: u.name ?? null,
    email: u.email ?? null,
    createdAt: u._creationTime,
    workspaces: memberships.length,
    verified: !!u.emailVerificationTime,
    twoFactor: !!secrets?.totpEnabledAt,
    status: statusOf(u),
  };
}

/** Everyone, newest first, optionally only suspended people, unverified emails or 2FA on. */
export const list = query({
  args: { paginationOpts: paginationOptsValidator, filter: filterArg },
  handler: async (ctx, { paginationOpts, filter }) => {
    await requireAdmin(ctx);
    if (filter === "twoFactor") {
      // 2FA lives in userSecrets (never read by app queries), so page through those instead.
      const page = await ctx.db
        .query("userSecrets")
        .order("desc")
        .filter((q) => q.neq(q.field("totpEnabledAt"), undefined))
        .paginate(paginationOpts);
      const users = await Promise.all(page.page.map((s) => ctx.db.get(s.userId)));
      const rows = await Promise.all(users.filter((u): u is Doc<"users"> => !!u).map((u) => row(ctx, u)));
      return { ...page, page: rows };
    }
    const base = ctx.db.query("users").order("desc");
    const filtered =
      filter === "suspended"
        ? base.filter((q) => q.neq(q.field("suspendedAt"), undefined))
        : filter === "unverified"
          ? base.filter((q) => q.and(q.eq(q.field("emailVerificationTime"), undefined), q.neq(q.field("deleted"), true)))
          : base;
    const page = await filtered.paginate(paginationOpts);
    return { ...page, page: await Promise.all(page.page.map((u) => row(ctx, u))) };
  },
});

/** Find people by email (exact or prefix, through the index) or by name (recent 2,000 people). */
export const search = query({
  args: { text: v.string() },
  handler: async (ctx, { text }) => {
    await requireAdmin(ctx);
    const s = text.trim().toLowerCase().slice(0, 200);
    if (!s) return [];
    const found = new Map<Id<"users">, Doc<"users">>();
    const id = ctx.db.normalizeId("users", s) ?? ctx.db.normalizeId("users", text.trim());
    if (id) {
      const u = await ctx.db.get(id);
      if (u) found.set(u._id, u);
    }
    const byEmail = await ctx.db
      .query("users")
      .withIndex("email", (q) => q.gte("email", s).lt("email", s + "￿"))
      .take(25);
    for (const u of byEmail) found.set(u._id, u);
    if (!s.includes("@") && found.size < 25) {
      const recent = await ctx.db.query("users").order("desc").take(2000);
      for (const u of recent) {
        if (found.size >= 25) break;
        if ((u.name ?? "").toLowerCase().includes(s)) found.set(u._id, u);
      }
    }
    return await Promise.all([...found.values()].map((u) => row(ctx, u)));
  },
});

/** Everything the admin may see about one person. Null when the id doesn't point at anyone. */
export const get = query({
  args: { userId: v.string() },
  handler: async (ctx, { userId }) => {
    const admin = await requireAdmin(ctx);
    const id = ctx.db.normalizeId("users", userId);
    const u = id ? await ctx.db.get(id) : null;
    if (!u) return null;
    const secrets = await ctx.db.query("userSecrets").withIndex("by_user", (q) => q.eq("userId", u._id)).first();
    const sessions = await ctx.db.query("authSessions").withIndex("userId", (q) => q.eq("userId", u._id)).order("desc").take(201);
    const accounts = await ctx.db.query("authAccounts").withIndex("userIdAndProvider", (q) => q.eq("userId", u._id)).take(20);
    const memberships = await ctx.db.query("members").withIndex("by_user", (q) => q.eq("userId", u._id)).take(200);
    const workspaces = await Promise.all(
      memberships.map(async (m) => {
        const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", m.wsId)).unique();
        return { cid: m.wsId, name: ws?.name ?? null, role: m.role, plan: planOf(ws?.plan).id, joinedAt: m.joinedAt, exists: !!ws };
      }),
    );
    const names = new Map(workspaces.map((w) => [w.cid, w.name]));
    const tokens = await ctx.db.query("apiTokens").withIndex("by_user", (q) => q.eq("userId", u._id)).take(200);
    const apns = await ctx.db.query("apnsDevices").withIndex("by_user", (q) => q.eq("userId", u._id)).take(51);
    const webPush = await ctx.db.query("pushSubscriptions").withIndex("by_user", (q) => q.eq("userId", u._id)).take(51);
    return {
      id: u._id,
      isMe: u._id === admin.viewer.userId,
      name: u.name ?? null,
      email: u.email ?? null,
      avatar: u.avatar ?? null,
      color: u.color ?? null,
      verifiedAt: u.emailVerificationTime ?? null,
      createdAt: u._creationTime,
      timezone: u.timezone ?? null,
      status: statusOf(u),
      suspendedAt: u.suspendedAt ?? null,
      suspendedReason: u.suspendedReason ?? null,
      twoFactorSince: secrets?.totpEnabledAt ?? null,
      signInMethods: [...new Set(accounts.map((a) => a.provider))],
      sessions: Math.min(sessions.length, 200),
      sessionsMore: sessions.length > 200,
      lastSessionAt: sessions[0]?._creationTime ?? null,
      workspaces,
      blockingWorkspaces: await ownedSharedWorkspaces(ctx, u._id),
      tokens: tokens
        .sort((a, b) => b.createdAt - a.createdAt)
        .map((t) => ({
          id: t._id,
          name: t.name,
          wsId: t.wsId,
          workspace: names.get(t.wsId) ?? null,
          scope: t.scope,
          platform: t.platform ?? null,
          deviceId: t.deviceId ?? null,
          createdAt: t.createdAt,
          lastUsedAt: t.lastUsedAt ?? null,
          revokedAt: t.revokedAt ?? null,
        })),
      apnsDevices: Math.min(apns.length, 50),
      webPush: Math.min(webPush.length, 50),
    };
  },
});

/* ───────── actions ───────── */

/** The person an action is about. Refuses deleted accounts and, unless allowed, the admin themselves. */
async function target(ctx: MutationCtx, adminId: Id<"users">, userId: Id<"users">, what: string, self = false) {
  const u = await ctx.db.get(userId);
  if (!u) throw new ConvexError("That person doesn't exist.");
  if (u.deleted) throw new ConvexError("That account was deleted.");
  if (!self && u._id === adminId) throw new ConvexError(`You can't ${what} your own account from the admin panel.`);
  return u;
}

const who = (u: Doc<"users">) => u.email || u.name || u._id;

/** Revokes every live API and device token, and the Apple push registrations that use them. */
async function revokeAllTokens(ctx: MutationCtx, userId: Id<"users">) {
  const now = Date.now();
  let n = 0;
  for (const t of await ctx.db.query("apiTokens").withIndex("by_user", (q) => q.eq("userId", userId)).take(200)) {
    if (t.revokedAt) continue;
    await ctx.db.patch(t._id, { revokedAt: now });
    for (const d of await ctx.db.query("apnsDevices").withIndex("by_api_token", (q) => q.eq("apiTokenId", t._id)).take(20)) await ctx.db.delete(d._id);
    n++;
  }
  return n;
}

/** Signs them out everywhere, revokes their tokens and refuses sign-in until lifted. */
export const suspend = mutation({
  args: { userId: v.id("users"), reason: v.string() },
  handler: async (ctx, { userId, reason }) => {
    const admin = await requireAdmin(ctx);
    const u = await target(ctx, admin.viewer.userId, userId, "suspend");
    const why = reason.trim().slice(0, 500);
    if (!why) throw new ConvexError("Add a reason. It's kept in the audit log.");
    if (u.suspendedAt) throw new ConvexError("That account is already suspended.");
    await ctx.db.patch(u._id, { suspendedAt: Date.now(), suspendedReason: why });
    const sessions = await endAllSessions(ctx, u._id);
    const tokens = await revokeAllTokens(ctx, u._id);
    await audit(ctx, admin, "user.suspend", u._id, `${who(u)}: ${why} (${sessions} sessions ended, ${tokens} tokens revoked)`);
    return null;
  },
});

export const unsuspend = mutation({
  args: { userId: v.id("users") },
  handler: async (ctx, { userId }) => {
    const admin = await requireAdmin(ctx);
    const u = await target(ctx, admin.viewer.userId, userId, "unsuspend");
    if (!u.suspendedAt) throw new ConvexError("That account isn't suspended.");
    await ctx.db.patch(u._id, { suspendedAt: undefined, suspendedReason: undefined });
    await audit(ctx, admin, "user.unsuspend", u._id, `${who(u)} (was: ${u.suspendedReason ?? "no reason"})`);
    return null;
  },
});

/** Ends every session and disconnects linked devices; they sign in again on each one. API tokens stay. */
export const signOutEverywhere = mutation({
  args: { userId: v.id("users") },
  handler: async (ctx, { userId }) => {
    const admin = await requireAdmin(ctx);
    const u = await target(ctx, admin.viewer.userId, userId, "sign out");
    const n = await endAllSessions(ctx, u._id);
    const devices = await revokeLinkedDevices(ctx, u._id);
    await audit(ctx, admin, "user.signout", u._id, `${who(u)}: ${n} ${n === 1 ? "session" : "sessions"} ended, ${devices} linked ${devices === 1 ? "device" : "devices"} disconnected`);
    return n;
  },
});

export const markEmailVerified = mutation({
  args: { userId: v.id("users") },
  handler: async (ctx, { userId }) => {
    const admin = await requireAdmin(ctx);
    const u = await target(ctx, admin.viewer.userId, userId, "verify", true);
    if (u.emailVerificationTime) return null;
    await ctx.db.patch(u._id, { emailVerificationTime: Date.now() });
    await audit(ctx, admin, "user.verify", u._id, `${who(u)}: email marked verified`);
    return null;
  },
});

export const revokeTokens = mutation({
  args: { userId: v.id("users") },
  handler: async (ctx, { userId }) => {
    const admin = await requireAdmin(ctx);
    const u = await target(ctx, admin.viewer.userId, userId, "revoke tokens for", true);
    const n = await revokeAllTokens(ctx, u._id);
    await audit(ctx, admin, "user.tokens.revoke", u._id, `${who(u)}: ${n} tokens revoked`);
    return n;
  },
});

/** Same rules as deleting your own account: owners of shared workspaces hand them over first. */
export const deleteUser = mutation({
  args: { userId: v.id("users"), confirm: v.string() },
  handler: async (ctx, { userId, confirm }) => {
    const admin = await requireAdmin(ctx);
    const u = await target(ctx, admin.viewer.userId, userId, "delete");
    const expected = (u.email || u._id).toLowerCase();
    if (confirm.trim().toLowerCase() !== expected) throw new ConvexError("That doesn't match the account's email.");
    const blocking = await ownedSharedWorkspaces(ctx, u._id);
    if (blocking.length) {
      throw new ConvexError(`They own ${blocking.map((w) => w.name).join(", ")}, which ${blocking.length === 1 ? "has" : "have"} other people in it. Someone else has to become the owner first.`);
    }
    const memberships = await ctx.db.query("members").withIndex("by_user", (q) => q.eq("userId", u._id)).take(200);
    await eraseAccount(ctx, u._id);
    await audit(ctx, admin, "user.delete", u._id, `${who(u)}: account deleted (was in ${memberships.length} workspaces)`);
    return null;
  },
});
