import { ConvexError, v } from "convex/values";
import { action, env, internalMutation, internalQuery, mutation, query, type MutationCtx } from "../_generated/server";
import { internal } from "../_generated/api";
import type { Doc, Id } from "../_generated/dataModel";
import { audit, requireAdmin } from "../lib/admin";
import { sendEmail } from "../lib/email";
import { supportReplyEmail } from "../lib/emailTemplates";
import { FLAG_DEFAULTS, FLAG_INFO, getFlags, type FlagKey } from "../lib/settings";

/*
 * Admin → Operations: support inbox, email log, outgoing webhooks, background jobs, switches and
 * the announcement banner. Every public function checks requireAdmin; every change is audited.
 * Lists are bounded scans of the newest rows (these tables have only time indexes), filtered here.
 */

const DAY = 86400e3;
const isEmail = (s: string) => /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(s);
const clip = (s: string, n: number) => (s.length > n ? s.slice(0, n - 1) + "…" : s);

/* ───────── support inbox ───────── */

/** Stores a contact-form message or a forwarded support@/hello@ email (called by convex/support.ts). */
export const recordSupport = internalMutation({
  args: {
    source: v.union(v.literal("contact"), v.literal("email")),
    fromEmail: v.string(),
    fromName: v.optional(v.string()),
    topic: v.optional(v.string()),
    subject: v.string(),
    text: v.string(),
  },
  handler: async (ctx, a) => {
    return await ctx.db.insert("supportMessages", {
      at: Date.now(),
      source: a.source,
      fromEmail: a.fromEmail.slice(0, 320).toLowerCase(),
      fromName: a.fromName ? a.fromName.slice(0, 120) : undefined,
      topic: a.topic ? a.topic.slice(0, 60) : undefined,
      subject: a.subject.slice(0, 300) || "(no subject)",
      text: a.text.slice(0, 20000),
      status: "open",
    });
  },
});

const OPEN_COUNT_CAP = 500;

export const supportList = query({
  args: { status: v.union(v.literal("open"), v.literal("closed"), v.literal("all")), search: v.optional(v.string()) },
  handler: async (ctx, { status, search }) => {
    await requireAdmin(ctx);
    const scan =
      status === "all"
        ? await ctx.db.query("supportMessages").withIndex("by_at").order("desc").take(500)
        : await ctx.db.query("supportMessages").withIndex("by_status_and_at", (q) => q.eq("status", status)).order("desc").take(500);
    const s = (search || "").trim().toLowerCase();
    const rows = (s ? scan.filter((m) => m.fromEmail.includes(s) || m.subject.toLowerCase().includes(s) || (m.fromName || "").toLowerCase().includes(s)) : scan).slice(0, 100);
    const open = await ctx.db.query("supportMessages").withIndex("by_status_and_at", (q) => q.eq("status", "open")).take(OPEN_COUNT_CAP);
    return {
      openCount: open.length,
      openCountCapped: open.length >= OPEN_COUNT_CAP,
      rows: rows.map((m) => ({
        id: m._id,
        at: m.at,
        source: m.source,
        fromEmail: m.fromEmail,
        fromName: m.fromName ?? null,
        topic: m.topic ?? null,
        subject: m.subject,
        preview: clip(m.text.replace(/\s+/g, " ").trim(), 140),
        status: m.status,
        repliedAt: m.repliedAt ?? null,
        hasNote: !!m.note,
      })),
    };
  },
});

export const supportGet = query({
  args: { id: v.string() },
  handler: async (ctx, { id }) => {
    await requireAdmin(ctx);
    const mid = ctx.db.normalizeId("supportMessages", id);
    const m = mid ? await ctx.db.get(mid) : null;
    if (!m) return null;
    return { ...m, id: m._id, note: m.note ?? "", fromName: m.fromName ?? null, topic: m.topic ?? null, repliedAt: m.repliedAt ?? null };
  },
});

async function loadMessage(ctx: MutationCtx, id: Id<"supportMessages">) {
  const m = await ctx.db.get(id);
  if (!m) throw new ConvexError("That message doesn't exist.");
  return m;
}

export const supportSetStatus = mutation({
  args: { id: v.id("supportMessages"), status: v.union(v.literal("open"), v.literal("closed")) },
  handler: async (ctx, { id, status }) => {
    const admin = await requireAdmin(ctx);
    const m = await loadMessage(ctx, id);
    if (m.status === status) return null;
    await ctx.db.patch(id, { status });
    await audit(ctx, admin, status === "closed" ? "support.close" : "support.reopen", id, `${m.fromEmail}: ${clip(m.subject, 120)}`);
    return null;
  },
});

