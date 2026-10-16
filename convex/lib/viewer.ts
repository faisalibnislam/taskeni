import { getAuthSessionId, getAuthUserId } from "@convex-dev/auth/server";
import { ConvexError } from "convex/values";
import type { Doc, Id } from "../_generated/dataModel";
import type { MutationCtx, QueryCtx } from "../_generated/server";
import { canSeeBoardWith, type Role } from "../../src/shared/core";

type Ctx = QueryCtx | MutationCtx;

export type Viewer = {
  userId: Id<"users">;
  sessionId: Id<"authSessions"> | null;
  user: Doc<"users">;
  /** True when the account has two-step verification on and this session hasn't passed it yet. */
  mfaLocked: boolean;
};

/** The signed-in person, or null. Does not enforce the second step. */
export async function getViewer(ctx: Ctx): Promise<Viewer | null> {
  const userId = await getAuthUserId(ctx);
  if (!userId) return null;
  const user = await ctx.db.get(userId);
  if (!user || user.deleted || user.suspendedAt) return null;
  const sessionId = await getAuthSessionId(ctx);
  // Signed out from elsewhere (Settings, or an admin's "sign out everywhere"): the token outlives the session.
  if (sessionId && !(await ctx.db.get(sessionId))) return null;
  const secrets = await ctx.db
    .query("userSecrets")
    .withIndex("by_user", (q) => q.eq("userId", userId))
    .first();
  let mfaLocked = false;
  if (secrets?.totpSecret) {
    const passed = sessionId
      ? await ctx.db
          .query("sessionMfa")
          .withIndex("by_session", (q) => q.eq("sessionId", sessionId))
          .unique()
      : null;
    mfaLocked = !passed;
  }
  return { userId, sessionId, user, mfaLocked };
}

/** The signed-in person with every gate passed; throws otherwise. Use for all app data access. */
export async function requireViewer(ctx: Ctx): Promise<Viewer> {
  const viewer = await getViewer(ctx);
  if (!viewer) throw new ConvexError("Sign in to continue.");
  if (viewer.mfaLocked) throw new ConvexError("Enter the code from your authenticator app to continue.");
  return viewer;
}

export async function roleIn(ctx: Ctx, wsId: string, userId: Id<"users">): Promise<Role | null> {
  const m = await ctx.db
    .query("members")
    .withIndex("by_ws_and_user", (q) => q.eq("wsId", wsId).eq("userId", userId))
    .unique();
  return m ? m.role : null;
}

export async function requireRole(ctx: Ctx, wsId: string, userId: Id<"users">, allowed?: Role[]): Promise<Role> {
  const role = await roleIn(ctx, wsId, userId);
  if (!role) throw new ConvexError("You're not a member of this workspace.");
  if (allowed && !allowed.includes(role)) throw new ConvexError("Only the workspace owner or an admin can do that.");
  return role;
}

export async function workspaceByCid(ctx: Ctx, cid: string) {
  return await ctx.db
    .query("workspaces")
    .withIndex("by_cid", (q) => q.eq("cid", cid))
    .unique();
}

export async function boardByCid(ctx: Ctx, cid: string) {
  return await ctx.db
    .query("boards")
    .withIndex("by_cid", (q) => q.eq("cid", cid))
    .unique();
}

/** Throws unless the viewer can see the board. Returns the board and the viewer's workspace role. */
export async function requireBoard(ctx: Ctx, boardCid: string, userId: Id<"users">) {
  const board = await boardByCid(ctx, boardCid);
  if (!board) throw new ConvexError("That board no longer exists.");
  const role = await roleIn(ctx, board.wsId, userId);
  if (!canSeeBoardWith(board, role, userId)) throw new ConvexError("You don't have access to this board.");
  return { board, role: role as Role };
}
