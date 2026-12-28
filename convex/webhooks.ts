import { ConvexError, v } from "convex/values";
import { internalAction, internalMutation, internalQuery, mutation, query } from "./_generated/server";
import { internal } from "./_generated/api";
import { requireRole, requireViewer } from "./lib/viewer";
import { randomToken } from "./lib/random";
import { WEBHOOK_EVENTS } from "./lib/outbox";
import { audit } from "./lib/audit";
import { liveGrant } from "./lib/connectedApps";
import { deleteWebhook, hookOwner, managesWebhooks } from "./lib/webhookAccess";
import { roleIn } from "./lib/viewer";
import type { Doc, Id } from "./_generated/dataModel";

/*
 * Outgoing webhooks. Each delivery is POSTed as JSON with a signature header:
 *   Taskeni-Signature: t=<unix seconds>,v1=<hex HMAC-SHA256 of "<t>.<body>" with the webhook secret>
 * Non-2xx responses and network errors retry with backoff (1m, 5m, 30m, 2h, 12h), then fail.
 * A retry sends the same body, so its `id` stays the same. `version` only goes up for a task, so a
 * receiver can drop an event that arrives late. The API is described in docs/API.md.
 */

const BACKOFF_MS = [60e3, 5 * 60e3, 30 * 60e3, 2 * 3600e3, 12 * 3600e3];

export async function sign(secret: string, timestamp: number, body: string) {
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const mac = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(`${timestamp}.${body}`));
  return Array.from(new Uint8Array(mac), (b) => b.toString(16).padStart(2, "0")).join("");
}

function validUrl(url: string) {
  try {
    const u = new URL(url);
    if (u.protocol !== "https:" && !(u.protocol === "http:" && (u.hostname === "localhost" || u.hostname === "127.0.0.1"))) return false;
    return true;
  } catch {
    return false;
  }
}

/* ───────── settings (owners and admins) ───────── */

export const list = query({
  args: { wsId: v.string() },
  handler: async (ctx, { wsId }) => {
    const me = await requireViewer(ctx);
    await requireRole(ctx, wsId, me.userId, ["owner", "admin"]);
    const hooks = await ctx.db.query("webhooks").withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(20);
    const out = [];
    for (const h of hooks) {
      const deliveries = await ctx.db.query("webhookDeliveries").withIndex("by_webhook", (q) => q.eq("webhookId", h._id)).order("desc").take(15);
      out.push({
        id: h._id, url: h.url, events: h.events, active: h.active, createdAt: h.createdAt,
        secretHint: h.secret.slice(0, 6) + "…",
        token: h.tokenId ? (await ctx.db.get(h.tokenId))?.name ?? null : null, // added by this API token
        app: h.grantId ? (await liveGrant(ctx, h.createdBy as Id<"users">, h.grantId))?.name ?? "a disconnected app" : null, // added by this connected app
        deliveries: deliveries.map((d) => ({ id: d._id, event: d.event, status: d.status, attempts: d.attempts, responseCode: d.responseCode ?? null, lastError: d.lastError ?? null, at: d.at })),
      });
    }
    return { hooks: out, events: WEBHOOK_EVENTS };
  },
});

export const create = mutation({
  args: { wsId: v.string(), url: v.string(), events: v.array(v.string()) },
  handler: async (ctx, { wsId, url, events }) => {
    const me = await requireViewer(ctx);
    await requireRole(ctx, wsId, me.userId, ["owner", "admin"]);
    if (!validUrl(url.trim())) throw new ConvexError("Use an https:// URL.");
    const chosen = events.filter((e) => (WEBHOOK_EVENTS as readonly string[]).includes(e));
    if (!chosen.length) throw new ConvexError("Pick at least one event.");
    const existing = await ctx.db.query("webhooks").withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(11);
    if (existing.length >= 10) throw new ConvexError("A workspace can have up to 10 webhooks.");
    const secret = "whsec_" + randomToken();
    const id = await ctx.db.insert("webhooks", { wsId, url: url.trim(), secret, events: chosen, active: true, createdBy: me.userId, createdAt: Date.now() });
    await audit(ctx, { wsId, actorId: me.userId, action: "webhook.created", targetId: id, targetName: url.trim(), meta: { events: chosen } });
    // The signing secret is shown once, now.
    return { id, secret };
  },
});

