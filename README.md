# Taskeni

Task management for teams that work across development, design, and marketing: boards with
board, list, table, calendar, and timeline views; task detail with checklists, comments (Markdown,
@mentions), files and image feedback pins, subtasks, dependencies, time tracking, reminders, and
recurring work; a home dashboard with a weekly review, My tasks, workload, notifications (in-app,
browser push, email digest), team activity, members and invitations, and two-step sign-in.

It also connects outward: an MCP server for AI assistants, a REST API with personal tokens,
signed webhooks, Slack, GitHub pull requests, request forms, email-to-task, and a calendar feed.

Built from the Taskeni design in Claude Design (`design-reference/`). The roadmap behind the
features is in `docs/strategy.md`.

## Stack

- **Next.js 16** (App Router) with Tailwind v4 (theme + utilities; no preflight); installable PWA
- **Convex** for data, live queries, file storage, scheduled jobs, HTTP endpoints, and auth
  (**Convex Auth**, email + password, password reset by emailed code); components
  `@convex-dev/mcp`, `@convex-dev/rate-limiter`, `@convex-dev/presence`
- **Resend** for all email (sending, inbound email-to-task, delivery webhooks)
- **Google Gemini** (Google AI Studio key) for the optional AI helpers
- The **Taskeni Design System 2.0** components in `src/ds` (inline-styled React, driven by CSS
  tokens), with light and dark Pastel themes

## Run it locally

```bash
npm install
TMPDIR=/tmp npx convex dev   # first run creates a local backend and writes .env.local
npm run dev -- --port 3100
npm run env:sync             # copies AI/Slack keys from .env.local to Convex, creates Web Push keys
```

Live: **https://app.taskeni.app** (also taskeni.vercel.app), backend `intent-heron-742` (Convex,
provisioned through the Vercel Marketplace). Vercel builds only from `main` and runs
`npx convex deploy --cmd 'npm run build'`; push in batches, since every push to `main` is a build.
Backend-only changes can ship without a Vercel build: `npx convex deploy` with the project's
deploy key (`vercel env pull` gives it). `node scripts/sync-env.mjs --cloud` copies settings to the
cloud deployment; `bash scripts/set-gemini-key.sh` asks for a Gemini key (hidden) and sets it on
both deployments.

`TMPDIR=/tmp` matters: the backend runs Node actions (Web Push) through a Unix socket under
`$TMPDIR`, and some environments use paths longer than a socket allows (pushes then fail with
a generic 500).

Convex Auth needs `JWT_PRIVATE_KEY`, `JWKS`, and `SITE_URL` on the deployment. For a new
deployment, generate them as described in `.claude/skills/convex-auth/SKILL.md` and set them
with `npx convex env set`.

```bash
npm test                  # Convex function tests + unit tests (Vitest)
npm run typecheck
npm run lint
npm run build
```

### Server settings (Convex environment)

| Variable | Used for |
| --- | --- |
| `APP_URL` | Links in emails, the MCP consent page, iCal (e.g. `http://localhost:3100`) |
| `RESEND_API_KEY` | Sending email (a send-only Resend key) |
| `RESEND_INBOUND_KEY` | Reading received mail for email-to-task (a full-access Resend key) |
| `RESEND_WEBHOOK_SECRET` | Verifying Resend webhooks (`/resend/webhook`) |
| `EMAIL_FROM` | Sender, e.g. `Taskeni <hello@taskeni.app>` once the domain is verified |
| `EMAIL_DEV_TO` | While testing: every email goes to this one inbox (real recipient in the subject) |
| `EMAIL_DEV_LOG` | `1` writes email text (reset codes) to the Convex logs; local only |
| `INBOUND_EMAIL_DOMAIN` | Board addresses, e.g. `taskeni.app` (`b-…@taskeni.app`) |
| `GEMINI_API_KEY`, `GEMINI_MODEL`, `GEMINI_MODEL_FAST` | AI helpers (defaults `gemini-3.8-flash` / `gemini-3.5-flash-lite`) |
| `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`, `VAPID_SUBJECT` | Web Push (created by `npm run env:sync`) |
| `SLACK_CLIENT_ID`, `SLACK_CLIENT_SECRET`, `SLACK_SIGNING_SECRET` | The Slack app |

Every integration is optional; without its settings the feature says it isn't configured.

### Email (Resend)

One Resend domain, `taskeni.app`, both sends (`hello@taskeni.app`) and receives: the root MX
points to Resend, so all mail to `@taskeni.app` arrives there and Taskeni keeps only board
addresses (`b-…@taskeni.app`). A regular mailbox provider on taskeni.app would need inbound moved
to a subdomain. DNS is at Namecheap (Custom MX mode). Setup: add a Resend webhook to
`https://<deployment>.convex.site/resend/webhook` for `email.received`, `email.bounced`,
`email.failed`, `email.complained`, and `email.suppressed`, and put its signing secret in
`RESEND_WEBHOOK_SECRET`. The Resend account also receives mail for other domains; the handler
ignores anything not addressed to `INBOUND_EMAIL_DOMAIN`.