export const supportSaveNote = mutation({
  args: { id: v.id("supportMessages"), note: v.string() },
  handler: async (ctx, { id, note }) => {
    const admin = await requireAdmin(ctx);
    const m = await loadMessage(ctx, id);
    const clean = note.trim().slice(0, 5000);
    if ((m.note ?? "") === clean) return null;
    await ctx.db.patch(id, { note: clean || undefined });
    await audit(ctx, admin, "support.note", id, clean ? clip(clean, 200) : "Note cleared");
    return null;
  },
});

export const supportForReply = internalQuery({
  args: { id: v.id("supportMessages") },
  handler: async (ctx, { id }) => {
    await requireAdmin(ctx);
    const m = await ctx.db.get(id);
    return m ? { fromEmail: m.fromEmail, subject: m.subject } : null;
  },
});

export const supportMarkReplied = internalMutation({
  args: { id: v.id("supportMessages"), text: v.string(), close: v.boolean() },
  handler: async (ctx, { id, text, close }) => {
    const admin = await requireAdmin(ctx);
    const m = await loadMessage(ctx, id);
    await ctx.db.patch(id, { repliedAt: Date.now(), ...(close ? { status: "closed" as const } : {}) });
    await audit(ctx, admin, "support.reply", id, `To ${m.fromEmail}${close ? " (closed)" : ""}: ${clip(text.replace(/\s+/g, " "), 300)}`);
    return null;
  },
});

/** The support address replies come from and go back to: support@ the inbound domain (or EMAIL_FROM's). */
export function supportSender() {
  const fromAddr = /<([^>]+)>/.exec(env.EMAIL_FROM || "")?.[1] || env.EMAIL_FROM || "";
  const fromDomain = fromAddr.includes("@") ? fromAddr.split("@")[1].toLowerCase() : "";
  const domain = (env.INBOUND_EMAIL_DOMAIN || fromDomain).toLowerCase();
  const support = domain ? `support@${domain}` : "";
  // Resend only sends from verified domains: use support@ when it's on EMAIL_FROM's domain, else EMAIL_FROM.
  const from = support && domain === fromDomain ? `Taskeni Support <${support}>` : undefined;
  return { from, replyTo: support || env.SUPPORT_EMAIL_TO || undefined };
}

/** Sends a reply (branded HTML plus the exact text) from support@ and marks the message replied. Throws if it couldn't be sent. */
export const supportReply = action({
  args: { id: v.id("supportMessages"), text: v.string(), close: v.boolean() },
  handler: async (ctx, { id, text, close }): Promise<null> => {
    const m: { fromEmail: string; subject: string } | null = await ctx.runQuery(internal.admin.ops.supportForReply, { id });
    if (!m) throw new ConvexError("That message doesn't exist.");
    const body = text.trim();
    if (body.length < 2) throw new ConvexError("Write a reply first.");
    if (body.length > 20000) throw new ConvexError("That reply is too long (20,000 characters at most).");
    if (!isEmail(m.fromEmail)) throw new ConvexError("This message has no address to reply to.");
    const { from, replyTo } = supportSender();
    const subject = /^re:/i.test(m.subject) ? m.subject : `Re: ${m.subject}`;
    const r = await sendEmail({ to: m.fromEmail, ...supportReplyEmail({ subject, body }), from, replyTo, tags: { kind: "support-reply" } }, ctx);
    if (!r.ok) throw new ConvexError(r.error);
    await ctx.runMutation(internal.admin.ops.supportMarkReplied, { id, text: body, close });
    return null;
  },
});

/* ───────── email log ───────── */

const STATUS_RANK: Record<string, number> = { skipped: 0, sent: 1, redirected: 1, delivered: 2, failed: 3, bounced: 3, complained: 4 };

