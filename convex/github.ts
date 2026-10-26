import { ConvexError, v } from "convex/values";
import { env, httpAction, internalMutation, internalQuery, mutation } from "./_generated/server";
import { internal } from "./_generated/api";
import type { Id } from "./_generated/dataModel";
import { requireRole, requireViewer } from "./lib/viewer";
import { randomToken } from "./lib/random";
import { audit } from "./lib/audit";
import { actorFor, applyOps } from "./lib/service";
import { uid } from "../src/shared/core";

/*
 * GitHub pull request linking through a repository (or organization) webhook.
 * A PR whose title, branch, or description mentions a task key (TSK-123) shows on that task with
 * its state; with "complete on merge" on, merging marks the task done (moving it to the board's
 * completion list), acting as the person who connected GitHub.
 * Deliveries are verified with X-Hub-Signature-256 (HMAC-SHA256 of the raw body).
 */

const KEY = /\b(TSK-\d+)\b/gi;
const siteUrl = () => (env.CONVEX_SITE_URL || "").replace(/\/$/, "");

export const connect = mutation({
  args: { wsId: v.string() },
  handler: async (ctx, { wsId }) => {
    const me = await requireViewer(ctx);
    await requireRole(ctx, wsId, me.userId, ["owner", "admin"]);
    const old = await ctx.db.query("integrations").withIndex("by_ws_and_kind", (q) => q.eq("wsId", wsId).eq("kind", "github")).take(5);
    for (const r of old) await ctx.db.delete(r._id);
    const secret = randomToken();
    await ctx.db.insert("integrations", { wsId, kind: "github", secret, config: { autoComplete: true }, createdBy: me.userId, createdAt: Date.now() });
    await audit(ctx, { wsId, actorId: me.userId, action: "github.connected", meta: { replaced: old.length > 0 } });
    // Shown once: paste both into GitHub → Settings → Webhooks.
    return { secret, webhookUrl: `${siteUrl()}/github/webhook?ws=${encodeURIComponent(wsId)}` };
  },
});

export const configure = mutation({
  args: { wsId: v.string(), autoComplete: v.boolean() },
  handler: async (ctx, { wsId, autoComplete }) => {
    const me = await requireViewer(ctx);
    await requireRole(ctx, wsId, me.userId, ["owner", "admin"]);
    const row = await ctx.db.query("integrations").withIndex("by_ws_and_kind", (q) => q.eq("wsId", wsId).eq("kind", "github")).first();
    if (!row) throw new ConvexError("GitHub isn't connected.");
    await ctx.db.patch(row._id, { config: { ...(row.config as object), autoComplete } });
    await audit(ctx, { wsId, actorId: me.userId, action: "github.updated", meta: { autoComplete } });
    return null;
  },
});

export const disconnect = mutation({
  args: { wsId: v.string() },
  handler: async (ctx, { wsId }) => {
    const me = await requireViewer(ctx);
    await requireRole(ctx, wsId, me.userId, ["owner", "admin"]);
    const rows = await ctx.db.query("integrations").withIndex("by_ws_and_kind", (q) => q.eq("wsId", wsId).eq("kind", "github")).take(5);
    for (const r of rows) await ctx.db.delete(r._id);
    if (rows.length) await audit(ctx, { wsId, actorId: me.userId, action: "github.disconnected" });
    return null;
  },
});

export const secretFor = internalQuery({
  args: { wsId: v.string() },
  handler: async (ctx, { wsId }) => {
    const row = await ctx.db.query("integrations").withIndex("by_ws_and_kind", (q) => q.eq("wsId", wsId).eq("kind", "github")).first();
    return row ? row.secret : null;
  },
});

export type PrInfo = { repo: string; number: number; title: string; url: string; state: "open" | "closed" | "merged" | "draft"; at: number; author: string };

