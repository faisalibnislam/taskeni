/*
 * Every email Taskeni sends is built here, on one shared layout: a white card with the Taskeni logo
 * on white above a thin Keni-yellow line, one heading, short copy, at most one ink button, and a footer with why the
 * email came, Help · Privacy · Terms, support, and the operator's name and postal address
 * (src/shared/company.ts). Light only (color-scheme light).
 *
 * Email-safe by construction: table layout, inline styles (a small <style> block only adds mobile
 * padding), a hosted PNG logo (SVG and data: URIs fail in Gmail and Outlook), and an Outlook
 * fixed-width wrapper. Each template describes its content once as blocks; `render` turns that into
 * the HTML and the plain-text alternative, so the two never drift apart.
 */
import { COMPANY, COMPANY_ADDRESS } from "../../src/shared/company";

/** Which address a message goes out from (resolved against EMAIL_FROM's domain in ./email.ts). */
export type Sender = "hello" | "notifications" | "no-reply";

export type RenderedEmail = { subject: string; html: string; text: string; sender: Sender };

/** The full logo, a 3x PNG on white (public/brand/email/taskeni-logo.png, 331×90, shown at 110×30). */
export const LOGO_URL = "https://app.taskeni.app/brand/email/taskeni-logo.png";
const SITE = "https://taskeni.app";
const SUPPORT = "support@taskeni.app";

const C = {
  page: "#EEF0EE",
  card: "#FFFFFF",
  accent: "#F8E77F", // Keni yellow: the line under the header
  ink: "#1E2120",
  soft: "#4F5652",
  faint: "#6B726E",
  line: "#D8DDD9",
  tint: "#F6F7F6",
};
const FONT = "-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif";
const MONO = "ui-monospace,SFMono-Regular,Menlo,Consolas,monospace";

export function esc(s: string) {
  return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;").replace(/'/g, "&#39;");
}

/* ───────── content model ───────── */

/** A run of text: plain, or bold. */
type Inline = string | { b: string };
type Item = { title: string; meta?: string; url?: string; lead?: string };
type Block =
  | { p: Inline[]; muted?: boolean }
  | { code: string }
  | { card: Item }
  | { list: Item[]; title?: string }
  | { pre: string };
type Link = { label: string; url: string };

type Email = {
  subject: string;
  /** Inbox preview line. */
  preheader: string;
  /** Small label above the heading (a date, a workspace). */
  eyebrow?: string;
  heading?: string;
  blocks: Block[];
  action?: Link;
  /** Print the action's URL under the button, for links people must be able to open (invite, confirm). */
  showUrl?: boolean;
  /** Why this email came. */
  reason: string;
  /** Extra footer links, e.g. email settings and unsubscribe. */
  links?: Link[];
  sender: Sender;
  /** Internal mail (to the support inbox): no Help · Privacy · Terms footer. */
  internal?: boolean;
};

const p = (...parts: Inline[]): Block => ({ p: parts });
const muted = (...parts: Inline[]): Block => ({ p: parts, muted: true });

/* ───────── HTML ───────── */

const inlineHtml = (parts: Inline[]) => parts.map((x) => (typeof x === "string" ? esc(x).replace(/\n/g, "<br>") : `<strong style="font-weight:600;color:${C.ink}">${esc(x.b)}</strong>`)).join("");
const inlineText = (parts: Inline[]) => parts.map((x) => (typeof x === "string" ? x : x.b)).join("");

function itemHtml(i: Item, first: boolean) {
  const title = i.url
    ? `<a href="${esc(i.url)}" style="color:${C.ink};text-decoration:none;font-weight:600">${esc(i.title)}</a>`
    : `<span style="font-weight:600">${esc(i.title)}</span>`;
  const lead = i.lead ? `<strong style="font-weight:600">${esc(i.lead)}</strong> ` : "";
  const meta = i.meta ? `<br><span style="font-size:13px;line-height:20px;color:${C.soft}">${esc(i.meta)}</span>` : "";
  return `<tr><td style="padding:12px 0;${first ? "" : `border-top:1px solid ${C.line};`}font-size:15px;line-height:22px;color:${C.ink}">${lead}${title}${meta}</td></tr>`;
}

