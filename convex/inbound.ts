import { ConvexError, v } from "convex/values";
import { env, httpAction, internalAction, internalMutation, mutation, query } from "./_generated/server";
import { internal } from "./_generated/api";
import type { Id } from "./_generated/dataModel";
import { requireBoard, requireViewer } from "./lib/viewer";
import { randomToken } from "./lib/random";
import { limits } from "./lib/limits";
import { actorFor, applyOps } from "./lib/service";
import { appUrl, sendEmail } from "./lib/email";
import { inboundReplyEmail } from "./lib/emailTemplates";
import { uid } from "../src/shared/core";
import { getFlags } from "./lib/settings";
import { recordUpload } from "./lib/uploads";

/*
 * Resend webhook: email-to-task and delivery problems.
 *
 * Email to task: every board can have a private address b-<token>@<INBOUND_EMAIL_DOMAIN>.
 * Mail to it becomes a task (subject → title, text → description, attachments → files) when
 * the sender is a member of the workspace who can see the board and the message passed DMARC
 * (or SPF and DKIM), so a forged From can't create tasks. The sender gets a reply with the link.
 *
 * The Resend account also receives mail for other domains; anything not addressed to
 * INBOUND_EMAIL_DOMAIN is acknowledged and ignored.
 *
 * Delivery events (bounced, failed, complained) for invitation emails mark the invitation and
 * tell the person who sent it.
 */

const MAX_FILES = 5;
const MAX_FILE = 10 * 1024 * 1024;

/* ───────── board address settings ───────── */

export const address = query({
  args: { boardId: v.string() },
  handler: async (ctx, { boardId }) => {
    const me = await requireViewer(ctx);
    const { board } = await requireBoard(ctx, boardId, me.userId);
    const domain = env.INBOUND_EMAIL_DOMAIN;
    return { available: !!domain && !!env.RESEND_INBOUND_KEY, address: board.inboundToken && domain ? `b-${board.inboundToken}@${domain}` : null };
  },
});

export const setAddress = mutation({
  args: { boardId: v.string(), enabled: v.boolean() },
  handler: async (ctx, { boardId, enabled }) => {
    const me = await requireViewer(ctx);
    const { board, role } = await requireBoard(ctx, boardId, me.userId);
    if (role === "guest") throw new ConvexError("Guests can't change the board's email address.");
    // Turning it on (again) always makes a fresh address, so an old leaked one stops working.
    await ctx.db.patch(board._id, { inboundToken: enabled ? randomToken().slice(0, 16).toLowerCase().replace(/[^a-z0-9]/g, "x") : undefined });
    return null;
  },
});

/* ───────── signature (Svix scheme used by Resend webhooks) ───────── */

