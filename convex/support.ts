import { v } from "convex/values";
import { env, httpAction, internalAction, internalMutation } from "./_generated/server";
import { internal } from "./_generated/api";
import { limits } from "./lib/limits";
import { sendEmail } from "./lib/email";
import { htmlToText, parseAddress, type Received } from "./inbound";

/*
 * Support inbox. Two ways in, one way out (SUPPORT_EMAIL_TO, the operator's inbox):
 *   - the contact form on taskeni.app/contact posts here (/contact);
 *   - mail to support@ or hello@ the inbound domain arrives through the Resend webhook
 *     (convex/inbound.ts) and is forwarded with Reply-To set to the sender.
 * Nothing is sent back to the person automatically, so the form can't be used to mail strangers.
 * Both are also kept in supportMessages for the admin support inbox (convex/admin/ops.ts).
 */

const ORIGINS = ["https://taskeni.app", "https://www.taskeni.app", "http://taskeni.localhost:3100", "http://localhost:3100"];
const TOPICS: Record<string, string> = { support: "Support", pro: "Pro plan", business: "Business plan", security: "Security", privacy: "Privacy", other: "Other" };

function cors(req: Request) {
  const origin = req.headers.get("origin") || "";
  return ORIGINS.includes(origin)
    ? { "Access-Control-Allow-Origin": origin, "Access-Control-Allow-Methods": "POST, OPTIONS", "Access-Control-Allow-Headers": "Content-Type", "Access-Control-Max-Age": "86400", Vary: "Origin" }
    : null;
}

const reply = (req: Request, status: number, body: object) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json", ...(cors(req) ?? {}) } });

export const contact = httpAction(async (ctx, req) => {
  const c = cors(req);
  if (req.method === "OPTIONS") return new Response(null, { status: c ? 204 : 403, headers: c ?? {} });
  if (!c) return new Response("forbidden", { status: 403 });
  let b: Record<string, unknown>;
  try {
    const raw = await req.json();
    if (!raw || typeof raw !== "object" || Array.isArray(raw)) throw new Error();
    b = raw as Record<string, unknown>;
  } catch {
    return reply(req, 400, { error: "Send the form as JSON." });
  }
  const s = (k: string, max: number) => (typeof b[k] === "string" ? (b[k] as string).trim().slice(0, max) : "");
  // A field people can't see; bots fill it in. Pretend it worked.
  if (s("website", 200)) return reply(req, 200, { ok: true });
  const name = s("name", 120);
  const email = s("email", 320).toLowerCase();
  const topic = TOPICS[s("topic", 30)] ? s("topic", 30) : "other";
  const message = s("message", 8000);
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return reply(req, 400, { error: "Check your email address." });
  if (message.length < 10) return reply(req, 400, { error: "Tell us a little more (at least a sentence)." });
  const mine = await limits.limit(ctx, "contactForm", { key: email });
  const all = await limits.limit(ctx, "contactGlobal");
  if (!mine.ok || !all.ok) return reply(req, 429, { error: "We've had a lot of messages just now. Please try again in an hour, or email support@taskeni.app." });
  // Kept for the admin support inbox; forwarding below is unchanged.
  try {
    await ctx.runMutation(internal.admin.ops.recordSupport, { source: "contact", fromEmail: email, fromName: name || undefined, topic: TOPICS[topic], subject: `Your message to Taskeni (${TOPICS[topic]})`, text: message });
  } catch (e) {
    console.warn("support message not stored:", e instanceof Error ? e.message : e);
  }
  await ctx.scheduler.runAfter(0, internal.support.deliver, {
    subject: `[${TOPICS[topic]}] ${name || email}`,
    text: `From: ${name || "(no name)"} <${email}>\nTopic: ${TOPICS[topic]}\nPage: ${s("page", 300) || "/contact"}\n\n${message}`,
    replyTo: email,
  });
  return reply(req, 200, { ok: true });
});

const escapeHtml = (t: string) => t.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");

export const deliver = internalAction({
  args: { subject: v.string(), text: v.string(), replyTo: v.string() },
  handler: async (ctx, a) => {
    const to = env.SUPPORT_EMAIL_TO;
    if (!to) { console.warn("support message dropped: SUPPORT_EMAIL_TO isn't set"); return null; }
    const r = await sendEmail({ to, subject: a.subject, text: a.text, html: `<pre style="font: 14px/1.5 ui-monospace, monospace; white-space: pre-wrap">${escapeHtml(a.text)}</pre>`, replyTo: a.replyTo, tags: { kind: "support" } }, ctx);
    if (!r.ok) console.warn("support message not sent:", r.error);
    return null;
  },
});

export const allowForward = internalMutation({
  args: {},
  handler: async (ctx) => (await limits.limit(ctx, "supportForward")).ok,
});

/** Mail to support@/hello@: fetch it from Resend and forward the text to the operator. */
export const forwardReceived = internalAction({
  args: { emailId: v.string(), to: v.string() },
  handler: async (ctx, { emailId, to }) => {
    const key = env.RESEND_INBOUND_KEY;
    if (!key || !emailId) return null;
    if (!(await ctx.runMutation(internal.support.allowForward, {}))) { console.warn("support forwarding paused: too many messages"); return null; }
    const res = await fetch(`https://api.resend.com/emails/receiving/${encodeURIComponent(emailId)}`, { headers: { Authorization: `Bearer ${key}` } });
    if (!res.ok) { console.warn("couldn't fetch received email", res.status); return null; }
    const mail = (await res.json()) as Received;
    const from = parseAddress(mail.from || "");
    const domain = (env.INBOUND_EMAIL_DOMAIN || "").toLowerCase();
    // Never forward our own mail back to ourselves (loops) or mail that fails authentication badly.
    if (!from || from.endsWith("@" + domain) || from === (env.SUPPORT_EMAIL_TO || "").toLowerCase()) return null;
    const auth = mail.authentication ?? {};
    const spoofed = auth.dmarc === "fail";
    const body = mail.text || (mail.html && !mail.html.startsWith("data:") ? htmlToText(mail.html) : "") || "(no text)";
    const files = (mail.attachments ?? []).filter((x) => x.content_disposition !== "inline");
    const fromName = /^\s*"?([^"<]*?)"?\s*</.exec(mail.from || "")?.[1]?.trim();
    try {
      await ctx.runMutation(internal.admin.ops.recordSupport, {
        source: "email",
        fromEmail: from,
        fromName: fromName || undefined,
        topic: to.split("@")[0],
        subject: mail.subject || "(no subject)",
        text: `${spoofed ? "Warning: this message failed DMARC; the sender may be forged.\n" : ""}${files.length ? `Attachments (not kept): ${files.map((f) => f.filename).join(", ")}\n` : ""}${spoofed || files.length ? "\n" : ""}${body.slice(0, 20000)}`,
      });
    } catch (e) {
      console.warn("support message not stored:", e instanceof Error ? e.message : e);
    }
    await ctx.runAction(internal.support.deliver, {
      subject: `[${to.split("@")[0]}] ${mail.subject || "(no subject)"}`,
      text: `From: ${mail.from}\nTo: ${to}${spoofed ? "\nWarning: this message failed DMARC; the sender may be forged." : ""}${files.length ? `\nAttachments (not forwarded): ${files.map((f) => f.filename).join(", ")}` : ""}\n\n${body.slice(0, 20000)}`,
      replyTo: from,
    });
    return null;
  },
});
