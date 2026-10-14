import { v } from "convex/values";
import { query } from "./_generated/server";
import type { Doc } from "./_generated/dataModel";
import type { QueryCtx } from "./_generated/server";
import { getViewer, requireViewer, roleIn } from "./lib/viewer";
import { canSeeBoardWith, type Role } from "../src/shared/core";

/*
 * Read side of the app. The client mirrors these results into one in-memory store with the
 * same shape the design prototype used (S.boards, S.tasks, …), keyed by each document's cid.
 *
 * Limits: a workspace is loaded whole (up to the caps below), which suits teams with a few
 * thousand tasks. Larger workspaces would need paging per board.
 */
const MAX_BOARDS = 500;
const MAX_LISTS = 3000;
const MAX_TASKS = 8000;
const MAX_THREAD_ROWS = 20000;
const MAX_NOTIFICATIONS = 300;

function strip<T extends { _id: unknown; _creationTime: number; cid: string }>(d: T) {
  const { _id, _creationTime, cid, ...rest } = d;
  void _id;
  void _creationTime;
  return { id: cid, ...rest };
}

function profileOf(u: Doc<"users">) {
  return {
    id: u._id as string,
    name: u.deleted ? "Deleted user" : u.name || (u.email ? u.email.split("@")[0] : "Teammate"),
    email: u.deleted ? "" : u.email || "",
    title: u.title || "",
    color: u.color || "gray",
    avatar: u.avatar || undefined,
    timezone: u.timezone || undefined,
    deleted: u.deleted || undefined,
  };
}

/** Everything about the signed-in person: profile, account flags, workspaces and their people. */
export const bootstrap = query({
  args: {},
  handler: async (ctx) => {
    const viewer = await getViewer(ctx);
    if (!viewer) return { signedIn: false as const };
    if (viewer.mfaLocked) return { signedIn: true as const, mfaRequired: true as const, email: viewer.user.email || "" };
    const { user, userId } = viewer;

    const memberships = await ctx.db
      .query("members")
      .withIndex("by_user", (q) => q.eq("userId", userId))
      .take(200);
    const workspaces: Record<string, unknown> = {};
    const users: Record<string, ReturnType<typeof profileOf>> = { [userId]: profileOf(user) };
    for (const m of memberships) {
      const ws = await ctx.db
        .query("workspaces")
        .withIndex("by_cid", (q) => q.eq("cid", m.wsId))
        .unique();
      if (!ws) continue;
      const people = await ctx.db
        .query("members")
        .withIndex("by_ws", (q) => q.eq("wsId", ws.cid))
        .take(1000);
      const roles: Record<string, Role> = {};
      const memberIds: string[] = [];
      for (const p of people) {
        roles[p.userId] = p.role;
        memberIds.push(p.userId);
        if (!users[p.userId]) {
          const u = await ctx.db.get(p.userId);
          if (u) users[p.userId] = profileOf(u);
        }
      }
      workspaces[ws.cid] = { ...strip(ws), roles, memberIds };
    }

    // Pending invitations addressed to this person, with enough of the workspace to show its name.
    const myInvitations = [];
    if (user.email) {
      const invs = await ctx.db
        .query("invitations")
        .withIndex("by_email", (q) => q.eq("email", user.email!.toLowerCase()))
        .take(50);
      for (const inv of invs) {
        if (inv.status !== "pending") continue;
        const ws = await ctx.db
          .query("workspaces")
          .withIndex("by_cid", (q) => q.eq("cid", inv.wsId))
          .unique();
        if (!ws) continue;
        if (!workspaces[ws.cid]) {
          workspaces[ws.cid] = { ...strip(ws), roles: {}, memberIds: [], invitedOnly: true };
        }
        const { token, ...rest } = strip(inv);
        void token;
        myInvitations.push(rest);
        if (inv.invitedBy && !users[inv.invitedBy]) {
          const u = await ctx.db.get(inv.invitedBy as never);
          if (u) users[inv.invitedBy] = profileOf(u as Doc<"users">);
        }
      }
    }

    const secrets = await ctx.db
      .query("userSecrets")
      .withIndex("by_user", (q) => q.eq("userId", userId))
      .unique();
    const sessionStartedAt = viewer.sessionId ? (await ctx.db.get(viewer.sessionId))?._creationTime ?? null : null;

    return {
      signedIn: true as const,
      mfaRequired: false as const,
      userId: userId as string,
      users,
      workspaces,
      myInvitations,
      prefs: user.prefs ?? {},
      currentWorkspaceId: user.currentWorkspaceId ?? null,
      onboarding: user.onboarding ?? null,
      account: {
        email: user.email || "",
        verified: !!user.emailVerificationTime,
        tfa: secrets?.totpSecret
          ? { enabled: true, enabledAt: secrets.totpEnabledAt ?? null, backupLeft: (secrets.backupCodes || []).length }
          : null,
        sessionStartedAt,
      },
    };
  },
});