export const update = mutation({
  args: { id: v.id("webhooks"), active: v.optional(v.boolean()), events: v.optional(v.array(v.string())) },
  handler: async (ctx, { id, active, events }) => {
    const me = await requireViewer(ctx);
    const h = await ctx.db.get(id);
    if (!h) return null;
    await requireRole(ctx, h.wsId, me.userId, ["owner", "admin"]);
    const patch: { active?: boolean; events?: string[] } = {};
    if (active !== undefined) patch.active = active;
    if (events) patch.events = events.filter((e) => (WEBHOOK_EVENTS as readonly string[]).includes(e));
    await ctx.db.patch(id, patch);
    const toggled = patch.active !== undefined && patch.active !== h.active;
    const changedEvents = !!patch.events && patch.events.join() !== h.events.join();
    if (toggled || changedEvents) await audit(ctx, { wsId: h.wsId, actorId: me.userId, action: "webhook.updated", targetId: id, targetName: h.url, meta: toggled ? { active: patch.active } : { events: patch.events } });
    return null;
  },
});

export const remove = mutation({
  args: { id: v.id("webhooks") },
  handler: async (ctx, { id }) => {
    const me = await requireViewer(ctx);
    const h = await ctx.db.get(id);
    if (!h) return null;
    await requireRole(ctx, h.wsId, me.userId, ["owner", "admin"]);
    await deleteWebhook(ctx, id);
    await audit(ctx, { wsId: h.wsId, actorId: me.userId, action: "webhook.deleted", targetId: id, targetName: h.url });
    return null;
  },
});

/** Sends a ping event so people can check their endpoint. */
export const test = mutation({
  args: { id: v.id("webhooks") },
  handler: async (ctx, { id }) => {
    const me = await requireViewer(ctx);
    const h = await ctx.db.get(id);
    if (!h) throw new ConvexError("That webhook no longer exists.");
    await requireRole(ctx, h.wsId, me.userId, ["owner", "admin"]);
    const payload = JSON.stringify({ id: "evt_ping_" + Date.now(), type: "ping", created_at: new Date().toISOString(), workspace_id: h.wsId, data: {} });
    const deliveryId = await ctx.db.insert("webhookDeliveries", { wsId: h.wsId, webhookId: id, event: "ping", payload, status: "pending", attempts: 0, at: Date.now() });
    await ctx.scheduler.runAfter(0, internal.webhooks.deliver, { deliveryId });
    return null;
  },
});

/* ───────── by API key: a token's own webhooks (GET, POST, DELETE /api/v1/webhooks) ───────── */

const publicHook = (h: Doc<"webhooks">) => ({ id: h._id as string, url: h.url, events: h.events, active: h.active, created_at: new Date(h.createdAt).toISOString() });

/** Who is asking: an API token, or a connected app's grant (convex/connectApps.ts). convex/rest.ts has checked it. */
const key = v.union(v.object({ tokenId: v.id("apiTokens") }), v.object({ grantId: v.string(), userId: v.id("users"), wsId: v.string() }));

export const keyList = internalQuery({
  args: { key },
  handler: async (ctx, { key }) => {
    const rows = "tokenId" in key
      ? await ctx.db.query("webhooks").withIndex("by_tokenId", (q) => q.eq("tokenId", key.tokenId)).take(20)
      : await ctx.db.query("webhooks").withIndex("by_grantId", (q) => q.eq("grantId", key.grantId)).take(20);
    return { webhooks: rows.map(publicHook), events: WEBHOOK_EVENTS };
  },
});

export const keyCreate = internalMutation({
  args: { key, url: v.string(), events: v.array(v.string()) },
  handler: async (ctx, { key, url, events }) => {
    const token = "tokenId" in key ? await ctx.db.get(key.tokenId) : null;
    const grant = "grantId" in key ? await liveGrant(ctx, key.userId, key.grantId) : null;
    const { wsId, userId } = token && !token.revokedAt && token.scope === "write" ? token
      : "grantId" in key && grant?.scope === "write" ? key : { wsId: null, userId: null };
    if (!wsId) throw new ConvexError({ status: 403, message: "This token can't add webhooks." });
    if (!managesWebhooks(await roleIn(ctx, wsId, userId))) throw new ConvexError({ status: 403, message: "Only a workspace owner's or admin's token can add webhooks." });
    if (url.length > 2000 || !validUrl(url.trim())) throw new ConvexError("Use an https:// URL.");
    const unknown = events.filter((e) => !(WEBHOOK_EVENTS as readonly string[]).includes(e));
    if (unknown.length || !events.length) throw new ConvexError(`${unknown.length ? `Unknown event ${unknown[0].slice(0, 80)}. ` : ""}"events" takes one or more of: ${WEBHOOK_EVENTS.join(", ")}.`);
    let existing = 0;
    for (const h of await ctx.db.query("webhooks").withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(20)) {
      // Ones left by an app that was disconnected are quiet for good; they make room here.
      if (h.grantId && !(await liveGrant(ctx, h.createdBy as Id<"users">, h.grantId))) await deleteWebhook(ctx, h._id);
      else existing++;
    }
    if (existing >= 10) throw new ConvexError("A workspace can have up to 10 webhooks.");
    const secret = "whsec_" + randomToken();
    const id = await ctx.db.insert("webhooks", {
      wsId, url: url.trim(), secret, events: [...new Set(events)], active: true, createdBy: userId, createdAt: Date.now(),
      ...("tokenId" in key ? { tokenId: key.tokenId } : { grantId: key.grantId }),
    });
    await audit(ctx, { wsId, actorId: userId, action: "webhook.created", source: "api", targetId: id, targetName: url.trim(), meta: { events } });
    return { ...publicHook((await ctx.db.get(id))!), secret };
  },
});

