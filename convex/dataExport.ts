import { v } from "convex/values";
import { ConvexError } from "convex/values";
import { action, internalAction, internalMutation, internalQuery, query } from "./_generated/server";
import type { ActionCtx, MutationCtx, QueryCtx } from "./_generated/server";
import { internal } from "./_generated/api";
import type { Doc, Id } from "./_generated/dataModel";
import { requireBoard, requireRole, requireViewer, workspaceByCid } from "./lib/viewer";
import { planFor } from "./lib/plan";
import { canSeeBoardWith, type Role } from "../src/shared/core";
import { buildExport, exportFileName, filterExport, type ExportParts, type ExportScope, type TaskeniExport } from "../src/shared/exportFormat";
import { boardVotes } from "./lib/votes";

/*
 * Full export and nightly backups (src/shared/exportFormat.ts).
 *
 * - "Export workspace (JSON)" (owners and admins: every board they can see) and "Export board
 *   (JSON)" (anyone who can see the board) are actions. They read in batches through internal
 *   queries (a board's tasks a page at a time, comments a page at a time), so a big workspace
 *   never hits one transaction's read limits, then build the document and hand it back. A very
 *   large file goes to file storage instead, as a link that is deleted after an hour.
 * - Business workspaces get a backup every night: the same document, written to file storage and
 *   listed in `backups`, kept 30 days. Restoring copies one board back in as a new board (the
 *   client runs the same importer as for files), so a restore never overwrites anything.
 */

const TASK_PAGE = 300;
const COMMENT_PAGE = 2000;
const MAX_BOARDS = 500;
const KEEP_DAYS = 30;
const DAY = 86400e3;
// Above this the export is stored and sent as a link (an action result can be at most 16 MiB).
const INLINE_MAX = 8 * 1024 * 1024;

const strip = <T extends { _id: unknown; _creationTime: number; cid: string }>(d: T) => {
  const { _id, _creationTime, cid, ...rest } = d;
  void _id;
  void _creationTime;
  return { id: cid, ...rest } as Record<string, unknown>;
};

/** Who may export what. Workspace: owners and admins, only boards they can see. Board: anyone who can see it. */
export const exportScope = internalQuery({
  args: { wsId: v.optional(v.string()), boardId: v.optional(v.string()) },
  handler: async (ctx, { wsId, boardId }): Promise<{ wsId: string; boardIds: string[]; name: string }> => {
    const viewer = await requireViewer(ctx);
    if (boardId) {
      const { board } = await requireBoard(ctx, boardId, viewer.userId);
      return { wsId: board.wsId, boardIds: [board.cid], name: board.name };
    }
    if (!wsId) throw new ConvexError("Pick a workspace or a board to export.");
    const role = await requireRole(ctx, wsId, viewer.userId, ["owner", "admin"]);
    const ws = await workspaceByCid(ctx, wsId);
    const boards = await ctx.db.query("boards").withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(MAX_BOARDS);
    return { wsId, boardIds: boards.filter((b) => canSeeBoardWith(b, role, viewer.userId)).map((b) => b.cid), name: ws?.name || "Workspace" };
  },
});

/** The workspace, its plan and its people (members only, with their emails). */
export const workspacePart = internalQuery({
  args: { wsId: v.string() },
  handler: async (ctx, { wsId }) => {
    const ws = await workspaceByCid(ctx, wsId);
    if (!ws) return null;
    const members = await ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(2000);
    const people = [];
    for (const m of members) {
      const u = await ctx.db.get(m.userId);
      if (!u) continue;
      people.push({ id: m.userId as string, name: u.deleted ? "Deleted user" : u.name || "Teammate", email: u.deleted ? "" : u.email || "", role: m.role });
    }
    return {
      workspace: { id: ws.cid, name: ws.name, icon: ws.icon, timezone: ws.timezone, defaultVisibility: ws.defaultVisibility, plan: planFor(ws).id },
      people,
      business: planFor(ws).id === "business",
    };
  },
});

