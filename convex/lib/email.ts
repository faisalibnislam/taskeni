import { makeFunctionReference } from "convex/server";
import { env } from "../_generated/server";
import type { Sender } from "./emailTemplates";

/*
 * All email goes through Resend: transactional sends here (plain fetch, so it runs in the
 * default Convex runtime), inbound email-to-task and delivery events through the Resend
 * webhook in ../resendWebhook.ts.
 *
 * Development safety: when EMAIL_DEV_TO is set, every message goes to that one inbox instead of
 * the real recipient, and the intended recipient is shown in the subject line. With
 * EMAIL_DEV_LOG=1 the text body is also written to the Convex logs (useful for sign-in codes
 * on a local backend).
 *
 * Email log (admin → Email log): pass the action's `ctx` as the second argument and every attempt
 * is recorded in emailLog (sent, failed, skipped without an API key, redirected to EMAIL_DEV_TO).
 * Logging never makes a send fail. Resend delivery events then move the row on (delivered,
 * bounced, complained), and sends from callers without a ctx are recorded from the email.sent event.
 */

export type EmailMessage = {
  to: string;
  subject: string;
  /** Optional: without it the message is plain text only. */
  html?: string;
  text: string;
  /** Overrides EMAIL_FROM and `sender` (must be on a verified domain), e.g. support replies. */
  from?: string;
  /** Which Taskeni address it comes from (templates set this); see senderAddress. */
  sender?: Sender;
  /** Adds List-Unsubscribe headers (digest and notification emails). */
  unsubscribeUrl?: string;
  replyTo?: string;
  /** Resend tags, echoed back on delivery webhooks (e.g. kind=invite, ref=<invitation cid>). */
  tags?: Record<string, string>;
};

export type SendResult = { ok: true; id: string } | { ok: false; error: string };

export function emailConfigured() {
  return !!env.RESEND_API_KEY;
}

export function appUrl(path = "") {
  const base = (env.APP_URL || "http://localhost:3100").replace(/\/$/, "");
  return base + path;
}

/**
 * The From line for a kind of email. EMAIL_FROM (e.g. "Taskeni <hello@taskeni.app>") is the hello
 * sender; notifications and no-reply mail use notifications@ and no-reply@ on the same verified
 * domain. Without a real domain (unset, or Resend's onboarding sandbox) everything uses EMAIL_FROM.
 */
export function senderAddress(sender?: Sender) {
  const base = env.EMAIL_FROM || "Taskeni <onboarding@resend.dev>";
  if (!sender || sender === "hello") return base;
  const addr = /<([^>]+)>/.exec(base)?.[1] || base;
  const domain = addr.includes("@") ? addr.split("@")[1].trim().toLowerCase() : "";
  if (!domain || domain === "resend.dev") return base;
  return `Taskeni <${sender}@${domain}>`;
}

const NOT_SET_UP = "Email isn't set up on this server yet.";

type LogArgs = { to: string; kind: string; subject: string; status: string; error?: string; resendId?: string };
// By name rather than through _generated/api, so this shared helper doesn't create an import cycle.
const logEmailRef = makeFunctionReference<"mutation", LogArgs, null>("admin/ops:logEmail");

/** Anything that can run a mutation: an action's ctx. */
export type EmailLogCtx = { runMutation: (ref: typeof logEmailRef, args: LogArgs) => Promise<null> };

export async function sendEmail(msg: EmailMessage, ctx?: EmailLogCtx): Promise<SendResult> {
  const devTo = env.EMAIL_DEV_TO;
  const redirected = !!devTo && devTo.toLowerCase() !== msg.to.toLowerCase();
  const log = async (r: SendResult, skipped = false) => {
    if (!ctx) return r;
    try {
      await ctx.runMutation(logEmailRef, {
        to: msg.to,
        kind: msg.tags?.kind || "other",
        subject: msg.subject,
        status: skipped ? "skipped" : !r.ok ? "failed" : redirected ? "redirected" : "sent",
        ...(r.ok ? (r.id ? { resendId: r.id } : {}) : { error: r.error }),
      });
    } catch (e) {
      console.warn("email log write failed:", e instanceof Error ? e.message : e);
    }
    return r;
  };
  const r = await deliver(msg, devTo, redirected);
  return await log(r, r.ok ? false : r.error === NOT_SET_UP);
}

async function deliver(msg: EmailMessage, devTo: string | undefined, redirected: boolean): Promise<SendResult> {
  const to = devTo || msg.to;
  const subject = redirected ? `[to ${msg.to}] ${msg.subject}` : msg.subject;
  if (env.EMAIL_DEV_LOG === "1") console.log(`[email] to=${msg.to} subject=${msg.subject}\n${msg.text}`);
  const key = env.RESEND_API_KEY;
  if (!key) return { ok: false, error: NOT_SET_UP };
  const headers: Record<string, string> = {};
  if (msg.unsubscribeUrl) {
    headers["List-Unsubscribe"] = `<${msg.unsubscribeUrl}>`;
    headers["List-Unsubscribe-Post"] = "List-Unsubscribe=One-Click";
  }
  // Resend tag values allow only ASCII letters, numbers, underscores, and dashes.
  const tags = Object.entries(msg.tags || {}).map(([name, value]) => ({ name, value: value.replace(/[^\w-]/g, "_").slice(0, 256) }));
  try {
    const res = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        from: msg.from || senderAddress(msg.sender),
        to: [to],
        subject,
        ...(msg.html ? { html: msg.html } : {}),
        text: msg.text,
        ...(msg.replyTo ? { reply_to: msg.replyTo } : {}),
        ...(Object.keys(headers).length ? { headers } : {}),
        ...(tags.length ? { tags } : {}),
      }),
    });
    const body = (await res.json().catch(() => ({}))) as { id?: string; message?: string };
    if (!res.ok) return { ok: false, error: body.message || `The email service answered ${res.status}.` };
    return { ok: true, id: body.id || "" };
  } catch (e) {
    return { ok: false, error: e instanceof Error ? e.message : "The email service couldn't be reached." };
  }
}
