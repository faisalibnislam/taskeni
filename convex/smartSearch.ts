import { ConvexError, v } from "convex/values";
import { action, internalAction, internalMutation, internalQuery, query } from "./_generated/server";
import { internal } from "./_generated/api";
import type { Doc, Id } from "./_generated/dataModel";
import { requireViewer, roleIn } from "./lib/viewer";
import { scopeFor, searchTasks, snippet, taskSummary } from "./lib/reads";
import { aiConfigured } from "./lib/gemini";
import { commentText, embedTexts, markDirty, queryText, taskText } from "./lib/embed";
import { limits } from "./lib/limits";
import { getFlags } from "./lib/settings";

/*
 * Smart search: tasks and comments found by meaning as well as by words (every plan, only while
 * the workspace's AI helpers are on).
 *
 * Indexing: the service layer marks tasks (title/description) and comments dirty in embedQueue;
 * `processQueue` (cron, and again right away while there's a backlog) embeds them with Gemini
 * and stores the vectors. Embedding cost is part of the plan's cost model, so indexing uses no
 * AI credits. Turning AI on backfills the workspace; turning it off deletes every embedding.
 *
 * Searching: `search` embeds the query, asks the vector index for the workspace's nearest rows,
 * and hydrates them in one internal query that re-checks which boards the person can see. Tasks
 * the keyword search already finds are left out, so the app shows them as a separate group.
 */

const BATCH = 50;
const MIN_SCORE = 0.55;
const MAX_RESULTS = 8;

/* ───────── is it on? ───────── */

/** Whether smart search runs for this workspace (AI helpers on and configured). */
export const enabled = query({
  args: { wsId: v.string() },
  handler: async (ctx, { wsId }) => {
    const me = await requireViewer(ctx);
    if (!(await roleIn(ctx, wsId, me.userId))) return false;
    const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", wsId)).unique();
    return aiConfigured() && !!ws?.ai?.enabled;
  },
});

/* ───────── keeping embeddings fresh ───────── */

/** AI turned on: queues every task, then every comment, a page at a time. */
export const backfill = internalMutation({
  args: { wsId: v.string(), phase: v.union(v.literal("tasks"), v.literal("comments")), cursor: v.union(v.string(), v.null()) },
  handler: async (ctx, { wsId, phase, cursor }) => {
    const ai = new Map<string, boolean>();
    let next: { isDone: boolean; continueCursor: string };
    if (phase === "tasks") {
      const page = await ctx.db.query("tasks").withIndex("by_ws", (q) => q.eq("wsId", wsId)).paginate({ numItems: 200, cursor });
      for (const t of page.page) if (!t.deletedAt) await markDirty(ctx, wsId, "task", t.cid, ai);
      next = page;
    } else {
      const page = await ctx.db.query("comments").withIndex("by_ws", (q) => q.eq("wsId", wsId)).paginate({ numItems: 200, cursor });
      for (const c of page.page) await markDirty(ctx, wsId, "comment", c.cid, ai);
      next = page;
    }
    if (ai.get(wsId) === false) return null; // turned off again meanwhile
    if (!next.isDone) await ctx.scheduler.runAfter(0, internal.smartSearch.backfill, { wsId, phase, cursor: next.continueCursor });
    else if (phase === "tasks") await ctx.scheduler.runAfter(0, internal.smartSearch.backfill, { wsId, phase: "comments", cursor: null });
    else await ctx.scheduler.runAfter(0, internal.smartSearch.processQueue, {});
    return null;
  },
});

/** AI turned off: every embedding and queued row of the workspace goes. */
export const clearWorkspace = internalMutation({
  args: { wsId: v.string() },
  handler: async (ctx, { wsId }) => {
    const rows = await ctx.db.query("embeddings").withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(500);
    for (const r of rows) await ctx.db.delete(r._id);
    const queued = await ctx.db.query("embedQueue").withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(500);
    for (const r of queued) await ctx.db.delete(r._id);
    if (rows.length === 500 || queued.length === 500) await ctx.scheduler.runAfter(0, internal.smartSearch.clearWorkspace, { wsId });
    return null;
  },
});