/** One row per send attempt (called by sendEmail in convex/lib/email.ts when it has a ctx). */
export const logEmail = internalMutation({
  args: { to: v.string(), kind: v.string(), subject: v.string(), status: v.string(), error: v.optional(v.string()), resendId: v.optional(v.string()) },
  handler: async (ctx, a) => {
    const row = { to: a.to.slice(0, 320), kind: a.kind.slice(0, 60) || "other", subject: a.subject.slice(0, 300), error: a.error?.slice(0, 500) };
    if (a.resendId) {
      // A delivery event may have arrived first and created the row.
      const existing = await ctx.db.query("emailLog").withIndex("by_resend_id", (q) => q.eq("resendId", a.resendId)).first();
      if (existing) {
        const keep = (STATUS_RANK[existing.status] ?? 0) > (STATUS_RANK[a.status] ?? 0);
        await ctx.db.patch(existing._id, { ...row, status: keep ? existing.status : a.status });
        return null;
      }
    }
    await ctx.db.insert("emailLog", { at: Date.now(), ...row, status: a.status, resendId: a.resendId || undefined });
    return null;
  },
});

const EVENT_STATUS: Record<string, { status: string; error?: string }> = {
  "email.sent": { status: "sent" },
  "email.delivered": { status: "delivered" },
  "email.bounced": { status: "bounced", error: "The address bounced." },
  "email.complained": { status: "complained", error: "The recipient marked it as spam." },
  "email.suppressed": { status: "bounced", error: "The address is on the suppression list." },
  "email.failed": { status: "failed", error: "The email service couldn't deliver it." },
};

/** A Resend delivery event (from the webhook in convex/inbound.ts): moves the row's status forward. */
export const emailEvent = internalMutation({
  args: { type: v.string(), resendId: v.string(), to: v.optional(v.string()), subject: v.optional(v.string()), kind: v.optional(v.string()) },
  handler: async (ctx, a) => {
    const e = EVENT_STATUS[a.type];
    if (!e || !a.resendId) return null;
    const row = await ctx.db.query("emailLog").withIndex("by_resend_id", (q) => q.eq("resendId", a.resendId)).first();
    if (!row) {
      // Sent by a caller that doesn't log yet (or before logging existed): record it from the event.
      await ctx.db.insert("emailLog", { at: Date.now(), to: (a.to || "").slice(0, 320), kind: (a.kind || "other").slice(0, 60), subject: (a.subject || "").slice(0, 300), status: e.status, error: e.error, resendId: a.resendId });
      return null;
    }
    const now = STATUS_RANK[row.status] ?? 0;
    const next = STATUS_RANK[e.status] ?? 0;
    // Redirected (dev) rows stay marked as such unless the dev inbox bounced or complained.
    if (next <= now || (row.status === "redirected" && next < 3)) return null;
    await ctx.db.patch(row._id, { status: e.status, ...(e.error ? { error: e.error } : {}) });
    return null;
  },
});

export const emailList = query({
  args: { now: v.number(), status: v.optional(v.string()), kind: v.optional(v.string()), search: v.optional(v.string()) },
  handler: async (ctx, { now, status, kind, search }) => {
    await requireAdmin(ctx);
    const recent = await ctx.db.query("emailLog").withIndex("by_at", (q) => q.gte("at", now - 7 * DAY)).order("desc").take(5000);
    const week = { total: recent.length, capped: recent.length >= 5000, failed: 0, bounced: 0, complained: 0, skipped: 0 };
    for (const r of recent) {
      if (r.status === "failed") week.failed++;
      else if (r.status === "bounced") week.bounced++;
      else if (r.status === "complained") week.complained++;
      else if (r.status === "skipped") week.skipped++;
    }
    const scan = await ctx.db.query("emailLog").withIndex("by_at").order("desc").take(1000);
    const kinds = [...new Set(scan.map((r) => r.kind))].sort();
    const s = (search || "").trim().toLowerCase();
    const rows = scan
      .filter((r) => (!status || r.status === status) && (!kind || r.kind === kind) && (!s || r.to.toLowerCase().includes(s)))
      .slice(0, 200)
      .map((r) => ({ id: r._id, at: r.at, to: r.to, kind: r.kind, subject: r.subject, status: r.status, error: r.error ?? null, resendId: r.resendId ?? null }));
    return { week, kinds, rows, scanned: scan.length };
  },
});

/** Deletes email log rows older than 90 days, in batches. Not on a schedule yet: add it to crons.ts. */
export const pruneEmailLog = internalMutation({
  args: {},
  handler: async (ctx) => {
    const cutoff = Date.now() - 90 * DAY;
    const old = await ctx.db.query("emailLog").withIndex("by_at", (q) => q.lt("at", cutoff)).take(500);
    for (const r of old) await ctx.db.delete(r._id);
    if (old.length === 500) await ctx.scheduler.runAfter(0, internal.admin.ops.pruneEmailLog, {});
    return null;
  },
});

/* ───────── outgoing webhooks ───────── */

