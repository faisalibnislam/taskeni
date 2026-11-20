# Taskeni — handoff

> Read this first if you are a Claude (or any agent) picking this project up, on this Mac or another one. Then read CLAUDE.md / AGENTS.md. Keep this file current: after every change to the project, update "Current state", "Next steps" and "Change log", and commit it.

Last updated: 2026-11-20 · Written on: Faisal's MacBook Pro M5

## 0. Taking over? Start here (2026-11-20)

Two lines of work are in flight, each on its own branch with its own notes. Neither is on `main` or deployed.

| Work | Branch / where | State | Waiting on the owner for |
| --- | --- | --- | --- |
| **Marketing site revamp** | `mac-menu-bar-revamp`, this checkout. Commit `1920fbc`, plus HANDOFF commits. | Done and reviewed by the owner in the browser. Committed, **not pushed** past `fa66792`. | A yes to push and merge into `main`. Merging into `main` deploys the site and the Convex backend. Also the App Store link for `APP_STORE_URL`. |
| **iPhone/iPad overhaul + native iOS 26 Liquid Glass chrome** | `ios-polish`, worktree `../taskeni-ios-polish` (this Mac only). | Bug-fix pass done. Liquid Glass Phases 1–3 are committed (`2fbcd13`, `d5ef1e1`, `2a24941`; head `7c7599e`), and all iPhone and iPad UI tests pass on the simulators. **Branch never pushed.** | Its look at the Phase 3 screenshots, then a go for Phase 4 (type: system font for UI, Geist for content). Also a yes before any TestFlight upload. |

- **The `ios-polish` branch has its own HANDOFF.md, which is the up-to-date record for the iOS work.** Read it, together with `docs/IOS_NATIVE_GLASS.md` (the plan, the owner's decisions, and what each phase built), from that branch: `git show ios-polish:HANDOFF.md`, `git show ios-polish:docs/IOS_NATIVE_GLASS.md`. The iOS notes in this file are only a summary.
- **On another Mac:** both branches must be pushed first, or they don't exist there. `ios-polish` lives only in this Mac's worktree, and `1920fbc` is local. Ask the owner before pushing. Pushing a branch other than `main` doesn't deploy (Vercel ignores it), but the owner hasn't yet approved pushing these commits. **Owner, 2026-11-20: the handoff is for this Mac only; don't push either branch until asked.**
- **The Claude session that ran the iOS work** is "Review and release app-quality fixes to TestFlight". It's on this Mac, idle, and asked the owner whether to start Phase 4. To take over instead of it, work in `../taskeni-ios-polish` (or a fresh clone of `ios-polish`). Don't work in this checkout: two writers on `apple/` will collide.

## 1. What this is

Taskeni is task management for cross-functional teams of 3 to 50 people (development, design, marketing, agencies). It is pitched as a lighter Trello/Asana alternative. Features:

- Boards with Board, List, Table, Calendar and Timeline views.
- Tasks with checklists, subtasks, dependencies, time tracking, reminders, recurring work, comments with @mentions, files and image feedback pins.
- A Home dashboard, an Inbox and notifications (in-app, Web Push, email digest).
- Connections: Slack, GitHub PR linking, an MCP server for AI assistants, a REST API with personal tokens, signed webhooks, request forms, email-to-task and an iCal feed.
- "Keni" / Ask Taskeni AI helpers (Google Gemini), off until a workspace turns them on.
- Paid plans (Pro, Business) billed through Polar.

- **Status: shipped and actively developed.** Current version **1.2.06** (released 2026-11-16, build 313).
- **Web app:** https://app.taskeni.app (also taskeni.vercel.app). Marketing site: https://taskeni.app (the same Next.js app, `src/app/(site)`).
- **Mac app:** distributed directly from https://taskeni.app/download as a Developer ID–signed, notarized DMG with Sparkle updates. It is **not** on the Mac App Store.
- **iPhone/iPad app:** on TestFlight (internal testing, build 313). It has **not** been submitted to the App Store, and the site says "coming soon" until `APP_STORE_URL` is set.
- Owner: Abu Mohammad Faisal (Airly Studio), Apple team `7K32QQ2FX8`.

## 2. Where it lives

- **GitHub:** https://github.com/faisalibnislam/taskeni (remote `origin`). Default branch `main`.
- **Current branch on this Mac:** `mac-menu-bar-revamp`: `main` (`5eb9f82`) plus the marketing site revamp and HANDOFF commits (see §9). The iOS work is on `ios-polish` in the worktree `../taskeni-ios-polish`.
- **Path on this Mac:** `/Volumes/Corsair/Github External/Airly Studio External/taskeni`, on the external Corsair drive. It is also reachable as `~/Documents/GitHub/Airly Studio/taskeni`, because `~/Documents/GitHub/Airly Studio` is a symlink to `/Volumes/Corsair/Github External/Airly Studio External`.
- **On a new Mac:** `git clone https://github.com/faisalibnislam/taskeni.git`. The Corsair drive is not needed.
- **Related:**
  - `design-reference/` (committed) holds the original Claude Design prototype (`Taskeni App Mock.dc.html`, `Taskeni Auth.dc.html`, `Taskeni Landing.dc.html`) and design-system files.
  - `docs/strategy.md` is the competitive analysis and roadmap. It was generated from a claude.ai artifact on 2026-10-14.
  - There are no shared packages outside this repo. The Swift package `apple/TaskeniKit` lives inside it.

## 3. Setting up on a new Mac

**Toolchain**

- **Node:** no `engines` field and no `.nvmrc`. This Mac runs Node v24.22.2; use Node 24. npm (`package-lock.json`).
- **Main packages:** Next.js 16.4.3, React 19.3, Convex ^1.46, Vitest 5, TypeScript 5, Tailwind v4.
- **Apple:** Xcode 26 or later (the README says it was built with Xcode 27), Swift 6 with strict concurrency, and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).
- **CLIs:** Vercel CLI (`vercel`) for `vercel env pull` and Blob uploads, and the Convex CLI (`npx convex`).
- **Sparkle:** `generate_keys` and `sign_update` come from the Sparkle package that Xcode resolves.

