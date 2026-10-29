/*
 * Email templates. Table layout and inline styles (what email clients render reliably), in the
 * Pastel palette: cream page, white card, ink text, the signature yellow for the one action.
 * Every template returns subject + html + a plain-text alternative.
 */

const C = { cream: "#EEF0EE", ink: "#1E2120", soft: "#4F5652", line: "#D8DDD9", yellow: "#1E2120", white: "#FFFFFF" }; // `yellow` is the button fill: ink since the 2026-10 palette

export function esc(s: string) {
  return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;").replace(/'/g, "&#39;");
}

type Layout = { preheader: string; heading: string; body: string; action?: { label: string; url: string }; footer?: string };

function layout({ preheader, heading, body, action, footer }: Layout) {
  const button = action
    ? `<tr><td style="padding:8px 0 4px"><a href="${esc(action.url)}" style="display:inline-block;background:${C.yellow};color:${C.white};text-decoration:none;font-weight:600;font-size:15px;padding:12px 20px;border-radius:10px">${esc(action.label)}</a></td></tr>`
    : "";
  return `<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width"><meta name="color-scheme" content="light"></head>
<body style="margin:0;padding:0;background:${C.cream}">
<span style="display:none;max-height:0;overflow:hidden;opacity:0">${esc(preheader)}</span>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:${C.cream};padding:32px 16px">
<tr><td align="center">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:520px;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Helvetica,Arial,sans-serif;color:${C.ink}">
<tr><td style="padding:0 4px 16px;font-weight:700;font-size:18px;letter-spacing:-0.01em">Taskeni</td></tr>
<tr><td style="background:${C.white};border:1px solid ${C.line};border-radius:16px;padding:28px">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0">
<tr><td style="font-size:20px;font-weight:600;line-height:1.3;padding-bottom:12px">${esc(heading)}</td></tr>
<tr><td style="font-size:15px;line-height:1.6;color:${C.ink}">${body}</td></tr>
${button}
</table></td></tr>
<tr><td style="padding:16px 4px;font-size:12px;line-height:1.5;color:${C.soft}">${footer ?? "You're getting this because of your Taskeni account."}</td></tr>
</table></td></tr></table></body></html>`;
}

const p = (s: string) => `<p style="margin:0 0 14px">${s}</p>`;

export function inviteEmail(o: { inviterName: string; workspaceName: string; role: string; url: string; expiresDays: number }) {
  const who = o.inviterName ? esc(o.inviterName) : "A teammate";
  const subject = `${o.inviterName || "A teammate"} invited you to ${o.workspaceName} on Taskeni`;
  const html = layout({
    preheader: `Join ${o.workspaceName} on Taskeni`,
    heading: `Join ${o.workspaceName}`,
    body: p(`${who} invited you to the <strong>${esc(o.workspaceName)}</strong> workspace on Taskeni as ${o.role === "guest" ? "a guest" : o.role === "admin" ? "an admin" : "a member"}.`) +
      p(`The link works for ${o.expiresDays} days.`),
    action: { label: "Accept invitation", url: o.url },
    footer: "If you weren't expecting this, you can ignore it. Nobody gets access unless you accept.",
  });
  const text = `${o.inviterName || "A teammate"} invited you to ${o.workspaceName} on Taskeni.\n\nAccept: ${o.url}\n\nThe link works for ${o.expiresDays} days. If you weren't expecting this, ignore it.`;
  return { subject, html, text };
}

export function resetCodeEmail(o: { code: string; minutes: number }) {
  const subject = `Your Taskeni password reset code: ${o.code}`;
  const html = layout({
    preheader: `Code ${o.code} — valid for ${o.minutes} minutes`,
    heading: "Reset your password",
    body: p("Enter this code in Taskeni to choose a new password:") +
      `<p style="margin:0 0 16px;font-size:30px;font-weight:700;letter-spacing:0.18em;font-family:ui-monospace,Menlo,monospace">${esc(o.code)}</p>` +
      p(`It works for ${o.minutes} minutes. Choosing a new password signs you out on your other devices.`),
    footer: "Didn't ask for this? Ignore this email; your password stays the same.",
  });
  const text = `Your Taskeni password reset code: ${o.code}\n\nIt works for ${o.minutes} minutes. Didn't ask for this? Ignore this email.`;
  return { subject, html, text };
}

export function verifyEmail(o: { name: string; url: string }) {
  const subject = "Confirm your email for Taskeni";
  const html = layout({
    preheader: "One click to confirm your address",
    heading: o.name ? `Welcome, ${o.name}` : "Welcome to Taskeni",
    body: p("Confirm this is your email address so invitations, password resets, and reminders reach you."),
    action: { label: "Confirm email", url: o.url },
    footer: "If you didn't create a Taskeni account, ignore this email.",
  });
  const text = `Confirm your email for Taskeni: ${o.url}\n\nIf you didn't create a Taskeni account, ignore this email.`;
  return { subject, html, text };
}

