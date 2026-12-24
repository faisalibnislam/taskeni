import { ConvexError, v } from "convex/values";
import { action, internalQuery, mutation, query } from "./_generated/server";
import type { MutationCtx } from "./_generated/server";
import { internal } from "./_generated/api";
import type { Id } from "./_generated/dataModel";
import { getAuthSessionId, invalidateSessions, modifyAccountCredentials, retrieveAccount } from "@convex-dev/auth/server";
import { getViewer, requireViewer, roleIn } from "./lib/viewer";
import { checkTotp, newSecret, otpauthUrl } from "./lib/totp";
import { sha256Hex } from "./lib/random";
import { assertGuestRoom, assertSeatFree } from "./lib/plan";
import { scheduleSeatSync } from "./lib/billing";
import { eraseAccount, ownedSharedWorkspaces } from "./lib/accountDeletion";
import { audit } from "./lib/audit";

/* ───────── two-step verification ───────── */

async function secretsFor(ctx: MutationCtx, userId: Id<"users">) {
  const row = await ctx.db.query("userSecrets").withIndex("by_user", (q) => q.eq("userId", userId)).first();
  if (row) return row;
  const id = await ctx.db.insert("userSecrets", { userId });
  return (await ctx.db.get(id))!;
}

const BACKUP_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
async function makeBackupCodes() {
  const codes = Array.from({ length: 10 }, () => {
    const bytes = new Uint8Array(10);
    crypto.getRandomValues(bytes);
    const raw = Array.from(bytes, (x) => BACKUP_ALPHABET[x % BACKUP_ALPHABET.length]).join("");
    return raw.slice(0, 5) + "-" + raw.slice(5);
  });
  const hashes = await Promise.all(codes.map((c) => sha256Hex(c.replace(/\W/g, ""))));
  return { codes, hashes };
}

async function markSessionVerified(ctx: MutationCtx) {
  const sessionId = await getAuthSessionId(ctx);
  if (!sessionId) return;
  const existing = await ctx.db.query("sessionMfa").withIndex("by_session", (q) => q.eq("sessionId", sessionId)).unique();
  if (!existing) await ctx.db.insert("sessionMfa", { sessionId, verifiedAt: Date.now() });
}

/** Step 1 of turning on 2FA: a new secret to add to an authenticator app. */
export const startTotpSetup = mutation({
  args: {},
  handler: async (ctx) => {
    const me = await requireViewer(ctx);
    const row = await secretsFor(ctx, me.userId);
    if (row.totpSecret) throw new ConvexError("Two-step verification is already on.");
    const secret = newSecret();
    await ctx.db.patch(row._id, { totpPendingSecret: secret });
    return { secret, otpauthUrl: otpauthUrl(secret, me.user.email || "Taskeni") };
  },
});

/** Step 2: prove the app works with a current code. Returns one-time backup codes. */
export const confirmTotpSetup = mutation({
  args: { code: v.string() },
  handler: async (ctx, { code }) => {
    const me = await requireViewer(ctx);
    const row = await secretsFor(ctx, me.userId);
    if (!row.totpPendingSecret) throw new ConvexError("Start the setup again.");
    if (!(await checkTotp(row.totpPendingSecret, code))) {
      throw new ConvexError("That code didn't work. Codes change every 30 seconds. Enter the newest one.");
    }
    const { codes, hashes } = await makeBackupCodes();
    await ctx.db.patch(row._id, {
      totpSecret: row.totpPendingSecret,
      totpPendingSecret: undefined,
      totpEnabledAt: Date.now(),
      backupCodes: hashes,
    });
    await markSessionVerified(ctx);
    return { codes };
  },
});

export const disableTotp = mutation({
  args: { code: v.string() },
  handler: async (ctx, { code }) => {
    const me = await requireViewer(ctx);
    const row = await secretsFor(ctx, me.userId);
    if (!row.totpSecret) return null;
    if (!(await checkTotp(row.totpSecret, code))) throw new ConvexError("That code didn't work.");
    await ctx.db.patch(row._id, { totpSecret: undefined, totpEnabledAt: undefined, backupCodes: [] });
    return null;
  },
});

export const regenerateBackupCodes = mutation({
  args: {},
  handler: async (ctx) => {
    const me = await requireViewer(ctx);
    const row = await secretsFor(ctx, me.userId);
    if (!row.totpSecret) throw new ConvexError("Two-step verification is off.");
    const { codes, hashes } = await makeBackupCodes();
    await ctx.db.patch(row._id, { backupCodes: hashes });
    return { codes };
  },
});