function blockHtml(b: Block) {
  if ("p" in b) return `<p style="margin:0 0 16px;font-size:${b.muted ? 14 : 16}px;line-height:${b.muted ? 22 : 26}px;color:${b.muted ? C.soft : C.ink}">${inlineHtml(b.p)}</p>`;
  if ("code" in b) {
    return `<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="margin:4px 0 20px"><tr><td align="center" bgcolor="${C.tint}" style="background:${C.tint};border:1px solid ${C.line};border-radius:12px;padding:18px 12px;font-family:${MONO};font-size:32px;line-height:40px;font-weight:700;letter-spacing:6px;color:${C.ink}">${esc(b.code)}</td></tr></table>`;
  }
  if ("card" in b) {
    return `<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="margin:0 0 20px"><tr><td bgcolor="${C.tint}" style="background:${C.tint};border:1px solid ${C.line};border-radius:12px;padding:4px 18px"><table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0">${itemHtml(b.card, true)}</table></td></tr></table>`;
  }
  if ("list" in b) {
    const title = b.title ? `<p style="margin:8px 0 0;font-size:12px;line-height:18px;font-weight:600;letter-spacing:0.06em;text-transform:uppercase;color:${C.soft}">${esc(b.title)}</p>` : "";
    return `${title}<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="margin:0 0 16px">${b.list.map((i, n) => itemHtml(i, n === 0)).join("")}</table>`;
  }
  return `<div style="margin:0 0 16px;padding:16px;background:${C.tint};border:1px solid ${C.line};border-radius:12px;font-family:${MONO};font-size:13px;line-height:20px;color:${C.ink};white-space:pre-wrap;word-break:break-word">${esc(b.pre)}</div>`;
}

const button = (a: Link) =>
  `<table role="presentation" cellpadding="0" cellspacing="0" border="0" class="tk-btn" style="margin:8px 0 4px"><tr><td align="center" bgcolor="${C.ink}" style="background:${C.ink};border-radius:10px;mso-padding-alt:14px 26px"><a href="${esc(a.url)}" target="_blank" style="display:inline-block;padding:14px 26px;font-family:${FONT};font-size:16px;line-height:20px;font-weight:600;color:#FFFFFF;text-decoration:none;border-radius:10px">${esc(a.label)}</a></td></tr></table>`;

const footerLink = (l: Link) => `<a href="${esc(l.url)}" style="color:${C.soft};text-decoration:underline">${esc(l.label)}</a>`;

const STANDARD_LINKS: Link[] = [
  { label: "Help", url: `${SITE}/help` },
  { label: "Privacy", url: `${SITE}/legal/privacy` },
  { label: "Terms", url: `${SITE}/legal/terms` },
];