**Clone and install**

```bash
git clone https://github.com/faisalibnislam/taskeni.git && cd taskeni
npm install
vercel link                      # pick the existing Vercel project "taskeni"
vercel env pull .env.local       # gets the Vercel-side env (see section 7)
TMPDIR=/tmp npx convex dev       # local backend; first run writes CONVEX_DEPLOYMENT etc. to .env.local
npm run env:sync                 # copies AI/Slack keys from .env.local to the Convex dev deployment, creates Web Push keys
```

**Config the machine needs (names only)**

- **`.env.local`** (git-ignored) holds these names: `BLOB_READ_WRITE_TOKEN`, `GEMINI_API_KEY`, `NEXT_PUBLIC_CONVEX_SITE_URL`, `NEXT_PUBLIC_CONVEX_URL`, `POLAR_ACCESS_TOKEN`, `VERCEL_OIDC_TOKEN`, `SLACK_CLIENT_ID`, `SLACK_CLIENT_SECRET`, `SLACK_SIGNING_SECRET` and `CONVEX_DEPLOYMENT`.
- **Convex Auth** needs `JWT_PRIVATE_KEY`, `JWKS` and `SITE_URL` on each deployment. For a new deployment, generate them as described in `.claude/skills/convex-auth/SKILL.md`.
- **`scripts/dev-test-accounts.json`** (git-ignored) holds local test accounts. It is not in git. Copy it from the old Mac, or sign up fresh local accounts. `convex/devSeed.ts` and `convex/devTeam.ts` seed local data; `scripts/seed-team.mjs` only adds avatar photos to them.
- **Apple signing:** copy `apple/Config/Team.xcconfig.example` to `apple/Config/Team.xcconfig` (git-ignored) and set `TASKENI_TEAM = 7K32QQ2FX8` and `TASKENI_SIGN_STYLE = Automatic`. Without this file the apps build ad-hoc and Simulator-only, and push, App Groups and widgets stay off. The copy on this Mac already has team 7K32QQ2FX8.

**Accounts the machine must be signed into**

- Xcode: the Apple Account faisal@airlystudio.com, team 7K32QQ2FX8.
- The Vercel CLI, on the account that owns project `taskeni`.
- The Convex CLI. Production is `intent-heron-742`, provisioned through the Vercel Marketplace.
- GitHub, with push access to `faisalibnislam/taskeni`.
- For releases, the login keychain needs:
  - the Developer ID and Apple Distribution certificates;
  - the notary profile `airly-notary`;
  - the Sparkle EdDSA key "taskeni";
  - the App Store Connect API key file at `~/.appstoreconnect/private_keys/AuthKey_HS88CK5RQF.p8`.

## 4. Architecture

**Stack**