/** The second sign-in step: an authenticator code or an unused backup code unlocks this session. */
export const verifySecondStep = mutation({
  args: { code: v.string() },
  handler: async (ctx, { code }) => {
    const viewer = await getViewer(ctx);
    if (!viewer) throw new ConvexError("Sign in to continue.");
    if (!viewer.mfaLocked) return { ok: true };
    const row = await secretsFor(ctx, viewer.userId);
    const digits = code.replace(/\D/g, "");
    if (digits.length === 6 && row.totpSecret && (await checkTotp(row.totpSecret, digits))) {
      await markSessionVerified(ctx);
      return { ok: true };
    }
    const hash = await sha256Hex(code.replace(/\W/g, "").toUpperCase());
    const backups = row.backupCodes || [];
    if (backups.includes(hash)) {
      await ctx.db.patch(row._id, { backupCodes: backups.filter((h) => h !== hash) });
      await markSessionVerified(ctx);
      return { ok: true, usedBackup: true, backupLeft: backups.length - 1 };
    }
    throw new ConvexError("That code didn't work. Check your authenticator app and try again.");
  },
});

/* ───────── password and sessions ───────── */

export const viewerForAction = internalQuery({
  args: {},
  handler: async (ctx) => {
    const viewer = await getViewer(ctx);
    if (!viewer || viewer.mfaLocked) return null;
    return { userId: viewer.userId, email: viewer.user.email || "", sessionId: viewer.sessionId };
  },
});

/**
 * Every other session and linked device signs in again with the new password. A native app's own
 * session keeps its device linked; the web app inside a shell (Mac, Windows, Linux) sends that
 * shell's deviceId, since its session isn't tied to the device's token.
 */
export const changePassword = action({
  args: { current: v.string(), next: v.string(), deviceId: v.optional(v.string()) },
  handler: async (ctx, { current, next, deviceId }) => {
    const me = await ctx.runQuery(internal.account.viewerForAction, {});
    if (!me) throw new ConvexError("Sign in to continue.");
    if (next.length < 8 || !/[A-Za-z]/.test(next) || !/\d/.test(next)) {
      throw new ConvexError("Use 8 or more characters, with at least one letter and one number.");
    }
    try {
      await retrieveAccount(ctx, { provider: "password", account: { id: me.email, secret: current } });
    } catch {
      throw new ConvexError("Your current password isn't right.");
    }
    await modifyAccountCredentials(ctx, { provider: "password", account: { id: me.email, secret: next } });
    // Device tokens first, so none can open a session after the sessions have ended.
    await ctx.runMutation(internal.devices.revokeLinked, { userId: me.userId, keepSession: me.sessionId ?? undefined, keepDeviceId: deviceId });
    await invalidateSessions(ctx, { userId: me.userId, except: me.sessionId ? [me.sessionId] : [] });
    return null;
  },
});

/**
 * Ends every session and linked device but the one calling. "Sign out everywhere" on the web and
 * iPhone/iPad then signs itself out; the Android app stays signed in ("Signed out everywhere else").
 */
export const signOutOtherSessions = action({
  args: {},
  handler: async (ctx) => {
    const me = await ctx.runQuery(internal.account.viewerForAction, {});
    if (!me) throw new ConvexError("Sign in to continue.");
    await ctx.runMutation(internal.devices.revokeLinked, { userId: me.userId, keepSession: me.sessionId ?? undefined });
    await invalidateSessions(ctx, { userId: me.userId, except: me.sessionId ? [me.sessionId] : [] });
    return null;
  },
});

/* ───────── invitations ───────── */

/** What an invite link points at. Public: the link itself is the secret. */
export const invitationPreview = query({
  args: { token: v.string() },
  handler: async (ctx, { token }) => {
    if (!token) return null;
    const inv = await ctx.db.query("invitations").withIndex("by_token", (q) => q.eq("token", token)).unique();
    if (!inv) return null;
    const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", inv.wsId)).unique();
    const inviter = inv.invitedBy ? await ctx.db.get(inv.invitedBy as Id<"users">) : null;
    const status = inv.status === "pending" && inv.expiresAt < Date.now() ? "expired" : inv.status;
    return {
      email: inv.email,
      role: inv.role,
      status,
      workspaceName: ws?.name ?? "a workspace",
      inviterName: inviter?.name ?? null,
    };
  },
});

