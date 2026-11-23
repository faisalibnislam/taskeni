import { ConvexError, v } from "convex/values";
import { internalMutation, internalQuery } from "./_generated/server";
import type { MutationCtx, QueryCtx } from "./_generated/server";
import type { Doc, Id } from "./_generated/dataModel";
import { actorFor, applyOps, type Op } from "./lib/service";
import { findBoard, findTask, listsOf, scopeFor, taskSummary, type Scope } from "./lib/reads";
import { OPEN } from "./lib/settled";
import { appUrl } from "./lib/email";
import { planFor } from "./lib/plan";
import { aiConfigured } from "./lib/gemini";
import { addNoteBy, noteBody, notesBy, ownNote, rankingFor } from "./team";
import { addDays, todayInZone, uid } from "../src/shared/core";
import { boardColorOf } from "../src/shared/boardColors";
import { BANDS, bandReason, boardStatus, byUrgency, loadOf } from "../src/shared/team";
import { commentFor, inboxPage, inboxRows, inboxUnreadCount, inboxUnreadRows } from "./lib/inbox";
import { clearReminderFor, setReminderFor } from "./inbox";

/*
 * Reads and small writes for the iOS and Mac apps (REST: convex/rest.ts, with the device's API
 * token). Shaped for one round trip per screen. Same visibility rules as the web app: everything
 * goes through the token's workspace scope (boards the person can see), writes through applyOps.
 */

const base = { userId: v.id("users"), tokenWs: v.string() };

type Person = { id: string; name: string; color: string; avatar: string | null };

async function peopleById(ctx: QueryCtx, ids: string[]): Promise<Map<string, Person>> {
  const out = new Map<string, Person>();
  for (const id of [...new Set(ids)].slice(0, 200)) {
    const u = await ctx.db.get(id as Id<"users">);
    if (!u) continue;
    out.set(id, {
      id,
      name: u.deleted ? "Deleted user" : u.name || (u.email ? u.email.split("@")[0] : "Teammate"),
      color: u.color || "gray",
      // Data-URL avatars are small; remote avatars aren't used. Leave large ones out of list payloads.
      avatar: u.avatar && u.avatar.length < 60_000 ? u.avatar : null,
    });
  }
  return out;
}

/** Open tasks (and recently settled ones) in the workspace that the person can see. */
async function liveTasks(ctx: QueryCtx, s: Scope, since: number) {
  const legacy = await ctx.db.query("tasks").withIndex("by_ws_and_settledAt", (q) => q.eq("wsId", s.wsId).eq("settledAt", undefined)).take(4000);
  const recent = await ctx.db.query("tasks").withIndex("by_ws_and_settledAt", (q) => q.eq("wsId", s.wsId).gte("settledAt", since)).take(8000);
  return legacy.concat(recent).filter((t) => s.boards.has(t.boardId) && !t.deletedAt && !t.archived);
}

const isOpen = (t: Doc<"tasks">) => !t.done && (t.settledAt === undefined || t.settledAt === OPEN);

export const home = internalQuery({
  args: { ...base, now: v.number() },
  handler: async (ctx, a) => {
    const s = await scopeFor(ctx, a.userId, a.tokenWs);
    const today = todayInZone(s.ws.timezone, a.now);
    const weekEnd = addDays(today, 7);
    const tasks = await liveTasks(ctx, s, a.now - 30 * 86400e3);
    const mine = tasks.filter((t) => t.assigneeIds.includes(a.userId));
    const open = mine.filter(isOpen);
    const byDue = (x: Doc<"tasks">, y: Doc<"tasks">) => (x.dueDate ?? "9999").localeCompare(y.dueDate ?? "9999") || (x.dueTime ?? "99").localeCompare(y.dueTime ?? "99") || x.order - y.order;
    const pick = async (rows: Doc<"tasks">[], n: number) => Promise.all(rows.sort(byDue).slice(0, n).map((t) => taskSummary(ctx, s, t)));
    const overdue = open.filter((t) => t.dueDate && t.dueDate < today);
    const dueToday = open.filter((t) => t.dueDate === today);
    const upcoming = open.filter((t) => t.dueDate && t.dueDate > today && t.dueDate <= weekEnd);
    const later = open.filter((t) => !t.dueDate || t.dueDate > weekEnd);
    const doneToday = mine.filter((t) => t.done && (t.completedAt ?? 0) >= a.now - 18 * 3600e3);
    // Starred is personal: my own stars, in my order, first.
    const stars = new Map(
      (await ctx.db.query("boardStars").withIndex("by_user_and_ws", (q) => q.eq("userId", a.userId).eq("wsId", s.wsId)).take(500)).map((r) => [r.boardId, r.order]),
    );
    const boards = [];
    for (const b of s.boards.values()) {
      if (b.archived) continue;
      const rows = tasks.filter((t) => t.boardId === b.cid);
      const bOpen = rows.filter(isOpen);
      boards.push({
        id: b.cid, name: b.name, icon: b.icon ?? "columns-3", color: boardColorOf(b).key, color_hex: boardColorOf(b).hex, private: b.visibility === "private", starred: stars.has(b.cid),
        open: bOpen.length, done: rows.length - bOpen.length, overdue: bOpen.filter((t) => t.dueDate && t.dueDate < today).length,
        // The web sidebar's grouping: the board's category and its shared place in the sidebar.
        category_id: b.categoryId ?? null, sidebar_order: b.sidebarOrder ?? null, star_order: stars.get(b.cid) ?? null,
        description: (b.description ?? "").slice(0, 200), category: null as string | null,
      });
    }
    boards.sort((x, y) => Number(y.starred) - Number(x.starred) || (stars.get(x.id) ?? 0) - (stars.get(y.id) ?? 0) || x.name.localeCompare(y.name));
    // Sidebar categories (shared groups of boards), in the workspace's order.
    const categories = (await ctx.db.query("boardCategories").withIndex("by_ws", (q) => q.eq("wsId", s.wsId)).take(200))
      .sort((x, y) => x.order - y.order || x.name.localeCompare(y.name))
      .map((c) => ({ id: c.cid, name: c.name }));
    const catName = new Map(categories.map((c) => [c.id, c.name]));
    for (const b of boards) b.category = b.category_id ? catName.get(b.category_id) ?? null : null;
    const me = (await peopleById(ctx, [a.userId])).get(a.userId);
    const user = await ctx.db.get(a.userId);
    // My running time-tracking timer, if any (one per person, like the web app).
    const running = tasks.find((t) => t.timer && typeof t.timer === "object" && (t.timer as { userId?: string }).userId === a.userId);
    return {
      today,
      workspace: { id: s.wsId, name: s.ws.name, role: s.role, plan: planFor(s.ws).id, avatar: s.ws.avatar ?? null },
      me: { ...me, email: user?.email ?? "" },
      counts: {
        overdue: overdue.length, today: dueToday.length, upcoming: upcoming.length, later: later.length, done_today: doneToday.length,
        // Home's "Assigned to you" gauge: my tasks, open and recently done.
        assigned: mine.length, assigned_done: mine.length - open.length,
      },
      overdue: await pick(overdue, 50),
      due_today: await pick(dueToday, 50),
      upcoming: await pick(upcoming, 50),
      later: await pick(later, 30),
      boards,
      categories,
      // The Inbox's own count (lib/inbox.ts): kinds I keep, tasks I can see, not archived.
      unread: await inboxUnreadCount(ctx, a.userId, s.wsId, s.boards),
      running_timer: running
        ? { id: running.cid, key: running.key, title: running.title, board: s.boards.get(running.boardId)?.name ?? "", board_id: running.boardId, started_at: (running.timer as { startedAt?: number }).startedAt ?? null }
        : null,
    };
  },
});

