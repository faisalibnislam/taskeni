import { ConvexError, v } from "convex/values";
import { internalMutation, internalQuery } from "./_generated/server";
import type { MutationCtx, QueryCtx } from "./_generated/server";
import type { Doc, Id } from "./_generated/dataModel";
import { actorFor, applyOps, type Op } from "./lib/service";
import { boardSummary, findBoard, findTask, listsOf, resolveWorkspace, scopeFor, searchTasks, taskSummary, userNames, workspaceTasks, type Scope } from "./lib/reads";
import { addDays, BOARD_TEMPLATES, PRIORITIES, todayInZone, uid } from "../src/shared/core";
import { appUrl } from "./lib/email";
import { boardColorOf } from "../src/shared/boardColors";

/*
 * The task service as seen by agents (MCP tools) and the REST API. Every function takes the
 * verified acting user (from the MCP connection or API token) — never from tool arguments —
 * and goes through the same checks as the web app: reads are scoped to boards the person can
 * see, writes go through applyOps (membership, board access, field whitelists, automations).
 * Text that came from other people (titles, descriptions, comments) is returned as data only.
 */

const ws = v.optional(v.union(v.string(), v.null()));

async function scope(ctx: QueryCtx, userId: Id<"users">, workspace?: string | null, tokenWs?: string | null): Promise<Scope> {
  // API tokens are tied to one workspace; MCP connections can name any workspace the person is in.
  const wsId = tokenWs ?? (await resolveWorkspace(ctx, userId, workspace));
  return await scopeFor(ctx, userId, wsId);
}

/* ───────── reads ───────── */

export const listBoards = internalQuery({
  args: { userId: v.id("users"), workspace: ws, tokenWs: ws, reference: v.optional(v.string()) },
  handler: async (ctx, { userId, workspace, tokenWs, reference }) => {
    const memberships = await ctx.db.query("members").withIndex("by_user", (q) => q.eq("userId", userId)).take(100);
    const workspaces = [];
    for (const m of memberships) {
      if (tokenWs && m.wsId !== tokenWs) continue;
      const w = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", m.wsId)).unique();
      if (w) workspaces.push({ id: w.cid, name: w.name, role: m.role });
    }
    const s = await scope(ctx, userId, workspace, tokenWs);
    // The sidebar's grouping: the workspace category a board is in, and whether I starred it.
    const categories = new Map((await ctx.db.query("boardCategories").withIndex("by_ws", (q) => q.eq("wsId", s.wsId)).take(100)).map((c) => [c.cid, c.name]));
    const stars = new Set((await ctx.db.query("boardStars").withIndex("by_user_and_ws", (q) => q.eq("userId", userId).eq("wsId", s.wsId)).take(500)).map((r) => r.boardId));
    // Another service's id for a board. Guests don't see it: it can name a client. Only a caller that
    // asks by reference gets it back, so the list the apps read stays as it was.
    const wanted = reference === undefined || s.role === "guest" ? [] : await ctx.db.query("boardReferences").withIndex("by_wsId_and_reference", (q) => q.eq("wsId", s.wsId).eq("reference", reference)).take(500);
    const matching = new Set(wanted.map((r) => r.boardId));
    const boards = [];
    for (const b of s.boards.values()) {
      if (b.archived || (reference !== undefined && !matching.has(b.cid))) continue;
      boards.push({
        id: b.cid, name: b.name, icon: b.icon ?? "columns-3", color: boardColorOf(b).key, color_hex: boardColorOf(b).hex, private: b.visibility === "private",
        category: (b.categoryId && categories.get(b.categoryId)) || null, starred: stars.has(b.cid),
        lists: (await listsOf(ctx, b)).map((l) => ({ id: l.cid, name: l.name })),
        ...(reference !== undefined ? { reference } : {}),
      });
    }
    return { workspace: { id: s.wsId, name: s.ws.name }, workspaces, boards };
  },
});