/** One board with its lists, schedules, automations, request form (no token) and vote counts. */
export const boardPart = internalQuery({
  args: { boardId: v.string() },
  handler: async (ctx, { boardId }) => {
    const b = await ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", boardId)).unique();
    if (!b) return null;
    const lists = await ctx.db.query("lists").withIndex("by_board", (q) => q.eq("boardId", boardId)).take(1000);
    const series = (await ctx.db.query("series").withIndex("by_ws", (q) => q.eq("wsId", b.wsId)).take(3000)).filter((s) => s.boardId === boardId);
    const automations = await ctx.db.query("automations").withIndex("by_board", (q) => q.eq("boardId", boardId)).take(200);
    const forms = await ctx.db.query("forms").withIndex("by_board", (q) => q.eq("boardId", boardId)).take(5);
    // Tasks of other boards shown here, with their key and title (the file may not hold the task).
    const placements = [];
    for (const p of await ctx.db.query("placements").withIndex("by_board", (q) => q.eq("boardId", boardId)).take(4000)) {
      const t = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", p.taskId)).unique();
      if (!t || t.deletedAt) continue;
      placements.push({ ...strip(p), task: { key: t.key, title: t.title } });
    }
    return {
      placements,
      board: strip(b),
      lists: lists.map(strip),
      series: series.map(strip),
      automations: automations.map(strip),
      forms: forms.map((f) => ({ boardId: f.boardId, enabled: f.enabled, title: f.title, intro: f.intro, listId: f.listId, fieldIds: f.fieldIds })),
      votes: b.votes ? await boardVotes(ctx, boardId) : {},
    };
  },
});

/** A page of a board's tasks (not the ones in Trash), files with their download links. */
export const taskPage = internalQuery({
  args: { boardId: v.string(), cursor: v.union(v.string(), v.null()) },
  handler: async (ctx, { boardId, cursor }) => {
    const page = await ctx.db.query("tasks").withIndex("by_board", (q) => q.eq("boardId", boardId)).paginate({ numItems: TASK_PAGE, cursor });
    const tasks = [];
    for (const t of page.page) {
      if (t.deletedAt) continue;
      const attachments = [];
      for (const a of t.attachments) attachments.push({ ...a, url: a.storageId ? await ctx.storage.getUrl(a.storageId) : null });
      tasks.push({ ...strip(t), attachments });
    }
    return { tasks, cursor: page.continueCursor, done: page.isDone };
  },
});

/** A page of the workspace's comments; the caller keeps the ones on exported boards. */
export const commentPage = internalQuery({
  args: { wsId: v.string(), cursor: v.union(v.string(), v.null()) },
  handler: async (ctx, { wsId, cursor }) => {
    const page = await ctx.db.query("comments").withIndex("by_ws", (q) => q.eq("wsId", wsId)).paginate({ numItems: COMMENT_PAGE, cursor });
    return { comments: page.page.map(strip), cursor: page.continueCursor, done: page.isDone };
  },
});

type Collected = { doc: ReturnType<typeof buildExport>; business: boolean };