export const boardDetail = internalQuery({
  args: { ...base, board: v.string(), now: v.number(), includeTasks: v.optional(v.boolean()) },
  handler: async (ctx, a) => {
    const s = await scopeFor(ctx, a.userId, a.tokenWs);
    const b = findBoard(s, a.board);
    const today = todayInZone(s.ws.timezone, a.now);
    const lists = await listsOf(ctx, b);
    const tasks = (await ctx.db.query("tasks").withIndex("by_board", (q) => q.eq("boardId", b.cid)).take(4000)).filter((t) => !t.deletedAt && !t.archived);
    const members = await ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", s.wsId)).take(1000);
    const visible = members.filter((m) => b.visibility !== "private" || b.memberIds.includes(m.userId)).map((m) => m.userId as string);
    const people = await peopleById(ctx, visible);
    return {
      id: b.cid, name: b.name, description: b.description ?? "", icon: b.icon ?? "columns-3", color: boardColorOf(b).key, color_hex: boardColorOf(b).hex, private: b.visibility === "private",
      completion_list_id: b.completionListId ?? null,
      lists: lists.map((l) => ({ id: l.cid, name: l.name, open: tasks.filter((t) => t.listId === l.cid && !t.done).length, total: tasks.filter((t) => t.listId === l.cid).length, wip_limit: l.wipLimit ?? null })),
      labels: b.labels.map((l) => ({ id: l.id, name: l.name, tone: l.tone })),
      people: [...people.values()],
      open: tasks.filter((t) => !t.done).length,
      done: tasks.filter((t) => t.done).length,
      overdue: tasks.filter((t) => !t.done && t.dueDate && t.dueDate < today).length,
      url: appUrl(`/b/${b.cid}`),
      // The apps' board views (Board, List, Calendar, Timeline, Table): every task, in list order.
      ...(a.includeTasks ? { tasks: await boardTaskRows(ctx, tasks, lists.map((l) => l.cid)) } : {}),
    };
  },
});

/** The fields a board view shows for each task, ordered by list, then position. */
async function boardTaskRows(ctx: QueryCtx, tasks: Doc<"tasks">[], listOrder: string[]) {
  const listIndex = new Map(listOrder.map((id, i) => [id, i]));
  const children = new Map<string, { done: number; total: number }>();
  for (const t of tasks) {
    if (!t.parentId) continue;
    const c = children.get(t.parentId) ?? { done: 0, total: 0 };
    c.total += 1;
    if (t.done) c.done += 1;
    children.set(t.parentId, c);
  }
  const rows = tasks
    .filter((t) => listIndex.has(t.listId))
    .sort((x, y) => listIndex.get(x.listId)! - listIndex.get(y.listId)! || x.order - y.order);
  const out = [];
  for (const t of rows) {
    const items = t.checklists.flatMap((c) => c.items);
    const sub = children.get(t.cid);
    const cover = t.coverAttachmentId ? t.attachments.find((f) => f.id === t.coverAttachmentId) : undefined;
    out.push({
      id: t.cid, key: t.key, title: t.title, list_id: t.listId, order: t.order, done: t.done,
      priority: t.priority ?? "none", due_date: t.dueDate ?? null, due_time: t.dueTime ?? null, start_date: t.startDate ?? null,
      assignee_ids: t.assigneeIds, label_ids: t.labelIds,
      checklist_done: items.filter((i) => i.done).length, checklist_total: items.length,
      subtasks_done: sub?.done ?? 0, subtasks_total: sub?.total ?? 0, parent_id: t.parentId ?? null,
      files: t.attachments.length,
      cover_url: cover?.storageId && (cover.mime ?? "").startsWith("image/") ? await ctx.storage.getUrl(cover.storageId) : null,
      created_at: t.createdAt, completed_at: t.completedAt ?? null,
    });
  }
  return out;
}

/**
 * Moves a task to a position in a list (index counts the list's other tasks; omitted = the end),
 * like dragging it in the web app: the list is renumbered, and moving into the board's completion
 * list completes the task, moving out of it reopens it.
 */
export const moveTask = internalMutation({
  args: { ...base, task: v.string(), list: v.string(), index: v.optional(v.number()) },
  handler: async (ctx, a) => {
    const s = await scopeFor(ctx, a.userId, a.tokenWs);
    const t = await findTask(ctx, s, a.task);
    const board = s.boards.get(t.boardId)!;
    const lists = await listsOf(ctx, board);
    const to = lists.find((l) => l.cid === a.list);
    const from = lists.find((l) => l.cid === t.listId);
    if (!to) throw new ConvexError("That list isn't on this board anymore.");
    const siblings = (await ctx.db.query("tasks").withIndex("by_board", (q) => q.eq("boardId", board.cid)).take(4000))
      .filter((x) => x.listId === to.cid && x.cid !== t.cid && !x.archived && !x.deletedAt)
      .sort((x, y) => x.order - y.order);
    const at = a.index === undefined ? siblings.length : Math.max(0, Math.min(Math.floor(a.index), siblings.length));
    const ordered = [...siblings.slice(0, at), t, ...siblings.slice(at)];
    const ops: Op[] = [];
    ordered.forEach((x, i) => {
      if (x.cid === t.cid) return;
      if (x.order !== i) ops.push({ c: "tasks", id: x.cid, op: "put", f: { order: i } });
    });
    const f: Record<string, unknown> = { listId: to.cid, order: at };
    let text = from && from.cid !== to.cid ? `moved this from ${from.name} to ${to.name}` : "";
    if (board.completionListId === to.cid && !t.done) {
      f.done = true; f.completedAt = Date.now(); text = `completed this task by moving it to ${to.name}`;
    } else if (board.completionListId && board.completionListId === from?.cid && board.completionListId !== to.cid && t.done) {
      f.done = false; f.completedAt = null; text = `reopened this task by moving it to ${to.name}`;
    }
    ops.push({ c: "tasks", id: t.cid, op: "put", f });
    if (text) ops.push({ c: "activity", id: uid("a"), op: "put", f: { taskId: t.cid, text } });
    await applyOps(ctx, await actorFor(ctx, a.userId), ops, { source: "app" });
    return await taskSummary(ctx, s, (await ctx.db.get(t._id))!);
  },
});

