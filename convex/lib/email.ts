import { env } from "../_generated/server";

/*
 * All email goes through Resend: transactional sends here (plain fetch, so it runs in the
 * default Convex runtime), inbound email-to-task and delivery events through the Resend
 * webhook in ../resendWebhook.ts.
 *
 * Development safety: when EMAIL_DEV_TO is set, every message goes to that one inbox instead of
 * the real recipient, and the intended recipient is shown in the subject line. With
 * EMAIL_DEV_LOG=1 the text body is also written to the Convex logs (useful for sign-in codes
 * on a local backend).
 */

export type EmailMessage = {
  to: string;
  subject: string;
  html: string;
  text: string;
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

export async function sendEmail(msg: EmailMessage): Promise<SendResult> {
  const devTo = env.EMAIL_DEV_TO;
  const to = devTo || msg.to;
  const subject = devTo && devTo.toLowerCase() !== msg.to.toLowerCase() ? `[to ${msg.to}] ${msg.subject}` : msg.subject;
  if (env.EMAIL_DEV_LOG === "1") console.log(`[email] to=${msg.to} subject=${msg.subject}\n${msg.text}`);
  const key = env.RESEND_API_KEY;
  if (!key) return { ok: false, error: "Email isn't set up on this server yet." };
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
        from: env.EMAIL_FROM || "Taskeni <onboarding@resend.dev>",
        to: [to],
        subject,
        html: msg.html,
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
