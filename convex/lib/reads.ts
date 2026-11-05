import { ConvexError } from "convex/values";
import type { QueryCtx } from "../_generated/server";
import type { Doc, Id } from "../_generated/dataModel";
import { roleIn } from "./viewer";
import { appUrl } from "./email";
import { addDays, canSeeBoardWith, todayInZone, type Role } from "../../src/shared/core";
import { computeFormulas, type FieldDef } from "../../src/shared/formula";
import { alsoOn } from "./placements";

/*
 * Read helpers shared by the REST API, the MCP tools, and in-app search. Every function takes the
 * acting user and returns only what that person can see in the workspace: boards they can't see
 * (private boards they're not on) never contribute tasks, comments, or counts.
 */

export type Scope = { wsId: string; userId: Id<"users">; role: Role; boards: Map<string, Doc<"boards">>; ws: Doc<"workspaces"> };

export async function scopeFor(ctx: QueryCtx, userId: Id<"users">, wsId: string): Promise<Scope> {
  const role = await roleIn(ctx, wsId, userId);
  if (!role) throw new ConvexError("You're not a member of that workspace.");
  const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", wsId)).unique();
  if (!ws) throw new ConvexError("That workspace no longer exists.");
  const all = await ctx.db.query("boards").withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(500);
  const boards = new Map(all.filter((b) => canSeeBoardWith(b, role, userId)).map((b) => [b.cid, b]));
  return { wsId, userId, role, boards, ws };
}

/** The workspace a request means: the one asked for, else the person's current one, else their first. */
export async function resolveWorkspace(ctx: QueryCtx, userId: Id<"users">, wanted?: string | null) {
  const memberships = await ctx.db.query("members").withIndex("by_user", (q) => q.eq("userId", userId)).take(100);
  if (!memberships.length) throw new ConvexError("You're not in any workspace yet.");
  if (wanted) {
    for (const m of memberships) {
      const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", m.wsId)).unique();
      if (ws && (ws.cid === wanted || ws.name.toLowerCase() === wanted.toLowerCase())) return ws.cid;
    }
    throw new ConvexError(`No workspace called "${wanted}". Use list_boards to see your workspaces.`);
  }
  const user = await ctx.db.get(userId);
  const current = user?.currentWorkspaceId;
  if (current && memberships.some((m) => m.wsId === current)) return current;
  return memberships[0].wsId;
}

/** A task's custom fields by name, only those with a value; formula fields are worked out here. */
export function customFields(board: Doc<"boards"> | undefined, t: Doc<"tasks">) {
  const fields = (Array.isArray(board?.fields) ? board.fields : []) as FieldDef[];
  const custom = (t.custom ?? {}) as Record<string, unknown>;
  const formulas = computeFormulas(custom, fields);
  const out: Record<string, string | number | boolean> = {};
  for (const f of fields) {
    const v = f.type === "formula" ? formulas[f.id] : custom[f.id];
    if (v === null || v === undefined || v === "") continue;
    if (typeof v === "string" || typeof v === "number" || typeof v === "boolean") out[f.name] = v;
  }
  return out;
}

export async function userNames(ctx: QueryCtx, ids: string[]) {
  const out: { id: string; name: string }[] = [];
  for (const id of ids.slice(0, 20)) {
    const u = await ctx.db.get(id as Id<"users">);
    if (u) out.push({ id, name: u.deleted ? "Deleted user" : u.name || (u.email ? u.email.split("@")[0] : "Teammate") });
  }
  return out;
}

export async function taskSummary(ctx: QueryCtx, s: Scope, t: Doc<"tasks">) {
  const board = s.boards.get(t.boardId);
  const list = await ctx.db.query("lists").withIndex("by_cid", (q) => q.eq("cid", t.listId)).unique();
  // Subtasks are listed under their parent's name ("in Social Media Creation"), not their own key.
  const parent = t.parentId ? await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", t.parentId!)).unique() : null;
  return {
    id: t.cid,
    key: t.key,
    title: t.title,
    board: board?.name ?? "",
    board_id: t.boardId,
    list: list?.name ?? "",
    list_id: t.listId,
    assignees: (await userNames(ctx, t.assigneeIds)).map((u) => u.name),
    priority: t.priority ?? "none",
    labels: t.labelIds.map((id) => board?.labels.find((l) => l.id === id)?.name).filter((x): x is string => !!x),
    label_tags: t.labelIds.map((id) => board?.labels.find((l) => l.id === id)).filter((l): l is { id: string; name: string; tone: string } => !!l).map((l) => ({ id: l.id, name: l.name, tone: l.tone })),
    due_date: t.dueDate ?? null,
    due_time: t.dueTime ?? null,
    done: t.done,
    // When it entered its current list (ms); older tasks fall back to their last update.
    list_entered_at: t.listEnteredAt ?? t.updatedAt,
    snoozed_until: t.snoozedUntil ?? null,
    custom_fields: customFields(board, t),
    // Other boards it also shows on ("Also show on…"), only boards this person can see.
    also_on: await alsoOn(ctx, t.cid, s.boards),
    url: appUrl(`/b/${t.boardId}/t/${t.cid}`),
    parent: parent && !parent.deletedAt ? { id: parent.cid, key: parent.key, title: parent.title } : null,
  };
}

export async function workspaceTasks(ctx: QueryCtx, s: Scope) {
  const rows = await ctx.db.query("tasks").withIndex("by_ws", (q) => q.eq("wsId", s.wsId)).take(8000);
  return rows.filter((t) => s.boards.has(t.boardId) && !t.deletedAt);
}