export const addList = internalMutation({
  args: { ...base, board: v.string(), name: v.string() },
  handler: async (ctx, a) => {
    const s = await scopeFor(ctx, a.userId, a.tokenWs);
    const b = findBoard(s, a.board);
    const name = a.name.trim().slice(0, 120);
    if (!name) throw new ConvexError("Give the list a name.");
    const id = uid("l");
    await applyOps(ctx, await actorFor(ctx, a.userId), [
      { c: "lists", id, op: "put", f: { boardId: b.cid, name, order: b.listOrder.length, archived: false } },
      { c: "boards", id: b.cid, op: "put", f: { listOrder: [...b.listOrder, id] } },
    ], { source: "app" });
    return { id, name };
  },
});

export const renameList = internalMutation({
  args: { ...base, list: v.string(), name: v.string() },
  handler: async (ctx, a) => {
    const s = await scopeFor(ctx, a.userId, a.tokenWs);
    const list = await ctx.db.query("lists").withIndex("by_cid", (q) => q.eq("cid", a.list)).unique();
    if (!list || list.archived || !s.boards.has(list.boardId)) throw new ConvexError("That list isn't on a board you can see.");
    const name = a.name.trim().slice(0, 120);
    if (!name) throw new ConvexError("Give the list a name.");
    await applyOps(ctx, await actorFor(ctx, a.userId), [{ c: "lists", id: list.cid, op: "put", f: { name } }], { source: "app" });
    return { id: list.cid, name };
  },
});

export const people = internalQuery({
  args: base,
  handler: async (ctx, a) => {
    const s = await scopeFor(ctx, a.userId, a.tokenWs);
    const members = await ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", s.wsId)).take(1000);
    const byId = await peopleById(ctx, members.map((m) => m.userId));
    return { people: members.map((m) => ({ ...byId.get(m.userId)!, role: m.role })).filter((p) => p.id && p.name !== "Deleted user") };
  },
});

export const taskDetail = internalQuery({
  args: { ...base, task: v.string() },
  handler: async (ctx, a) => {
    const s = await scopeFor(ctx, a.userId, a.tokenWs);
    const t = await findTask(ctx, s, a.task);
    const board = s.boards.get(t.boardId)!;
    const comments = (await ctx.db.query("comments").withIndex("by_task", (q) => q.eq("taskId", t.cid)).take(1000)).slice(-60);
    const activity = (await ctx.db.query("activity").withIndex("by_task", (q) => q.eq("taskId", t.cid)).take(1000)).slice(-60);
    const logs = Array.isArray(t.timeLogs) ? (t.timeLogs as { id?: string; userId?: string; minutes?: number; at?: number }[]) : [];
    const people = await peopleById(ctx, [...t.assigneeIds, ...comments.map((c) => c.authorId), ...activity.map((x) => x.userId), ...logs.map((l) => l.userId ?? ""), t.createdBy ?? ""].filter(Boolean));
    const siblings = await ctx.db.query("tasks").withIndex("by_board", (q) => q.eq("boardId", t.boardId)).take(4000);
    const subtasks = siblings.filter((x) => x.parentId === t.cid && !x.deletedAt);
    const blockers = siblings.filter((x) => (t.blockedBy ?? []).includes(x.cid) && !x.deletedAt);
    const parent = t.parentId ? siblings.find((x) => x.cid === t.parentId) : null;
    const files = [];
    for (const f of t.attachments) files.push({ id: f.id, name: f.name, mime: f.mime ?? null, size: f.size ?? null, url: f.storageId ? await ctx.storage.getUrl(f.storageId) : null });
    return {
      ...(await taskSummary(ctx, s, t)),
      description: t.description ?? "",
      start_date: t.startDate ?? null,
      created_at: t.createdAt,
      created_by: t.createdBy ? people.get(t.createdBy)?.name ?? null : null,
      people: t.assigneeIds.map((id) => people.get(id)).filter((p): p is Person => !!p),
      label_tags: t.labelIds.map((id) => board.labels.find((l) => l.id === id)).filter((l): l is { id: string; name: string; tone: string } => !!l),
      checklists: t.checklists.map((c) => ({ id: c.id, title: c.title, items: c.items.map((i) => ({ id: i.id, text: i.text, done: i.done })) })),
      subtasks: subtasks.map((x) => ({ id: x.cid, key: x.key, title: x.title, done: x.done })),
      blocked_by: blockers.map((x) => ({ id: x.cid, key: x.key, title: x.title, done: x.done })),
      parent: parent ? { id: parent.cid, key: parent.key, title: parent.title } : null,
      estimate_minutes: typeof t.estimate === "number" ? t.estimate : null,
      tracked_minutes: logs.reduce((n, l) => n + (Number(l.minutes) || 0), 0),
      timer: t.timer && typeof t.timer === "object" ? { user_id: (t.timer as { userId?: string }).userId ?? null, started_at: (t.timer as { startedAt?: number }).startedAt ?? null } : null,
      // Every time entry, newest first: the apps add and remove entries by writing the whole list back.
      time_logs: logs
        .map((l) => ({ id: l.id ?? "", user_id: l.userId ?? "", user_name: people.get(l.userId ?? "")?.name ?? "Someone", minutes: Number(l.minutes) || 0, at: Number(l.at) || 0, mine: l.userId === a.userId }))
        .sort((x, y) => y.at - x.at),
      files,
      comments: comments.map((c) => ({ id: c.cid, author: people.get(c.authorId) ?? { id: c.authorId, name: "Someone", color: "gray", avatar: null }, body: c.body, at: c.createdAt, edited: !!c.editedAt, mine: c.authorId === a.userId })),
      activity: activity.reverse().map((x) => ({ id: x.cid, who: people.get(x.userId)?.name ?? "Someone", text: x.text, at: x.at })),
      can_edit: s.role !== "guest" || board.memberIds.includes(a.userId),
    };
  },
});

/**
 * The Inbox (web: InboxPage.jsx), one round trip: what the Inbox shows (lib/inbox.ts) with read,
 * archived and bookmarked, each update's person, its task (board, list, due, people) and, for
 * comments and mentions, the comment it's about with its likes; plus my pending reminders.
 *
 * Paging (newer iOS, iPad and Mac builds): `pageSize` (default 60, at most 200) rows after the cursor
 * `before`, the `_creationTime` of the last notification the previous page read (rows come newest
 * first), and `next`, the cursor for the page after this one (null at the end). A page reads the index
 * from the cursor down (lib/inbox.ts › inboxPage), so it costs about its own rows. The unread count
 * reads only unread rows. Without `pageSize` or `before` it's the older apps' one-shot list: the
 * newest `limit` rows (default 400, at most 600).
 */