const queueItem = v.object({
  queueId: v.id("embedQueue"),
  at: v.number(),
  wsId: v.string(),
  kind: v.union(v.literal("task"), v.literal("comment")),
  refId: v.string(),
  taskId: v.string(),
  text: v.union(v.string(), v.null()), // null: nothing to embed any more (deleted, or AI off)
});

/** The oldest queued rows with the text to embed. */
export const nextBatch = internalQuery({
  args: { limit: v.number() },
  handler: async (ctx, { limit }) => {
    if (!(await getFlags(ctx)).ai) return []; // AI paused for everyone: the queue waits
    const rows = await ctx.db.query("embedQueue").withIndex("by_at").take(Math.min(100, limit));
    const ws = new Map<string, boolean>();
    const out = [];
    for (const r of rows) {
      if (!ws.has(r.wsId)) ws.set(r.wsId, !!(await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", r.wsId)).unique())?.ai?.enabled);
      let text: string | null = null;
      let taskId = r.refId;
      if (ws.get(r.wsId)) {
        if (r.kind === "task") {
          const t = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", r.refId)).unique();
          if (t && !t.deletedAt) text = taskText(t);
        } else {
          const c = await ctx.db.query("comments").withIndex("by_cid", (q) => q.eq("cid", r.refId)).unique();
          const t = c ? await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", c.taskId)).unique() : null;
          if (c && t && !t.deletedAt && c.body.trim()) {
            text = commentText(c.body, t.title);
            taskId = c.taskId;
          }
        }
      }
      out.push({ queueId: r._id, at: r.at, wsId: r.wsId, kind: r.kind, refId: r.refId, taskId, text });
    }
    return out;
  },
});

export const store = internalMutation({
  args: { items: v.array(v.object({ item: queueItem, embedding: v.union(v.array(v.float64()), v.null()) })) },
  handler: async (ctx, { items }) => {
    const ws = new Map<string, boolean>();
    for (const { item, embedding } of items) {
      if (!ws.has(item.wsId)) ws.set(item.wsId, !!(await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", item.wsId)).unique())?.ai?.enabled);
      const existing = await ctx.db.query("embeddings").withIndex("by_ref", (q) => q.eq("refId", item.refId)).first();
      if (embedding && ws.get(item.wsId)) {
        const doc = { wsId: item.wsId, kind: item.kind, refId: item.refId, taskId: item.taskId, embedding, at: Date.now() };
        if (existing) await ctx.db.replace(existing._id, doc);
        else await ctx.db.insert("embeddings", doc);
      } else if (item.text === null && existing) {
        await ctx.db.delete(existing._id);
      }
      // Edited again while this batch was out: keep the row so the newer text is embedded next time.
      const q = await ctx.db.get(item.queueId);
      if (q && q.at === item.at) await ctx.db.delete(q._id);
    }
    return null;
  },
});

/** Embeds queued tasks and comments in batches. Runs from a cron and re-runs while there's a backlog. */
export const processQueue = internalAction({
  args: {},
  handler: async (ctx) => {
    if (!aiConfigured()) return null;
    const items = await ctx.runQuery(internal.smartSearch.nextBatch, { limit: BATCH });
    if (!items.length) return null;
    const todo = items.filter((i) => i.text !== null);
    let vectors: number[][] = [];
    try {
      vectors = await embedTexts(todo.map((i) => i.text!));
    } catch (err) {
      console.warn("smart search: embedding failed, will retry", err instanceof Error ? err.message : err);
      // Rows with nothing to embed still clear out.
      await ctx.runMutation(internal.smartSearch.store, { items: items.filter((i) => i.text === null).map((item) => ({ item, embedding: null })) });
      return null;
    }
    const byRef = new Map(todo.map((i, n) => [i.refId, vectors[n]]));
    await ctx.runMutation(internal.smartSearch.store, { items: items.map((item) => ({ item, embedding: byRef.get(item.refId) ?? null })) });
    if (items.length === BATCH) await ctx.scheduler.runAfter(0, internal.smartSearch.processQueue, {});
    return null;
  },
});

/* ───────── searching ───────── */

export const searchGate = internalQuery({
  args: { userId: v.id("users"), wsId: v.string() },
  handler: async (ctx, { userId, wsId }) => {
    const s = await scopeFor(ctx, userId, wsId);
    return aiConfigured() && !!s.ws.ai?.enabled;
  },
});

export type SmartHit = Awaited<ReturnType<typeof taskSummary>> & { match: "smart"; snippet: string; commentId: string | null; score: number };

/** Turns vector hits into results the person can see, best first, without tasks keyword search already finds. */
export const hydrate = internalQuery({
  args: { userId: v.id("users"), wsId: v.string(), q: v.string(), hits: v.array(v.object({ id: v.id("embeddings"), score: v.number() })) },
  handler: async (ctx, { userId, wsId, q, hits }): Promise<SmartHit[]> => {
    const s = await scopeFor(ctx, userId, wsId);
    if (!s.ws.ai?.enabled) return [];
    const keyword = new Set((await searchTasks(ctx, s, q, 30)).map((h) => h.task.cid));
    const seen = new Set<string>();
    const out: SmartHit[] = [];
    for (const h of hits) {
      if (h.score < MIN_SCORE || out.length >= MAX_RESULTS) continue;
      const row = await ctx.db.get(h.id);
      if (!row || row.wsId !== wsId || seen.has(row.taskId) || keyword.has(row.taskId)) continue;
      const task: Doc<"tasks"> | null = await ctx.db.query("tasks").withIndex("by_cid", (x) => x.eq("cid", row.taskId)).unique();
      // Visibility is checked now, against the task's current board, not when it was embedded.
      if (!task || task.deletedAt || task.wsId !== wsId || !s.boards.has(task.boardId)) continue;
      let snip = snippet(task.description ?? "", q);
      let commentId: string | null = null;
      if (row.kind === "comment") {
        const c = await ctx.db.query("comments").withIndex("by_cid", (x) => x.eq("cid", row.refId)).unique();
        if (!c || c.taskId !== task.cid) continue;
        snip = snippet(c.body, q);
        commentId = c.cid;
      }
      seen.add(task.cid);
      out.push({ ...(await taskSummary(ctx, s, task)), match: "smart", snippet: snip, commentId, score: Math.round(h.score * 1000) / 1000 });
    }
    return out;
  },
});

export const search = action({
  args: { wsId: v.string(), q: v.string() },
  handler: async (ctx, { wsId, q }): Promise<SmartHit[]> => {
    const text = q.trim();
    if (text.length < 3) return [];
    const me = await ctx.runQuery(internal.account.viewerForAction, {});
    if (!me) throw new ConvexError("Sign in to continue.");
    const userId = me.userId as Id<"users">;
    // While AI is off nothing is sent to the model provider: search stays keyword-only.
    if (!(await ctx.runQuery(internal.smartSearch.searchGate, { userId, wsId }))) return [];
    const rl = await limits.limit(ctx, "smartSearch", { key: me.userId });
    if (!rl.ok) throw new ConvexError("Slow down a little: too many searches. Try again in a few seconds.");
    const [vector] = await embedTexts([queryText(text)]);
    const hits = await ctx.vectorSearch("embeddings", "by_embedding", { vector, limit: 32, filter: (f) => f.eq("wsId", wsId) });
    return await ctx.runQuery(internal.smartSearch.hydrate, { userId, wsId, q: text, hits: hits.map((h) => ({ id: h._id, score: h._score })) });
  },
});
