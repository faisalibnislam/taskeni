# Taskeni site brief

The facts, voice, and limits every page on taskeni.app follows. Content lives in
`src/site/content` (shapes in `src/site/content/types.ts`); plans and prices come from
`src/shared/plans.ts` and are never typed into copy by hand except as written below.

## Product in one paragraph

Taskeni is task management for teams of 3 to 50 who work across development, design, and
marketing. Boards with Board, List, Table, Calendar, and Timeline views; tasks with checklists,
subtasks, blocked-by dependencies, custom fields, time tracking with estimates, reminders,
recurring work, comments with Markdown and @mentions, files and image feedback pins. A Home
dashboard with a weekly review, My tasks, workload, notifications (in-app, browser/app push, email
digest), team activity, members and guests, and two-step sign-in. It connects outward: an MCP
server for AI assistants, a REST API with personal tokens, signed webhooks, Slack, GitHub pull
requests, request forms, email-to-task, and a calendar (iCal) feed. Optional AI helpers use
Google Gemini and are off until a workspace owner or admin turns them on.

**Importing**: Trello boards import one at a time from Trello's "Export as JSON" file (lists, cards,
descriptions, checklists, labels, start/due dates, archived cards; assignees matched by email or
name; attachments, comments, custom fields and Power-Ups are skipped) — Settings → Data & Trash, onboarding,
or the Boards page. Any tool's tasks can come in through CSV import into one board (title, list or
status, dates, assignee, labels, priority, description). Workspace export is JSON.

## URLs

- Marketing site: https://taskeni.app (pages: /, /pricing, /features/…, /teams/…, /compare/…,
  /help/…, /blog/…, /changelog, /apps, /security, /legal/…, /contact)
- The app: https://app.taskeni.app — sign up at https://app.taskeni.app/signup, sign in at
  https://app.taskeni.app/signin
- Apps: /download (iPhone, iPad, Mac; /apps redirects there)
- Support: support@taskeni.app (or the form at /contact)

## Plans (from src/shared/plans.ts — keep in sync)