function b64ToBytes(b64: string) {
  const bin = atob(b64);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

export async function verifySvix(secret: string, headers: Headers, body: string, nowSec = Date.now() / 1000) {
  const id = headers.get("svix-id");
  const ts = headers.get("svix-timestamp");
  const sigs = headers.get("svix-signature");
  if (!id || !ts || !sigs) return false;
  if (Math.abs(nowSec - Number(ts)) > 300) return false;
  const key = await crypto.subtle.importKey("raw", b64ToBytes(secret.replace(/^whsec_/, "")), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const mac = new Uint8Array(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(`${id}.${ts}.${body}`)));
  const expected = btoa(String.fromCharCode(...mac));
  return sigs.split(" ").some((s) => {
    const [ver, val] = s.split(",");
    if (ver !== "v1" || !val || val.length !== expected.length) return false;
    let d = 0;
    for (let i = 0; i < val.length; i++) d |= val.charCodeAt(i) ^ expected.charCodeAt(i);
    return d === 0;
  });
}

export function parseAddress(raw: string) {
  const m = /<([^>]+)>/.exec(raw);
  return (m ? m[1] : raw).trim().toLowerCase();
}

/* ───────── creating the task ───────── */

export const createFromEmail = internalMutation({
  args: { token: v.string(), from: v.string(), subject: v.string(), text: v.string(), authPassed: v.boolean() },
  handler: async (ctx, a) => {
    if (!(await getFlags(ctx)).emailToTask) return { error: "email to task is paused" };
    const board = await ctx.db.query("boards").withIndex("by_inbound", (q) => q.eq("inboundToken", a.token)).unique();
    if (!board || board.archived) return { error: "unknown address" };
    if (!a.authPassed) return { error: "sender not authenticated" };
    const rl = await limits.limit(ctx, "inboundEmail", { key: board.cid });
    if (!rl.ok) return { error: "rate limited" };
    const user = await ctx.db.query("users").withIndex("email", (q) => q.eq("email", a.from)).first();
    if (!user || user.deleted) return { error: "sender is not a Taskeni user" };
    let actor;
    try {
      actor = await actorFor(ctx, user._id);
      await requireBoard(ctx, board.cid, user._id);
    } catch {
      return { error: "sender can't see this board" };
    }
    const title = (a.subject.replace(/^\s*((re|fwd?|aw|wg)\s*:\s*)+/i, "").trim() || "Email with no subject").slice(0, 300);
    const taskId = uid("t");
    const listId = board.listOrder[0];
    if (!listId) return { error: "board has no lists" };
    const order = (await ctx.db.query("tasks").withIndex("by_board", (q) => q.eq("boardId", board.cid)).take(4000)).filter((t) => t.listId === listId).length;
    await applyOps(ctx, actor, [
      { c: "tasks", id: taskId, op: "put", f: { boardId: board.cid, listId, order, title, description: a.text.trim().slice(0, 50000), followers: [user._id] } },
      { c: "activity", id: uid("a"), op: "put", f: { taskId, text: "created this by email" } },
    ], { source: "email" });
    const task = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", taskId)).unique();
    return { taskId, key: task?.key ?? "", boardId: board.cid, boardName: board.name, title, userId: user._id as string };
  },
});

export const attachFile = internalMutation({
  args: { taskId: v.string(), userId: v.id("users"), storageId: v.id("_storage"), name: v.string(), mime: v.optional(v.string()), size: v.number() },
  handler: async (ctx, a) => {
    const t = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", a.taskId)).unique();
    if (!t) { await ctx.storage.delete(a.storageId); return null; }
    // Stored by this server for this task: the file is this workspace's (lib/uploads.ts).
    if (!(await recordUpload(ctx, a.storageId, t.wsId, a.userId))) return null;
    await ctx.db.patch(t._id, {
      attachments: [...t.attachments, { id: uid("f"), name: a.name.slice(0, 200) || "attachment", mime: a.mime, size: a.size, storageId: a.storageId, uploaderId: a.userId, uploadedAt: Date.now() }],
    });
    return null;
  },
});

export type Received = {
  from: string; subject: string; text: string | null; html: string | null;
  authentication?: { spf?: string; dkim?: string; dmarc?: string };
  attachments?: { id: string; filename: string; content_type?: string; size?: number; content_disposition?: string | null }[];
};

export function htmlToText(html: string) {
  return html
    .replace(/<(script|style)[\s\S]*?<\/\1>/gi, "")
    .replace(/<br\s*\/?>/gi, "\n").replace(/<\/(p|div|li|h\d|tr)>/gi, "\n")
    .replace(/<[^>]+>/g, "")
    .replace(/&nbsp;/g, " ").replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&#39;/g, "'")
    .replace(/\n{3,}/g, "\n\n").trim();
}

export const processEmail = internalAction({
  args: { emailId: v.string(), token: v.string() },
  handler: async (ctx, { emailId, token }) => {
    const key = env.RESEND_INBOUND_KEY;
    if (!key) return null;
    const res = await fetch(`https://api.resend.com/emails/receiving/${encodeURIComponent(emailId)}`, { headers: { Authorization: `Bearer ${key}` } });
    if (!res.ok) { console.warn("couldn't fetch received email", res.status); return null; }
    const mail = (await res.json()) as Received;
    const auth = mail.authentication ?? {};
    const authPassed = auth.dmarc === "pass" || (auth.spf === "pass" && auth.dkim === "pass");
    const from = parseAddress(mail.from || "");
    const text = mail.text || (mail.html && !mail.html.startsWith("data:") ? htmlToText(mail.html) : "") || "";
    const made = await ctx.runMutation(internal.inbound.createFromEmail, { token, from, subject: mail.subject || "", text, authPassed });
    if ("error" in made) { console.log("inbound email ignored:", made.error); return null; }
    // Attachments (not inline images), up to five files of 10 MB.
    const files = (mail.attachments ?? []).filter((x) => x.content_disposition !== "inline" && (x.size ?? 0) <= MAX_FILE).slice(0, MAX_FILES);
    if (files.length) {
      const list = await fetch(`https://api.resend.com/emails/receiving/${encodeURIComponent(emailId)}/attachments`, { headers: { Authorization: `Bearer ${key}` } });
      const data = list.ok ? ((await list.json()) as { data?: { id: string; filename?: string; content_type?: string; size?: number; download_url?: string }[] }).data ?? [] : [];
      for (const f of files) {
        const meta = data.find((d) => d.id === f.id);
        if (!meta?.download_url) continue;
        const blob = await (await fetch(meta.download_url)).blob();
        if (blob.size > MAX_FILE) continue;
        const storageId = await ctx.storage.store(blob);
        await ctx.runMutation(internal.inbound.attachFile, { taskId: made.taskId!, userId: made.userId as Id<"users">, storageId, name: f.filename, mime: f.content_type, size: blob.size });
      }
    }
    const url = appUrl(`/b/${made.boardId}/t/${made.taskId}`);
    await sendEmail({ to: from, ...inboundReplyEmail({ title: made.title!, key: made.key!, boardName: made.boardName!, url }), tags: { kind: "inbound_reply" } }, ctx);
    return null;
  },
});

/* ───────── delivery problems ───────── */

export const deliveryProblem = internalMutation({
  args: { kind: v.string(), ref: v.string(), reason: v.string() },
  handler: async (ctx, { kind, ref, reason }) => {
    if (kind !== "invite") return null;
    await ctx.runMutation(internal.emails.markInvite, { invitationCid: ref, ok: false, error: reason });
    return null;
  },
});

function tagsOf(data: Record<string, unknown>): Record<string, string> {
  const t = data.tags;
  if (Array.isArray(t)) return Object.fromEntries(t.map((x: { name?: string; value?: string }) => [String(x.name), String(x.value)]));
  if (t && typeof t === "object") return t as Record<string, string>;
  return {};
}

const LOGGED_EVENTS = ["email.sent", "email.delivered", "email.bounced", "email.complained", "email.failed", "email.suppressed"];

export const webhook = httpAction(async (ctx, req) => {
  const body = await req.text();
  const secret = env.RESEND_WEBHOOK_SECRET;
  if (!secret || !(await verifySvix(secret, req.headers, body))) return new Response("invalid signature", { status: 401 });
  let evt: { type?: string; data?: Record<string, unknown> };
  try { evt = JSON.parse(body); } catch { return new Response("bad request", { status: 400 }); }
  const data = evt.data ?? {};
  if (evt.type === "email.received") {
    const domain = (env.INBOUND_EMAIL_DOMAIN || "").toLowerCase();
    const to = (Array.isArray(data.to) ? data.to : []).map((x) => parseAddress(String(x)));
    const mine = to.find((addr) => domain && addr.endsWith("@" + domain) && /^b-[a-z0-9]+@/.test(addr));
    const support = to.find((addr) => domain && (addr === "support@" + domain || addr === "hello@" + domain));
    if (!mine && support) {
      await ctx.scheduler.runAfter(0, internal.support.forwardReceived, { emailId: String(data.email_id ?? data.id ?? ""), to: support });
      return new Response("forwarding");
    }
    if (!mine) return new Response("ignored"); // another domain on the same Resend account
    const token = mine.slice(2, mine.indexOf("@"));
    await ctx.scheduler.runAfter(0, internal.inbound.processEmail, { emailId: String(data.email_id ?? data.id ?? ""), token });
    return new Response("queued");
  }
  if (typeof evt.type === "string" && LOGGED_EVENTS.includes(evt.type) && data.email_id) {
    // Email log (admin): sent / delivered / bounced / complained, matched by Resend's email id.
    try {
      await ctx.runMutation(internal.admin.ops.emailEvent, {
        type: evt.type,
        resendId: String(data.email_id),
        to: Array.isArray(data.to) ? String(data.to[0] ?? "") : typeof data.to === "string" ? data.to : undefined,
        subject: typeof data.subject === "string" ? data.subject : undefined,
        kind: tagsOf(data).kind,
      });
    } catch (e) {
      console.warn("email log event not recorded:", e instanceof Error ? e.message : e);
    }
  }
  if (evt.type === "email.bounced" || evt.type === "email.failed" || evt.type === "email.complained" || evt.type === "email.suppressed") {
    const tags = tagsOf(data);
    if (tags.kind && tags.ref) {
      const reason = evt.type === "email.bounced" ? "The address bounced." : evt.type === "email.complained" ? "The recipient marked it as spam." : evt.type === "email.suppressed" ? "The address is on the suppression list." : "The email service couldn't deliver it.";
      await ctx.runMutation(internal.inbound.deliveryProblem, { kind: tags.kind, ref: tags.ref, reason });
    }
  }
  return new Response("ok");
});