async function joinWorkspace(ctx: MutationCtx, userId: Id<"users">, inv: { _id: Id<"invitations">; wsId: string; role: string; boardId?: string | null; invitedBy?: string }) {
  const existing = await roleIn(ctx, inv.wsId, userId);
  const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", inv.wsId)).unique();
  if (!existing) {
    const role = (["admin", "member", "guest"].includes(inv.role) ? inv.role : "member") as "admin" | "member" | "guest";
    if (ws) await assertSeatFree(ctx, ws, role);
    await ctx.db.insert("members", { wsId: inv.wsId, userId, role, joinedAt: Date.now() });
    if (role !== "guest") await scheduleSeatSync(ctx, inv.wsId);
    await audit(ctx, { wsId: inv.wsId, actorId: userId, action: "member.joined", targetId: userId, meta: { role, invitedBy: inv.invitedBy ?? null } });
  }
  if (inv.boardId) {
    const board = await ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", inv.boardId!)).unique();
    if (board && !board.memberIds.includes(userId)) {
      if (ws) await assertGuestRoom(ctx, ws, [...board.memberIds, userId]);
      await ctx.db.patch(board._id, { memberIds: [...board.memberIds, userId] });
    }
  }
  await ctx.db.patch(inv._id, { status: "accepted" });
  // Someone who joins a team skips onboarding: the workspace, people, and boards already exist.
  await ctx.db.patch(userId, { currentWorkspaceId: inv.wsId, onboarding: null });
}

/** Accept by invite link (any signed-in person holding the link) or from Settings (invitations sent to your email). */
export const acceptInvitation = mutation({
  args: { token: v.optional(v.string()), invitationId: v.optional(v.string()) },
  handler: async (ctx, { token, invitationId }) => {
    const me = await requireViewer(ctx);
    const inv = token
      ? await ctx.db.query("invitations").withIndex("by_token", (q) => q.eq("token", token)).unique()
      : invitationId
        ? await ctx.db.query("invitations").withIndex("by_cid", (q) => q.eq("cid", invitationId)).unique()
        : null;
    if (!inv) throw new ConvexError("That invitation doesn't exist anymore.");
    if (!token && inv.email !== (me.user.email || "").toLowerCase()) throw new ConvexError("That invitation is for someone else.");
    if (inv.status === "accepted" && (await roleIn(ctx, inv.wsId, me.userId))) return { wsId: inv.wsId };
    if (inv.status !== "pending") throw new ConvexError("That invitation is no longer active. Ask the owner to send a new one.");
    if (inv.expiresAt < Date.now()) {
      await ctx.db.patch(inv._id, { status: "expired" });
      throw new ConvexError("That invitation has expired. Ask the owner to send a new one.");
    }
    await joinWorkspace(ctx, me.userId, inv);
    return { wsId: inv.wsId };
  },
});

export const declineInvitation = mutation({
  args: { invitationId: v.string() },
  handler: async (ctx, { invitationId }) => {
    const me = await requireViewer(ctx);
    const inv = await ctx.db.query("invitations").withIndex("by_cid", (q) => q.eq("cid", invitationId)).unique();
    if (!inv || inv.email !== (me.user.email || "").toLowerCase()) return null;
    await ctx.db.patch(inv._id, { status: "revoked" });
    return null;
  },
});

/* ───────── files ───────── */

export const generateUploadUrl = mutation({
  args: {},
  handler: async (ctx) => {
    await requireViewer(ctx);
    return await ctx.storage.generateUploadUrl();
  },
});

/* ───────── deleting an account ───────── */

export const deleteAccount = mutation({
  args: { confirmEmail: v.string() },
  handler: async (ctx, { confirmEmail }) => {
    const me = await requireViewer(ctx);
    const email = (me.user.email || "").toLowerCase();
    if (confirmEmail.trim().toLowerCase() !== email) throw new ConvexError("That email doesn't match your account.");
    const blocking = await ownedSharedWorkspaces(ctx, me.userId);
    if (blocking.length) throw new ConvexError(`You own ${blocking[0].name}. Make someone else the owner first.`);
    await eraseAccount(ctx, me.userId);
    return null;
  },
});