/** Finds a task by id or key (TSK-12) that the person can see. Same error for "missing" and "not allowed". */
export async function findTask(ctx: QueryCtx, s: Scope, idOrKey: string) {
  const ref = idOrKey.trim();
  const byKey = /^TSK-\d+$/i.test(ref);
  const t = byKey
    ? await ctx.db.query("tasks").withIndex("by_ws_and_key", (q) => q.eq("wsId", s.wsId).eq("key", ref.toUpperCase())).unique()
    : await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", ref)).unique();
  if (!t || t.deletedAt || t.wsId !== s.wsId || !s.boards.has(t.boardId)) throw new ConvexError(`No task ${ref} that you can see.`);
  return t;
}

export function findBoard(s: Scope, ref: string) {
  const r = ref.trim().toLowerCase();
  const b = s.boards.get(ref) ?? [...s.boards.values()].find((x) => !x.archived && x.name.toLowerCase() === r) ?? [...s.boards.values()].find((x) => !x.archived && x.name.toLowerCase().startsWith(r));
  if (!b) throw new ConvexError(`No board "${ref}" that you can see. Use list_boards to see the names.`);
  return b;
}

export async function listsOf(ctx: QueryCtx, board: Doc<"boards">) {
  const lists = await ctx.db.query("lists").withIndex("by_board", (q) => q.eq("boardId", board.cid)).take(500);
  const byId = new Map(lists.map((l) => [l.cid, l]));
  return board.listOrder.map((id) => byId.get(id)).filter((l): l is Doc<"lists"> => !!l && !l.archived);
}

export function snippet(text: string, query: string, width = 70) {
  const plain = text.replace(/\s+/g, " ").trim();
  const words = query.toLowerCase().split(/\s+/).filter(Boolean);
  const lower = plain.toLowerCase();
  let at = -1;
  for (const w of words) {
    at = lower.indexOf(w);
    if (at >= 0) break;
  }
  if (at < 0) return plain.slice(0, width * 2) + (plain.length > width * 2 ? "…" : "");
  const start = Math.max(0, at - width);
  const end = Math.min(plain.length, at + width);
  return (start > 0 ? "…" : "") + plain.slice(start, end) + (end < plain.length ? "…" : "");
}

export type SearchHit = { task: Doc<"tasks">; match: "title" | "description" | "comment"; snippet: string; commentId?: string };

/** Server full-text search: titles first, then descriptions, then comments (with a snippet). */
export async function searchTasks(ctx: QueryCtx, s: Scope, text: string, limit = 25): Promise<SearchHit[]> {
  const q = text.trim().slice(0, 200);
  if (!q) return [];
  const hits: SearchHit[] = [];
  const seen = new Set<string>();
  const add = (task: Doc<"tasks"> | null, match: SearchHit["match"], snip: string, commentId?: string) => {
    if (!task || task.deletedAt || !s.boards.has(task.boardId) || seen.has(task.cid)) return;
    seen.add(task.cid);
    hits.push({ task, match, snippet: snip, commentId });
  };
  // Exact task keys jump straight to the task.
  const key = /^TSK-\d+$/i.exec(q);
  if (key) add(await ctx.db.query("tasks").withIndex("by_ws_and_key", (x) => x.eq("wsId", s.wsId).eq("key", q.toUpperCase())).unique(), "title", "");
  for (const t of await ctx.db.query("tasks").withSearchIndex("search_title", (x) => x.search("title", q).eq("wsId", s.wsId)).take(40)) add(t, "title", "");
  for (const t of await ctx.db.query("tasks").withSearchIndex("search_description", (x) => x.search("description", q).eq("wsId", s.wsId)).take(40)) {
    add(t, "description", snippet(t.description ?? "", q));
  }
  for (const c of await ctx.db.query("comments").withSearchIndex("search_body", (x) => x.search("body", q).eq("wsId", s.wsId)).take(40)) {
    if (!s.boards.has(c.boardId)) continue;
    const t = await ctx.db.query("tasks").withIndex("by_cid", (x) => x.eq("cid", c.taskId)).unique();
    add(t, "comment", snippet(c.body, q), c.cid);
  }
  return hits.slice(0, limit);
}

export async function boardSummary(ctx: QueryCtx, s: Scope, board: Doc<"boards">, now: number) {
  const today = todayInZone(s.ws.timezone, now);
  const weekEnd = addDays(today, 7);
  const tasks = (await ctx.db.query("tasks").withIndex("by_board", (q) => q.eq("boardId", board.cid)).take(4000)).filter((t) => !t.deletedAt && !t.archived);
  const lists = await listsOf(ctx, board);
  const open = tasks.filter((t) => !t.done);
  const recent = (await ctx.db.query("activity").withIndex("by_ws", (q) => q.eq("wsId", s.wsId)).order("desc").take(400)).filter((a) => a.boardId === board.cid).slice(0, 10);
  const names = new Map((await userNames(ctx, [...new Set(recent.map((a) => a.userId))])).map((u) => [u.id, u.name]));
  const titles = new Map(tasks.map((t) => [t.cid, `${t.key} ${t.title}`]));
  return {
    board: board.name,
    board_id: board.cid,
    lists: lists.map((l) => ({ id: l.cid, name: l.name, open: open.filter((t) => t.listId === l.cid).length, total: tasks.filter((t) => t.listId === l.cid).length })),
    open: open.length,
    done: tasks.length - open.length,
    overdue: open.filter((t) => t.dueDate && t.dueDate < today).length,
    due_this_week: open.filter((t) => t.dueDate && t.dueDate >= today && t.dueDate <= weekEnd).length,
    recent_activity: recent.map((a) => ({ who: names.get(a.userId) ?? "Someone", what: a.text, task: titles.get(a.taskId) ?? "", at: new Date(a.at).toISOString() })),
  };
}