| | Free | Pro | Business |
|---|---|---|---|
| Price | $0 | $6 per member/month billed yearly ($7.50 monthly) | $12 per member/month billed yearly ($15 monthly) |
| Status | Available now | Available now (14-day free trial) | Available now (no trial) |
| Members | Up to 10 (guests don't count) | Unlimited | Unlimited |
| Guests | 3 per board | Unlimited | Unlimited |
| AI credits | 100 per workspace per month (a trial) | 300 per member per month, pooled | 1,000 per member per month, pooled |
| Automations, reports, client share links | — | Yes | Yes |
| Audit log (Settings → Audit log, kept a year) | — | — | Yes |
| Priority support | — | — | Yes |

Everything else (all views, unlimited boards and tasks, subtasks, dependencies, time tracking,
recurring tasks, custom fields, integrations, MCP, REST API, webhooks, two-step sign-in, data
export) is on every plan, Free included.

- **AI credits**: AI use is measured in credits that follow what each request actually costs the
  model provider. A quick helper (parse notes into tasks, a short catch-up) uses a fraction of a
  credit; a long recap or an assistant request with lots of context uses several. Allowances renew
  on the 1st. **Top-ups**: packs of 1,000 credits for $4, 5,000 for $20, or 10,000 for $40, on any
  plan, bought by owners and admins in Settings → Plan & billing; used after the monthly allowance,
  never expire. Be open that AI is metered — never say "unlimited AI" or "we
  don't meter AI".
- Paid plans are on sale. Owners and admins upgrade in Settings → Plan & billing
  (app.taskeni.app/settings/billing). Pro has a 14-day free trial, once per workspace: card
  required at checkout, not charged until the trial ends, cancel before then to pay nothing.
  Business has no trial. Don't invent discounts or other trials.
- **Billing**: per member (guests are free). Someone who joins is added for the rest of the period
  (prorated charge); someone who leaves comes back as a credit on the next bill. Upgrades (Pro to
  Business, monthly to yearly) take effect now and charge the prorated difference; downgrades take
  effect at the next renewal. Cancelling keeps the plan to the end of the paid period (or ends a
  trial without charge), then the workspace moves to Free: boards and tasks stay, Pro features
  pause, new members are limited to 10. Invoices, receipts, and card changes are under "Billing
  details". Payments are handled by Polar (polar.sh), the merchant of record, which also handles
  sales tax and VAT.

## Features that are new (describe exactly like this)

- **Client share links** (Pro and Business): anyone who can edit a board can create a read-only
  link (`app.taskeni.app/s/…`). Visitors see the board's lists and tasks as a board or a list —
  titles, due dates, labels, checklist progress, and (optionally) assignee names. No comments,
  files, time logs, or private boards ever. Links can expire (7, 30 or 90 days, or never), can be
  revoked at any time, show a view count, and are hidden from search engines. No sign-in needed
  for the visitor.
- **Reports** (Pro and Business): per board or the whole workspace, for the last 4, 12, or 26
  weeks: **cycle time** (median and 85th percentile days from when work started — the task left
  its board's first list, or its start date — to done), **throughput** (tasks completed per week),
  and the **overdue trend** (open overdue tasks at the end of each week). Filter by board,
  assignee, and label; download any chart as CSV.
- **Smart search** (every plan, when AI helpers are on): search finds tasks and comments by
  meaning as well as by words — "reset link lands on sign-in" finds the task called "Password
  redirect bug". Works in ⌘K and on the search page. Uses Google Gemini embeddings; while AI is
  off, search stays keyword-only and nothing is sent to the model provider.
- **The assistant** ("Ask Taskeni", every plan, uses AI credits): press ⌘J (or the sparkle
  button) and ask in plain language. It answers questions about work you can see ("what's overdue
  for Priya this week?") and proposes changes — move, reschedule, assign, label, set priority,
  complete, create tasks, add a comment. Nothing changes until you review the list and click
  Apply; one Undo reverts the whole batch. It never deletes anything, never changes permissions or
  settings, and only sees what you can see.
- **Apps**: native iPhone, iPad, and Mac apps are **live** (say so plainly: "available now").
  iPhone and iPad (iOS/iPadOS 26.1+): a native Home (overdue, today, next 7 days), task details,
  Inbox, search, swipe to complete, quick add (works offline), widgets, Siri and Shortcuts, the
  Share sheet, push notifications, a Live Activity for the running timer (iPhone), Keni AI beside
  your work (iPad). Mac (macOS 26+, notarized DMG at /download/mac, Sparkle updates): windows and
  tabs, and a menu bar with quick add (⌃⌥Space), Today, Upcoming and Inbox tabs, and the timer.
  No native Android app: Android and other devices install Taskeni from the browser (PWA).
  The App Store link lives in one constant, `APP_STORE_URL` in `src/site/ui.tsx`; until it is set,
  pages tell people to search "Taskeni" in the App Store. Swimlanes, totals, formulas, the board
  guide and placements are web-only for now.
- **Built in (the Power-Up set)**: stale-work signals (idle chips, time in each column), snooze,
  number totals, subtask roll-ups, board guide, votes, swimlanes — every plan. Formula fields, one
  task on several boards ("Also show on…"), timesheets, public voting on request forms — Pro and
  Business. Nightly backups (30 days, restore) — Business. Page: /features/built-in.

## Voice

- Plain, calm, specific. Short sentences. Say what something does, not how amazing it is.
- No hype words: revolutionary, seamless, supercharge, unlock, game-changer, effortless,
  blazing, cutting-edge, robust, leverage, empower, delightful.
- No fake social proof: no customer logos, testimonials, user counts, ratings, "trusted by",
  or invented statistics. Product numbers are fine ("five views", "ten backup codes").
- Competitors: fair and factual, dated, with sources. Say where they're stronger. Never disparage.
- American English. Sentence case headings. Numbers as digits for 10+.
- Every page has one clear next step (usually "Start free" → https://app.taskeni.app/signup).

## Operator and legal

Taskeni is operated by Space Cherries LLC, 5242 Elbetee Lane, Alexandria, VA 22312, USA
(www.spacecherries.com; since 2026-11-27). Contact: support@taskeni.app. Governing law: Virginia, USA. Data is hosted by Convex (database, files,
functions; US region), Vercel (web app hosting), Resend (email), Google (Gemini AI, only when a
workspace turns AI on), and Apple/Google push services for notifications. Payments go through
Polar (polar.sh), the merchant of record and seller of record, which also handles sales tax and VAT.
Analytics: Vercel Web Analytics, cookieless, no personal data. The app uses local storage for
sign-in and preferences and no advertising or tracking cookies.

## Security facts you may state

Two-step verification (TOTP) with ten backup codes; sign-in throttling after repeated wrong
passwords; sessions list and "sign out other sessions"; private boards and guest access limited to
shared boards; expiring invite links; API tokens stored hashed, scoped read or write, revocable;
webhooks signed with HMAC-SHA256; data encrypted in transit (TLS) and at rest by the hosting
providers; workspace and personal data export at any time; account deletion; items in Trash for 30
days. AI helpers are off by default and only send the data a request needs. Don't claim SOC 2,
ISO 27001, HIPAA, or any certification.