/** Links (or updates) one PR on every task it mentions. Returns which keys matched. */
export const applyPullRequest = internalMutation({
  args: { wsId: v.string(), keys: v.array(v.string()), pr: v.any(), merged: v.boolean() },
  handler: async (ctx, { wsId, keys, pr, merged }) => {
    const integ = await ctx.db.query("integrations").withIndex("by_ws_and_kind", (q) => q.eq("wsId", wsId).eq("kind", "github")).first();
    if (!integ) return { linked: [] as string[] };
    const info = pr as PrInfo;
    const linked: string[] = [];
    for (const key of keys) {
      const task = await ctx.db.query("tasks").withIndex("by_ws_and_key", (q) => q.eq("wsId", wsId).eq("key", key)).unique();
      if (!task || task.deletedAt) continue;
      const prs = ((task.prs as PrInfo[] | undefined) ?? []).filter((p) => !(p.repo === info.repo && p.number === info.number));
      const isNew = prs.length === ((task.prs as PrInfo[] | undefined) ?? []).length;
      await ctx.db.patch(task._id, { prs: [info, ...prs].slice(0, 20) });
      linked.push(key);
      const verb = merged ? "merged" : isNew ? "linked" : null;
      if (verb) {
        await ctx.db.insert("activity", {
          cid: uid("a"), wsId, boardId: task.boardId, taskId: task.cid, userId: integ.createdBy,
          text: `GitHub: pull request #${info.number} ${verb} (${info.repo})`, at: Date.now(),
        });
      }
      if (merged && !task.done && (integ.config as { autoComplete?: boolean }).autoComplete) {
        const board = await ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", task.boardId)).unique();
        const f: Record<string, unknown> = { done: true, completedAt: Date.now() };
        if (board?.completionListId && board.completionListId !== task.listId) f.listId = board.completionListId;
        try {
          const actor = await actorFor(ctx, integ.createdBy as Id<"users">);
          await applyOps(ctx, actor, [{ c: "tasks", id: task.cid, op: "put", f }], { source: "github" });
        } catch (e) {
          console.warn("GitHub auto-complete skipped:", e);
        }
      }
    }
    return { linked };
  },
});

async function hmacHex(secret: string, body: string) {
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const mac = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(body));
  return Array.from(new Uint8Array(mac), (b) => b.toString(16).padStart(2, "0")).join("");
}

function safeEqual(a: string, b: string) {
  if (a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return d === 0;
}

export function keysIn(...texts: (string | null | undefined)[]) {
  const out = new Set<string>();
  for (const t of texts) for (const m of String(t ?? "").matchAll(KEY)) out.add(m[1].toUpperCase());
  return [...out];
}

export const webhook = httpAction(async (ctx, req) => {
  const wsId = new URL(req.url).searchParams.get("ws") || "";
  const body = await req.text();
  const secret = wsId ? await ctx.runQuery(internal.github.secretFor, { wsId }) : null;
  if (!secret) return new Response("not found", { status: 404 });
  const sig = req.headers.get("x-hub-signature-256") || "";
  if (!safeEqual(sig, "sha256=" + (await hmacHex(secret, body)))) return new Response("invalid signature", { status: 401 });
  const event = req.headers.get("x-github-event");
  if (event === "ping") return new Response("pong");
  if (event !== "pull_request") return new Response("ignored");
  let p: {
    action?: string;
    repository?: { full_name?: string };
    pull_request?: { number: number; title: string; body?: string | null; html_url: string; state: string; merged?: boolean; draft?: boolean; head?: { ref?: string }; user?: { login?: string } };
  };
  try { p = JSON.parse(body); } catch { return new Response("bad request", { status: 400 }); }
  const pr = p.pull_request;
  if (!pr) return new Response("ignored");
  const keys = keysIn(pr.title, pr.head?.ref, pr.body);
  if (!keys.length) return new Response("no task keys");
  const merged = p.action === "closed" && !!pr.merged;
  const info: PrInfo = {
    repo: p.repository?.full_name || "", number: pr.number, title: pr.title.slice(0, 300), url: pr.html_url,
    state: merged ? "merged" : pr.state === "closed" ? "closed" : pr.draft ? "draft" : "open",
    at: Date.now(), author: pr.user?.login || "",
  };
  const res = await ctx.runMutation(internal.github.applyPullRequest, { wsId, keys, pr: info, merged });
  return new Response(JSON.stringify(res), { headers: { "Content-Type": "application/json" } });
});