export const listMyTasks = internalQuery({
  args: { userId: v.id("users"), workspace: ws, tokenWs: ws, due: v.optional(v.string()), board: v.optional(v.string()), includeDone: v.optional(v.boolean()), now: v.number() },
  handler: async (ctx, a) => {
    const s = await scope(ctx, a.userId, a.workspace, a.tokenWs);
    const today = todayInZone(s.ws.timezone, a.now);
    const boardId = a.board ? findBoard(s, a.board).cid : null;
    const until = a.due === "today" ? today : a.due === "week" ? addDays(today, 7) : a.due === "overdue" ? addDays(today, -1) : null;
    const tasks = (await workspaceTasks(ctx, s))
      .filter((t) => t.assigneeIds.includes(a.userId) && !t.archived && (a.includeDone || !t.done))
      .filter((t) => !boardId || t.boardId === boardId)
      .filter((t) => !until || (t.dueDate && t.dueDate <= until))
      .sort((x, y) => (x.dueDate ?? "9999").localeCompare(y.dueDate ?? "9999"))
      .slice(0, 100);
    return { today, tasks: await Promise.all(tasks.map((t) => taskSummary(ctx, s, t))) };
  },
});

export const search = internalQuery({
  args: { userId: v.id("users"), workspace: ws, tokenWs: ws, query: v.string(), limit: v.optional(v.number()) },
  handler: async (ctx, a) => {
    const s = await scope(ctx, a.userId, a.workspace, a.tokenWs);
    const hits = await searchTasks(ctx, s, a.query, Math.min(50, a.limit ?? 20));
    return { results: await Promise.all(hits.map(async (h) => ({ ...(await taskSummary(ctx, s, h.task)), match: h.match, snippet: h.snippet }))) };
  },
});

export const getTask = internalQuery({
  args: { userId: v.id("users"), workspace: ws, tokenWs: ws, task: v.string() },
  handler: async (ctx, a) => {
    const s = await scope(ctx, a.userId, a.workspace, a.tokenWs);
    const t = await findTask(ctx, s, a.task);
    const comments = (await ctx.db.query("comments").withIndex("by_task", (q) => q.eq("taskId", t.cid)).take(500)).slice(-15);
    const authors = new Map((await userNames(ctx, [...new Set(comments.map((c) => c.authorId))])).map((u) => [u.id, u.name]));
    const all = await workspaceTasks(ctx, s);
    const subtasks = all.filter((x) => x.parentId === t.cid);
    const blockers = all.filter((x) => (t.blockedBy ?? []).includes(x.cid));
    return {
      ...(await taskSummary(ctx, s, t)),
      description: t.description ?? "",
      start_date: t.startDate ?? null,
      checklists: t.checklists.map((c) => ({ title: c.title, items: c.items.map((i) => ({ text: i.text, done: i.done })) })),
      subtasks: subtasks.map((x) => ({ key: x.key, title: x.title, done: x.done })),
      blocked_by: blockers.map((x) => ({ key: x.key, title: x.title, done: x.done })),
      files: t.attachments.map((f) => f.name),
      pull_requests: ((t.prs as { repo: string; number: number; state: string; url: string }[] | undefined) ?? []).map((p) => ({ repo: p.repo, number: p.number, state: p.state, url: p.url })),
      recent_comments: comments.map((c) => ({ author: authors.get(c.authorId) ?? "Someone", body: c.body, at: new Date(c.createdAt).toISOString() })),
    };
  },
});

export const getBoardSummary = internalQuery({
  args: { userId: v.id("users"), workspace: ws, tokenWs: ws, board: v.string(), now: v.number() },
  handler: async (ctx, a) => {
    const s = await scope(ctx, a.userId, a.workspace, a.tokenWs);
    return await boardSummary(ctx, s, findBoard(s, a.board), a.now);
  },
});

/* ───────── writes ───────── */

async function writeScope(ctx: MutationCtx, userId: Id<"users">, workspace?: string | null, tokenWs?: string | null) {
  const s = await scope(ctx, userId, workspace, tokenWs);
  if (s.role === "guest") {
    // Guests can work on boards they were added to, same as in the app.
  }
  return s;
}

