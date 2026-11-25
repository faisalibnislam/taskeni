import { v } from "convex/values";
import { query } from "./_generated/server";
import type { Doc } from "./_generated/dataModel";
import type { QueryCtx } from "./_generated/server";
import { getViewer, requireViewer, roleIn } from "./lib/viewer";
import { canSeeBoardWith, type Role } from "../src/shared/core";
import { boardsVotes } from "./lib/votes";
import { maskTask, visiblePlacements } from "./lib/placements";
import { readPrefs } from "./lib/prefs";

/*
 * Read side of the app. The client mirrors these results into one in-memory store with the
 * same shape the design prototype used (S.boards, S.tasks, …), keyed by each document's cid.
 *
 * Hot and cold data: the live workspace subscription carries open work and anything that
 * changed recently. Tasks completed (or archived) before `cutoff` (the client passes "60 days
 * ago", rounded to the day) are cold: they stay out of the always-on queries, which keeps
 * payloads small for big workspaces, and boards load them on demand (coldTasks).
 */
const isCold = (t: { done: boolean; completedAt?: number | null; archived?: boolean; updatedAt: number }, cutoff?: number) =>
  !!cutoff && ((t.done && (t.completedAt ?? t.updatedAt) < cutoff) || (!!t.archived && t.updatedAt < cutoff));
const MAX_BOARDS = 500;
const MAX_LISTS = 3000;
const MAX_TASKS = 8000;
const MAX_THREAD_ROWS = 20000;
// Archived rows count too, so the inbox keeps a longer tail than it shows at once.
const MAX_NOTIFICATIONS = 600;
const MAX_CATEGORIES = 100;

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
      .first();
    const sessionStartedAt = viewer.sessionId ? (await ctx.db.get(viewer.sessionId))?._creationTime ?? null : null;
    // People who only use Google or Apple have no password to change.
    const hasPassword = !!(await ctx.db
      .query("authAccounts")
      .withIndex("userIdAndProvider", (q) => q.eq("userId", userId).eq("provider", "password"))
      .first());

    return {
      signedIn: true as const,
      mfaRequired: false as const,
      userId: userId as string,
      users,
      workspaces,
      myInvitations,
      // Preferences come from myPrefs (their own subscription): a preference change (every task
      // opened records "seen") then re-sends only them, not every profile. Kept here for app
      // versions from before the split.
      prefs: (user.prefs as Record<string, unknown> | undefined) ?? {},
      // A saved workspace the person no longer belongs to (left, removed, or deleted) falls back to
      // one they do belong to, so the app never opens onto a workspace it can't read.
      currentWorkspaceId: user.currentWorkspaceId && workspaces[user.currentWorkspaceId] ? user.currentWorkspaceId : (Object.keys(workspaces)[0] ?? null),
      onboarding: user.onboarding ?? null,
      account: {
        email: user.email || "",
        verified: !!user.emailVerificationTime,
        tfa: secrets?.totpSecret
          ? { enabled: true, enabledAt: secrets.totpEnabledAt ?? null, backupLeft: (secrets.backupCodes || []).length }
          : null,
        sessionStartedAt,
        hasPassword,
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
  return { viewer, role, boards: mine, ids: new Set(mine.map((b) => b.cid)), byId: new Map(mine.map((b) => [b.cid, b])) };
}

/*
 * One task on several boards (lib/placements.ts): the placements on boards the viewer can see
 * (archived boards' don't count), and the ids of the tasks they show. A placed task whose home
 * board the viewer can't see is sent masked: no home column or column history.
 */
async function placedScope(ctx: QueryCtx, wsId: string, scope: NonNullable<Awaited<ReturnType<typeof visibleBoards>>>) {
  const rows = await visiblePlacements(ctx, wsId, scope.byId);
  return { rows, taskIds: new Set(rows.map((p) => p.taskId)) };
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
    // Sidebar: the workspace's categories (everyone sees all of them; each person only sees the
    // boards in them they can see) and the viewer's own starred boards, as { id: boardCid, order }.
    const categories = (
      await ctx.db
        .query("boardCategories")
        .withIndex("by_ws", (q) => q.eq("wsId", wsId))
        .take(MAX_CATEGORIES)
    ).map(strip);
    const stars = (
      await ctx.db
        .query("boardStars")
        .withIndex("by_user_and_ws", (q) => q.eq("userId", scope.viewer.userId).eq("wsId", wsId))
        .take(MAX_BOARDS)
    )
      .filter((s) => scope.ids.has(s.boardId))
      .map((s) => ({ id: s.boardId, order: s.order }));
    return {
      boards: scope.boards.map(strip),
      lists: lists.map(strip),
      series: series.map(strip),
      invitations,
      categories,
      stars,
    };
  },
});

async function withUrls(ctx: QueryCtx, t: Doc<"tasks">) {
  const attachments = [];
  for (const a of t.attachments) attachments.push({ ...a, url: a.storageId ? await ctx.storage.getUrl(a.storageId) : null });
  return { ...strip(t), attachments };
}