export const notifications = internalQuery({
  args: { ...base, limit: v.optional(v.number()), pageSize: v.optional(v.number()), before: v.optional(v.number()) },
  handler: async (ctx, a) => {
    const s = await scopeFor(ctx, a.userId, a.tokenWs);
    // Paged (newer apps): `pageSize` rows after `before`. Without paging (older apps): the newest
    // `limit` rows. Either way the page is read from the index down, not cut from the whole Inbox.
    const paged = a.pageSize !== undefined || a.before !== undefined;
    const size = paged ? Math.max(1, Math.min(200, Math.floor(a.pageSize ?? 60))) : Math.max(0, Math.min(600, a.limit ?? 400));
    const { rows, next } = size ? await inboxPage(ctx, a.userId, s.wsId, s.boards, size, a.before) : { rows: [], next: null };
    const comments = new Map<string, Doc<"comments">[]>();
    const lists = new Map<string, string>();
    const ids: string[] = [];
    for (const { n, task } of rows) {
      if (n.actorId) ids.push(n.actorId);
      if (task) ids.push(...task.assigneeIds);
    }
    const people = await peopleById(ctx, ids);
    const items = [];
    for (const { n, task: t } of rows) {
      let comment = null;
      if (t && (n.kind === "comment" || n.kind === "mention")) {
        if (!comments.has(t.cid)) comments.set(t.cid, await ctx.db.query("comments").withIndex("by_task", (q) => q.eq("taskId", t.cid)).take(500));
        const c = commentFor(comments.get(t.cid)!, n);
        if (c) {
          const likes = (((c.reactions ?? {}) as Record<string, string[]>).like ?? []).filter((id) => typeof id === "string");
          comment = { id: c.cid, body: c.body.slice(0, 2000), likes: likes.length, liked: likes.includes(a.userId), liked_by: likes.slice(0, 20) };
        }
      }
      let task = null;
      if (t) {
        if (!lists.has(t.listId)) lists.set(t.listId, (await ctx.db.query("lists").withIndex("by_cid", (q) => q.eq("cid", t.listId)).unique())?.name ?? "");
        const b = s.boards.get(t.boardId)!;
        task = {
          id: t.cid, key: t.key, title: t.title, board_id: t.boardId, board: b.name, board_icon: b.icon ?? "columns-3", board_color: boardColorOf(b).key, board_color_hex: boardColorOf(b).hex,
          list: lists.get(t.listId) ?? "", done: t.done, due_date: t.dueDate ?? null, due_time: t.dueTime ?? null,
          assignees: t.assigneeIds.map((id) => people.get(id)).filter((p): p is Person => !!p), mine: t.assigneeIds.includes(a.userId),
        };
      }
      items.push({
        id: n.cid, kind: n.kind, text: n.text, at: n.at, read: n.read, archived: !!n.archived, bookmarked: !!n.bookmarked,
        board_id: n.boardId ?? null, actor: n.actorId ? people.get(n.actorId) ?? null : null, task, comment,
      });
    }
    const reminders = (await ctx.db.query("inboxReminders").withIndex("by_user", (q) => q.eq("userId", a.userId)).take(200))
      .filter((r) => r.wsId === s.wsId)
      .map((r) => ({ id: r._id, task_id: r.taskId, at: r.at }));
    return { unread: await inboxUnreadCount(ctx, a.userId, s.wsId, s.boards), items, reminders, next };
  },
});

/**
 * Read, archived or bookmarked on my notifications (by id, or all the Inbox shows). Archiving also
 * marks read, as on the web. Through applyOps, so the web app sees the change at once.
 */
const flagArgs = {
  ...base, ids: v.optional(v.array(v.string())), all: v.optional(v.boolean()),
  field: v.union(v.literal("read"), v.literal("archived"), v.literal("bookmarked")), value: v.boolean(),
};

async function setFlag(ctx: MutationCtx, a: { userId: Id<"users">; tokenWs: string; ids?: string[]; all?: boolean; field: "read" | "archived" | "bookmarked"; value: boolean }) {
  const s = await scopeFor(ctx, a.userId, a.tokenWs);
  // "Mark all read" needs only the unread rows (all of them, loaded in the app or not).
  const unreadOnly = a.all && a.field === "read" && a.value;
  const rows = (unreadOnly ? await inboxUnreadRows(ctx, a.userId, s.wsId, s.boards) : await inboxRows(ctx, a.userId, s.wsId, s.boards)).map((r) => r.n);
  const ids = new Set(a.ids ?? []);
  const want = rows.filter((n) => (a.all || ids.has(n.cid)) && (!!n[a.field] !== a.value || (a.field === "archived" && a.value && !n.read)));
  if (!want.length) return { changed: 0, ids: [] as string[] };
  const f = a.field === "archived" && a.value ? { archived: true, read: true } : { [a.field]: a.value };
  const ops: Op[] = want.slice(0, 600).map((n) => ({ c: "notifications", id: n.cid, op: "put", f }));
  await applyOps(ctx, await actorFor(ctx, a.userId), ops, { source: "app" });
  // The ids changed, so the apps can undo the whole change (including rows they hadn't loaded).
  return { changed: ops.length, ids: ops.map((o) => o.id) };
}

export const setInboxFlag = internalMutation({ args: flagArgs, handler: (ctx, a) => setFlag(ctx, a) });

/** Kept for app versions before the Inbox: POST /notifications/read. */
export const markRead = internalMutation({
  args: { ...base, ids: v.optional(v.array(v.string())), all: v.optional(v.boolean()), read: v.optional(v.boolean()) },
  handler: (ctx, a) => setFlag(ctx, { userId: a.userId, tokenWs: a.tokenWs, ids: a.ids, all: a.all, field: "read", value: a.read ?? true }),
});

/** Like or unlike a comment (the thumbs-up, reaction "like"), on a task I can see. */
export const likeComment = internalMutation({
  args: { ...base, comment: v.string(), liked: v.optional(v.boolean()) },
  handler: async (ctx, a) => {
    const s = await scopeFor(ctx, a.userId, a.tokenWs);
    const c = await ctx.db.query("comments").withIndex("by_cid", (q) => q.eq("cid", a.comment)).unique();
    if (!c || c.wsId !== s.wsId || !s.boards.has(c.boardId)) throw new ConvexError("No comment like that.");
    const reactions = { ...((c.reactions ?? {}) as Record<string, string[]>) };
    const likes = (reactions.like ?? []).filter((id) => id !== a.userId);
    const liked = a.liked ?? !(reactions.like ?? []).includes(a.userId);
    if (liked) likes.push(a.userId);
    if (likes.length) reactions.like = likes;
    else delete reactions.like;
    await applyOps(ctx, await actorFor(ctx, a.userId), [{ c: "comments", id: c.cid, op: "put", f: { reactions } }], { source: "app" });
    return { liked, likes: likes.length };
  },
});

/** Remind me (convex/inbox.ts): set or replace the reminder on a task, or cancel one. */
export const setReminder = internalMutation({
  args: { ...base, task: v.string(), at: v.number() },
  handler: async (ctx, a) => {
    const s = await scopeFor(ctx, a.userId, a.tokenWs);
    const t = await findTask(ctx, s, a.task);
    const id = await setReminderFor(ctx, a.userId, t.cid, a.at);
    return { id, task_id: t.cid, at: a.at };
  },
});

export const clearReminder = internalMutation({
  args: { ...base, id: v.string() },
  handler: async (ctx, a) => {
    const id = ctx.db.normalizeId("inboxReminders", a.id);
    if (id) await clearReminderFor(ctx, a.userId, id);
    return { ok: true };
  },
});