function html(e: Email) {
  const year = new Date().getFullYear();
  const eyebrow = e.eyebrow ? `<p style="margin:0 0 8px;font-size:13px;line-height:18px;font-weight:600;color:${C.soft}">${esc(e.eyebrow)}</p>` : "";
  const heading = e.heading ? `<h1 class="tk-h" style="margin:0 0 16px;font-size:24px;line-height:31px;font-weight:700;letter-spacing:-0.01em;color:${C.ink}">${esc(e.heading)}</h1>` : "";
  const action = e.action
    ? button(e.action) + (e.showUrl
      ? `<p style="margin:16px 0 0;font-size:13px;line-height:20px;color:${C.soft}">Button not working? Paste this link into your browser:<br><a href="${esc(e.action.url)}" style="color:${C.ink};word-break:break-all">${esc(e.action.url)}</a></p>`
      : "")
    : "";
  const links = [...(e.links ?? []), ...(e.internal ? [] : STANDARD_LINKS)];
  const sep = `<span style="color:${C.faint}">&nbsp;·&nbsp;</span>`;
  return `<!doctype html>
<html lang="en" xmlns="http://www.w3.org/1999/xhtml" xmlns:o="urn:schemas-microsoft-com:office:office">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="x-apple-disable-message-reformatting">
<meta name="format-detection" content="telephone=no, date=no, address=no, email=no">
<meta name="color-scheme" content="light">
<meta name="supported-color-schemes" content="light">
<title>${esc(e.subject)}</title>
<!--[if mso]><noscript><xml><o:OfficeDocumentSettings><o:PixelsPerInch>96</o:PixelsPerInch></o:OfficeDocumentSettings></xml></noscript><![endif]-->
<style>
:root { color-scheme: light; supported-color-schemes: light; }
body { margin: 0; padding: 0; width: 100% !important; -webkit-text-size-adjust: 100%; }
a { color: ${C.ink}; }
@media (max-width: 600px) {
  .tk-outer { padding: 16px 8px !important; }
  .tk-head { padding: 20px 22px 18px !important; }
  .tk-body { padding-top: 26px !important; padding-left: 22px !important; padding-right: 22px !important; }
  .tk-foot { padding: 20px 22px 8px !important; }
  .tk-h { font-size: 22px !important; line-height: 29px !important; }
  .tk-btn { width: 100% !important; }
  .tk-btn a { display: block !important; }
}
</style>
</head>
<body style="margin:0;padding:0;background:${C.page}">
<div style="display:none;max-height:0;max-width:0;overflow:hidden;opacity:0;mso-hide:all;font-size:1px;line-height:1px;color:${C.page}">${esc(e.preheader)}${"&#8199;&#847;&zwnj;&nbsp;".repeat(30)}</div>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" bgcolor="${C.page}" style="background:${C.page}">
<tr><td align="center" class="tk-outer" style="padding:32px 16px">
<!--[if mso]><table role="presentation" width="560" align="center" cellpadding="0" cellspacing="0" border="0"><tr><td><![endif]-->
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:560px;font-family:${FONT};color:${C.ink}">
<tr><td style="background:${C.card};border:1px solid ${C.line};border-radius:16px;overflow:hidden" bgcolor="${C.card}">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0">
<tr><td class="tk-head" bgcolor="${C.card}" style="background:${C.card};padding:24px 32px 22px;border-radius:15px 15px 0 0"><a href="${SITE}" target="_blank" style="text-decoration:none"><img src="${LOGO_URL}" width="110" height="30" alt="Taskeni" style="display:block;border:0;outline:none;width:110px;height:30px;font-family:${FONT};font-size:20px;line-height:30px;font-weight:700;color:${C.ink}"></a></td></tr>
<tr><td height="4" bgcolor="${C.accent}" style="background:${C.accent};height:4px;font-size:0;line-height:0;mso-line-height-rule:exactly">&nbsp;</td></tr>
<tr><td class="tk-body" style="padding:32px 32px ${e.action ? 34 : 18}px;font-family:${FONT}">
${eyebrow}${heading}${e.blocks.map(blockHtml).join("")}${action}
</td></tr>
</table>
</td></tr>
<tr><td class="tk-foot" style="padding:22px 32px 8px;font-family:${FONT};font-size:12px;line-height:19px;color:${C.soft}">
<p style="margin:0 0 10px">${e.reason}</p>
${links.length ? `<p style="margin:0 0 10px">${links.map(footerLink).join(sep)}</p>` : ""}
<p style="margin:0;color:${C.faint}">© ${year} ${esc(COMPANY.name)}${sep}<a href="mailto:${SUPPORT}" style="color:${C.faint};text-decoration:underline">${SUPPORT}</a></p>
<p style="margin:6px 0 0;color:${C.faint}">Taskeni is operated by ${esc(COMPANY.name)}, ${esc(COMPANY_ADDRESS)}.</p>
</td></tr>
</table>
<!--[if mso]></td></tr></table><![endif]-->
</td></tr>
</table>
</body>
</html>`;
}

/* ───────── plain text ───────── */

const htmlToPlain = (s: string) => s.replace(/<[^>]+>/g, "").replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&#39;/g, "'");

function itemText(i: Item) {
  const meta = i.meta ? ` (${i.meta})` : "";
  return `- ${i.lead ? i.lead + " " : ""}${i.title}${meta}${i.url ? `\n  ${i.url}` : ""}`;
}

function blockText(b: Block) {
  if ("p" in b) return inlineText(b.p);
  if ("code" in b) return `    ${b.code}`;
  if ("card" in b) return itemText(b.card);
  if ("list" in b) return `${b.title ? b.title.toUpperCase() + "\n" : ""}${b.list.map(itemText).join("\n")}`;
  return b.pre;
}