export type DigestTask = { key: string; title: string; board: string; due: string | null; url: string };
export type DigestNote = { text: string; actor: string; task: string; url: string };

function taskRows(items: DigestTask[]) {
  return items
    .map((t) => `<tr><td style="padding:8px 0;border-top:1px solid ${C.line};font-size:14px"><a href="${esc(t.url)}" style="color:${C.ink};text-decoration:none;font-weight:600">${esc(t.title)}</a><br><span style="color:${C.soft};font-size:12px">${esc(t.key)} · ${esc(t.board)}${t.due ? " · " + esc(t.due) : ""}</span></td></tr>`)
    .join("");
}

export function digestEmail(o: { name: string; dateLabel: string; overdue: DigestTask[]; today: DigestTask[]; notes: DigestNote[]; homeUrl: string; unsubscribeUrl: string; settingsUrl: string }) {
  const parts: string[] = [];
  const counts: string[] = [];
  const section = (title: string, rows: string) =>
    `<p style="margin:18px 0 4px;font-size:12px;font-weight:600;letter-spacing:0.04em;text-transform:uppercase;color:${C.soft}">${title}</p><table role="presentation" width="100%" cellpadding="0" cellspacing="0">${rows}</table>`;
  if (o.overdue.length) { parts.push(section(`Overdue (${o.overdue.length})`, taskRows(o.overdue))); counts.push(`${o.overdue.length} overdue`); }
  if (o.today.length) { parts.push(section(`Due today (${o.today.length})`, taskRows(o.today))); counts.push(`${o.today.length} due today`); }
  if (o.notes.length) {
    const rows = o.notes
      .map((n) => `<tr><td style="padding:8px 0;border-top:1px solid ${C.line};font-size:14px"><strong>${esc(n.actor)}</strong> ${esc(n.text)}<br><a href="${esc(n.url)}" style="color:${C.soft};font-size:12px">${esc(n.task)}</a></td></tr>`)
      .join("");
    parts.push(section(`For you since yesterday (${o.notes.length})`, rows));
    counts.push(`${o.notes.length} update${o.notes.length === 1 ? "" : "s"}`);
  }
  const subject = `Your Taskeni day: ${counts.join(", ")}`;
  const html = layout({
    preheader: counts.join(" · "),
    heading: `Good morning${o.name ? ", " + o.name : ""}`,
    body: p(`Here's your ${esc(o.dateLabel)}.`) + parts.join(""),
    action: { label: "Open Taskeni", url: o.homeUrl },
    footer: `One email a day, only when there's something to report. <a href="${esc(o.settingsUrl)}" style="color:${C.soft}">Change email settings</a> · <a href="${esc(o.unsubscribeUrl)}" style="color:${C.soft}">Unsubscribe</a>`,
  });
  const line = (t: DigestTask) => `- ${t.title} (${t.key}, ${t.board}${t.due ? ", " + t.due : ""}) ${t.url}`;
  const text = [
    `Your Taskeni ${o.dateLabel}`,
    o.overdue.length ? `\nOverdue:\n${o.overdue.map(line).join("\n")}` : "",
    o.today.length ? `\nDue today:\n${o.today.map(line).join("\n")}` : "",
    o.notes.length ? `\nFor you since yesterday:\n${o.notes.map((n) => `- ${n.actor} ${n.text}: ${n.task} ${n.url}`).join("\n")}` : "",
    `\nUnsubscribe: ${o.unsubscribeUrl}`,
  ].join("\n");
  return { subject, html, text };
}

export function notificationEmail(o: { actor: string; text: string; task: string; url: string; unsubscribeUrl: string; settingsUrl: string }) {
  const subject = `${o.actor} ${o.text}: ${o.task}`;
  const html = layout({
    preheader: o.task,
    heading: o.task,
    body: p(`<strong>${esc(o.actor)}</strong> ${esc(o.text)}.`),
    action: { label: "Open task", url: o.url },
    footer: `You get an email for each notification. <a href="${esc(o.settingsUrl)}" style="color:${C.soft}">Switch to a daily digest</a> · <a href="${esc(o.unsubscribeUrl)}" style="color:${C.soft}">Unsubscribe</a>`,
  });
  const text = `${o.actor} ${o.text}: ${o.task}\n${o.url}\n\nUnsubscribe: ${o.unsubscribeUrl}`;
  return { subject, html, text };
}

export function formReceiptEmail(o: { boardName: string; title: string; key: string; formTitle: string }) {
  const subject = `We got your request: ${o.title}`;
  const html = layout({
    preheader: `Request ${o.key} received`,
    heading: "Request received",
    body: p(`Thanks — your request <strong>${esc(o.title)}</strong> was added to ${esc(o.boardName)} as ${esc(o.key)}.`) +
      p("You'll get an email when it's done."),
    footer: `Sent because this address was used on the “${esc(o.formTitle)}” request form.`,
  });
  const text = `Thanks — your request "${o.title}" was added to ${o.boardName} as ${o.key}. You'll get an email when it's done.`;
  return { subject, html, text };
}