/** Adds an item to a checklist (by id; none = the first, created as "Checklist" if the task has none). */
export const addChecklistItem = internalMutation({
  args: { ...base, task: v.string(), checklist: v.optional(v.string()), text: v.string() },
  handler: async (ctx, a) => {
    const s = await scopeFor(ctx, a.userId, a.tokenWs);
    const t = await findTask(ctx, s, a.task);
    const text = a.text.trim().slice(0, 500);
    if (!text) throw new ConvexError("Write the item first.");
    const checklists = t.checklists.map((c) => ({ ...c, items: [...c.items] }));
    let target = a.checklist ? checklists.find((c) => c.id === a.checklist) : checklists[0];
    if (a.checklist && !target) throw new ConvexError("That checklist isn't on this task anymore.");
    if (!target) {
      target = { id: uid("cl"), title: "Checklist", items: [] };
      checklists.push(target);
    }
    const item = { id: uid("ci"), text, done: false };
    target.items.push(item);
    await applyOps(ctx, await actorFor(ctx, a.userId), [
      { c: "tasks", id: t.cid, op: "put", f: { checklists } },
      { c: "activity", id: uid("a"), op: "put", f: { taskId: t.cid, text: `added "${text}" to ${target.title}` } },
    ], { source: "app" });
    return { id: item.id, checklist: target.id };
  },
});

/** Tick, rename or delete one checklist item (whichever of `done`, `text` and `remove` is given). */
export const setChecklistItem = internalMutation({
  args: { ...base, task: v.string(), item: v.string(), done: v.optional(v.boolean()), text: v.optional(v.string()), remove: v.optional(v.boolean()) },
  handler: async (ctx, a) => {
    const s = await scopeFor(ctx, a.userId, a.tokenWs);
    const t = await findTask(ctx, s, a.task);
    const text = a.text?.trim();
    if (a.text !== undefined && !text) throw new ConvexError("A checklist item needs some text.");
    if (text && text.length > 500) throw new ConvexError("Keep a checklist item under 500 characters.");
    let found = false;
    const checklists = t.checklists.map((c) => ({
      ...c,
      items: c.items.flatMap((i) => {
        if (i.id !== a.item) return [i];
        found = true;
        if (a.remove) return [];
        return [{ ...i, ...(a.done !== undefined ? { done: a.done } : {}), ...(text ? { text } : {}) }];
      }),
    }));
    if (!found) throw new ConvexError("That checklist item isn't on this task anymore.");
    await applyOps(ctx, await actorFor(ctx, a.userId), [{ c: "tasks", id: t.cid, op: "put", f: { checklists } }], { source: "app" });
    return { ok: true };
  },
});

/* ───────── the Team screen (owners and admins; members get only their own record) ─────────
 * Everything the web's Team page shows (src/app-view/features/team/teamData.js), worked out here so
 * the apps make one request: the track record (convex/team.ts → rankingFor), standups, the next two
 * weeks of deadlines, blocked and in-review work, missing details and every board's health, for the
 * boards picked in the filter. Sections refer to tasks by id; `tasks` holds each one once.
 */

const DAY = 86400e3;
// Lists where work waits for someone else's sign-off (as on the web).
const REVIEW_RE = /review|verif|approv|\bqa\b|testing/i;
const DOW = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
const PRIO_RANK: Record<string, number> = { urgent: 0, high: 1, medium: 2, low: 3, none: 4 };
const periodDays = v.union(v.literal(30), v.literal(90), v.literal(182), v.literal(365));
const teamArgs = { ...base, days: periodDays, now: v.number(), boards: v.union(v.array(v.string()), v.null()) };
type TeamArgs = { userId: Id<"users">; tokenWs: string; days: 30 | 90 | 182 | 365; now: number; boards: string[] | null };