function text(e: Email) {
  const parts = [e.heading, ...e.blocks.map(blockText), e.action ? `${e.action.label}: ${e.action.url}` : ""].filter(Boolean);
  const foot = [
    htmlToPlain(e.reason),
    ...(e.links ?? []).map((l) => `${l.label}: ${l.url}`),
    e.internal ? "" : `Help: ${SITE}/help`,
    `© ${new Date().getFullYear()} ${COMPANY.name} · ${SUPPORT}`,
    `Taskeni is operated by ${COMPANY.name}, ${COMPANY_ADDRESS}.`,
  ].filter(Boolean);
  return `${parts.join("\n\n")}\n\n—\n${foot.join("\n")}\n`;
}

export function render(e: Email): RenderedEmail {
  return { subject: e.subject, html: html(e), text: text(e), sender: e.sender };
}

/** Footer note for addresses nobody reads. */
const NO_REPLY = `This mailbox isn't monitored. Questions? Write to <a href="mailto:${SUPPORT}" style="color:${C.soft};text-decoration:underline">${SUPPORT}</a>.`;

/* ───────── account ───────── */

export function inviteEmail(o: { inviterName: string; workspaceName: string; role: string; url: string; expiresDays: number }) {
  const who = o.inviterName || "A teammate";
  const as = o.role === "guest" ? "a guest" : o.role === "admin" ? "an admin" : "a member";
  return render({
    subject: `${who} invited you to ${o.workspaceName} on Taskeni`,
    preheader: `Join ${o.workspaceName} as ${as}. The link works for ${o.expiresDays} days.`,
    heading: `Join ${o.workspaceName} on Taskeni`,
    blocks: [
      p(o.inviterName ? { b: o.inviterName } : "A teammate", " invited you to the ", { b: o.workspaceName }, ` workspace as ${as}. Taskeni is where the team plans, tracks and finishes its work.`),
      muted(`The invitation works for ${o.expiresDays} day${o.expiresDays === 1 ? "" : "s"}.`),
    ],
    action: { label: "Accept invitation", url: o.url },
    showUrl: true,
    reason: "Weren't expecting this? You can ignore it. Nobody gets access unless you accept.",
    sender: "hello",
  });
}

export function verifyEmail(o: { name: string; url: string }) {
  return render({
    subject: "Confirm your email for Taskeni",
    preheader: "One click to confirm your address.",
    heading: "Confirm your email",
    blocks: [
      p(`${o.name ? `Welcome to Taskeni, ${o.name}!` : "Welcome to Taskeni!"} Confirm this is your address so invitations, password resets and reminders reach you.`),
      muted("The link works for 3 days."),
    ],
    action: { label: "Confirm email", url: o.url },
    showUrl: true,
    reason: `You're getting this because this address was used to create a Taskeni account. If that wasn't you, ignore this email. ${NO_REPLY}`,
    sender: "no-reply",
  });
}

export function resetCodeEmail(o: { code: string; minutes: number }) {
  return render({
    subject: `Your Taskeni password reset code: ${o.code}`,
    preheader: `Code ${o.code}. It works for ${o.minutes} minutes.`,
    heading: "Reset your password",
    blocks: [
      p("Enter this code in Taskeni to choose a new password:"),
      { code: o.code },
      muted(`It works for ${o.minutes} minutes. Choosing a new password signs you out on your other devices.`),
    ],
    reason: `Didn't ask for this? Ignore this email; your password stays the same. ${NO_REPLY}`,
    sender: "no-reply",
  });
}

/* ───────── notifications and the daily digest ───────── */

export type DigestTask = { key: string; title: string; board: string; due: string | null; url: string };
export type DigestNote = { text: string; actor: string; task: string; url: string };

const emailPrefs = (settingsUrl: string, unsubscribeUrl: string, settingsLabel = "Email settings"): Link[] => [
  { label: settingsLabel, url: settingsUrl },
  { label: "Unsubscribe", url: unsubscribeUrl },
];

/** "assigned you to" → "assigned you to this task"; "marked this complete" stays. */
export function withObject(text: string) {
  return /\b(to|on|about|in|for|from|with)$/i.test(text.trim()) ? `${text.trim()} this task` : text.trim();
}