/** Reads every part of the export in batches and builds the document. */
async function collect(ctx: ActionCtx, wsId: string, boardIds: string[], scope: ExportScope): Promise<Collected | null> {
  const ws = await ctx.runQuery(internal.dataExport.workspacePart, { wsId });
  if (!ws) return null;
  const parts: ExportParts = { scope, exportedAt: Date.now(), workspace: ws.workspace, people: ws.people, boards: [], lists: [], tasks: [], comments: [], series: [], automations: [], forms: [], votes: {}, placements: [] };
  const ids = new Set<string>();
  for (const boardId of boardIds) {
    const b = await ctx.runQuery(internal.dataExport.boardPart, { boardId });
    if (!b || b.board.wsId !== wsId) continue;
    ids.add(boardId);
    parts.boards.push(b.board);
    parts.lists.push(...b.lists);
    parts.series!.push(...b.series);
    parts.automations!.push(...b.automations);
    parts.forms!.push(...b.forms);
    Object.assign(parts.votes!, b.votes);
    parts.placements!.push(...b.placements);
    let cursor: string | null = null;
    for (;;) {
      const page: { tasks: Record<string, unknown>[]; cursor: string; done: boolean } = await ctx.runQuery(internal.dataExport.taskPage, { boardId, cursor });
      parts.tasks.push(...page.tasks);
      if (page.done) break;
      cursor = page.cursor;
    }
  }
  if (ids.size) {
    let cursor: string | null = null;
    for (;;) {
      const page: { comments: Record<string, unknown>[]; cursor: string; done: boolean } = await ctx.runQuery(internal.dataExport.commentPage, { wsId, cursor });
      parts.comments!.push(...page.comments.filter((c) => ids.has(c.boardId as string)));
      if (page.done) break;
      cursor = page.cursor;
    }
  }
  return { doc: buildExport(parts), business: ws.business };
}

const exportResult = v.object({ name: v.string(), json: v.union(v.string(), v.null()), url: v.union(v.string(), v.null()) });
type ExportResult = { name: string; json: string | null; url: string | null };
type Scope = { wsId: string; boardIds: string[]; name: string };

async function deliver(ctx: ActionCtx, name: string, doc: Collected["doc"]): Promise<ExportResult> {
  const json = JSON.stringify(doc, null, 2);
  const file = exportFileName(name, doc.exportedAt.slice(0, 10));
  if (json.length <= INLINE_MAX) return { name: file, json, url: null };
  const storageId = await ctx.storage.store(new Blob([json], { type: "application/json" }));
  await ctx.scheduler.runAfter(3600e3, internal.dataExport.dropFile, { storageId });
  return { name: file, json: null, url: await ctx.storage.getUrl(storageId) };
}

/** Settings → Data: the whole workspace (owners and admins), every board they can see. */
export const exportWorkspace = action({
  args: { wsId: v.string() },
  returns: exportResult,
  handler: async (ctx, { wsId }): Promise<ExportResult> => {
    const scope: Scope = await ctx.runQuery(internal.dataExport.exportScope, { wsId });
    const got = await collect(ctx, scope.wsId, scope.boardIds, "workspace");
    if (!got) throw new ConvexError("That workspace no longer exists.");
    return await deliver(ctx, scope.name, got.doc);
  },
});

/** Board menu: one board, for anyone who can see it. */
export const exportBoard = action({
  args: { boardId: v.string() },
  returns: exportResult,
  handler: async (ctx, { boardId }): Promise<ExportResult> => {
    const scope: Scope = await ctx.runQuery(internal.dataExport.exportScope, { boardId });
    const got = await collect(ctx, scope.wsId, scope.boardIds, "board");
    if (!got) throw new ConvexError("That board no longer exists.");
    return await deliver(ctx, scope.name, got.doc);
  },
});

export const dropFile = internalMutation({
  args: { storageId: v.id("_storage") },
  handler: async (ctx, { storageId }) => {
    if (await ctx.db.system.get("_storage", storageId)) await ctx.storage.delete(storageId);
  },
});

/* ───────── nightly backups (Business) ───────── */

/** The nightly cron: a page of workspaces at a time; each Business one gets its backup job. */
export const planBackups = internalMutation({
  args: { cursor: v.optional(v.union(v.string(), v.null())) },
  handler: async (ctx, { cursor }) => {
    const page = await ctx.db.query("workspaces").paginate({ numItems: 200, cursor: cursor ?? null });
    let n = 0;
    for (const ws of page.page) {
      if (planFor(ws).id !== "business") continue;
      // Spread out so a night with many workspaces doesn't run every backup at once.
      await ctx.scheduler.runAfter(n++ * 5000, internal.dataExport.backupWorkspace, { wsId: ws.cid });
    }
    if (!page.isDone) await ctx.scheduler.runAfter(0, internal.dataExport.planBackups, { cursor: page.continueCursor });
  },
});