async function teamScreen(ctx: QueryCtx, a: TeamArgs) {
  const s = await scopeFor(ctx, a.userId, a.tokenWs);
  const rank = await rankingFor(ctx, a.userId, { wsId: s.wsId, days: a.days, now: a.now, boardIds: a.boards });
  const tz = s.ws.timezone;
  const today = todayInZone(tz, a.now);
  const members = await ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", s.wsId)).take(2000);
  const role = new Map(members.map((m) => [m.userId as string, m.role]));
  // Avatars come from the apps' member list; names here keep the screen whole without it.
  const people: { id: string; name: string; color: string; title: string | null; role: string }[] = [];
  for (const m of rank.manager ? members : members.filter((x) => x.userId === a.userId)) {
    const u = await ctx.db.get(m.userId);
    if (!u || u.deleted) continue;
    people.push({ id: m.userId, name: u.name || (u.email ? u.email.split("@")[0] : "Teammate"), color: u.color || "gray", title: u.title ?? null, role: m.role });
  }
  const known = new Set(people.map((p) => p.id));
  const records = rank.records.filter((r) => known.has(r.userId)).sort(byUrgency).map((r) => ({
    user_id: r.userId, band: r.band, reason: bandReason(r), rate: r.rate, due: r.due, on_time: r.onTime, late: r.late, missed: r.missed,
    overdue_now: r.overdueNow, open: r.open, done: r.done, estimated: r.estimated, logged: r.logged,
  }));
  const head = { manager: rank.manager, truncated: rank.truncated, days: a.days, today, me: a.userId as string, ai_on: aiConfigured() && !!s.ws.ai?.enabled, people, records };
  if (!rank.manager) {
    return { ...head, tasks: [], boards: [], standup: { since_label: "Yesterday", rows: [] }, deadlines: { days: [], overdue: [] }, blocked: [], review: [], missing: { unassigned: [], no_due: [] } };
  }

  const day = (ms: number) => todayInZone(tz, ms);
  const dow = new Date(today + "T12:00:00Z").getUTCDay();
  const back = dow === 1 ? 3 : dow === 0 ? 2 : 1; // on Monday (and Sunday) "yesterday" is Friday
  const standupFrom = addDays(today, -back);
  const recentFrom = addDays(today, -13);
  const live = await liveTasks(ctx, s, a.now - 16 * DAY);
  const byCid = new Map(live.map((t) => [t.cid, t]));
  const only = a.boards && a.boards.length ? new Set(a.boards) : null;
  const boards = [...s.boards.values()].filter((b) => !b.archived && (!only || only.has(b.cid)));
  const inScope = new Set(boards.map((b) => b.cid));
  const all = live.filter((t) => inScope.has(t.boardId));
  const open = all.filter((t) => !t.done);
  const listName = new Map<string, string>();
  for (const b of boards) for (const l of await listsOf(ctx, b)) listName.set(l.cid, l.name);
  const byDue = (x: Doc<"tasks">, y: Doc<"tasks">) => (x.dueDate ?? "9999").localeCompare(y.dueDate ?? "9999");
  const byPrio = (x: Doc<"tasks">, y: Doc<"tasks">) => (PRIO_RANK[x.priority ?? "none"] ?? 4) - (PRIO_RANK[y.priority ?? "none"] ?? 4) || x.createdAt - y.createdAt;
  const used = new Set<string>();
  const ids = (rows: Doc<"tasks">[]) => rows.map((t) => (used.add(t.cid), t.cid));
  const activityOf = async (t: Doc<"tasks">) => ctx.db.query("activity").withIndex("by_task", (q) => q.eq("taskId", t.cid)).take(300);

  // Blocked: open work waiting on another open task. In review: open work in a review list.
  const blockedRows: { t: Doc<"tasks">; on: Doc<"tasks">[]; since: number }[] = [];
  for (const t of open) {
    const on = (t.blockedBy ?? []).map((id) => byCid.get(id)).filter((x): x is Doc<"tasks"> => !!x && !x.done);
    if (!on.length || blockedRows.length >= 300) continue;
    const mark = (await activityOf(t)).filter((x) => /blocked by/.test(x.text)).pop();
    blockedRows.push({ t, on, since: mark ? mark.at : t.updatedAt || t.createdAt });
  }
  blockedRows.sort((x, y) => x.since - y.since);
  const blockedIds = new Set(blockedRows.map((x) => x.t.cid));
  const reviewRows: { t: Doc<"tasks">; list: string; since: number; days: number }[] = [];
  for (const t of open) {
    const list = listName.get(t.listId) ?? "";
    if (!REVIEW_RE.test(list) || reviewRows.length >= 300) continue;
    let since = t.createdAt || 0;
    for (const x of await activityOf(t)) if (x.at > since && (x.text === "moved this to " + list || x.text.endsWith(" to " + list))) since = x.at;
    reviewRows.push({ t, list, since, days: Math.max(0, Math.floor((a.now - since) / DAY)) });
  }
  reviewRows.sort((x, y) => x.since - y.since);

  // Standup, per person.
  const mine = new Map<string, Doc<"tasks">[]>();
  for (const t of all) for (const id of t.assigneeIds) { const l = mine.get(id); if (l) l.push(t); else mine.set(id, [t]); }
  const standup = people.map((p) => {
    const rows = mine.get(p.id) ?? [];
    const openP = rows.filter((t) => !t.done).sort(byDue);
    return {
      user_id: p.id,
      done: ids(rows.filter((t) => t.done && t.completedAt && day(t.completedAt) >= standupFrom).sort((x, y) => (y.completedAt ?? 0) - (x.completedAt ?? 0))),
      due_today: ids(openP.filter((t) => t.dueDate === today)),
      overdue: ids(openP.filter((t) => t.dueDate && t.dueDate < today)),
      blocked: ids(openP.filter((t) => blockedIds.has(t.cid))),
      open: ids(openP),
    };
  });

  // Deadlines: the next 14 days, and what's already overdue.
  const dated = open.filter((t) => t.dueDate);
  const days = Array.from({ length: 14 }, (_, i) => {
    const iso = addDays(today, i);
    const d = new Date(iso + "T12:00:00Z");
    return { iso, dow: DOW[d.getUTCDay()], day: d.getUTCDate(), weekend: d.getUTCDay() === 0 || d.getUTCDay() === 6, tasks: ids(dated.filter((t) => t.dueDate === iso)) };
  });

  // Every board's health (the same rules as Home and the alerts).
  const boardRows = boards.map((b) => {
    const rows = all.filter((t) => t.boardId === b.cid);
    const o = rows.filter((t) => !t.done);
    const overdue = o.filter((t) => t.dueDate && t.dueDate < today).length;
    const doneRecent = rows.filter((t) => t.done && t.completedAt && day(t.completedAt) >= recentFrom).length;
    const unassigned = o.filter((t) => !t.assigneeIds.length).length;
    const status = boardStatus({ open: o.length, overdue, doneRecent, unassigned });
    const why: string[] = [];
    if (overdue) why.push(`${overdue} of ${o.length} open ${overdue === 1 ? "is" : "are"} overdue`);
    if (doneRecent) why.push(`${doneRecent} done in 14 days`);
    else if (o.length) why.push("nothing done in 14 days");
    if (unassigned && o.length >= 3 && unassigned / o.length > 0.5) why.push(`${unassigned} open with no one assigned`);
    if (!o.length) why.push(rows.length ? "nothing open" : "no tasks yet");
    else if (!overdue) why.push("nothing overdue");
    return {
      id: b.cid, name: b.name, icon: b.icon ?? "columns-3", color_hex: boardColorOf(b).hex, status, why,
      open: o.length, overdue, done_recent: doneRecent, unassigned,
      blocked: blockedRows.filter((x) => x.t.boardId === b.cid).length, review: reviewRows.filter((x) => x.t.boardId === b.cid).length,
    };
  });

  const topLevel = open.filter((t) => !t.parentId);
  const out = {
    ...head,
    boards: boardRows,
    standup: { since_label: back === 1 ? "Yesterday" : "Since Friday", rows: standup },
    deadlines: { days, overdue: ids(dated.filter((t) => t.dueDate! < today).sort(byDue)) },
    blocked: blockedRows.map((x) => ({ task: ids([x.t])[0], on: x.on.map((o) => ({ key: o.key, title: o.title })), since: x.since })),
    review: reviewRows.map((x) => ({ task: ids([x.t])[0], list: x.list, days: x.days })),
    missing: {
      unassigned: ids(topLevel.filter((t) => !t.assigneeIds.length).sort(byPrio)),
      no_due: ids(topLevel.filter((t) => !t.dueDate && t.assigneeIds.length).sort(byPrio)),
    },
  };
  const tasks = [...used].map((id) => byCid.get(id)!).map((t) => ({
    id: t.cid, key: t.key, title: t.title, board_id: t.boardId, list: listName.get(t.listId) ?? "", priority: t.priority ?? "none",
    due_date: t.dueDate ?? null, assignee_ids: t.assigneeIds, done: t.done, completed_at: t.completedAt ?? null,
  }));
  return { ...out, tasks };
}

export type TeamScreen = Awaited<ReturnType<typeof teamScreen>>;

export const team = internalQuery({ args: teamArgs, handler: (ctx, a) => teamScreen(ctx, a) });

