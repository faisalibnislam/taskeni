import { ConvexError, v } from "convex/values";
import { internalMutation, internalQuery } from "./_generated/server";
import type { QueryCtx } from "./_generated/server";
import type { Doc, Id } from "./_generated/dataModel";
import { actorFor, applyOps, type Op } from "./lib/service";
import { findBoard, findTask, listsOf, scopeFor, taskSummary, type Scope } from "./lib/reads";
import { OPEN } from "./lib/settled";
import { appUrl } from "./lib/email";
import { planFor } from "./lib/plan";
import { addDays, todayInZone, uid } from "../src/shared/core";
import { boardColorOf } from "../src/shared/boardColors";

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
    const notes = await ctx.db.query("notifications").withIndex("by_user", (q) => q.eq("userId", a.userId)).order("desc").take(200);
    const me = (await peopleById(ctx, [a.userId])).get(a.userId);
    const user = await ctx.db.get(a.userId);
    // My running time-tracking timer, if any (one per person, like the web app).
    const running = tasks.find((t) => t.timer && typeof t.timer === "object" && (t.timer as { userId?: string }).userId === a.userId);
    return {
      today,
      workspace: { id: s.wsId, name: s.ws.name, role: s.role, plan: planFor(s.ws).id },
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
      unread: notes.filter((n) => !n.read && (!n.wsId || n.wsId === s.wsId)).length,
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
    const activity = (await ctx.db.query("activity").withIndex("by_task", (q) => q.eq("taskId", t.cid)).take(1000)).slice(-25);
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
      activity: activity.reverse().map((x) => ({ who: people.get(x.userId)?.name ?? "Someone", text: x.text, at: x.at })),
      can_edit: s.role !== "guest" || board.memberIds.includes(a.userId),
    };
  },
});

export const notifications = internalQuery({
  args: { ...base, limit: v.optional(v.number()) },
  handler: async (ctx, a) => {
    const s = await scopeFor(ctx, a.userId, a.tokenWs);
    const rows = (await ctx.db.query("notifications").withIndex("by_user", (q) => q.eq("userId", a.userId)).order("desc").take(300))
      .filter((n) => !n.wsId || n.wsId === s.wsId)
      .slice(0, Math.min(200, a.limit ?? 80));
    const actors = await peopleById(ctx, rows.map((n) => n.actorId ?? "").filter(Boolean));
    const items = [];
    for (const n of rows) {
      const t = n.taskId ? await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", n.taskId!)).unique() : null;
      const visible = t && !t.deletedAt && s.boards.has(t.boardId);
      items.push({
        id: n.cid, kind: n.kind, text: n.text, at: n.at, read: n.read,
        actor: n.actorId ? actors.get(n.actorId) ?? null : null,
        task: visible ? { id: t.cid, key: t.key, title: t.title, board_id: t.boardId, board: s.boards.get(t.boardId)?.name ?? "", done: t.done } : null,
      });
    }
    return { unread: items.filter((i) => !i.read).length, items };
  },
});

export const markRead = internalMutation({
  args: { ...base, ids: v.optional(v.array(v.string())), all: v.optional(v.boolean()), read: v.optional(v.boolean()) },
  handler: async (ctx, a) => {
    const s = await scopeFor(ctx, a.userId, a.tokenWs);
    const read = a.read ?? true;
    const mine = (await ctx.db.query("notifications").withIndex("by_user", (q) => q.eq("userId", a.userId)).order("desc").take(500)).filter((n) => !n.wsId || n.wsId === s.wsId);
    const want = a.all ? mine.filter((n) => n.read !== read) : mine.filter((n) => (a.ids ?? []).includes(n.cid) && n.read !== read);
    if (!want.length) return { changed: 0 };
    const ops: Op[] = want.slice(0, 500).map((n) => ({ c: "notifications", id: n.cid, op: "put", f: { read } }));
    await applyOps(ctx, await actorFor(ctx, a.userId), ops, { source: "app" });
    return { changed: ops.length };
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

export const setChecklistItem = internalMutation({
  args: { ...base, task: v.string(), item: v.string(), done: v.boolean() },
  handler: async (ctx, a) => {
    const s = await scopeFor(ctx, a.userId, a.tokenWs);
    const t = await findTask(ctx, s, a.task);
    let found = false;
    const checklists = t.checklists.map((c) => ({ ...c, items: c.items.map((i) => (i.id === a.item ? ((found = true), { ...i, done: a.done }) : i)) }));
    if (!found) throw new ConvexError("That checklist item isn't on this task anymore.");
    await applyOps(ctx, await actorFor(ctx, a.userId), [{ c: "tasks", id: t.cid, op: "put", f: { checklists } }], { source: "app" });
    return { ok: true };
  },
});