- **Web:** Next.js 16 App Router, installable PWA, Tailwind v4 with no preflight. UI components are the Taskeni Design System 2.0 in `src/ds`, with tokens and themes in `src/styles`.
- **Backend:** Convex for data, live queries, file storage, crons, HTTP endpoints and Convex Auth (email + password; Apple and Google OAuth). It also uses the Convex components `@convex-dev/mcp`, `rate-limiter` and `presence`.
- **Native apps:** `apple/` holds SwiftUI/AppKit/UIKit shells around the web app plus native screens. There are no third-party dependencies except Sparkle on the Mac.

**Key paths** (the README's "How it fits together" table has the full list)

| Path | What |
| --- | --- |
| `convex/schema.ts` | Data model. Workspace-scoped rows carry a client-generated `cid`. |
| `convex/app.ts` | Read side (`bootstrap`, `workspaceCore`, `workspaceTasks`, …). |
| `convex/lib/service.ts` | **The single write path.** Membership, visibility, roles, field whitelists, change events, Trash. Used by `sync.apply`, MCP, REST, Slack, GitHub, forms and email-to-task. |
| `convex/sync.ts`, `src/app-view/sync.js` | Client sync. The client diffs its local store into field-level ops, replays unconfirmed ops and supports Undo. |
| `src/app-view/controller.jsx` | The app's state machine. **Generated** by `scripts/port-controller.py` from `scripts/port/controller.raw.js` and `scripts/controller-overrides/`. Do not hand-edit it. |
| `src/app-view/features/` | Everything added on top of the design (palette, shortcuts, Reports, Ask Taskeni, share dialog, `MacShell.jsx`, …). |
| `src/shared/` | Pure logic shared by client and server (dates, recurrence, quick-add parser, Markdown, CSV, iCal, `version.ts`, `plans.ts`). |
| `src/app/(app)` | Signed-in app, admin, sign-in/up, OAuth, share pages `s/[token]`, forms `f/`. |
| `src/app/(site)`, `src/site/` | Marketing site. Content is in `src/site/content` (help articles in Markdown, `changelog.ts`, `releases.ts`). `src/site/macRelease.ts` serves `/download/mac` and `/mac/appcast.xml` from Vercel Blob. |
| `convex/emails.ts`, `inbound.ts`, `lib/email.ts` | Email through Resend: invites, verification, digests, email-to-task, bounces. |
| `convex/mcp.ts`, `agent.ts`, `rest.ts`, `webhooks.ts`, `slack.ts`, `github.ts` | Integrations. |
| `convex/ai.ts`, `assistant.ts`, `smartSearch.ts`, `lib/gemini.ts`, `lib/embed.ts` | Gemini AI helpers, Ask Taskeni (⌘J) and vector smart search. |
| `convex/billing.ts`, `plans.ts`, `pricing.ts`, `scripts/polar-setup.mjs` | Plans and Polar billing. |
| `convex/push.ts`, `pushNode.ts` | Web Push (VAPID) and native APNs (`apnsJwt()` in `pushNode.ts`). |
| `convex/crons.ts` | Scheduled jobs (digest, embeddings, cleanup, …). |
| `apple/project.yml` | XcodeGen spec. It generates `apple/Taskeni.xcodeproj`, which is committed. |
| `apple/TaskeniKit/` | Swift package: REST client, quick-add parser port, Keychain token store, web↔native bridge, offline queue. |
| `apple/App/` | Native SwiftUI screens used by the iOS/iPadOS app (Home, Inbox, Search, Task, Settings, …). |
| `apple/macOS/`, `apple/iOS/`, `apple/Shared/` | Mac app (WKWebView windows, menu bar quick add, hotkey), iOS app, share extensions, widgets, Live Activity and App Intents. |

**Data flow.** The browser keeps a local store. `touch()` diffs it into ops and sends them to `sync.apply` in Convex. Live queries merge teammates' edits back in place. The native apps link to an account through the web view (`window.TaskeniNative` bridge, which mints a device token stored in the Keychain) and then call the REST API in `convex/rest.ts`.

**External services:**

- Convex (prod `intent-heron-742`).
- Vercel: hosting, plus the Blob store `taskeni-downloads` for Mac DMGs and the appcast.
- Resend (domain `taskeni.app` sends and receives; DNS at Namecheap).
- Google Gemini.
- Polar (billing).
- Slack app (manifest in `docs/slack-app-manifest.yml`).
- GitHub repo webhooks.
- APNs (key `5PG87M528M`) and Web Push (VAPID).
- Sign in with Apple (Services ID `app.taskeni.signin`).
- Google OAuth (`AUTH_GOOGLE_*`; the README says Google sign-in "isn't set up", so it is partly done).
- Vercel Analytics.

## 5. Build, run, test

**Web and backend**

```bash
TMPDIR=/tmp npx convex dev          # terminal 1: local Convex backend (TMPDIR matters, see Gotchas)
npm run dev -- --port 3100          # terminal 2: web app at http://localhost:3100
npm test                            # Vitest: Convex function tests + unit tests (~882 tests)
npm run typecheck                   # tsc --noEmit
npm run lint                        # eslint (0 errors, ~53 warnings is the known baseline)
npm run build                       # next build
npm run release:check               # checks VERSION agrees everywhere
node scripts/email-previews.mjs     # renders email previews into .email-previews/
```

`.claude/launch.json` defines preview servers: `taskeni` (port 3100), `taskeni-web` (3101), `convex`, `design-reference` (4400) and `email-previews` (4410).

**Apple** (from `apple/`)

```bash
cd apple
xcodegen                                         # only after editing project.yml
xcodebuild -project Taskeni.xcodeproj -scheme Taskeni-macOS -configuration Debug -derivedDataPath build/DerivedData build
scripts/install-mac.sh                           # Release build into /Applications/Taskeni.app
xcodebuild -project Taskeni.xcodeproj -scheme Taskeni-iOS -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build/DerivedData build
(cd TaskeniKit && swift test)                    # Swift package tests (~82)
xcodebuild -project Taskeni.xcodeproj -scheme Taskeni-macOS -derivedDataPath build/DerivedData test
TEST_RUNNER_TASKENI_TOKEN=tk_… xcodebuild test -project Taskeni.xcodeproj -scheme Taskeni-iOS \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -derivedDataPath build/DerivedData   # UI tests vs local backend
```

- **Schemes:** `Taskeni-macOS` and `Taskeni-iOS`.
- **Bundle IDs:** `app.taskeni.mac`, `app.taskeni.mac.share`, `app.taskeni.ios`, `app.taskeni.ios.share` and `app.taskeni.ios.widgets`.
- **Groups:** App Group `group.app.taskeni`; Keychain group `$(AppIdentifierPrefix)app.taskeni.shared`.
- **Minimum OS:** macOS 26.0 and iOS 26.1.
- **Debug launch arguments:** `--demo-data`, `--server local`, `--token tk_…` and `--open /b/<board>`.

## 6. Release / deploy

**A push to `main` deploys production.**

- Vercel's git integration builds only `main` (`vercel.json` `ignoreCommand`).
- The build command is `npx convex deploy --cmd 'npm run build'`, so every push to `main` deploys **both** the Convex backend (`intent-heron-742`) and the web app.
- Push in batches.
- Backend-only changes can ship with `npx convex deploy`, using the deploy key from `vercel env pull`.

**Versioning** is described in CLAUDE.md and the README under "Versions and releases":

- One version for web, Mac and iOS, in the form `MAJOR.UPDATE.PATCH` (e.g. `1.2.06`). It lives in `VERSION`.
- **Only** `node scripts/release.mjs` changes the version:
  - `npm run release -- patch --title "…" --fixed "…"`
  - `npm run release -- update --title "…" --added "…"`
  - `major` needs `--confirm-major X.0.00`, and only when the user explicitly asks for it.
- `npm run release -- changes` lists the changes since the last release.
- The release script writes `src/site/content/changelog.ts`, `VERSION`, `package.json`, `package-lock.json` and `MARKETING_VERSION` in `apple/project.yml`.
- After committing, `npm run release -- tag` creates a local tag `vX.Y.ZZ`. Tags `v1.2.03`–`v1.2.06` exist locally, and it is unverified whether they were pushed.
- Apple build numbers are the commit count (`git rev-list --count HEAD`, currently 314), so release from a committed tree.
- Do not commit, tag, push or deploy a release without the user's go-ahead.

**Release sequence used for 1.2.06** (see `docs/audits/2026-11-16-ipad-iphone-ui.md`):

1. `npm test && npm run typecheck && npm run lint && npm run build && npm run release:check`.
2. `node scripts/release.mjs patch …`, commit, tag, push `main`. Vercel deploys the web app and the backend.
3. **Mac:**
   - `apple/scripts/release-mac.sh --skip-notarize` is a dry run.
   - `--notes notes.md` builds, signs with Developer ID, notarizes with `airly-notary` and staples.
   - `--notes notes.md --publish` also uploads the DMG, `mac/appcast.xml` and `mac/latest.json` to Vercel Blob with `BLOB_READ_WRITE_TOKEN` from `.env.local`, and it is live at once (no Vercel deploy needed).
4. **iOS:** `apple/scripts/testflight-ios.sh` archives, exports and validates. `--upload` uploads to TestFlight with API key `HS88CK5RQF`. **Ask the user before every upload.** App Store submission is done by the user, because the API key has the Developer role.

## 7. Secrets and accounts (locations only, never values)

| Secret | Where it lives | Moving to a new Mac |
| --- | --- | --- |
| Convex prod env: `APP_URL`, `RESEND_API_KEY`, `RESEND_INBOUND_KEY`, `RESEND_WEBHOOK_SECRET`, `EMAIL_FROM`, `INBOUND_EMAIL_DOMAIN`, `GEMINI_API_KEY`, `GEMINI_MODEL(_FAST)`, `VAPID_*`, `SLACK_*`, `POLAR_ACCESS_TOKEN`, `POLAR_WEBHOOK_SECRET`, `POLAR_PRODUCTS`, `POLAR_SERVER`, `APNS_KEY_ID`, `APNS_TEAM_ID`, `APNS_PRIVATE_KEY`, `AUTH_APPLE_*`, `AUTH_GOOGLE_*`, `JWT_PRIVATE_KEY`, `JWKS`, `SITE_URL` | Convex dashboard → deployment `intent-heron-742` → Environment Variables | Nothing to move; sign in to Convex. |
| Convex dev env | Local Convex deployment, set by `npm run env:sync` from `.env.local` | Re-run `env:sync` after `npx convex dev`. |
| `.env.local` (Blob token, Gemini, Polar, Slack, Convex URLs, `CONVEX_DEPLOYMENT`, `VERCEL_OIDC_TOKEN`) | Repo root, git-ignored | `vercel env pull .env.local`, then re-add the Slack and Gemini keys (`bash scripts/set-slack-keys.sh`, `bash scripts/set-gemini-key.sh`) or copy the file securely. |
| `CONVEX_DEPLOY_KEY` | Vercel project env (added by the Marketplace integration) | `vercel env pull`. |
| App Store Connect API key `HS88CK5RQF` | `~/.appstoreconnect/private_keys/AuthKey_HS88CK5RQF.p8` | Copy the file securely. Never read or print it. |
| Notary profile `airly-notary` | Login keychain | Recreate with `xcrun notarytool store-credentials airly-notary` (with API key HS88CK5RQF). |
| Developer ID / Apple Distribution certificates (team 7K32QQ2FX8) | Login keychain | Export and import a .p12, or let Xcode download them. Developer ID expires **2027-02-01**. |
| Sparkle EdDSA private key "taskeni" | Login keychain (`generate_keys --account taskeni`) | Export with `generate_keys --account taskeni -x <file>` and import on the new Mac. **Losing it means installed Mac apps can never update.** The public key is `SUPublicEDKey` in `apple/project.yml`. |
| APNs key `5PG87M528M` | `~/.appstoreconnect/apns/AuthKey_5PG87M528M.p8`; its contents are in Convex env `APNS_PRIVATE_KEY` | Server-side only; never in the app or the repo. |
| Apple Sign in key (`AUTH_APPLE_PRIVATE_KEY`) | Convex env | Nothing to move. |
| Resend, Slack, Polar, Gemini dashboards | Their web consoles | Sign in. |
| `scripts/dev-test-accounts.json` | Repo, git-ignored | Copy, or recreate local accounts. |

## 8. Rules and conventions

- Read `CLAUDE.md` and `AGENTS.md`.
- **Convex:** read `convex/_generated/ai/guidelines.md` before touching Convex code. Project skills are in `.claude/skills/convex-*`.
- **Next.js 16 differs from your training data.** Read `node_modules/next/dist/docs/` before writing Next code. `next dev` re-adds an agent-rules block to AGENTS.md; committing it keeps the tree clean.
- **Version changes only through `scripts/release.mjs`, and only when the user asks.** Never pick a major release yourself. Never commit, tag, push or deploy a release without a go-ahead.
- **Every write goes through `convex/lib/service.ts`.** Don't add a mutation that writes tables directly and bypasses permissions.
- **Don't edit `src/app-view/controller.jsx`.** Edit `scripts/port/controller.raw.js` or `scripts/controller-overrides/`, then run `scripts/port-controller.py`.
- **Don't edit `apple/Taskeni.xcodeproj` by hand.** Edit `apple/project.yml` and run `xcodegen`. The generated project is committed.
- Site copy follows `docs/site-brief.md` and `docs/marketing/brand-review.md`: plain and specific, no invented social proof. Prices come from `src/shared/plans.ts`.
- Global conventions (from the user's global CLAUDE.md): team `7K32QQ2FX8`, automatic signing, minimum OS 26, ask before any App Store Connect upload or submission.

## 9. Current state (as of 2026-11-20)

**Git**

- Branch `mac-menu-bar-revamp` is `main` (`5eb9f82`, 2026-11-16) plus:
  - HANDOFF.md commits: `origin/mac-menu-bar-revamp` is at `fa66792`, and the later ones are local;
  - **`1920fbc`, the marketing site revamp (2026-11-18 to 11-19), committed but not pushed and not on `main`.** It changes 41 files.
- Branch `ios-polish` (worktree `../taskeni-ios-polish`, **local only, never pushed**) is `2b5d560` plus the iPhone/iPad overhaul. In order:
  - bug fixes: `68482d1`, `5046f87`, `75a00c6`, `d01434f` (audit), `24f8cf0`;
  - Liquid Glass Phase 1, native navigation (`2fbcd13`);
  - Phase 2, system sheets, alerts and menus (`d5ef1e1`);
  - Phase 3, native controls, system lists and swipes, the task page as grouped sections (`2a24941`);
  - its own HANDOFF commits (head `7c7599e`).
  See §0 and that branch's HANDOFF.md.
- There are **no unpushed commits on `main`**, and production still runs 1.2.06's site.
- **What the revamp changes:**
  - Every site page uses a card layout: a grey frame, sections as cards 20px apart, a floating nav card and a black footer card with the call to action.
  - The home page's product pictures are coded HTML in the app's real styles (`src/site/landing/home/AppScreens.jsx`, `screens.css`; no screenshots): the hero board with an iPhone, a pinned tour that scrolls sideways, Keni AI docked in the app (`KeniCard.jsx`), requests with real Slack, GitHub, Claude and Cursor logos, and an iPad, iPhone and Mac line-up.
  - Pricing comes from `src/shared/plans.ts` with a yearly/monthly switch.
  - The sample people use `public/brand/people/{amara,dana,jun,marco,omar,priya}.jpg` (from the owner's in-house avatar set); `person-1…5.jpg` were deleted.
  - The demo sample workspace (`src/app-view/demo/snapshot.json`) gained labels and more tasks, and `/demo?at=<path>` opens one screen.
  - The copy spec is `docs/marketing/landing-copy-v3.md`. Checks before the commit: typecheck, lint (0 errors), 882 tests and `next build` all passed.
- Untracked and not meant for git: `.claude/homepage-full.jpg` and `.claude/phase{1,2,3}-screens/` (review screenshots; the iOS session's copies), and `.serena/`.
- **Local branches:**
  - `main`: tracks origin.
  - `mac-menu-bar-revamp`: the marketing site revamp (see above). Pushed up to the HANDOFF commits; `1920fbc` is local only.
  - `claude/trusting-thompson-436960` and `claude/zealous-mendel-033222`: pushed, both equal to `main`.
  - `powerup-features`: pushed. It was already squash-merged into `main` as `123d740`. It has 11 commits not on `main` by hash, but its content is in `main`.
- **Worktrees:** `.claude/worktrees/powerup-features`, which is clean, and `../taskeni-ios-polish` (branch `ios-polish`), where the iPhone and iPad overhaul happens. No stashes.
- **Tags** `v1.2.03`–`v1.2.06` are local; whether they are on the remote is unverified.

**What works.** Release 1.2.06 is live on the web (Vercel production), on the Mac (notarized DMG with the Sparkle feed) and on TestFlight (internal). The release checks passed: web tests 882 passed, typecheck and build passed, Swift package 82 tests, Mac tests 4.

**Half-done or unverified**

- The marketing site revamp is committed on `mac-menu-bar-revamp` (`1920fbc`) but not pushed, merged or deployed. The owner reviewed it section by section in the browser.
- **iPhone and iPad overhaul (started 2026-11-19).** The owner reports the native apps are buggy and unpolished:
  - the board is finicky;
  - there's no swipe-back in Settings;
  - the Settings top bar is cut off;
  - there's no animation;
  - type sizes and hierarchy are inconsistent.
  It was handed to the Claude session "Review and release app-quality fixes to TestFlight", which works in the worktree `../taskeni-ios-polish` (branch `ios-polish`).
  - First came a bug-fix pass: board drag, swipe-back, top bars, sheets, motion and type. The audit is on that branch in `docs/audits/`.
  - On 2026-11-20 the owner approved moving the iPhone and iPad apps to iOS 26's native chrome (Liquid Glass), following the Folevi iOS rebuild. The rule: system chrome, Taskeni content; glass only on navigation and controls, never on cards or rows; Taskeni's colours kept.
  - Owner's decisions: as native as possible, keeping our colours. San Francisco for UI and Geist for content. SF Symbols in system chrome and Lucide inside pages. System Lists for My tasks, Inbox, Search, Activities, Members and Settings, with Home cards and board columns staying custom. Taskeni ink as the tint, Keni yellow for AI.
  - Phases 1–3 are done (see the table in §0). **Phase 4 (type) waits for the owner's look at the Phase 3 screenshots.**
  - Known gaps (in `docs/IOS_NATIVE_GLASS.md`):
    - the bottom search field (search-role tab) didn't engage on the 27.2 simulator;
    - Inbox tabs and Quick add's header are still drawn;
    - Reduce Transparency, Reduce Motion and an Instruments pass are not run yet;
    - nothing from this branch is on TestFlight yet.
- iOS is not submitted to the App Store, and `APP_STORE_URL` is not set.
- Not verified on iPad: Split View, Slide Over and Stage Manager. Dark mode and VoiceOver are not verified either.
- Sparkle's in-app update from an installed copy was not run end to end.
- Sign in with Google is not fully set up.
- Email-to-task has no allow-list for outside domains.

**Recent activity** (newest first, 2026-11-15 → 2026-11-16)

- **1.2.06** (iPad/iPhone UI fixes):
  - keyboard avoidance on the iPad board, Quick Add and Settings;
  - sheets as centred cards on iPad;
  - Inbox card actions on one row;
  - large-text layouts;
  - Debug sample data no longer touches the real account;
  - new `IPadLayoutUITests`.
- **1.2.05:** account-scoped offline queue and caches, stale-reply guards on the Mac, ordered web saves.
- **1.2.04:** retry-safe task creates (a client key de-duplicates creates).
- Marketing site revamp: new home page, dark mode, the download page and a built-in features page. The site says iPhone/iPad are "coming soon".
- **1.2.03:** fixes from the app-quality review.
- Audit write-ups are in `docs/audits/2026-11-15-*.md` and `2026-11-16-ipad-iphone-ui.md`.

## 10. Next steps / open work

1. **Ship the marketing site revamp** when the owner says so: push `mac-menu-bar-revamp` and merge it into `main`. Pushing to `main` deploys the site and the Convex backend. Open follow-ups:
   - Set `APP_STORE_URL` in `src/site/ui.tsx`.
   - Add real customer quotes once they exist.
   - Replace the ChatGPT tile with a real logo if one is added to `BrandIcon.jsx`.
   - The `/features/[slug]` pages show a Next.js dev warning about reading URL data outside Suspense. It predates this work.
2. **iPhone and iPad overhaul** (see §0 and Current state), on branch `ios-polish`:
   1. Get the owner's look at the Phase 3 screenshots.
   2. Phase 4, type: system text styles with Dynamic Type for UI, Geist snapped to Apple's sizes for content.
   3. The accessibility and performance checks still open.
   4. Push the branch and merge it into `main` (this touches only `apple/`, but the merge still deploys whatever else is on `main`).
   5. A TestFlight build, only with the owner's yes.
   Follow `docs/IOS_NATIVE_GLASS.md` on that branch.
3. **Mac menu bar revamp.** Guess: the branch name `mac-menu-bar-revamp` suggests this was the next planned piece of work, but there are no commits or notes for it yet. Ask the user.
4. **iOS App Store.** External TestFlight is READY_FOR_BETA_SUBMISSION but not submitted, and so is the App Store release. The user does both; ask before any upload.
5. **Fill the verification gaps** from the 2026-11-16 audit: iPad multitasking windows, dark mode, VoiceOver, iPhone landscape, and an end-to-end Sparkle update.
6. **Mac App Store channel.** The global convention says every Mac app gets both a Mac App Store build (sandboxed, no Sparkle) and a direct download. Taskeni ships direct-download only. Confirm with the user whether a sandboxed MAS configuration is wanted.
7. **Bundle-ID convention gap.** Taskeni uses `app.taskeni.mac` and `app.taskeni.ios`, while the global convention is `app.<appname>.<AppName>` (e.g. `app.taskeni.Taskeni`). The root `app.taskeni`, App Group `group.app.taskeni` and team 7K32QQ2FX8 already conform. Renaming would reset settings, keychain items and privacy permissions, and on the App Store it would create a new app. Ask before changing; probably leave it as is.
8. **Roadmap items** still open in `docs/strategy.md` and the README's "Known limits": Google sign-in, a GitHub App instead of a repo webhook, and an email-to-task outside-domain allow-list.
9. **Housekeeping:** delete the merged `powerup-features` branch and worktree, and the stale `claude/*` branches, but only with the user's OK.

## 11. Gotchas

- **The repo lives on an external drive.** If `/Volumes/Corsair` isn't mounted, `~/Documents/GitHub/Airly Studio/taskeni` is a dead symlink.
- **Use `TMPDIR=/tmp` for `npx convex dev`.** The local backend runs Node actions (Web Push) through a Unix socket under `$TMPDIR`, and long macOS temp paths exceed the socket limit. Pushes then fail with a generic 500.
- **Every push to `main` deploys the backend too.** The Vercel build runs `convex deploy`, so a broken schema change reaches production. Pushes to other branches are ignored by Vercel.
- **Slack, GitHub webhooks and Resend inbound can't reach a local backend.** Test them on production or through a tunnel.
- **Without `apple/Config/Team.xcconfig`** (git-ignored), Apple builds silently fall back to ad-hoc signing with no push, App Group or widgets data. Recreate it on every new Mac.
- **Apple build numbers are the commit count.** Releasing from a dirty or uncommitted tree gives a wrong or duplicate build number. Sparkle orders updates by build number.
- **Read `MARKETING_VERSION` correctly.** Apple reads `1.2.06` as 1.2.6. That is fine, but never hand-edit `MARKETING_VERSION`; `release.mjs` keeps it in step.
- **Keychain prompts on Debug Mac builds.** Ad-hoc signatures change every build, so macOS may ask once per build. Sign with the team to stop it.
- **iPad keyboard UI tests** skip when a Mac's developer tools are connected, because iPadOS then treats the Mac as a hardware keyboard.
- **`.vercelignore` excludes** `apple`, `design-reference`, `.claude`, `.agents` and `.env*` from Vercel uploads.
- **`docs/strategy.md` is a snapshot from 2026-10-14.** Many of its P0/P1 items (Trello import, shortcuts, email, MCP, Slack, …) have since shipped, so check the code before trusting its "Missing" labels.
- **graphify:** `graphify-out/graph.json` was built on 2026-11-19 (code-only). Use `graphify query "…"` before grepping, and run `graphify update .` after code changes.

## 12. Change log

- 2026-11-20 — Owner: hand off on this Mac only; neither branch is to be pushed for now.
- 2026-11-20 — Handoff brought up to date for another Claude to take over: §0 table of the two branches; the iOS Liquid Glass Phases 1–3 on `ios-polish`, with Phase 4 waiting for the owner.
- 2026-11-20 — The native iOS 26 (Liquid Glass) plan approved and sent to the iOS session. Phases 1–3 were built and committed on `ios-polish` (`2fbcd13`, `d5ef1e1`, `2a24941`).

- 2026-11-19 — Marketing site revamp committed on `mac-menu-bar-revamp` as `1920fbc` (not pushed or deployed).
- 2026-11-19 — iPhone and iPad overhaul handed to the "Review and release app-quality fixes to TestFlight" session (worktree `../taskeni-ios-polish`, branch `ios-polish`).
- 2026-11-19 — Marketing site revamp continued (uncommitted): card layout on every page, coded app screens, new pricing, black footer with the call to action.
- 2026-11-19 — Handoff created.
- 2026-11-18 — Landing page v3 work started (uncommitted on this Mac).
- 2026-11-16 — 1.2.06 released: web, Mac (notarized DMG with Sparkle) and TestFlight build 313.
- 2026-11-15 — 1.2.03, 1.2.04 and 1.2.05 released. Marketing site revamp.