/** Plain facts for Keni's briefing (as the web's briefingFacts), one line per person and board, each starting with its id. */
export function briefingFacts(d: TeamScreen) {
  const name = new Map(d.people.map((p) => [p.id, p]));
  const st = new Map(d.standup.rows.map((r) => [r.user_id, r]));
  const lines: string[] = [];
  for (const r of d.records) {
    const p = name.get(r.user_id);
    if (!p) continue;
    const judged = r.band === "new" ? "too little due to judge" : `${Math.round((r.rate ?? 0) * 100)}% on time (${r.on_time} of ${r.due})`;
    lines.push(`[${p.id}] ${p.name}${p.title ? " (" + p.title + ")" : ""}: ${judged}, ${r.overdue_now} overdue now, ${r.open} open, ${st.get(p.id)?.blocked.length ?? 0} blocked`);
  }
  const health = { risk: "at risk", attention: "needs attention", good: "on track" } as const;
  for (const b of d.boards) {
    lines.push(`[${b.id}] Board ${b.name}: ${health[b.status]}, ${b.open} open, ${b.overdue} overdue, ${b.done_recent} done in 14 days, ${b.blocked} blocked, ${b.review} waiting in review, ${b.unassigned} with no one assigned`);
  }
  const old = d.review.filter((x) => x.days >= 5).length;
  if (old) lines.push(`${old} tasks have waited in review for 5 days or more.`);
  const named = (rs: typeof d.records) => rs.map((r) => name.get(r.user_id)?.name).filter(Boolean).join(", ") || "no one";
  const avg = d.records.length ? d.records.reduce((n, r) => n + r.open, 0) / d.records.length : 0;
  const summary = [
    `Summary. ${BANDS.support.label}: ${named(d.records.filter((r) => r.band === "support"))}.`,
    `${BANDS.great.label}: ${d.records.filter((r) => r.band === "great").length} people. Too little due to judge: ${named(d.records.filter((r) => r.band === "new"))}.`,
    `Boards at risk: ${d.boards.filter((b) => b.status === "risk").map((b) => b.name).join(", ") || "none"}. Boards that need attention (not at risk): ${d.boards.filter((b) => b.status === "attention").map((b) => b.name).join(", ") || "none"}.`,
    `Has room for more work (half the team's average of ${Math.round(avg)} open tasks or less): ${named(d.records.filter((r) => r.band !== "new" && loadOf(r.open, avg) === "room"))}.`,
    `High load: ${named(d.records.filter((r) => loadOf(r.open, avg) === "high"))}.`,
  ];
  return { facts: summary.concat(lines).join("\n"), ids: d.people.map((p) => p.id).concat(d.boards.map((b) => b.id)) };
}

/** Nudges whoever has a task (not you): a "nudge" notification, as the Team page's bell. Owners and admins. */
export const nudge = internalMutation({
  args: { ...base, task: v.string() },
  handler: async (ctx, a) => {
    const s = await scopeFor(ctx, a.userId, a.tokenWs);
    if (s.role !== "owner" && s.role !== "admin") throw new ConvexError("Only owners and admins can nudge from the Team page.");
    const t = await findTask(ctx, s, a.task);
    const to = t.assigneeIds.filter((id) => id !== a.userId);
    if (!to.length) throw new ConvexError("No one else has this task to nudge.");
    const ops: Op[] = to.map((id) => ({ c: "notifications", id: uid("n"), op: "put", f: { userId: id, kind: "nudge", taskId: t.cid, text: "nudged you about" } }));
    await applyOps(ctx, await actorFor(ctx, a.userId), ops, { source: "app" });
    const names = await peopleById(ctx, to);
    return { to: to.map((id) => names.get(id)?.name ?? "Someone") };
  },
});

/* 1:1 notes, through convex/team.ts: only their writer can read them. */

function subjectId(ctx: QueryCtx, id: string) {
  const u = ctx.db.normalizeId("users", id);
  if (!u) throw new ConvexError("No one by that id on this workspace.");
  return u;
}
function noteId(ctx: QueryCtx, id: string) {
  const n = ctx.db.normalizeId("teamNotes", id);
  if (!n) throw new ConvexError("That note is gone.");
  return n;
}
const noteRow = (n: { id: string; body: string; createdAt: number; updatedAt: number }) => ({ id: n.id, body: n.body, created_at: n.createdAt, updated_at: n.updatedAt });

export const teamNotes = internalQuery({
  args: { ...base, subject: v.string() },
  handler: async (ctx, a) => ({ notes: (await notesBy(ctx, a.userId, a.tokenWs, subjectId(ctx, a.subject))).map(noteRow) }),
});

export const addTeamNote = internalMutation({
  args: { ...base, subject: v.string(), body: v.string() },
  handler: async (ctx, a) => ({ id: await addNoteBy(ctx, a.userId, a.tokenWs, subjectId(ctx, a.subject), a.body) }),
});

export const updateTeamNote = internalMutation({
  args: { ...base, note: v.string(), body: v.string() },
  handler: async (ctx, a) => {
    const n = await ownNote(ctx, a.userId, noteId(ctx, a.note), a.tokenWs);
    await ctx.db.patch(n._id, { body: noteBody(a.body), updatedAt: Date.now() });
    return { ok: true };
  },
});

export const removeTeamNote = internalMutation({
  args: { ...base, note: v.string() },
  handler: async (ctx, a) => {
    const n = await ownNote(ctx, a.userId, noteId(ctx, a.note), a.tokenWs);
    await ctx.db.delete(n._id);
    return { ok: true };
  },
});

/* ───────── Home: the cards about your own work (web: features/home/MyHome.jsx) ───────── */


/**
 * My week ahead, Waiting on me, Done lately, My time this week, My boards and Following,
 * worked out as the web does from open work and the last 60 days. Days are the device's (`offset`:
 * minutes east of UTC, `today`: its date), as the web uses the browser's. The track record is
 * GET /team (members get their own record).
 */