/*
 * Hot tasks come from two ranges of `by_ws_and_settledAt`: settled on or after the cutoff
 * (OPEN tasks sort last, so they're included), plus rows written before `settledAt` existed.
 * Edits to hot tasks never touch the cold range, so they don't re-run cold reads, and the
 * always-on query no longer reads every finished task the workspace ever had.
 */
async function hotTaskRows(ctx: QueryCtx, wsId: string, cutoff?: number) {
  if (!cutoff) return await ctx.db.query("tasks").withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(MAX_TASKS);
  const legacy = (
    await ctx.db.query("tasks").withIndex("by_ws_and_settledAt", (q) => q.eq("wsId", wsId).eq("settledAt", undefined)).take(MAX_TASKS)
  ).filter((t) => !isCold(t, cutoff));
  const hot = await ctx.db
    .query("tasks")
    .withIndex("by_ws_and_settledAt", (q) => q.eq("wsId", wsId).gte("settledAt", cutoff))
    .take(MAX_TASKS - legacy.length);
  return legacy.concat(hot);
}

async function coldTaskRows(ctx: QueryCtx, wsId: string, cutoff: number) {
  const legacy = (
    await ctx.db.query("tasks").withIndex("by_ws_and_settledAt", (q) => q.eq("wsId", wsId).eq("settledAt", undefined)).take(MAX_TASKS)
  ).filter((t) => isCold(t, cutoff));
  const cold = await ctx.db
    .query("tasks")
    .withIndex("by_ws_and_settledAt", (q) => q.eq("wsId", wsId).gte("settledAt", 0).lt("settledAt", cutoff))
    .take(MAX_TASKS);
  return legacy.concat(cold);
}

/** Every hot task on the boards the viewer can see, with signed URLs for uploaded files. */
export const workspaceTasks = query({
  args: { wsId: v.string(), cutoff: v.optional(v.number()) },
  handler: async (ctx, { wsId, cutoff }) => {
    const scope = await visibleBoards(ctx, wsId);
    if (!scope) return null;
    const placed = await placedScope(ctx, wsId, scope);
    const out = [];
    for (const t of await hotTaskRows(ctx, wsId, cutoff)) {
      if (t.deletedAt || isCold(t, cutoff)) continue;
      if (scope.ids.has(t.boardId)) out.push(await withUrls(ctx, t));
      else if (placed.taskIds.has(t.cid)) out.push(maskTask(await withUrls(ctx, t)));
    }
    return out;
  },
});

/** How many cold tasks each board has (for "Show older completed tasks"). */
export const coldCounts = query({
  args: { wsId: v.string(), cutoff: v.number() },
  handler: async (ctx, { wsId, cutoff }) => {
    const scope = await visibleBoards(ctx, wsId);
    if (!scope) return {};
    const counts: Record<string, number> = {};
    for (const t of await coldTaskRows(ctx, wsId, cutoff)) if (scope.ids.has(t.boardId) && !t.deletedAt) counts[t.boardId] = (counts[t.boardId] ?? 0) + 1;
    return counts;
  },
});

/** Cold tasks of the boards someone opened "older" on, with their comments and history. */
export const coldTasks = query({
  args: { wsId: v.string(), boardIds: v.array(v.string()), cutoff: v.number() },
  handler: async (ctx, { wsId, boardIds, cutoff }) => {
    const scope = await visibleBoards(ctx, wsId);
    if (!scope) return { tasks: [], comments: [], activity: [] };
    const tasks = [];
    const comments = [];
    const activity = [];
    for (const boardId of boardIds.slice(0, 20)) {
      if (!scope.ids.has(boardId)) continue;
      const rows = await ctx.db.query("tasks").withIndex("by_board", (q) => q.eq("boardId", boardId)).take(4000);
      for (const t of rows) {
        if (t.deletedAt || !isCold(t, cutoff)) continue;
        tasks.push(await withUrls(ctx, t));
        for (const c of await ctx.db.query("comments").withIndex("by_task", (q) => q.eq("taskId", t.cid)).take(500)) comments.push(strip(c));
        for (const a of await ctx.db.query("activity").withIndex("by_task", (q) => q.eq("taskId", t.cid)).take(500)) activity.push(strip(a));
      }
    }
    return { tasks, comments, activity };
  },
});

/*
 * Comments and history are two subscriptions so that logging a change (an activity row on
 * nearly every edit) doesn't re-read every comment. Rows for tasks that aren't loaded are
 * ignored by the client, so neither query needs the cold set. History covers the last
 * `since` window (the client passes its 60-day cutoff); older history arrives with a board's
 * older tasks (coldTasks).
 */
const MAX_ACTIVITY = 6000;

// `placed`: tasks shown on a board the viewer sees through a placement; their comments come too (one thread).
async function commentRows(ctx: QueryCtx, wsId: string, ids: Set<string>, placed?: Set<string>) {
  return (await ctx.db.query("comments").withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(MAX_THREAD_ROWS)).filter((c) => ids.has(c.boardId) || !!placed?.has(c.taskId));
}

