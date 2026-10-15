import { ConvexError } from "convex/values";
import type { MutationCtx } from "../_generated/server";
import { env } from "../_generated/server";

/*
 * Smart search plumbing shared by the service layer and convex/smartSearch.ts.
 *
 * Writes never call the model: they only mark a task or comment "dirty" (embedQueue), and a
 * scheduled job embeds dirty rows in batches. Nothing is queued while a workspace's AI helpers
 * are off, and turning them off deletes every embedding the workspace had.
 */

export const EMBED_MODEL = "gemini-embedding-2";
export const EMBED_DIMS = 768;
/** Characters of task or comment text that go into one embedding. */
export const EMBED_CHARS = 2000;

type Kind = "task" | "comment";

async function aiOn(ctx: MutationCtx, wsId: string, cache?: Map<string, boolean>) {
  if (cache?.has(wsId)) return cache.get(wsId)!;
  const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", wsId)).unique();
  const on = !!ws?.ai?.enabled;
  cache?.set(wsId, on);
  return on;
}

/** Queues a task or comment for (re-)embedding, once, if the workspace has AI helpers on. */
export async function markDirty(ctx: MutationCtx, wsId: string, kind: Kind, refId: string, cache?: Map<string, boolean>) {
  if (!(await aiOn(ctx, wsId, cache))) return;
  const at = Date.now();
  const row = await ctx.db.query("embedQueue").withIndex("by_ref", (q) => q.eq("refId", refId)).first();
  if (row) await ctx.db.patch(row._id, { at });
  else await ctx.db.insert("embedQueue", { wsId, kind, refId, at });
}

/** Removes one task's or comment's embedding and any pending queue row. */
export async function dropEmbedding(ctx: MutationCtx, refId: string) {
  for (const r of await ctx.db.query("embeddings").withIndex("by_ref", (q) => q.eq("refId", refId)).take(10)) await ctx.db.delete(r._id);
  for (const r of await ctx.db.query("embedQueue").withIndex("by_ref", (q) => q.eq("refId", refId)).take(10)) await ctx.db.delete(r._id);
}

/** Removes a task's embedding and the embeddings of its comments. */
export async function dropTaskEmbeddings(ctx: MutationCtx, taskCid: string) {
  await dropEmbedding(ctx, taskCid);
  for (const r of await ctx.db.query("embeddings").withIndex("by_task", (q) => q.eq("taskId", taskCid)).take(2000)) await ctx.db.delete(r._id);
}

/** Queues a task and its comments again (a task restored from Trash). */
export async function requeueTask(ctx: MutationCtx, wsId: string, taskCid: string) {
  await markDirty(ctx, wsId, "task", taskCid);
  for (const c of await ctx.db.query("comments").withIndex("by_task", (q) => q.eq("taskId", taskCid)).take(500)) await markDirty(ctx, wsId, "comment", c.cid);
}

/** The text a task is embedded from: title and the start of its description. */
export function taskText(t: { title: string; description?: string | null }) {
  const desc = (t.description ?? "").replace(/\s+/g, " ").trim();
  return `title: ${t.title.trim()} | text: ${desc}`.slice(0, EMBED_CHARS);
}

export function commentText(body: string, taskTitle: string) {
  return `title: ${taskTitle.trim()} | text: ${body.replace(/\s+/g, " ").trim()}`.slice(0, EMBED_CHARS);
}

export function queryText(q: string) {
  return `task: search result | query: ${q.trim().slice(0, 500)}`;
}

function normalize(v: number[]) {
  const n = Math.sqrt(v.reduce((s, x) => s + x * x, 0)) || 1;
  return v.map((x) => x / n);
}

/**
 * Embeds texts with Gemini (batchEmbedContents, 768 dimensions). gemini-embedding-2 takes the
 * retrieval task as a text prefix (see queryText/taskText) rather than a taskType field.
 */
export async function embedTexts(texts: string[]): Promise<number[][]> {
  const key = env.GEMINI_API_KEY;
  if (!key) throw new ConvexError("AI isn't set up on this server yet.");
  if (!texts.length) return [];
  const model = `models/${EMBED_MODEL}`;
  let res: Response;
  try {
    res = await fetch(`https://generativelanguage.googleapis.com/v1beta/${model}:batchEmbedContents`, {
      method: "POST",
      headers: { "Content-Type": "application/json", "x-goog-api-key": key },
      body: JSON.stringify({
        requests: texts.map((text) => ({ model, content: { parts: [{ text }] }, outputDimensionality: EMBED_DIMS })),
      }),
      signal: AbortSignal.timeout(20_000),
    });
  } catch {
    throw new ConvexError("The AI service didn't answer in time. Try again.");
  }
  const body = (await res.json().catch(() => ({}))) as { embeddings?: { values?: number[] }[]; error?: { message?: string } };
  if (!res.ok) {
    console.warn("gemini embed error", res.status, body.error?.message);
    throw new ConvexError(res.status === 429 ? "The AI service is busy. Try again in a minute." : "The AI service couldn't handle that request.");
  }
  const out = (body.embeddings ?? []).map((e) => e.values ?? []);
  if (out.length !== texts.length || out.some((v) => v.length !== EMBED_DIMS)) throw new ConvexError("The AI service sent back an unexpected answer.");
  return out.map(normalize);
}