export const myHome = internalQuery({
  args: { ...base, now: v.number(), today: v.string(), offset: v.number() },
  handler: async (ctx, a) => {
    const s = await scopeFor(ctx, a.userId, a.tokenWs);
    const me = a.userId as string;
    const DAY = 86400e3;
    const startOf = (iso: string) => Date.parse(iso + "T00:00:00Z") - a.offset * 60e3;
    const weekday = (iso: string) => new Date(iso + "T12:00:00Z").getUTCDay();
    const today = a.today;
    const all = (await liveTasks(ctx, s, a.now - 60 * DAY)).filter((t) => !s.boards.get(t.boardId)?.archived);
    const isMine = (t: Doc<"tasks">) => t.assigneeIds.includes(me);
    const my = all.filter(isMine);
    const open = my.filter((t) => !t.done);
    const listName = new Map<string, string>();
    const list = async (id: string) => {
      if (!listName.has(id)) listName.set(id, (await ctx.db.query("lists").withIndex("by_cid", (q) => q.eq("cid", id)).unique())?.name ?? "");
      return listName.get(id)!;
    };
    const row = async (t: Doc<"tasks">) => ({
      id: t.cid, key: t.key, title: t.title, board_id: t.boardId, board: s.boards.get(t.boardId)?.name ?? "", list: await list(t.listId),
      due_date: t.dueDate ?? null, due_time: t.dueTime ?? null, done: t.done, completed_at: t.completedAt ?? null, updated_at: t.updatedAt, assignee_ids: t.assigneeIds,
      priority: t.priority ?? "none", board_icon: s.boards.get(t.boardId)?.icon ?? "columns-3",
      board_color_hex: s.boards.has(t.boardId) ? boardColorOf(s.boards.get(t.boardId)!).hex : null,
    });
    const rows = (ts: Doc<"tasks">[]) => Promise.all(ts.map(row));

    // My week ahead: the next 7 days from today, and what's overdue.
    const week = [];
    for (let i = 0; i < 7; i++) {
      const iso = addDays(today, i);
      week.push({ iso, weekend: weekday(iso) === 0 || weekday(iso) === 6, tasks: await rows(open.filter((t) => t.dueDate === iso)) });
    }
    const overdue = await rows(open.filter((t) => t.dueDate && t.dueDate < today).sort((x, y) => x.dueDate!.localeCompare(y.dueDate!)));

    // Waiting on me: others' open work blocked by mine, and work I asked for waiting in a review list.
    const openIds = new Set(open.map((t) => t.cid));
    const holding = new Map<string, Doc<"tasks">[]>();
    for (const t of all) {
      if (t.done || isMine(t)) continue;
      for (const id of t.blockedBy ?? []) if (openIds.has(id)) (holding.get(id) ?? holding.set(id, []).get(id)!).push(t);
    }
    const blocking = [];
    for (const [id, waiting] of [...holding].sort((x, y) => y[1].length - x[1].length)) {
      const t = open.find((x) => x.cid === id)!;
      blocking.push({ task: await row(t), waiting: await rows(waiting) });
    }
    const review = [];
    for (const t of all.filter((t) => !t.done && t.createdBy === me && !isMine(t)).sort((x, y) => x.updatedAt - y.updatedAt)) {
      if (REVIEW_RE.test(await list(t.listId))) review.push(await row(t));
    }

    // Done lately: the last 7 days and the 7 weeks before.
    const todayEnd = startOf(today) + DAY;
    const weeks = Array.from({ length: 8 }, (_, i) => ({ from: todayEnd - (8 - i) * 7 * DAY, to: todayEnd - (7 - i) * 7 * DAY, n: 0 }));
    const doneWeek: Doc<"tasks">[] = [];
    for (const t of my) {
      if (!t.done || !t.completedAt) continue;
      const w = weeks.find((x) => t.completedAt! >= x.from && t.completedAt! < x.to);
      if (w) w.n++;
      if (t.completedAt >= weeks[7].from) doneWeek.push(t);
    }
    doneWeek.sort((x, y) => (y.completedAt ?? 0) - (x.completedAt ?? 0));
    const before = weeks.slice(0, 7).map((w) => w.n).sort((x, y) => x - y);

    // My time this week (from Monday), by day and board; logged against estimate on what I finished in 30 days.
    const monday = addDays(today, -((weekday(today) + 6) % 7));
    const days = Array.from({ length: 7 }, (_, i) => ({ iso: addDays(monday, i), min: 0 }));
    const perBoard = new Map<string, number>();
    let est = 0, logged = 0, estN = 0;
    const since30 = todayEnd - 30 * DAY;
    for (const t of all) {
      const logs = (Array.isArray(t.timeLogs) ? (t.timeLogs as { userId?: string; at?: number; minutes?: number }[]) : []).filter((l) => l && l.userId === me);
      for (const l of logs) {
        const d = days.find((x) => (l.at ?? 0) >= startOf(x.iso) && (l.at ?? 0) < startOf(x.iso) + DAY);
        if (!d) continue;
        d.min += l.minutes ?? 0;
        perBoard.set(t.boardId, (perBoard.get(t.boardId) ?? 0) + (l.minutes ?? 0));
      }
      if (isMine(t) && t.done && (t.completedAt ?? 0) >= since30 && (t.estimate ?? 0) > 0) {
        const m = logs.reduce((n, l) => n + (l.minutes ?? 0), 0);
        if (m > 0) { est += t.estimate!; logged += m; estN++; }
      }
    }

    // My boards: a member, or with open work of mine there; with the board's health (HomeExtras healthOf).
    const since14 = startOf(addDays(today, -13));
    const RANK = { risk: 0, attention: 1, good: 2 } as const;
    const myBoards = [];
    for (const b of s.boards.values()) {
      if (b.archived || !(b.memberIds.includes(me) || open.some((t) => t.boardId === b.cid))) continue;
      const bt = all.filter((t) => t.boardId === b.cid);
      const bOpen = bt.filter((t) => !t.done);
      const bOverdue = bOpen.filter((t) => t.dueDate && t.dueDate < today).length;
      const doneRecent = bt.filter((t) => t.done && (t.completedAt ?? 0) >= since14).length;
      const unassigned = bOpen.filter((t) => !t.assigneeIds.length).length;
      const status = boardStatus({ open: bOpen.length, overdue: bOverdue, doneRecent, unassigned });
      const mineOpen = bOpen.filter(isMine);
      myBoards.push({
        id: b.cid, name: b.name, icon: b.icon ?? "columns-3", color: boardColorOf(b).key, color_hex: boardColorOf(b).hex, status, open: bOpen.length,
        mine_open: mineOpen.length, mine_overdue: mineOpen.filter((t) => t.dueDate && t.dueDate < today).length,
      });
    }
    myBoards.sort((x, y) => RANK[x.status] - RANK[y.status] || y.mine_open - x.mine_open);

    // Following: others' changes in 14 days on tasks I follow but don't have.
    const followed = all.filter((t) => !isMine(t) && t.followers.includes(me));
    const follow: { id: string; focus: string; who: string; text: string; at: number; t: Doc<"tasks"> }[] = [];
    for (const t of followed.slice(0, 300)) {
      for (const x of await ctx.db.query("activity").withIndex("by_task", (q) => q.eq("taskId", t.cid)).take(300)) {
        if (x.userId !== me && x.at >= todayEnd - 14 * DAY && !/^commented on/.test(x.text)) follow.push({ id: x.cid, focus: "a-" + x.cid, who: x.userId, text: x.text, at: x.at, t });
      }
      for (const c of await ctx.db.query("comments").withIndex("by_task", (q) => q.eq("taskId", t.cid)).take(300)) {
        if (c.authorId !== me && c.createdAt >= todayEnd - 14 * DAY) follow.push({ id: c.cid, focus: "c-" + c.cid, who: c.authorId, text: "commented on", at: c.createdAt, t });
      }
    }
    follow.sort((x, y) => y.at - x.at);
    const followTop = follow.slice(0, 40);
    const followers = await peopleById(ctx, followTop.map((x) => x.who));

    return {
      week, overdue,
      blocking, review,
      done: { weeks: weeks.map((w) => ({ from: w.from, n: w.n })), tasks: await rows(doneWeek.slice(0, 60)), count: doneWeek.length, usual: before.length ? before[3] : null },
      time: {
        days, total: days.reduce((n, d) => n + d.min, 0),
        boards: [...perBoard].filter(([id]) => s.boards.has(id)).sort((x, y) => y[1] - x[1]).map(([id, min]) => ({ id, name: s.boards.get(id)!.name, icon: s.boards.get(id)!.icon ?? "columns-3", color_hex: boardColorOf(s.boards.get(id)!).hex, min })),
        est, logged, est_n: estN,
      },
      boards: myBoards,
      following: await Promise.all(followTop.map(async (x) => ({ id: x.id, focus: x.focus, text: x.text, at: x.at, who: followers.get(x.who) ?? null, task: await row(x.t) }))),
    };
  },
});