const hostOf = (url: string) => {
  try {
    return new URL(url).host;
  } catch {
    return "(invalid URL)";
  }
};

export const webhookFailures = query({
  args: {},
  handler: async (ctx) => {
    await requireAdmin(ctx);
    // No status index on webhookDeliveries: look at the newest deliveries (kept 30 days) and filter.
    const scan = await ctx.db.query("webhookDeliveries").order("desc").take(2000);
    const failed = scan.filter((d) => d.status === "failed");
    const pending = scan.filter((d) => d.status === "pending" && d.attempts > 0).length;
    const hooks = new Map<Id<"webhooks">, Doc<"webhooks"> | null>();
    const names = new Map<string, string | null>();
    const ids = [...new Set(failed.map((d) => d.webhookId))].slice(0, 200);
    for (const id of ids) hooks.set(id, await ctx.db.get(id));
    for (const h of hooks.values()) {
      if (h && !names.has(h.wsId)) names.set(h.wsId, (await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", h.wsId)).unique())?.name ?? null);
    }
    const summary = new Map<string, { webhookId: string; host: string; wsId: string; workspace: string | null; active: boolean; failures: number; lastAt: number }>();
    for (const d of failed) {
      const h = hooks.get(d.webhookId);
      const s = summary.get(d.webhookId) ?? { webhookId: d.webhookId, host: h ? hostOf(h.url) : "(deleted)", wsId: d.wsId, workspace: names.get(d.wsId) ?? null, active: !!h?.active, failures: 0, lastAt: 0 };
      s.failures++;
      s.lastAt = Math.max(s.lastAt, d.at);
      summary.set(d.webhookId, s);
    }
    return {
      scanned: scan.length,
      retrying: pending,
      failures: failed.slice(0, 100).map((d) => {
        const h = hooks.get(d.webhookId);
        return { id: d._id, at: d.at, wsId: d.wsId, workspace: names.get(d.wsId) ?? null, event: d.event, attempts: d.attempts, responseCode: d.responseCode ?? null, lastError: d.lastError ?? null, host: h ? hostOf(h.url) : "(deleted)", canRetry: !!h?.active };
      }),
      hooks: [...summary.values()].sort((a, b) => b.failures - a.failures),
    };
  },
});

/** Sends a failed delivery once more (through convex/webhooks.ts's normal delivery; fails again if it fails). */
export const retryWebhookDelivery = mutation({
  args: { id: v.id("webhookDeliveries") },
  handler: async (ctx, { id }) => {
    const admin = await requireAdmin(ctx);
    const d = await ctx.db.get(id);
    if (!d) throw new ConvexError("That delivery doesn't exist any more.");
    if (d.status !== "failed") throw new ConvexError("Only failed deliveries can be retried.");
    const h = await ctx.db.get(d.webhookId);
    if (!h || !h.active) throw new ConvexError("The webhook is off or was deleted.");
    await ctx.db.patch(id, { status: "pending" });
    await ctx.scheduler.runAfter(0, internal.webhooks.deliver, { deliveryId: id });
    await audit(ctx, admin, "webhook.retry", d.wsId, `${d.event} to ${hostOf(h.url)} (attempt ${d.attempts + 1})`);
    return null;
  },
});

/* ───────── background jobs ───────── */

export const jobs = query({
  args: { now: v.number() },
  handler: async (ctx, { now }) => {
    await requireAdmin(ctx);
    const scan = await ctx.db.system
      .query("_scheduled_functions")
      .withIndex("by_creation_time", (q) => q.gte("_creationTime", now - DAY))
      .order("desc")
      .take(1000);
    const counts = { pending: 0, inProgress: 0, success: 0, failed: 0, canceled: 0 };
    for (const f of scan) counts[f.state.kind]++;
    const rows = scan
      .filter((f) => f.state.kind !== "success")
      .slice(0, 300)
      .map((f) => ({
        id: f._id,
        name: f.name,
        createdAt: f._creationTime,
        scheduledTime: f.scheduledTime,
        completedTime: f.completedTime ?? null,
        state: f.state.kind,
        error: f.state.kind === "failed" ? f.state.error : null,
      }));
    return { counts, scanned: scan.length, capped: scan.length >= 1000, rows };
  },
});

/* ───────── switches & announcement ───────── */

const FLAG_KEY = v.union(v.literal("signups"), v.literal("ai"), v.literal("emailToTask"), v.literal("checkout"));

async function settingRow(ctx: MutationCtx, key: string) {
  return await ctx.db.query("appSettings").withIndex("by_key", (q) => q.eq("key", key)).unique();
}

export const settings = query({
  args: { now: v.number() },
  handler: async (ctx, { now }) => {
    await requireAdmin(ctx);
    const flags = await getFlags(ctx);
    const rows = await ctx.db.query("appSettings").take(50);
    const flagRow = rows.find((r) => r.key === "flags");
    const annRow = rows.find((r) => r.key === "announcement");
    const a = annRow?.value as { text?: string; tone?: "info" | "warning"; link?: string; until?: number } | null | undefined;
    return {
      flags: (Object.keys(FLAG_DEFAULTS) as FlagKey[]).map((key) => ({ key, on: flags[key], default: FLAG_DEFAULTS[key], ...FLAG_INFO[key] })),
      flagsUpdatedAt: flagRow?.updatedAt ?? null,
      flagsUpdatedBy: flagRow?.updatedBy ?? null,
      announcement: a?.text
        ? { text: a.text, tone: a.tone === "warning" ? ("warning" as const) : ("info" as const), link: a.link ?? null, until: a.until ?? null, expired: !!a.until && a.until < now, updatedAt: annRow!.updatedAt, updatedBy: annRow!.updatedBy ?? null }
        : null,
    };
  },
});

export const setFlag = mutation({
  args: { key: FLAG_KEY, on: v.boolean() },
  handler: async (ctx, { key, on }) => {
    const admin = await requireAdmin(ctx);
    const row = await settingRow(ctx, "flags");
    const saved = row?.value && typeof row.value === "object" ? (row.value as Record<string, unknown>) : {};
    const before = typeof saved[key] === "boolean" ? (saved[key] as boolean) : FLAG_DEFAULTS[key];
    if (before === on && typeof saved[key] === "boolean") return null;
    const value = { ...saved, [key]: on };
    if (row) await ctx.db.patch(row._id, { value, updatedAt: Date.now(), updatedBy: admin.email });
    else await ctx.db.insert("appSettings", { key: "flags", value, updatedAt: Date.now(), updatedBy: admin.email });
    await audit(ctx, admin, "switch.set", key, `${FLAG_INFO[key].label}: ${before ? "on" : "off"} → ${on ? "on" : "off"}`);
    return null;
  },
});

export const ANNOUNCEMENT_MAX = 200;

export const setAnnouncement = mutation({
  args: { text: v.string(), tone: v.union(v.literal("info"), v.literal("warning")), link: v.optional(v.string()), until: v.optional(v.number()) },
  handler: async (ctx, a) => {
    const admin = await requireAdmin(ctx);
    const text = a.text.replace(/\s+/g, " ").trim();
    if (!text) throw new ConvexError("Write the announcement first.");
    if (text.length > ANNOUNCEMENT_MAX) throw new ConvexError(`Keep it to ${ANNOUNCEMENT_MAX} characters.`);
    let link: string | undefined;
    if (a.link && a.link.trim()) {
      let u: URL;
      try {
        u = new URL(a.link.trim());
      } catch {
        throw new ConvexError("The link isn't a valid URL.");
      }
      if (u.protocol !== "https:") throw new ConvexError("Links must start with https://.");
      link = u.toString();
    }
    if (a.until !== undefined && (!Number.isFinite(a.until) || a.until <= Date.now())) throw new ConvexError("“Show until” must be in the future.");
    const value = { text, tone: a.tone, ...(link ? { link } : {}), ...(a.until ? { until: a.until } : {}) };
    const row = await settingRow(ctx, "announcement");
    if (row) await ctx.db.patch(row._id, { value, updatedAt: Date.now(), updatedBy: admin.email });
    else await ctx.db.insert("appSettings", { key: "announcement", value, updatedAt: Date.now(), updatedBy: admin.email });
    await audit(ctx, admin, "announcement.publish", undefined, `${a.tone}: ${text}${link ? ` (${link})` : ""}${a.until ? ` until ${new Date(a.until).toISOString()}` : ""}`);
    return null;
  },
});

export const clearAnnouncement = mutation({
  args: {},
  handler: async (ctx) => {
    const admin = await requireAdmin(ctx);
    const row = await settingRow(ctx, "announcement");
    if (!row) return null;
    await ctx.db.delete(row._id);
    await audit(ctx, admin, "announcement.clear", undefined, (row.value as { text?: string } | null)?.text);
    return null;
  },
});