export const keyRemove = internalMutation({
  args: { key, id: v.string() },
  handler: async (ctx, { key, id }) => {
    const hookId = ctx.db.normalizeId("webhooks", id);
    const h = hookId ? await ctx.db.get(hookId) : null;
    // The same answer for one that doesn't exist and one that belongs to someone else.
    if (!h || ("tokenId" in key ? h.tokenId !== key.tokenId : h.grantId !== key.grantId)) throw new ConvexError({ status: 404, message: "No webhook with that id was added by this token." });
    await deleteWebhook(ctx, h._id);
    await audit(ctx, { wsId: h.wsId, actorId: "tokenId" in key ? (await ctx.db.get(key.tokenId))?.userId ?? null : key.userId, action: "webhook.deleted", source: "api", targetId: id, targetName: h.url });
    return { ok: true };
  },
});

/* ───────── delivery ───────── */

export const deliveryData = internalQuery({
  args: { deliveryId: v.id("webhookDeliveries") },
  handler: async (ctx, { deliveryId }) => {
    const d = await ctx.db.get(deliveryId);
    if (!d || d.status !== "pending") return null;
    const h = await ctx.db.get(d.webhookId);
    if (!h || !h.active || !(await hookOwner(ctx, h))) return null;
    return { url: h.url, secret: h.secret, payload: d.payload, attempts: d.attempts, event: d.event };
  },
});

export const recordAttempt = internalMutation({
  args: { deliveryId: v.id("webhookDeliveries"), ok: v.boolean(), responseCode: v.optional(v.number()), error: v.optional(v.string()) },
  handler: async (ctx, { deliveryId, ok, responseCode, error }) => {
    const d = await ctx.db.get(deliveryId);
    if (!d) return null;
    const attempts = d.attempts + 1;
    if (ok) {
      await ctx.db.patch(deliveryId, { status: "ok", attempts, responseCode, lastError: undefined });
      return null;
    }
    const retryIn = BACKOFF_MS[attempts - 1];
    await ctx.db.patch(deliveryId, { status: retryIn ? "pending" : "failed", attempts, responseCode, lastError: error });
    if (retryIn) await ctx.scheduler.runAfter(retryIn, internal.webhooks.deliver, { deliveryId });
    return null;
  },
});

export const deliver = internalAction({
  args: { deliveryId: v.id("webhookDeliveries") },
  handler: async (ctx, { deliveryId }) => {
    const d = await ctx.runQuery(internal.webhooks.deliveryData, { deliveryId });
    if (!d) return null;
    const t = Math.floor(Date.now() / 1000);
    const signature = await sign(d.secret, t, d.payload);
    try {
      const res = await fetch(d.url, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "User-Agent": "Taskeni-Webhooks/1",
          "Taskeni-Event": d.event,
          "Taskeni-Delivery": deliveryId,
          "Taskeni-Signature": `t=${t},v1=${signature}`,
        },
        body: d.payload,
        signal: AbortSignal.timeout(10_000),
      });
      await ctx.runMutation(internal.webhooks.recordAttempt, { deliveryId, ok: res.ok, responseCode: res.status, error: res.ok ? undefined : `HTTP ${res.status}` });
    } catch (e) {
      await ctx.runMutation(internal.webhooks.recordAttempt, { deliveryId, ok: false, error: e instanceof Error ? e.message.slice(0, 200) : "Network error" });
    }
    return null;
  },
});

/** Daily: delivery logs older than 30 days go. */
export const pruneDeliveries = internalMutation({
  args: {},
  handler: async (ctx) => {
    const cutoff = Date.now() - 30 * 86400e3;
    const old = await ctx.db.query("webhookDeliveries").order("asc").take(500);
    for (const d of old) if (d.at < cutoff) await ctx.db.delete(d._id);
    return null;
  },
});

export type WebhookId = Id<"webhooks">;