async function resolvePeople(ctx: QueryCtx, s: Scope, refs: string[], board: Doc<"boards">) {
  const members = await ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", s.wsId)).take(1000);
  const people: { id: string; name: string; email: string; role: string }[] = [];
  for (const m of members) {
    const u = await ctx.db.get(m.userId);
    if (u && !u.deleted) people.push({ id: m.userId, name: u.name ?? "", email: (u.email ?? "").toLowerCase(), role: m.role });
  }
  const out: string[] = [];
  for (const raw of refs) {
    const r = raw.trim().replace(/^@/, "").toLowerCase();
    if (!r) continue;
    if (r === "me") { out.push(s.userId); continue; }
    // Apps send member ids; people and agents send names or emails.
    const byId = people.filter((p) => p.id === raw.trim());
    const hit = byId.length ? byId : people.filter((p) => p.email === r || p.name.toLowerCase() === r || p.name.split(" ")[0].toLowerCase() === r);
    if (hit.length !== 1) throw new ConvexError(hit.length ? `"${raw}" matches more than one person; use their email.` : `No one called "${raw}" in this workspace.`);
    const p = hit[0];
    if (board.visibility === "private" && !board.memberIds.includes(p.id)) throw new ConvexError(`${p.name} can't see the ${board.name} board.`);
    out.push(p.id);
  }
  return [...new Set(out)];
}

function resolveLabels(board: Doc<"boards">, names: string[]) {
  return names.map((n) => {
    const l = board.labels.find((x) => x.name.toLowerCase() === n.trim().toLowerCase());
    if (!l) throw new ConvexError(`The ${board.name} board has no label "${n}". Its labels: ${board.labels.map((x) => x.name).join(", ") || "none"}.`);
    return l.id;
  });
}

function checkDate(d: string | null | undefined) {
  if (d == null || d === "") return null;
  if (!/^\d{4}-\d{2}-\d{2}$/.test(d)) throw new ConvexError("Dates use YYYY-MM-DD.");
  return d;
}
function checkTime(t: string | null | undefined) {
  if (t == null || t === "") return null;
  if (!/^([01]\d|2[0-3]):[0-5]\d$/.test(t)) throw new ConvexError("Times use 24-hour HH:MM.");
  return t;
}
function checkPriority(p: string | undefined) {
  if (p === undefined) return undefined;
  if (!PRIORITIES.some((x) => x.value === p)) throw new ConvexError("Priority is one of none, low, medium, high, urgent.");
  return p;
}

async function apply(ctx: MutationCtx, userId: Id<"users">, ops: Op[], source: string) {
  await applyOps(ctx, await actorFor(ctx, userId), ops, { source });
}

async function notifyOps(ctx: MutationCtx, s: Scope, t: { cid: string; boardId: string }, userIds: string[], kind: string, text: string): Promise<Op[]> {
  return userIds.filter((id) => id !== s.userId).map((id) => ({ c: "notifications", id: uid("n"), op: "put" as const, f: { userId: id, kind, taskId: t.cid, text } }));
}

const taskFields = {
  description: v.optional(v.string()),
  assignees: v.optional(v.array(v.string())),
  due_date: v.optional(v.union(v.string(), v.null())),
  due_time: v.optional(v.union(v.string(), v.null())),
  start_date: v.optional(v.union(v.string(), v.null())),
  priority: v.optional(v.string()),
  labels: v.optional(v.array(v.string())),
};