export const allBoardIds = internalQuery({
  args: { wsId: v.string() },
  handler: async (ctx, { wsId }) => (await ctx.db.query("boards").withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(MAX_BOARDS)).map((b) => b.cid),
});

/**
 * One workspace's backup: every board (private ones too), into file storage, then old ones go.
 * The file is never handed out as it is: people get a copy with only the boards they can see
 * (backupFile below), and the list names only those boards.
 */
export const backupWorkspace = internalAction({
  args: { wsId: v.string() },
  handler: async (ctx, { wsId }) => {
    const boardIds: string[] = await ctx.runQuery(internal.dataExport.allBoardIds, { wsId });
    const got = await collect(ctx, wsId, boardIds, "backup");
    if (!got || !got.business) return null; // gone, or no longer on Business
    const json = JSON.stringify(got.doc);
    const storageId = await ctx.storage.store(new Blob([json], { type: "application/json" }));
    const per = (rows: Record<string, unknown>[], id: string) => rows.filter((r) => r.boardId === id).length;
    const boards = got.doc.boards.map((b) => {
      const id = b.id as string;
      const priv = b.visibility === "private";
      return { id, name: String(b.name || "Untitled board"), private: priv, ...(priv ? { memberIds: (b.memberIds as string[] | undefined) ?? [] } : {}), tasks: per(got.doc.tasks, id), comments: per(got.doc.comments, id) };
    });
    await ctx.runMutation(internal.dataExport.recordBackup, { wsId, storageId, size: json.length, counts: got.doc.counts, boards });
    return null;
  },
});

const countsV = v.object({ boards: v.number(), lists: v.number(), tasks: v.number(), comments: v.number(), attachments: v.number() });
const backupBoardV = v.object({ id: v.string(), name: v.string(), private: v.optional(v.boolean()), memberIds: v.optional(v.array(v.string())), tasks: v.optional(v.number()), comments: v.optional(v.number()) });

export const recordBackup = internalMutation({
  args: { wsId: v.string(), storageId: v.id("_storage"), size: v.number(), counts: countsV, boards: v.array(backupBoardV) },
  handler: async (ctx, a) => {
    const now = Date.now();
    await ctx.db.insert("backups", { wsId: a.wsId, storageId: a.storageId, createdAt: now, size: a.size, counts: a.counts, boards: a.boards.slice(0, 500) });
    const old = await ctx.db.query("backups").withIndex("by_ws_and_createdAt", (q) => q.eq("wsId", a.wsId).lt("createdAt", now - KEEP_DAYS * DAY)).take(100);
    for (const r of old) await dropBackup(ctx, r);
  },
});

export async function dropBackup(ctx: MutationCtx, r: Doc<"backups">) {
  if (await ctx.db.system.get("_storage", r.storageId)) await ctx.storage.delete(r.storageId);
  await ctx.db.delete(r._id);
}

type BoardAccess = { visibility: string; memberIds: string[] };

/** The workspace's boards as they are now, for deciding which backed-up boards someone may see. */
async function currentBoards(ctx: QueryCtx, wsId: string) {
  const out = new Map<string, BoardAccess>();
  for (const b of await ctx.db.query("boards").withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(MAX_BOARDS)) out.set(b.cid, { visibility: b.visibility, memberIds: b.memberIds });
  return out;
}

/**
 * May this person see a board from a backup? By the board as it is now, the same rule as a manual
 * export; a board deleted since goes by who could see it when the backup was made.
 */
function seesBackedUp(id: string, then: BoardAccess, now: Map<string, BoardAccess>, role: Role, userId: string) {
  return canSeeBoardWith({ wsId: "", ...(now.get(id) ?? then) }, role, userId);
}