async function visibleBoards(ctx: QueryCtx, wsId: string) {
  const viewer = await requireViewer(ctx);
  const role = await roleIn(ctx, wsId, viewer.userId);
  if (!role) return null;
  const boards = await ctx.db
    .query("boards")
    .withIndex("by_ws", (q) => q.eq("wsId", wsId))
    .take(MAX_BOARDS);
  const mine = boards.filter((b) => canSeeBoardWith(b, role, viewer.userId));
  return { viewer, role, boards: mine, ids: new Set(mine.map((b) => b.cid)) };
}

/** Boards, lists, recurring series, and invitations for one workspace. */
export const workspaceCore = query({
  args: { wsId: v.string() },
  handler: async (ctx, { wsId }) => {
    const scope = await visibleBoards(ctx, wsId);
    if (!scope) return null;
    const lists = (
      await ctx.db
        .query("lists")
        .withIndex("by_ws", (q) => q.eq("wsId", wsId))
        .take(MAX_LISTS)
    ).filter((l) => scope.ids.has(l.boardId));
    const series = (
      await ctx.db
        .query("series")
        .withIndex("by_ws", (q) => q.eq("wsId", wsId))
        .take(MAX_LISTS)
    ).filter((s) => scope.ids.has(s.boardId));
    const canManage = scope.role === "owner" || scope.role === "admin";
    const invitations = (
      await ctx.db
        .query("invitations")
        .withIndex("by_ws", (q) => q.eq("wsId", wsId))
        .take(500)
    ).map((i) => {
      const out = strip(i);
      // Invite links are only for the people who can manage invitations.
      return canManage ? out : { ...out, token: undefined };
    });
    return {
      boards: scope.boards.map(strip),
      lists: lists.map(strip),
      series: series.map(strip),
      invitations,
    };
  },
});

/** Every task on the boards the viewer can see, with signed URLs for uploaded files. */
export const workspaceTasks = query({
  args: { wsId: v.string() },
  handler: async (ctx, { wsId }) => {
    const scope = await visibleBoards(ctx, wsId);
    if (!scope) return null;
    const tasks = await ctx.db
      .query("tasks")
      .withIndex("by_ws", (q) => q.eq("wsId", wsId))
      .take(MAX_TASKS);
    const out = [];
    for (const t of tasks) {
      if (!scope.ids.has(t.boardId) || t.deletedAt) continue;
      const attachments = [];
      for (const a of t.attachments) {
        attachments.push({ ...a, url: a.storageId ? await ctx.storage.getUrl(a.storageId) : null });
      }
      out.push({ ...strip(t), attachments });
    }
    return out;
  },
});

/** Comments and activity history for the visible boards. */
export const workspaceThreads = query({
  args: { wsId: v.string() },
  handler: async (ctx, { wsId }) => {
    const scope = await visibleBoards(ctx, wsId);
    if (!scope) return null;
    const comments = (
      await ctx.db
        .query("comments")
        .withIndex("by_ws", (q) => q.eq("wsId", wsId))
        .take(MAX_THREAD_ROWS)
    ).filter((c) => scope.ids.has(c.boardId));
    const activity = (
      await ctx.db
        .query("activity")
        .withIndex("by_ws", (q) => q.eq("wsId", wsId))
        .take(MAX_THREAD_ROWS)
    ).filter((a) => scope.ids.has(a.boardId));
    return { comments: comments.map(strip), activity: activity.map(strip) };
  },
});

/** The viewer's inbox, newest first. */
export const myNotifications = query({
  args: {},
  handler: async (ctx) => {
    const viewer = await getViewer(ctx);
    if (!viewer || viewer.mfaLocked) return [];
    const rows = await ctx.db
      .query("notifications")
      .withIndex("by_user", (q) => q.eq("userId", viewer.userId))
      .order("desc")
      .take(MAX_NOTIFICATIONS);
    return rows.map(strip);
  },
});