async function activityRows(ctx: QueryCtx, wsId: string, ids: Set<string>, since?: number) {
  return (
    await ctx.db
      .query("activity")
      .withIndex("by_ws_and_at", (q) => q.eq("wsId", wsId).gte("at", since ?? 0))
      .order("desc")
      .take(MAX_ACTIVITY)
  ).filter((a) => ids.has(a.boardId));
}

/*
 * Votes on boards with Votes on, one entry per task: who in the workspace voted (user ids) and how
 * many visitors did (never who). Its own subscription, so a vote doesn't re-send every task; one
 * index range per board, never a read per task.
 */
export const workspaceVotes = query({
  args: { wsId: v.string() },
  handler: async (ctx, { wsId }) => {
    const scope = await visibleBoards(ctx, wsId);
    if (!scope) return null;
    // One tally row per voted task (lib/votes.ts), within one read budget for the whole workspace.
    return Object.values(await boardsVotes(ctx, scope.boards.filter((b) => b.votes && !b.archived).map((b) => b.cid)));
  },
});

/*
 * Where tasks also show ("Also show on…"): placements on boards the viewer can see, not archived.
 * Its own subscription, so dragging a placed card doesn't re-send every task. History (activity)
 * stays with the home board: its lines name the home board's columns.
 */
export const workspacePlacements = query({
  args: { wsId: v.string() },
  handler: async (ctx, { wsId }) => {
    const scope = await visibleBoards(ctx, wsId);
    if (!scope) return null;
    return (await placedScope(ctx, wsId, scope)).rows.map((p) => ({
      id: p.cid, taskId: p.taskId, boardId: p.boardId, listId: p.listId, order: p.order,
      createdBy: p.createdBy, createdAt: p.createdAt, listEnteredAt: p.listEnteredAt ?? p.createdAt,
    }));
  },
});

export const workspaceComments = query({
  args: { wsId: v.string() },
  handler: async (ctx, { wsId }) => {
    const scope = await visibleBoards(ctx, wsId);
    if (!scope) return null;
    const placed = await placedScope(ctx, wsId, scope);
    return (await commentRows(ctx, wsId, scope.ids, placed.taskIds)).map(strip);
  },
});

export const workspaceActivity = query({
  args: { wsId: v.string(), since: v.optional(v.number()) },
  handler: async (ctx, { wsId, since }) => {
    const scope = await visibleBoards(ctx, wsId);
    if (!scope) return null;
    return (await activityRows(ctx, wsId, scope.ids, since)).map(strip);
  },
});

/**
 * The Activities page for a date range reaching past what the app holds (60 days): the history and
 * comments in [from, to) on boards I can see, newest first, with a few fields of each task they're
 * on (older finished tasks aren't in the app). `truncated` when the range has more than one read.
 */
export const activityRange = query({
  args: { wsId: v.string(), from: v.number(), to: v.number() },
  handler: async (ctx, { wsId, from, to }) => {
    const scope = await visibleBoards(ctx, wsId);
    if (!scope) return null;
    const rows = await ctx.db
      .query("activity")
      .withIndex("by_ws_and_at", (q) => q.eq("wsId", wsId).gte("at", from).lt("at", to))
      .order("desc")
      .take(MAX_ACTIVITY);
    const activity = rows.filter((a) => scope.ids.has(a.boardId));
    const comments = (await commentRows(ctx, wsId, scope.ids)).filter((c) => c.createdAt >= from && c.createdAt < to);
    const taskIds = [...new Set([...activity.map((a) => a.taskId), ...comments.map((c) => c.taskId)])].slice(0, 3000);
    const tasks = [];
    for (const id of taskIds) {
      const t = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", id)).unique();
      if (!t || t.deletedAt || !scope.ids.has(t.boardId)) continue;
      tasks.push({ id: t.cid, key: t.key, title: t.title, boardId: t.boardId, listId: t.listId, assigneeIds: t.assigneeIds, followers: t.followers, done: t.done, archived: !!t.archived, settledAt: t.settledAt ?? null });
    }
    return {
      activity: activity.map(strip),
      comments: comments.map((c) => ({ id: c.cid, taskId: c.taskId, authorId: c.authorId, body: c.body, createdAt: c.createdAt })),
      tasks,
      truncated: rows.length === MAX_ACTIVITY,
    };
  },
});

/** Both at once, for app versions from before the split (installed PWAs update on next load). */
export const workspaceThreads = query({
  args: { wsId: v.string(), cutoff: v.optional(v.number()) },
  handler: async (ctx, { wsId, cutoff }) => {
    const scope = await visibleBoards(ctx, wsId);
    if (!scope) return null;
    const comments = await commentRows(ctx, wsId, scope.ids);
    const activity = await activityRows(ctx, wsId, scope.ids, cutoff);
    return { comments: comments.map(strip), activity: activity.map(strip) };
  },
});

/** The viewer's preferences (lib/prefs.ts), on their own so changing one re-sends only them. */
export const myPrefs = query({
  args: {},
  handler: async (ctx) => {
    const viewer = await getViewer(ctx);
    if (!viewer || viewer.mfaLocked) return null;
    return await readPrefs(ctx, viewer.userId, viewer.user);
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