/** Settings → Data: this workspace's backups, newest first (owners and admins, Business). Each lists only the boards the viewer can see. */
export const backups = query({
  args: { wsId: v.string() },
  handler: async (ctx, { wsId }) => {
    const viewer = await requireViewer(ctx);
    const ws = await workspaceByCid(ctx, wsId);
    if (!ws) return null;
    const role = await requireRole(ctx, wsId, viewer.userId);
    const business = planFor(ws).id === "business";
    const canManage = role === "owner" || role === "admin";
    if (!business || !canManage) return { business, canManage, rows: [] };
    const rows = await ctx.db.query("backups").withIndex("by_ws_and_createdAt", (q) => q.eq("wsId", wsId)).order("desc").take(KEEP_DAYS + 5);
    const now = await currentBoards(ctx, wsId);
    const out = [];
    for (const r of rows) {
      const all = r.boards ?? [];
      const boards = all.filter((b) => seesBackedUp(b.id, { visibility: b.private ? "private" : "workspace", memberIds: b.memberIds ?? [] }, now, role, viewer.userId));
      const sum = (k: "tasks" | "comments") => boards.reduce((n, b) => n + (b[k] ?? 0), 0);
      out.push({
        id: r._id as string,
        createdAt: r.createdAt,
        boards: boards.map((b) => ({ id: b.id, name: b.name })),
        counts: { boards: boards.length, tasks: sum("tasks"), comments: sum("comments") },
        // The file's size only when the viewer gets all of it.
        size: boards.length === all.length ? r.size : null,
      });
    }
    return { business, canManage, rows: out };
  },
});

/** Who's asking for a backup's file, and the workspace's boards now (backupFile). */
export const backupAccess = internalQuery({
  args: { backupId: v.id("backups") },
  handler: async (ctx, { backupId }) => {
    const viewer = await requireViewer(ctx);
    const r = await ctx.db.get(backupId);
    if (!r) throw new ConvexError("That backup is gone.");
    const role = await requireRole(ctx, r.wsId, viewer.userId, ["owner", "admin"]);
    const ws = await workspaceByCid(ctx, r.wsId);
    if (planFor(ws).id !== "business") throw new ConvexError("Nightly backups are part of the Business plan.");
    return { storageId: r.storageId, createdAt: r.createdAt, role, userId: viewer.userId as string, boards: [...(await currentBoards(ctx, r.wsId)).entries()] };
  },
});

/**
 * Settings → Data → a backup → Download or "Restore a board…": the backup with only the boards the
 * viewer can see (src/shared/exportFormat.ts filterExport: their tasks, comments, files and
 * placements; nothing of the others), stored as a link that's deleted after an hour.
 */
export const backupFile = action({
  args: { backupId: v.id("backups") },
  returns: v.object({ name: v.string(), url: v.string() }),
  handler: async (ctx, { backupId }): Promise<{ name: string; url: string }> => {
    const a: { storageId: Id<"_storage">; createdAt: number; role: Role; userId: string; boards: [string, BoardAccess][] } = await ctx.runQuery(internal.dataExport.backupAccess, { backupId });
    const blob = await ctx.storage.get(a.storageId);
    if (!blob) throw new ConvexError("This backup's file is gone.");
    const doc = JSON.parse(await blob.text()) as TaskeniExport;
    const now = new Map(a.boards);
    const keep = new Set<string>();
    for (const b of Array.isArray(doc.boards) ? doc.boards : []) {
      const then = { visibility: b.visibility === "private" ? "private" : "workspace", memberIds: Array.isArray(b.memberIds) ? (b.memberIds as string[]) : [] };
      if (seesBackedUp(b.id as string, then, now, a.role, a.userId)) keep.add(b.id as string);
    }
    const json = JSON.stringify(filterExport(doc, keep));
    const storageId = await ctx.storage.store(new Blob([json], { type: "application/json" }));
    await ctx.scheduler.runAfter(3600e3, internal.dataExport.dropFile, { storageId });
    const url = await ctx.storage.getUrl(storageId);
    if (!url) throw new ConvexError("Couldn't prepare the backup. Try again.");
    return { name: "Taskeni backup " + new Date(a.createdAt).toISOString().slice(0, 10) + ".json", url };
  },
});