export function notificationEmail(o: { actor: string; text: string; task: string; url: string; unsubscribeUrl: string; settingsUrl: string }) {
  const [key, ...rest] = o.task.split(" ");
  const title = rest.join(" ") || o.task;
  const what = withObject(o.text);
  return render({
    subject: `${o.actor} ${o.text}: ${o.task}`,
    preheader: `${o.actor} ${what}: ${title}`,
    heading: `${o.actor} ${what}`,
    blocks: [{ card: { title, meta: rest.length ? key : undefined, url: o.url } }],
    action: { label: "Open task", url: o.url },
    reason: "You get an email for each notification. Prefer one a day? Switch to the daily digest in email settings.",
    links: emailPrefs(o.settingsUrl, o.unsubscribeUrl),
    sender: "notifications",
  });
}

const taskItem = (t: DigestTask): Item => ({ title: t.title, meta: `${t.key} · ${t.board}${t.due ? " · " + t.due : ""}`, url: t.url });

export function digestEmail(o: { name: string; dateLabel: string; overdue: DigestTask[]; today: DigestTask[]; notes: DigestNote[]; homeUrl: string; unsubscribeUrl: string; settingsUrl: string }) {
  const counts: string[] = [];
  const blocks: Block[] = [];
  if (o.overdue.length) counts.push(`${o.overdue.length} overdue`);
  if (o.today.length) counts.push(`${o.today.length} due today`);
  if (o.notes.length) counts.push(`${o.notes.length} update${o.notes.length === 1 ? "" : "s"}`);
  blocks.push(p("Here's what needs you today: ", { b: counts.join(", ") }, "."));
  if (o.overdue.length) blocks.push({ title: `Overdue · ${o.overdue.length}`, list: o.overdue.map(taskItem) });
  if (o.today.length) blocks.push({ title: `Due today · ${o.today.length}`, list: o.today.map(taskItem) });
  if (o.notes.length) {
    blocks.push({ title: `For you since yesterday · ${o.notes.length}`, list: o.notes.map((n) => ({ lead: n.actor, title: n.text, meta: n.task, url: n.url })) });
  }
  return render({
    subject: `Your Taskeni day: ${counts.join(", ")}`,
    preheader: counts.join(" · "),
    eyebrow: o.dateLabel,
    heading: `Good morning${o.name ? ", " + o.name : ""}`,
    blocks,
    action: { label: "Open Taskeni", url: o.homeUrl },
    reason: "Your daily digest: one email a day, only when there's something to report.",
    links: emailPrefs(o.settingsUrl, o.unsubscribeUrl),
    sender: "notifications",
  });
}

/* ───────── request forms and email-to-task ───────── */

const formReason = (formTitle: string) => `You're getting this because this address was used on the “${esc(formTitle)}” request form. ${NO_REPLY}`;

export function formReceiptEmail(o: { boardName: string; title: string; key: string; formTitle: string }) {
  return render({
    subject: `We got your request: ${o.title}`,
    preheader: `Request ${o.key} received. We'll email you when it's done.`,
    heading: "We got your request",
    blocks: [
      p("Thanks! Your request was added to ", { b: o.boardName }, ":"),
      { card: { title: o.title, meta: o.key } },
      muted("You'll get another email when it's done."),
    ],
    reason: formReason(o.formTitle),
    sender: "no-reply",
  });
}

/** `voted`: sent to a visitor who voted for the request on the request page, not the person who sent it. */
export function formDoneEmail(o: { title: string; key: string; formTitle: string; voted?: boolean }) {
  return render({
    subject: `Done: ${o.title}`,
    preheader: `${o.key} is complete.`,
    heading: o.voted ? "A request you voted for is done" : "Your request is done",
    blocks: [p(o.voted ? "Good news: a request you voted for was marked complete." : "Good news: this request was marked complete."), { card: { title: o.title, meta: o.key } }],
    reason: o.voted
      ? `You're getting this because this address voted on the “${esc(o.formTitle)}” request page. This is the only email about it. ${NO_REPLY}`
      : formReason(o.formTitle),
    sender: "no-reply",
  });
}