export const createTask = internalMutation({
  args: {
    userId: v.id("users"), workspace: ws, tokenWs: ws, source: v.string(), board: v.string(), list: v.optional(v.string()), title: v.string(), ...taskFields,
    // Chosen by the client once per task and resent on every retry of it.
    clientKey: v.optional(v.string()),
  },
  handler: async (ctx, a) => {
    const s = await writeScope(ctx, a.userId, a.workspace, a.tokenWs);
    const clientKey = checkClientKey(a.clientKey);
    if (clientKey) {
      const seen = await ctx.db.query("createKeys").withIndex("by_userId_and_key", (q) => q.eq("userId", a.userId).eq("key", clientKey)).unique();
      if (seen) {
        // A retry of a create that already went through: answer with that task, make nothing new.
        const made = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", seen.taskId)).unique();
        if (made && !made.deletedAt && made.wsId === s.wsId && s.boards.has(made.boardId)) return await taskSummary(ctx, s, made);
        throw new ConvexError("This task was already created, and it has since been deleted or moved somewhere you can't see.");
      }
    }
    const board = findBoard(s, a.board);
    const lists = await listsOf(ctx, board);
    const list = a.list ? lists.find((l) => l.cid === a.list || l.name.toLowerCase() === a.list!.trim().toLowerCase()) : lists[0];
    if (!list) throw new ConvexError(a.list ? `The ${board.name} board has no list "${a.list}". Lists: ${lists.map((l) => l.name).join(", ")}.` : `The ${board.name} board has no lists.`);
    const title = a.title.trim().slice(0, 500);
    if (!title) throw new ConvexError("Give the task a title.");
    const assigneeIds = await resolvePeople(ctx, s, a.assignees ?? [], board);
    const id = uid("t");
    const order = (await ctx.db.query("tasks").withIndex("by_board", (q) => q.eq("boardId", board.cid)).take(4000)).filter((t) => t.listId === list.cid).length;
    const ops: Op[] = [
      {
        c: "tasks", id, op: "put",
        f: {
          boardId: board.cid, listId: list.cid, order, title, description: a.description ?? "",
          assigneeIds, priority: checkPriority(a.priority) ?? "none", labelIds: resolveLabels(board, a.labels ?? []),
          dueDate: checkDate(a.due_date), dueTime: checkTime(a.due_time), startDate: checkDate(a.start_date), followers: [...new Set([a.userId, ...assigneeIds])],
          done: board.completionListId === list.cid, completedAt: board.completionListId === list.cid ? Date.now() : null,
        },
      },
      { c: "activity", id: uid("a"), op: "put", f: { taskId: id, text: a.source === "mcp" ? "created this task (via an agent)" : "created this task (via API)" } },
    ];
    ops.push(...(await notifyOps(ctx, s, { cid: id, boardId: board.cid }, assigneeIds, "assigned", "assigned you to")));
    await apply(ctx, a.userId, ops, a.source);
    if (clientKey) await ctx.db.insert("createKeys", { userId: a.userId, key: clientKey, taskId: id, at: Date.now() });
    const t = (await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", id)).unique())!;
    return await taskSummary(ctx, s, t);
  },
});

function checkClientKey(key: string | undefined) {
  const clientKey = key?.trim() || undefined;
  if (clientKey !== undefined && (clientKey.length > 100 || !/^[A-Za-z0-9_.:-]+$/.test(clientKey))) {
    throw new ConvexError("client_key must be up to 100 letters, digits, dashes, underscores, dots or colons.");
  }
  return clientKey;
}

/**
 * A new board from one of the built-in templates, with its lists, labels and starter tasks, as
 * "New board" in the app makes it (controller.jsx buildBoard).
 */
export const createBoard = internalMutation({
  args: {
    userId: v.id("users"), tokenWs: v.string(), source: v.string(), template: v.string(), name: v.string(),
    description: v.optional(v.string()), visibility: v.optional(v.string()), reference: v.optional(v.string()), clientKey: v.optional(v.string()),
  },
  handler: async (ctx, a) => {
    const s = await scopeFor(ctx, a.userId, a.tokenWs);
    if (s.role === "guest") throw new ConvexError({ status: 403, message: "Guests can't create boards in this workspace." });
    const clientKey = checkClientKey(a.clientKey);
    const answer = async (boardId: string) => {
      const b = (await scopeFor(ctx, a.userId, a.tokenWs)).boards.get(boardId);
      if (!b) throw new ConvexError("This board was already created, and it has since been deleted or hidden from you.");
      const ref = await ctx.db.query("boardReferences").withIndex("by_boardId", (q) => q.eq("boardId", boardId)).first();
      return {
        id: b.cid, name: b.name, description: b.description ?? "", private: b.visibility === "private", reference: ref?.reference ?? null,
        lists: (await listsOf(ctx, b)).map((l) => ({ id: l.cid, name: l.name })), labels: b.labels.map((l) => ({ id: l.id, name: l.name })),
        url: appUrl(`/b/${b.cid}`),
      };
    };
    // No task key can hold a space, so a board's key never meets a task's.
    const stored = clientKey && `board ${clientKey}`;
    if (stored) {
      const seen = await ctx.db.query("createKeys").withIndex("by_userId_and_key", (q) => q.eq("userId", a.userId).eq("key", stored)).unique();
      if (seen) return await answer(seen.taskId);
    }
    const name = a.name.trim();
    if (!name || name.length > 300) throw new ConvexError("Give the board a name of up to 300 characters.");
    const tpl = BOARD_TEMPLATES.find((t) => t.id === a.template);
    if (!tpl) throw new ConvexError(`"template" is one of: ${BOARD_TEMPLATES.map((t) => t.id).join(", ")}.`);
    if (a.visibility !== undefined && a.visibility !== "workspace" && a.visibility !== "private") throw new ConvexError(`"visibility" is workspace or private.`);
    const reference = a.reference?.trim() || undefined;
    if (reference && reference.length > 200) throw new ConvexError(`"reference" can be up to 200 characters.`);
    const boardId = uid("b");
    const listIds = tpl.lists.map(() => uid("l"));
    const perList = new Map<string, number>();
    const ops: Op[] = [
      {
        c: "boards", id: boardId, op: "put",
        f: {
          wsId: s.wsId, name, description: a.description?.slice(0, 5000) || (tpl.id === "blank" ? "" : tpl.description),
          visibility: a.visibility ?? s.ws.defaultVisibility ?? "workspace", memberIds: [a.userId],
          labels: tpl.labels.map(([n, tone]) => ({ id: uid("lb"), name: n, tone })), listOrder: listIds, completionListId: listIds.at(-1),
          ...(tpl.color ? { color: tpl.color } : {}),
        },
      },
      ...tpl.lists.map((n, i): Op => ({ c: "lists", id: listIds[i], op: "put", f: { boardId, name: n, order: i } })),
    ];
    for (const [i, title] of tpl.tasks) {
      const listId = listIds[Math.min(i, listIds.length - 1)];
      const order = perList.get(listId) ?? 0;
      perList.set(listId, order + 1);
      const id = uid("t");
      ops.push(
        { c: "tasks", id, op: "put", f: { boardId, listId, order, title, followers: [a.userId] } },
        { c: "activity", id: uid("a"), op: "put", f: { taskId: id, text: "created this task (via API)" } },
      );
    }
    await apply(ctx, a.userId, ops, a.source);
    if (reference) await ctx.db.insert("boardReferences", { wsId: s.wsId, boardId, reference });
    if (stored) await ctx.db.insert("createKeys", { userId: a.userId, key: stored, taskId: boardId, at: Date.now() });
    return await answer(boardId);
  },
});

/** Client keys are only needed while a client may still retry; a week is ample. */
export const pruneCreateKeys = internalMutation({
  args: {},
  handler: async (ctx) => {
    const cutoff = Date.now() - 7 * 86400e3;
    const old = await ctx.db.query("createKeys").withIndex("by_at", (q) => q.lt("at", cutoff)).take(1000);
    for (const k of old) await ctx.db.delete(k._id);
    return null;
  },
});

export const updateTask = internalMutation({
  args: {
    userId: v.id("users"), workspace: ws, tokenWs: ws, source: v.string(), task: v.string(),
    title: v.optional(v.string()), ...taskFields,
    add_checklist_items: v.optional(v.array(v.string())), check_items: v.optional(v.array(v.string())),
  },
  handler: async (ctx, a) => {
    const s = await writeScope(ctx, a.userId, a.workspace, a.tokenWs);
    const t = await findTask(ctx, s, a.task);
    const board = s.boards.get(t.boardId)!;
    const f: Record<string, unknown> = {};
    const did: string[] = [];
    if (a.title !== undefined) { const title = a.title.trim().slice(0, 500); if (!title) throw new ConvexError("The title can't be empty."); f.title = title; did.push("renamed this"); }
    if (a.description !== undefined) { f.description = a.description; did.push("edited the description"); }
    let added: string[] = [];
    if (a.assignees !== undefined) {
      const ids = await resolvePeople(ctx, s, a.assignees, board);
      added = ids.filter((x) => !t.assigneeIds.includes(x));
      f.assigneeIds = ids;
      f.followers = [...new Set([...t.followers, ...ids])];
      did.push("changed the assignees");
    }
    if (a.due_date !== undefined) { f.dueDate = checkDate(a.due_date); did.push(f.dueDate ? `set the due date to ${f.dueDate}` : "removed the due date"); }
    if (a.due_time !== undefined) f.dueTime = checkTime(a.due_time);
    if (a.start_date !== undefined) { f.startDate = checkDate(a.start_date); did.push(f.startDate ? `set the start date to ${f.startDate}` : "removed the start date"); }
    if (a.priority !== undefined) { f.priority = checkPriority(a.priority); did.push(`set priority to ${a.priority}`); }
    if (a.labels !== undefined) { f.labelIds = resolveLabels(board, a.labels); did.push("changed the labels"); }
    if (a.add_checklist_items?.length || a.check_items?.length) {
      const cls = t.checklists.map((c) => ({ ...c, items: c.items.map((i) => ({ ...i })) }));
      if (a.add_checklist_items?.length) {
        const target = cls[0] ?? { id: uid("cl"), title: "Checklist", items: [] };
        if (!cls.length) cls.push(target);
        for (const text of a.add_checklist_items) if (text.trim()) target.items.push({ id: uid("ci"), text: text.trim().slice(0, 500), done: false });
        did.push(`added ${a.add_checklist_items.length} checklist item${a.add_checklist_items.length === 1 ? "" : "s"}`);
      }
      for (const text of a.check_items ?? []) {
        const item = cls.flatMap((c) => c.items).find((i) => i.text.toLowerCase() === text.trim().toLowerCase());
        if (!item) throw new ConvexError(`No checklist item "${text}" on ${t.key}.`);
        item.done = true;
      }
      if (a.check_items?.length) did.push("checked off checklist items");
      f.checklists = cls;
    }
    if (!Object.keys(f).length) throw new ConvexError("Nothing to change.");
    const ops: Op[] = [{ c: "tasks", id: t.cid, op: "put", f }];
    if (did.length) ops.push({ c: "activity", id: uid("a"), op: "put", f: { taskId: t.cid, text: did.join(", ") } });
    ops.push(...(await notifyOps(ctx, s, t, added, "assigned", "assigned you to")));
    await apply(ctx, a.userId, ops, a.source);
    return await taskSummary(ctx, s, (await ctx.db.get(t._id))!);
  },
});

export const moveTask = internalMutation({
  args: { userId: v.id("users"), workspace: ws, tokenWs: ws, source: v.string(), task: v.string(), list: v.string(), board: v.optional(v.string()) },
  handler: async (ctx, a) => {
    const s = await writeScope(ctx, a.userId, a.workspace, a.tokenWs);
    const t = await findTask(ctx, s, a.task);
    const board = a.board ? findBoard(s, a.board) : s.boards.get(t.boardId)!;
    const lists = await listsOf(ctx, board);
    const list = lists.find((l) => l.cid === a.list || l.name.toLowerCase() === a.list.trim().toLowerCase());
    if (!list) throw new ConvexError(`The ${board.name} board has no list "${a.list}". Lists: ${lists.map((l) => l.name).join(", ")}.`);
    const order = (await ctx.db.query("tasks").withIndex("by_board", (q) => q.eq("boardId", board.cid)).take(4000)).filter((x) => x.listId === list.cid).length;
    const f: Record<string, unknown> = { listId: list.cid, order };
    if (board.cid !== t.boardId) {
      f.boardId = board.cid;
      // Labels follow by name; ones the other board doesn't have are dropped.
      const from = s.boards.get(t.boardId)!;
      f.labelIds = t.labelIds.map((id) => from.labels.find((l) => l.id === id)?.name).map((n) => board.labels.find((l) => l.name === n)?.id).filter(Boolean);
    }
    if (board.completionListId === list.cid && !t.done) { f.done = true; f.completedAt = Date.now(); }
    await apply(ctx, a.userId, [
      { c: "tasks", id: t.cid, op: "put", f },
      { c: "activity", id: uid("a"), op: "put", f: { taskId: t.cid, text: `moved this to ${list.name}${board.cid !== t.boardId ? " on " + board.name : ""}` } },
    ], a.source);
    return await taskSummary(ctx, s, (await ctx.db.get(t._id))!);
  },
});

export const completeTask = internalMutation({
  args: { userId: v.id("users"), workspace: ws, tokenWs: ws, source: v.string(), task: v.string(), done: v.boolean() },
  handler: async (ctx, a) => {
    const s = await writeScope(ctx, a.userId, a.workspace, a.tokenWs);
    const t = await findTask(ctx, s, a.task);
    if (t.done === a.done) return await taskSummary(ctx, s, t);
    const board = s.boards.get(t.boardId)!;
    const f: Record<string, unknown> = { done: a.done, completedAt: a.done ? Date.now() : null };
    const ops: Op[] = [];
    if (a.done && board.completionListId && board.completionListId !== t.listId) {
      f.listId = board.completionListId;
      f.order = (await ctx.db.query("tasks").withIndex("by_board", (q) => q.eq("boardId", board.cid)).take(4000)).filter((x) => x.listId === board.completionListId).length;
    }
    ops.push({ c: "tasks", id: t.cid, op: "put", f }, { c: "activity", id: uid("a"), op: "put", f: { taskId: t.cid, text: a.done ? "marked this complete" : "reopened this task" } });
    await apply(ctx, a.userId, ops, a.source);
    return await taskSummary(ctx, s, (await ctx.db.get(t._id))!);
  },
});

export const addComment = internalMutation({
  args: { userId: v.id("users"), workspace: ws, tokenWs: ws, source: v.string(), task: v.string(), body: v.string() },
  handler: async (ctx, a) => {
    const s = await writeScope(ctx, a.userId, a.workspace, a.tokenWs);
    const t = await findTask(ctx, s, a.task);
    const body = a.body.trim().slice(0, 20000);
    if (!body) throw new ConvexError("The comment is empty.");
    const board = s.boards.get(t.boardId)!;
    // Mentions notify like in the app: @First for people who can see this board.
    const members = await ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", s.wsId)).take(1000);
    const mentioned: string[] = [];
    for (const m of members) {
      if (board.visibility === "private" && !board.memberIds.includes(m.userId)) continue;
      const u = await ctx.db.get(m.userId);
      const first = (u?.name ?? "").split(" ")[0];
      if (first && new RegExp("@" + first.replace(/[.*+?^${}()|[\]\\]/g, "\\$&") + "\\b", "i").test(body)) mentioned.push(m.userId);
    }
    const followers = [...new Set([...t.followers, a.userId])];
    const cid = uid("c");
    const ops: Op[] = [
      { c: "comments", id: cid, op: "put", f: { taskId: t.cid, body } },
      { c: "tasks", id: t.cid, op: "put", f: { followers } },
      ...(await notifyOps(ctx, s, t, mentioned, "mention", "mentioned you on")),
      ...(await notifyOps(ctx, s, t, followers.filter((id) => !mentioned.includes(id)), "comment", "commented on")),
    ];
    await apply(ctx, a.userId, ops, a.source);
    return { task: t.key, comment_id: cid, posted: true };
  },
});

/* For the REST API: day-to-day helpers that read the current time from the caller. */
export const today = internalQuery({
  args: { userId: v.id("users"), tokenWs: v.string(), now: v.number() },
  handler: async (ctx, { userId, tokenWs, now }) => {
    const s = await scopeFor(ctx, userId, tokenWs);
    return todayInZone(s.ws.timezone, now);
  },
});