export function formDoneEmail(o: { title: string; key: string; formTitle: string }) {
  const subject = `Done: ${o.title}`;
  const html = layout({
    preheader: `${o.key} is complete`,
    heading: "Your request is done",
    body: p(`<strong>${esc(o.title)}</strong> (${esc(o.key)}) was marked complete.`),
    footer: `Sent because this address was used on the “${esc(o.formTitle)}” request form.`,
  });
  return { subject, html, text: `Your request "${o.title}" (${o.key}) was marked complete.` };
}

export function inboundReplyEmail(o: { title: string; key: string; boardName: string; url: string }) {
  const subject = `Re: ${o.title}`;
  const html = layout({
    preheader: `Task ${o.key} created`,
    heading: "Task created",
    body: p(`Your email became <strong>${esc(o.title)}</strong> (${esc(o.key)}) on ${esc(o.boardName)}.`),
    action: { label: "Open task", url: o.url },
  });
  return { subject, html, text: `Your email became "${o.title}" (${o.key}) on ${o.boardName}: ${o.url}` };
}

/* ───────── Team page: alerts and the weekly owner digest (owners and admins) ───────── */

const teamFooter = (settingsUrl: string, unsubscribeUrl: string) =>
  `For workspace owners and admins. <a href="${esc(settingsUrl)}" style="color:${C.soft}">Change email settings</a> · <a href="${esc(unsubscribeUrl)}" style="color:${C.soft}">Unsubscribe</a>`;

export function teamAlertEmail(o: { workspace: string; alerts: string[]; teamUrl: string; settingsUrl: string; unsubscribeUrl: string }) {
  const n = o.alerts.length;
  const subject = n === 1 ? `${o.workspace}: ${o.alerts[0]}` : `${o.workspace}: ${n} things need a look`;
  const rows = o.alerts.map((a) => `<tr><td style="padding:8px 0;border-top:1px solid ${C.line};font-size:14px">${esc(a)}</td></tr>`).join("");
  const html = layout({
    preheader: o.alerts.join(" · "),
    heading: n === 1 ? "Something on your team needs a look" : `${n} things on your team need a look`,
    body: p(`New on ${esc(o.workspace)} since the last check:`) + `<table role="presentation" width="100%" cellpadding="0" cellspacing="0">${rows}</table>`,
    action: { label: "Open the Team page", url: o.teamUrl },
    footer: teamFooter(o.settingsUrl, o.unsubscribeUrl),
  });
  const text = [`New on ${o.workspace}:`, ...o.alerts.map((a) => `- ${a}`), "", `Team page: ${o.teamUrl}`, `Unsubscribe: ${o.unsubscribeUrl}`].join("\n");
  return { subject, html, text };
}

export function teamDigestEmail(o: {
  name: string; workspace: string; dateLabel: string; summary: string;
  support: { name: string; why: string }[]; risk: { name: string; why: string }[];
  teamUrl: string; settingsUrl: string; unsubscribeUrl: string;
}) {
  const section = (title: string, items: { name: string; why: string }[]) => items.length
    ? `<p style="margin:18px 0 4px;font-size:12px;font-weight:600;letter-spacing:0.04em;text-transform:uppercase;color:${C.soft}">${esc(title)}</p><table role="presentation" width="100%" cellpadding="0" cellspacing="0">${items
      .map((i) => `<tr><td style="padding:8px 0;border-top:1px solid ${C.line};font-size:14px"><strong>${esc(i.name)}</strong><br><span style="color:${C.soft};font-size:12px">${esc(i.why)}</span></td></tr>`).join("")}</table>`
    : "";
  const subject = `${o.workspace} this week: ${o.summary}`;
  const html = layout({
    preheader: o.summary,
    heading: `Your team this week${o.name ? ", " + o.name : ""}`,
    body: p(`${esc(o.dateLabel)} · ${esc(o.summary)}.`) + section("Needs support", o.support) + section("Boards at risk", o.risk)
      + (!o.support.length && !o.risk.length ? p("No one needs support and no board is at risk.") : ""),
    action: { label: "Open the Team page", url: o.teamUrl },
    footer: teamFooter(o.settingsUrl, o.unsubscribeUrl),
  });
  const list = (title: string, items: { name: string; why: string }[]) => (items.length ? `\n${title}:\n${items.map((i) => `- ${i.name}: ${i.why}`).join("\n")}` : "");
  const text = [`${o.workspace}, ${o.dateLabel}: ${o.summary}`, list("Needs support", o.support), list("Boards at risk", o.risk), `\nTeam page: ${o.teamUrl}`, `Unsubscribe: ${o.unsubscribeUrl}`].join("\n");
  return { subject, html, text };
}
