#!/usr/bin/env node
/*
 * Renders every Taskeni email with sample data into .email-previews/ (git-ignored):
 * one .html and one .txt per email, plus index.html showing each at desktop and phone width.
 *
 *   node scripts/email-previews.mjs
 *
 * Then open .email-previews/index.html, or serve it (the "email-previews" entry in .claude/launch.json).
 * The hosted logo is swapped for a local copy so previews work before it's deployed.
 */
import { copyFileSync, mkdirSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import * as T from "../convex/lib/emailTemplates.ts";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const out = join(root, ".email-previews");
mkdirSync(out, { recursive: true });
copyFileSync(join(root, "public/brand/email/taskeni-logo.png"), join(out, "taskeni-logo.png"));

const app = "https://app.taskeni.app";
const prefs = { settingsUrl: `${app}/settings/notifications`, unsubscribeUrl: `${app}/unsubscribe?t=sample` };
const task = (key, title, board, due) => ({ key, title, board, due, url: `${app}/b/b_1/t/${key}` });

export const samples = {
  invite: T.inviteEmail({ inviterName: "Maya Chen", workspaceName: "Northwind Studio", role: "member", url: `${app}/invite/3f9c2a7d1e`, expiresDays: 7 }),
  verify: T.verifyEmail({ name: "Sam", url: `${app}/verify?token=8d1f0c6b2a` }),
  reset: T.resetCodeEmail({ code: "48201937", minutes: 15 }),
  notification: T.notificationEmail({ actor: "Maya Chen", text: "assigned you to", task: "WEB-142 Redesign the pricing page hero", url: `${app}/b/b_1/t/WEB-142`, ...prefs }),
  digest: T.digestEmail({
    name: "Sam", dateLabel: "Thursday, November 5", homeUrl: `${app}/home`, ...prefs,
    overdue: [task("WEB-138", "Fix signup form validation on Safari", "Website", "Nov 3")],
    today: [task("WEB-142", "Redesign the pricing page hero", "Website", "3:00 PM"), task("OPS-21", "Renew the SSL certificate", "Operations", null)],
    notes: [{ actor: "Maya Chen", text: "mentioned you in a comment", task: "WEB-140 Write launch announcement", url: `${app}/b/b_1/t/WEB-140` }],
  }),
  "form-receipt": T.formReceiptEmail({ boardName: "IT Requests", title: "New laptop for the design team", key: "IT-57", formTitle: "IT help desk" }),
  "form-done": T.formDoneEmail({ title: "New laptop for the design team", key: "IT-57", formTitle: "IT help desk" }),
  "inbound-reply": T.inboundReplyEmail({ title: "Quarterly report figures", key: "FIN-12", boardName: "Finance", url: `${app}/b/b_2/t/FIN-12` }),
  "team-alert": T.teamAlertEmail({ workspace: "Northwind Studio", alerts: ["Jordan has 6 overdue tasks", "Website board hasn't moved in 5 days"], teamUrl: `${app}/team`, ...prefs }),
  "team-digest": T.teamDigestEmail({
    name: "Alex", workspace: "Northwind Studio", dateLabel: "Week of Nov 2", summary: "38 tasks done, 4 overdue, 2 people need support",
    support: [{ name: "Jordan Lee", why: "6 overdue tasks, most on Website" }, { name: "Priya Patel", why: "Assigned 14 open tasks, double the team average" }],
    risk: [{ name: "Website", why: "Launch is Friday and 9 tasks are still open" }],
    teamUrl: `${app}/team`, ...prefs,
  }),
  "support-reply": T.supportReplyEmail({ subject: "Re: Your message to Taskeni (Billing)", body: "Hi Jane,\n\nThanks for writing in. I've moved your workspace to the annual plan and refunded the difference for this month; it should show on your card within 5 business days.\n\nAnything else, just reply here.\n\nFaisal\nTaskeni Support" }),
  "support-forward": T.supportForwardEmail({ subject: "[Billing] Jane Doe", text: "From: Jane Doe <jane@example.com>\nTopic: Billing\nPage: /pricing\n\nHi! Can I switch my workspace to annual billing mid-month?" }),
};

const local = (html) => html.replaceAll(T.LOGO_URL, "taskeni-logo.png");
const esc = (s) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;");
const cards = [];
for (const [name, m] of Object.entries(samples)) {
  writeFileSync(join(out, `${name}.html`), local(m.html));
  writeFileSync(join(out, `${name}.txt`), m.text);
  cards.push(`<section id="${name}"><h2>${name}</h2><p><b>Subject:</b> ${esc(m.subject)} &nbsp; <b>From:</b> ${m.sender}@ &nbsp; <a href="${name}.html">open</a> · <a href="${name}.txt">text</a></p>
<div class="row"><iframe src="${name}.html" style="width:680px"></iframe><iframe src="${name}.html" style="width:375px"></iframe><pre>${esc(m.text)}</pre></div></section>`);
}
writeFileSync(join(out, "index.html"), `<!doctype html><meta charset="utf-8"><title>Taskeni email previews</title>
<style>body{font:14px -apple-system,sans-serif;margin:24px;background:#fafafa}section{margin:0 0 48px}h2{margin:0 0 4px}.row{display:flex;gap:16px;align-items:flex-start}iframe{height:760px;border:1px solid #ccc;background:#fff}pre{width:360px;white-space:pre-wrap;font-size:12px;background:#fff;border:1px solid #ccc;padding:12px;margin:0;max-height:736px;overflow:auto}</style>
<h1>Taskeni email previews</h1><p>${Object.keys(samples).map((n) => `<a href="#${n}">${n}</a>`).join(" · ")}</p>${cards.join("\n")}`);
console.log(`Wrote ${cards.length} emails to ${out}`);