export function inboundReplyEmail(o: { title: string; key: string; boardName: string; url: string }) {
  return render({
    subject: `Re: ${o.title}`,
    preheader: `Your email is now ${o.key} on ${o.boardName}.`,
    heading: "Your email is now a task",
    blocks: [p("It was added to ", { b: o.boardName }, ":"), { card: { title: o.title, meta: o.key, url: o.url } }],
    action: { label: "Open task", url: o.url },
    reason: `You're getting this because you emailed a Taskeni board address. ${NO_REPLY}`,
    sender: "no-reply",
  });
}

/* ───────── Team page: alerts and the weekly owner digest (owners and admins) ───────── */

const TEAM_REASON = "For workspace owners and admins.";

export function teamAlertEmail(o: { workspace: string; alerts: string[]; teamUrl: string; settingsUrl: string; unsubscribeUrl: string }) {
  const n = o.alerts.length;
  return render({
    subject: n === 1 ? `${o.workspace}: ${o.alerts[0]}` : `${o.workspace}: ${n} things need a look`,
    preheader: o.alerts.join(" · "),
    eyebrow: o.workspace,
    heading: n === 1 ? "Something on your team needs a look" : `${n} things on your team need a look`,
    blocks: [p("New since the last check:"), { list: o.alerts.map((a) => ({ title: a })) }],
    action: { label: "Open the Team page", url: o.teamUrl },
    reason: TEAM_REASON,
    links: emailPrefs(o.settingsUrl, o.unsubscribeUrl),
    sender: "notifications",
  });
}

export function teamDigestEmail(o: {
  name: string; workspace: string; dateLabel: string; summary: string;
  support: { name: string; why: string }[]; risk: { name: string; why: string }[];
  teamUrl: string; settingsUrl: string; unsubscribeUrl: string;
  /** "12 h logged last week (8 h billable)", when any time was logged. */
  time?: string;
}) {
  const said = (items: { name: string; why: string }[]): Item[] => items.map((i) => ({ title: i.name, meta: i.why }));
  const blocks: Block[] = [p(`${o.summary.charAt(0).toUpperCase()}${o.summary.slice(1)}.`)];
  if (o.time) blocks.push(muted(`${o.time.charAt(0).toUpperCase()}${o.time.slice(1)}.`));
  if (o.support.length) blocks.push({ title: "Needs support", list: said(o.support) });
  if (o.risk.length) blocks.push({ title: "Boards at risk", list: said(o.risk) });
  if (!o.support.length && !o.risk.length) blocks.push(muted("No one needs support and no board is at risk. Nice."));
  return render({
    subject: `${o.workspace} this week: ${o.summary}`,
    preheader: o.summary,
    eyebrow: `${o.workspace} · ${o.dateLabel}`,
    heading: `Your team this week${o.name ? ", " + o.name : ""}`,
    blocks,
    action: { label: "Open the Team page", url: o.teamUrl },
    reason: `${TEAM_REASON} The weekly digest comes on Monday mornings.`,
    links: emailPrefs(o.settingsUrl, o.unsubscribeUrl),
    sender: "notifications",
  });
}

/* ───────── support ───────── */

/** A reply written in the admin support inbox: a letter, no heading or button. The text part is exactly what was written. */
export function supportReplyEmail(o: { subject: string; body: string }) {
  const paragraphs = o.body.split(/\n\s*\n/).map((s) => s.trim()).filter(Boolean);
  const r = render({
    subject: o.subject,
    preheader: paragraphs[0]?.slice(0, 120) ?? "",
    blocks: paragraphs.map((s) => p(s)),
    reason: "You're getting this because you wrote to Taskeni support. Reply to this email to continue the conversation.",
    sender: "hello",
  });
  return { ...r, text: o.body };
}

/** A contact-form message or support@ email forwarded to the operator's inbox. */
export function supportForwardEmail(o: { subject: string; text: string }) {
  return render({
    subject: o.subject,
    preheader: o.text.slice(0, 120),
    eyebrow: "Support inbox",
    heading: o.subject,
    blocks: [{ pre: o.text }],
    reason: "Forwarded by Taskeni. Reply to this email to answer the sender directly; it's also in Admin → Support.",
    sender: "hello",
    internal: true,
  });
}