### Slack app

The whole app is in [`docs/slack-app-manifest.yml`](docs/slack-app-manifest.yml), pointed at the
production backend. Create it at api.slack.com/apps → *Create New App* → *From an app manifest*
(for another deployment, swap `intent-heron-742.convex.site` and the unfurl domain first). It sets:
- **OAuth & Permissions** → Redirect URL `https://<deployment>.convex.site/slack/oauth`; bot
  scopes `incoming-webhook`, `chat:write`, `links:read`, `links:write`, `users:read`,
  `users:read.email`, `commands`.
- **Event Subscriptions** → Request URL `https://<deployment>.convex.site/slack/events`; bot
  event `link_shared`; unfurl domain `taskeni.app` (covers `APP_URL`, `app.taskeni.app`).
- **Interactivity & Shortcuts** → Request URL `https://<deployment>.convex.site/slack/interactivity`;
  a *message* shortcut with callback ID `create_task` ("Create task in Taskeni").

Then, from *Basic Information* → *App Credentials*, run `bash scripts/set-slack-keys.sh`: it asks
for the client ID, client secret, and signing secret (secrets hidden), saves them to `.env.local`,
and sets only those three on the cloud deployment (`sync-env.mjs --cloud --only …`; it loads nvm
if `node` isn't on PATH). Back in Slack, *Event Subscriptions* shows the request URL as unverified until the
signing secret is set: click *Retry*. Then Taskeni → Settings → Integrations → Connect Slack.

Slack must reach the backend over the internet, so a local backend (`127.0.0.1`) gets no OAuth
callback, events, or shortcuts. Test on production, or make a second Slack app whose URLs point
at a tunnel to the local backend's HTTP port. Installing into Slack workspaces other than the one
that owns the app needs *Manage Distribution* → *Activate Public Distribution*.

### GitHub

Settings → Integrations → Connect GitHub shows a webhook URL and secret once. Run
`bash scripts/add-github-webhook.sh owner/repo` and paste both (the secret is hidden), or add it
by hand: repository Settings → Webhooks → Add webhook, content type `application/json`, events
*Pull requests*. Mention a task key (TSK-12) in a PR's title, branch, or description.

### AI assistants (MCP)

The MCP server is `https://<deployment>.convex.site/mcp` (OAuth 2.1 with a consent page at
`/connect`, or an API key from Settings → API & AI agents). Ten tools: five reads and five
non-destructive writes; nothing can delete.

## How it fits together

| Path | What it is |
| --- | --- |
| `convex/schema.ts` | Data model. Workspace-scoped rows carry a client-generated `cid` and their workspace id. |
| `convex/app.ts` | Read side: `bootstrap`, `workspaceCore`, `workspaceTasks` (hot tasks), `workspaceThreads`, `coldTasks`, `myNotifications`. |
| `convex/lib/service.ts` | The one write path: membership, board visibility, role checks, field whitelists, change events, Trash. Used by `sync.apply`, MCP, REST, Slack, GitHub, forms, and email-to-task. |
| `convex/lib/automations.ts`, `automations.ts` | Board rules that run after each change (never trigger each other). |
| `convex/lib/outbox.ts`, `webhooks.ts`, `slack.ts`, `github.ts` | Outgoing webhooks (HMAC-signed, retried), Slack, GitHub PR linking. |
| `docs/API.md` | The API for other services: time entries, webhooks, event order. |
| `convex/emails.ts`, `lib/email.ts`, `inbound.ts` | Email through Resend: invitations, verification, notifications, the daily digest, email-to-task, bounces. |
| `convex/mcp.ts`, `agent.ts`, `rest.ts` | MCP server, the acting-user functions behind it, and the REST API. |
| `convex/ai.ts`, `lib/gemini.ts` | Opt-in AI helpers with a per-workspace monthly cap. |
| `convex/assistant.ts`, `lib/assistant.ts` | Ask Taskeni (⌘J): gathers the work the viewer can see, asks Gemini for an answer plus proposed changes, and validates every change server-side (never deletes or touches settings). The app applies accepted changes as one batch and one Undo (`features/assistant/`). |
| `convex/smartSearch.ts`, `lib/embed.ts` | Smart search: writes mark tasks/comments dirty (`embedQueue`), a cron embeds them (`gemini-embedding-2`, 768 dims) into `embeddings` (vector index), only while AI is on; turning AI off deletes them. Queries re-check board visibility and skip keyword hits. |
| `convex/reports.ts`, `src/shared/reports.ts` | Reports (Pro): cycle time from `tasks.startedAt` (set by the service layer when a task leaves its board's first list), throughput, overdue trend; read from the `by_ws_and_settledAt` index while the page is open. |
| `convex/share.ts`, `src/app/(app)/s/[token]` | Client share links (Pro): hashed tokens, a public read-only board page (no descriptions, comments, files, or private boards), expiry, revoke, and view counts. |
| `convex/platform.ts`, `forms.ts`, `push.ts`, `presence.ts` | iCal feed, Trash and storage cleanup, full-text search, request forms, Web Push, presence. |
| `src/app-view/controller.jsx` | The app's state machine and view models, ported from the design prototype. |
| `src/app-view/features/` | Everything added on top of the design's screens: shortcuts, palette, bulk actions, quick add, calendar, settings tabs, task extras, home review, workload, Reports, Ask Taskeni, share dialog, smart results. |
| `src/app-view/sync.js` | Client sync: builds the local store from queries, diffs edits into ops, replays unconfirmed ops. |
| `src/shared/` | Pure logic shared by client and server (dates, recurrence, quick-add parser, Markdown, CSV, iCal, weekly review). |
| `src/ds` | Design system components; `src/styles` holds tokens, the Pastel skin (light and dark), and tints. |

The controller keeps the prototype's structure: it edits a local store and calls `touch()`.
`touch()` diffs the store against what was last synced and sends field-level ops to
`sync.apply` (in chunks); the inverse of each local change is kept for Undo (⌘Z). Live query
results are merged back in place, so edits made by teammates appear without a reload, and edits
made offline are sent when the connection returns.

`src/app-view/controller.jsx` is generated by `scripts/port-controller.py` from
`scripts/port/controller.raw.js` plus the method overrides in `scripts/controller-overrides/`.
Change those inputs and rerun the script rather than editing the output.

## Versions and releases

One version for the web app, the Mac app and the iPhone/iPad app: `MAJOR.UPDATE.PATCH`, e.g.
`1.0.00`, `1.0.09`, `1.10.100`, `10.250.1500`. No part has a limit or rolls over; PATCH shows at
least two digits; no extra leading zeros (never `1.0.1`, `1.0.001` or `1.01.00`). The rules
(parse, format, validate, compare, increment) are in `src/shared/version.ts`; the number itself is
in `VERSION`, and screens read it with `getCurrentVersion()` (`src/shared/appVersion.ts`).

| Release | Command | Example |
| --- | --- | --- |
| Small Update | `npm run release -- patch --title "…" --fixed "…"` | `1.0.99` → `1.0.100` |
| Big Update | `npm run release -- update --title "…" --added "…"` | `1.9.99` → `1.10.99` (PATCH kept) |
| Major | `npm run release -- major --confirm-major 2.0.00 --title "…" …` | `1.5.25` → `2.0.00` |

- **Only a release changes the version.** Ordinary commits, fixes and features never do, and a
  major release needs `--confirm-major` with the exact version it makes.
- `npm run release -- changes` lists what changed since the last release, to choose between a
  Big and a Small Update. `npm run release:check` checks every copy agrees (the tests do too).
- Changes go in as `--added`, `--improved`, `--fixed`, `--breaking` (repeat each), or `--notes
  notes.md`. Add `--dry-run` to preview.
- The script refuses a version already released or tagged, one older than the newest, or a
  second release before the last is committed. It writes the record (version, time, type,
  changes, tag) to `src/site/content/changelog.ts` (the public changelog; `getReleaseHistory()`
  in `src/site/content/releases.ts`) and the version to `VERSION`, `package.json`,
  `package-lock.json` and the Apple apps' `MARKETING_VERSION`, all or nothing.
- After committing the release, `npm run release -- tag` tags it `v1.2.03` locally. Nothing is
  pushed, deployed or shipped by these commands.
- Apple's build number is separate: `apple/scripts/release-mac.sh` and `testflight-ios.sh` set it
  from the commit count.

The version shows at the bottom of Settings (with the Mac or iPhone app's own version when it
differs), in the admin sidebar, in the Mac app's About window, in the iPhone/iPad app's Settings,
and on the changelog and download pages.

## Known limits

- **Completed history is loaded per board.** Tasks finished or archived more than 60 days ago
  stay on the server until a board's "Show older" is used; workspace-wide caps (8,000 tasks,
  20,000 comment/history rows) still apply to the live data.
- **Email to task** accepts mail only from workspace members whose mail passes DMARC (or SPF and
  DKIM); there's no allow-list for outside domains yet.
- **Sign in with Google** isn't set up (skipped for now).
- The GitHub integration is a repository webhook rather than a GitHub App.
