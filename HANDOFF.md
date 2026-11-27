# Taskeni — handoff

> Read this first if you are a Claude (or any agent) picking this project up, on this Mac or another one. Then read CLAUDE.md / AGENTS.md. Keep this file current: after every change to the project, update "Current state", "Next steps" and "Change log", and commit it.

Last updated: 2026-11-25 · Written on: Faisal's MacBook Pro M5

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
- **Android app (phones, tablets, Chromebooks):** being built natively on branch `claude/android-native-app-17a807` (`android/`), started 2026-11-23; not released. See `docs/ANDROID_NATIVE.md`.
- **iPhone/iPad app:** on TestFlight (internal testing, build 313). It has **not** been submitted to the App Store, and the site says "coming soon" until `APP_STORE_URL` is set.
- Owner: Abu Mohammad Faisal (Airly Studio), Apple team `7K32QQ2FX8`.

## 2. Where it lives

- **GitHub:** https://github.com/faisalibnislam/taskeni (remote `origin`). Default branch `main`.
- **Current branch on this Mac:** `mac-menu-bar-revamp`: today's merged `main` (`0ce26a1`: the native iPhone/iPad, Mac and Android apps) plus the marketing site revamp (`1920fbc`), which is committed but **not on `main`**; the owner keeps the site revamp separate (2026-11-24). The native app branches are in worktrees under `.claude/worktrees/`.
- **Path on this Mac:** `/Volumes/Corsair/Github External/Airly Studio External/taskeni`, on the external Corsair drive. It is also reachable as `~/Documents/GitHub/Airly Studio/taskeni`, because `~/Documents/GitHub/Airly Studio` is a symlink to `/Volumes/Corsair/Github External/Airly Studio External`.
- **On a new Mac:** `git clone https://github.com/faisalibnislam/taskeni.git`. The Corsair drive is not needed.
- **Related:**
  - `design-reference/` (committed) holds the original Claude Design prototype (`Taskeni App Mock.dc.html`, `Taskeni Auth.dc.html`, `Taskeni Landing.dc.html`) and design-system files.
  - `docs/strategy.md` is the competitive analysis and roadmap. It was generated from a claude.ai artifact on 2026-10-14.
  - There are no shared packages outside this repo. The Swift package `apple/TaskeniKit` lives inside it.

## 3. Setting up on a new Mac

**Toolchain**

- **Node:** no `engines` field and no `.nvmrc`. This Mac runs Node v24.22.2; use Node 24. npm (`package-lock.json`).
- **Main packages:** Next.js 16.4.6, React 19.3, Convex ^1.46, Vitest 5, TypeScript 5, Tailwind v4.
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
- **Android:** `android/`: Kotlin, Jetpack Compose, Material 3 Expressive, Navigation 3, Hilt, Room 3, OkHttp + kotlinx.serialization, WorkManager. Same backend as iOS (REST + Convex HTTP calls), no server changes. Rules for screens: `android/README.md`.
- **Native apps:** `apple/` holds SwiftUI/AppKit/UIKit shells around the web app plus native screens. There are no third-party dependencies except Sparkle on the Mac.

**Key paths** (the README's "How it fits together" table has the full list)

| Path | What |
| --- | --- |
| `convex/schema.ts` | Data model. Workspace-scoped rows carry a client-generated `cid`. |
| `convex/app.ts` | Read side (`bootstrap`, `workspaceCore`, `workspaceTasks`, …). |
| `convex/lib/service.ts` | **The single write path.** Membership, visibility, roles, field whitelists, change events, Trash. Used by `sync.apply`, MCP, REST, Slack, GitHub, forms and email-to-task. |
| `convex/sync.ts`, `src/app-view/sync.js` | Client sync. The client diffs its local store into field-level ops, replays unconfirmed ops and supports Undo. |
| `src/app-view/controller.jsx` | The app's state machine. Originally generated by `scripts/port-controller.py`; it has been edited directly since, so the generator is stale (see Gotchas). |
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
| `apple/iOSApp/` | The iPhone/iPad app (rebuilt natively 2026-11, see `docs/IOS_REBUILD.md`): `Engine/` (AppState, Router, stores), `Design/` (palette, type, Lucide icons, motion; `Design/Shared` also in the extensions), `Components/`, `Shell/`, `Features/`. `apple/App/Resources` holds the fonts, colours and icon set. |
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

**Windows and Linux desktop app** (`desktop/`, Tauri 2; Rust via rustup, Node 24). Read `desktop/README.md`.

```bash
cd desktop && npm ci
(cd src-tauri && cargo test)        # unit tests, any OS
npx tauri dev                       # the shell against app.taskeni.app (runs on a Mac too, for development)
TASKENI_APP_URL=http://localhost:3100 npx tauri dev   # against a local web app
```

Windows installers can't be cross-built from the Mac (`ring` needs the Windows SDK): `.github/workflows/desktop-windows.yml` builds them on `windows-latest` on every push to `main` that touches `desktop/`, then installs the .exe on the runner and checks the bridge both ways, `taskeni://` links and single instance against a stand-in page (`desktop/tests/bridge/`).

**Linux** is built and tested on this Mac in the Lima VM `taskeni-linux` (Ubuntu 24.04 arm64 with Rosetta for x86_64; `desktop/scripts/vm-linux.sh` creates it, `brew install lima`). Packaging and the steps are in `desktop/packaging/linux/README.md`. `desktop/scripts/build-linux.sh [--fast] [--arch x86_64|aarch64]` builds the AppImage, .deb and .rpm in Ubuntu 22.04 containers (`--fast` = thin LTO, minutes instead of ~20; never for releases); `flatpak-linux.sh` and `snap-linux.sh` build the Flatpak (Flathub's own builder) and the Snap from the .deb; `smoke-linux.sh` installs each package on Ubuntu 22.04/24.04, Debian 12/13, Fedora, openSUSE Tumbleweed and Arch containers (plus Flatpak, Snap and Wayland/Weston in the VM) and checks, through `TASKENI_SMOKE_TEST=1`, that the bridge answers from the sign-in page; `screenshots-linux.sh` takes the store screenshots on app.taskeni.app/demo. `.github/workflows/desktop-linux.yml` builds x86_64 on `ubuntu-22.04` for every push touching `desktop/` and smoke-tests the .deb under Xvfb.

**Android** (from `android/`; JDK 17 at `/opt/homebrew/opt/openjdk@17`, Android SDK at `~/Library/Android/sdk`, unit tests run on JDK 27 via a Gradle toolchain because Robolectric needs Java 21+)

```bash
export JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home
echo "sdk.dir=$HOME/Library/Android/sdk" > local.properties   # once, git-ignored
./gradlew :app:assembleDebug            # debug APK
./gradlew :app:testDebugUnitTest        # unit + Robolectric Compose tests
./gradlew :app:recordRoborazziDebug     # JVM screenshots -> app/build/outputs/roborazzi/
./gradlew :app:assembleRelease          # R8-optimised (signed with the debug key; no release key exists yet)
scripts/demo-shot.sh <serial> <section> <out.png>   # demo mode on an emulator + screenshot
```

Emulators (Android 17, API 37): `Taskeni_Phone_API37`, `Taskeni_Tablet_API37`, `Taskeni_Desktop_API37`. Other projects' emulators may be running too: always pass `-s <serial>` / `ANDROID_SERIAL`.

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

**Windows (and the desktop updater):** `desktop/scripts/release-windows.sh` takes the installers CI built for a commit (default `origin/main`; `--run <id>` for a specific run), signs them for the Tauri updater on this Mac, writes `windows/latest.json` and the winget manifest (`desktop/packaging/windows/winget/manifests/…`), and `--publish` uploads `windows/b<build>/Taskeni-<version>-Setup.exe`, `Taskeni-<version>.msi` and `windows/latest.json` to the same Blob store as the Mac app. The installers are unsigned (no Windows certificate yet). Installed apps check `latest.json` a minute after launch and every 6 hours and install only when the person clicks "Restart to Update". winget submission is the owner's (`desktop/packaging/windows/winget/README.md`). The VERSION `1.3.07` becomes SemVer `1.3.7` in the installers and the updater (`desktop/scripts/version.mjs`).

**Linux:** `desktop/scripts/release-linux.sh` builds both arches signed with the Tauri updater key (in parallel; `--skip-build` reuses them), verifies every signature against the app's public key, smoke-tests the AppImage, .deb and .rpm on the distros above, writes `linux/latest.json` (at once the Tauri updater feed, keys `linux-<arch>-appimage|deb|rpm`, SemVer `version`, and the download page's pointer, `displayVersion`/`packages`), adds the AppStream `<release>` from the changelog, points the Flathub manifest at the new .deb, assembles `build/release/store/` (the Flathub folder and both .snap files), and with `--publish` uploads `linux/b<build>/…` and `linux/latest.json` to the Blob store (`--screenshots` also `linux/screenshots/`). Live at once on taskeni.app/download (Linux card) and for installed apps. Commit the manifest and AppStream changes it makes. Flathub and the Snap Store are the owner's to submit (steps in the packaging README).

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
| Android Play upload key `taskeni-upload` | `~/.android-keys/taskeni-upload.jks`; password in the login Keychain item `taskeni-upload` | Copy the .jks and the password securely and back both up. Losing them means a Play upload-key reset request. |
| Developer ID / Apple Distribution certificates (team 7K32QQ2FX8) | Login keychain | Export and import a .p12, or let Xcode download them. Developer ID expires **2027-02-01**. |
| Tauri updater key (Windows and Linux apps) | Private key `~/.tauri/taskeni-updater.key` (password-protected); its password in the login Keychain, service `taskeni-tauri-updater`, account `taskeni`. Public key in `desktop/src-tauri/tauri.conf.json` (`plugins.updater.pubkey`). Not in GitHub. | Copy the key file and the password securely and **back both up** (only on this Mac today). Losing them means installed Windows/Linux apps can never update. |
| Sparkle EdDSA private key "taskeni" | Login keychain (`generate_keys --account taskeni`) | Export with `generate_keys --account taskeni -x <file>` and import on the new Mac. **Losing it means installed Mac apps can never update.** The public key is `SUPublicEDKey` in `apple/project.yml`. |
| APNs key `5PG87M528M` | `~/.appstoreconnect/apns/AuthKey_5PG87M528M.p8`; its contents are in Convex env `APNS_PRIVATE_KEY` | Server-side only; never in the app or the repo. |
| Apple Sign in key (`AUTH_APPLE_PRIVATE_KEY`) | Convex env | Nothing to move. |
| `FCM_RELAY_SECRET` (Android push relay, shared secret, 64 hex chars; set 2026-11-24 on the owner's "Set the secret") | Vercel project env (Production only) and Convex prod env `intent-heron-742`, same value in both. Optional `FCM_RELAY_URL` in Convex (defaults to `https://app.taskeni.app/api/push/fcm`). | Nothing to move. To rotate: generate 48 random bytes, set both places, redeploy. |
| Google Cloud project `taskeni` (325676890594): workload identity pool `vercel`, service account `fcm-sender@taskeni.iam.gserviceaccount.com` | Google Cloud console. No key exists (the org forbids service-account keys); Vercel production proves itself with its OIDC token. | Sign in to Google Cloud. |
| Resend, Slack, Polar, Gemini dashboards | Their web consoles | Sign in. |
| `scripts/dev-test-accounts.json` | Repo, git-ignored | Copy, or recreate local accounts. |

## 8. Rules and conventions

- Read `CLAUDE.md` and `AGENTS.md`.
- **Convex:** read `convex/_generated/ai/guidelines.md` before touching Convex code. Project skills are in `.claude/skills/convex-*`.
- **Next.js 16 differs from your training data.** Read `node_modules/next/dist/docs/` before writing Next code. `next dev` re-adds an agent-rules block to AGENTS.md; committing it keeps the tree clean.
- **Version changes only through `scripts/release.mjs`, and only when the user asks.** Never pick a major release yourself. Never commit, tag, push or deploy a release without a go-ahead.
- **Every write goes through `convex/lib/service.ts`.** Don't add a mutation that writes tables directly and bypasses permissions.
- **Edit `src/app-view/controller.jsx` directly; don't run `scripts/port-controller.py`.** The generator is stale: run on 2026-11-25 it rewrote about 2,650 lines and dropped about 1,850 lines of later work (the overrides in `scripts/controller-overrides/` are older than the file).
- **Don't edit `apple/Taskeni.xcodeproj` by hand.** Edit `apple/project.yml` and run `xcodegen`. The generated project is committed.
- Site copy follows `docs/site-brief.md` and `docs/marketing/brand-review.md`: plain and specific, no invented social proof. Prices come from `src/shared/plans.ts`.
- Global conventions (from the user's global CLAUDE.md): team `7K32QQ2FX8`, automatic signing, minimum OS 26, ask before any App Store Connect upload or submission.

## 9. Current state (as of 2026-11-19)

**Performance pass, web + Convex (2026-11-25, branch `claude/fervent-hypatia-b427fe`).** Measured first, fixed the biggest costs, measured again (numbers in the change log and in the side-session notes file `perf-web-convex-baseline.md`):
- *Client saves:* the controller diffed the whole store both ways and deep-copied it on every save (each keystroke or drag): 87–102 ms on a 3,000-task workspace on an M5, several times that on a phone. Now only changed documents are compared (`changedDocs` → `diffChanged` → `refreshShadow` in `src/app-view/sync.js`): 5–6 ms. Server updates 62–100 ms → 24–29 ms (`reconcile` skips equal parts and keeps their objects). Equivalence is pinned by `src/app-view/syncIncremental.test.js` (600 random edit rounds produce exactly the old ops and order); timings: `PERF=1 npx vitest run src/app-view/sync.perf.test.js`.
- *Convex re-runs:* every app query reads the signed-in person's `users` document, and opening a task wrote `prefs.seen` into it; creating a task bumped `workspaces.taskSeq`, which `bootstrap` reads for every member (and bootstrap sends every member's avatar). For a 25-person team that was ~11 MB of query re-runs per task opened and 25 bootstrap re-runs (~8.7 MB) per task created (`PERF=1 npx vitest run convex/perf.test.ts`). Now preferences live in `userPrefs` (`convex/lib/prefs.ts`, served by `app.myPrefs`; `users.prefs` stays as the read fallback and is never cleared) and the key counter in `taskCounters` (`convex/lib/taskSeq.ts`; `workspaces.taskSeq` is the starting value). No migration needed. Pinned by the "write isolation" tests in `convex/platform.test.ts`.
- *Convex OCC (prod insights, 72 h):* `rest.authenticate` (111 conflicts) is now a query; "last used" is written by `rest.touchToken` after the response, at most once a minute. `apiRead`/`apiWrite` rate limits (229 conflicts) are sharded 4/2.
- *Web first load:* Settings, Team, Reports, Activities, Workload, automations and the Keni AI panel load in their own files (`src/app-view/features/lazyScreen.jsx`) and are fetched in idle time after boot (`preloadScreens`). Signed-out app route: 470 → 414 KB gzipped JS, script evaluation 347 → 287 ms (Lighthouse, 4× CPU, medians of 8, interleaved). Geist is self-hosted with `next/font` in the app and demo layouts (3 origins → 1, no render-blocking Google stylesheet). Landing page CLS 0.09 → 0.01 (hero buttons one per row on phones). LCP/FCP on localhost unchanged (already "good").
- Lint 0 errors / 53 warnings, typecheck, 958 tests, `next build` pass.

**Web ready for the shells (2026-11-24): on `main` as `80b09d5` and deployed (Vercel `dpl_DmwcBoTj4ve8YtpJnETu39PskfyX` READY, Convex prod deployed by its build), on the owner's "Push to main".** Branch `claude/web-everywhere-33966d`. Four commits on `084a80a`: `3ab1c27` the bridge (one contract for macOS/iOS/Android/Windows/Linux in `src/shared/nativeShell.ts`; `devices.link` takes all five platforms; push registrations carry `provider` apns|fcm, FCM stored but not sent), `5916f9c` responsive layout (size classes 600/1024 in `src/shared/layout.ts`, safe areas, touch targets, folds), `7b68ebe` offline read and edit (service worker v2, IndexedDB copy and outbox in `src/app-view/offline.js`, `sync.apply` `batchId` + `syncBatches` table), `eb68dea` download page "coming soon" cards for Windows, Linux and Android, `9905996` the Linux download card fed by Blob `linux/latest.json` (plus `/download/linux`; Flathub/Snap badges behind `LINUX_STORES_LIVE` in `src/site/linuxRelease.ts`), `/.well-known/apple-app-site-association` and `assetlinks.json` on both hosts (`src/site/appLinks.ts`; Android fingerprints still to add), and the shells' URL (`https://app.taskeni.app`) in `docs/CROSS_PLATFORM.md`. Then keyless FCM sending (`src/server/fcm.ts`, `src/app/api/push/fcm`, `convex/pushNode.ts`; needs `FCM_RELAY_SECRET` set in Vercel production and Convex prod before it sends; see §7). Then the Windows card and `/download/windows` (`?type=msi`) from Blob `windows/latest.json` (`src/site/windowsRelease.ts`; live feed: 1.3.07 build 653, unsigned, so the page explains SmartScreen). Lint, typecheck, 918 tests and `next build` pass. Checked live after the deploy: both `.well-known` files on both hosts (JSON), `/download/windows` → build 656, `/download/linux` → `/download` (no Linux release yet), `sw.js` v2, the FCM relay answers 401 without the secret. Android push is on: `FCM_RELAY_SECRET` set in Vercel production and Convex prod on 2026-11-24, production redeployed, and a relay call with a dummy token came back 200 with FCM rejecting only the token (so Vercel OIDC → Google STS → fcm-sender → FCM works). Then (branch `claude/site-apps`, on `main` as `6b80e8a` and live since 2026-11-24 on the owner's "Push to main"): every app is linked across the marketing site from one config, `src/site/apps.ts` (`APP_STORE_URL`, `PLAY_STORE_URL`: set them when the listings are public), with live state from the release feeds (`src/site/appStatus.ts`) and the visitor's platform first (`src/site/PlatformDownload.tsx`): landing hero, strip, apps section and FAQ, footer Apps column, download page header and cards (anchors `#mac #windows #linux #ios #android #web`), and an apps band on pricing and features. Same branch: Android App Links fingerprints in `assetlinks.json`, FCM data-only payload (`title`, `body`, `path`, `badge`). Screenshots: side-session notes `site-apps-screens-2026-11-24/`. Everything built and verified is in `docs/CROSS_PLATFORM.md` (the exact bridge contract, Layout › How it's built, Offline › How it's built). Screenshots at every size and of the offline run: the side-session notes folder, `web-layout-screens-2026-11-24/` and `web-offline-screens-2026-11-24/`.
**Windows and Linux desktop app (2026-11-24, Windows session):** Tauri 2 shell `desktop/` on `main` (`7e588f2`, `1f6a594`, `060b15f`), identifier `app.taskeni.Taskeni` (changed from `app.taskeni.desktop` before anyone installed it: Flathub/Wayland need it, and it's the owner's bundle-ID convention), binary `taskeni` (`Taskeni.exe` on Windows), loads https://app.taskeni.app. Shared core: bridge (`TaskeniNative`, `taskeni_message`, `taskeni-native` events), tray (Open, Quick Add, Stop Timer, Boards, updates, Quit), global quick add `Ctrl+Alt+Space`, Inbox notifications by polling the REST API with the device token, taskbar overlay badge, `taskeni://` links, single instance, window state, OAuth through the browser and `taskeni://auth-callback`, Tauri updater. Windows CI builds unsigned NSIS and MSI installers and smoke-tests them on `windows-latest` (install, bridge both ways on WebView2, deep links, single instance). Linux packaging and `src/platform/linux.rs` belong to the Linux session. **Published 2026-11-24: Taskeni for Windows 1.4.07, build 710** (from `333c794`, CI run 45410807229; unsigned NSIS `windows/b710/Taskeni-1.4.07-Setup.exe` and MSI, feed `windows/latest.json`, signatures verified, files match). taskeni.app/download lists Windows; `/download/windows` and `?type=msi` redirect to build 710. Upgrade checked in CI: the published 1.3.07 (build 656) upgraded with the feed's installer as the updater runs it keeps its settings and starts as 1.4.07 (`.github/workflows/desktop-windows-upgrade.yml`, run 45412966769); an older copy finds, downloads and verifies 1.4.7. Tested on Windows in CI (2026-11-24, run 45400814861) with the installed app: on the live app.taskeni.app (signed out, driven over WebView2's DevTools port) TaskeniNative with `features: ['oauth']`, the bridge from the production origin (other commands refused), Google/Apple buttons shown, "Continue with Google" handed to Edge via `/oauth/start` (that URL then reaches Google's and Apple's sign-in pages), the `taskeni://auth-callback` return, `taskeni://open` into the router, external links in the browser; against a stand-in page the bridge both ways, deep links, single instance, the `Ctrl+Alt+Space` shortcut, close to tray and back, the close-hint notification; and a 0.0.1 copy finds, downloads and verifies the published update. The app log is `%LOCALAPPDATA%\app.taskeni.Taskeni\logs\taskeni.log`. Not tested: anything signed in (the `link` message, Inbox notifications, `taskeni://task`; checked by reading the code only, since CI can't sign in to production), tray menu clicks, a notification click, the taskbar badge's look, and an update actually installing.
**Release 1.4.07 (Big Update, 2026-11-24), "Taskeni on every screen":** cut on the owner's "release all apps when ready". Web deployed with main. Each app publishes 1.4.07 from its own session: iOS shell to TestFlight (`apple/scripts/testflight-ios.sh --shell --upload`), Android shell to Play internal testing (manual upload of `android/shell/build/outputs/bundle/release/shell-release.aab`), Mac via `apple/scripts/release-mac.sh --publish`, Windows and Linux to `windows/latest.json` and `linux/latest.json`. Tag `v1.4.07` is local only. **Published 1.4.07:** web (deployed), Mac b710 (DMG + Sparkle), Windows b710 (`windows/latest.json`), Linux b734 (`linux/latest.json`: AppImage, .deb, .rpm; Flathub/Snap submissions prepared for the owner), Android APK b724 (`android/latest.json`, direct download with an in-app update check), iOS TestFlight b721 (with app links). TestFlight public link https://testflight.apple.com/join/v23K6mRe (group "Public beta") waits for Beta App Review of build 721; when approved, the web session cherry-picks `be4acf3` (TESTFLIGHT_URL) from `claude/download-live`. Android Play internal testing: the owner uploads `~/Downloads/Taskeni-1.4.07-710.aab` by hand. Firebase: project `taskeni` (on the existing Google Cloud project), keyless FCM via Vercel OIDC → workload identity pool `vercel` → `fcm-sender@taskeni.iam.gserviceaccount.com`; the Taskeni `google-services.json` is still missing, so Android push is off.

**Linux desktop app (2026-11-24, Linux session), branch `claude/linux-shell-bf8811`, merged into `main` by Taskeni Main (2026-11-24, `2000a72` and `584e898`)** (the session's own push to `main` had been blocked by its permission classifier; merge it: desktop/ and `.github/workflows/desktop-linux.yml` only, no web code). Adds `desktop/packaging/linux/` (AppStream, .desktop + Tauri template with the `taskeni://` handler, icons, Flathub manifest on GNOME 51, Snap core24/strict, store screenshots, Flathub PR text, Snap listing, owner steps in its README), `platform/linux.rs` (WebKitGTK workarounds for NVIDIA and GPU-less machines, AppImage link registration, portal notifications with click-through, the quick-add shortcut through the GlobalShortcuts portal on Wayland, updater off in Flatpak/Snap, tray picture readable from sandboxes, closing quits when there's no tray host, the `TASKENI_SMOKE_TEST` hook), small shared-core additions (Linux crates in Cargo.toml, `bundle.linux`, `platform::keep_running_on_close`), the Linux scripts and CI. **Published 2026-11-24: Taskeni for Linux 1.4.07, build 734** (from `95e1f40`): AppImage, .deb, .rpm for x86_64 and aarch64 in Blob `linux/b734/`, `linux/latest.json` (updater feed + download pointer), `linux/screenshots/`; taskeni.app/download/linux serves it. All six updater signatures verified. Smoke-tested (window, taskeni.app, sign-in page, bridge answers with `platform: linux`, `1.4.07`): AppImage on Ubuntu 22.04, Debian 13, Fedora, Arch (x86_64) and Ubuntu 22.04, Debian 13, Fedora (arm64); .deb on Ubuntu 22.04/24.04 and Debian 12/13 (both arches); .rpm on Fedora (both) and openSUSE Tumbleweed (x86_64); Flatpak x86_64 and arm64; the release Snap on arm64; Wayland (Weston). Not testable here: openSUSE arm64 (its WebKitGTK SIGILLs on Apple-silicon VMs), the amd64 Snap (snapd refuses foreign arches); not tested anywhere yet: tray, global shortcut, notification clicks, badge and a real self-update on a desktop. Store builds for the owner: the main checkout's `.claude/linux-store/1.4.07/` (untracked; the Flathub folder, lint clean, and `taskeni_1.4.07_amd64.snap`, `taskeni_1.4.07_arm64.snap`; both snaps checked to carry 1.4.07). Notes for the coordinating session: side-session notes `linux-shell.md`.

**iOS web-view shell (2026-11-24), branch `claude/ios-shell` (worktree `.claude/worktrees/ios-app-8c597f`), rebased on `origin/main` `80b09d5`, not pushed or merged.** Target `Taskeni-iOSShell` (sources `apple/iOS/Shell/`, UI tests `apple/iOS/ShellUITests/`, bundle id `app.taskeni.ios`, product `TaskeniShell`). Verified signed out against app.taskeni.app: UI tests pass on iPhone 17 Pro, iPad Pro 13 and iPhone Duo; app.taskeni.app links open the shell (Debug build with the uncommitted associated-domains entitlement). **Signed in end to end (2026-11-24, local backend):** `ShellSignedInUITests` (needs `TEST_RUNNER_TASKENI_EMAIL`/`_PASSWORD`/`_TASK_KEY`; account in the worktree's git-ignored `scripts/dev-test-accounts.json`, local Convex Auth keys set on the worktree's own local deployment on port 3210/3211 with the owner's OK) covers sign-in and relaunch, device link, push registration (apns sandbox row), widget snapshot, timer Live Activity (Dynamic Island) and the share hand-off, on iPhone, iPad and Duo. Fixes from it: widgets refresh at launch and no longer wait behind the notification prompt; `--server-local` honours the linked API base (TaskeniKit `Preferences.server`, Debug only); Live Activity errors logged (`app.taskeni.ios` subsystem). Design/perf pass: status bar follows the page's light/dark background, notices are title + message, widget refresh at most every 2 min on resume. Not verified: badge, real push delivery, Shortcuts runs. Code changes uncommitted until the final three-device run passes; then merge to main and tell Taskeni Main READY (Main uploads after its version release). Gotcha: `npx convex dev` in a worktree writes `.env.local`; never symlink it to the main checkout's (it was restored once).

**Strategy change (2026-11-24): one web codebase, thin web-view shells on every platform.** Plan and the owner's decisions: `docs/CROSS_PLATFORM.md`. The web-view Mac app (1.3.07 build 648) stays. Native iOS (TestFlight 1.3.06 build 644) and native Android keep shipping until their shells reach parity. Code graph of main: `.claude/worktrees/graph-main/graphify-out/graph.json`.

**Latest release (2026-11-24): 1.3.06, build 644**, on the owner's "Release it" in the Mac session.
- `main` = `origin/main` = `4d7642d` ("1.3.06"); tag `v1.3.06` is local only.
- Web: production deploy `dpl_3jKC8fejZPJkGKqeXVgz1iRRvthb` is Ready, and the changelog shows 1.3.06.
- Mac: `mac/b644/Taskeni-1.3.06.dmg`, notarized and stapled. The appcast and `/download/mac` serve build 644.
- iOS: 1.3.06 build 644 uploaded to TestFlight (delivery `bdcfb3e2-1f63-4dbd-8149-6914a4f6cf48`).
- Android: the Play bundle is to be rebuilt as 1.3.06 by the Android session. Google requires the owner to make the first Play upload by hand.
- Taskeni Main had shipped 1.2.06 build 643 minutes earlier; 644 replaces it.
- Notes: the side-session notes folder `release-1.3.06.md`.
- Everything below this release note is the 2026-11-19 snapshot.

**Git**

- Branch `mac-menu-bar-revamp`, which is the same commit as `main` and `origin/main` (`5eb9f82`, 2026-11-16). There are **no unpushed commits on `main`**.
- **37 uncommitted changes, all a marketing home page revamp ("landing copy v3", 2026-11-18). They exist only on this Mac:**
  - 26 modified files under `src/site/**`, `src/app/(site)/**` and `src/app-view/demo/` (home page, nav, footer, pricing, download, help, CSS).
  - 5 **staged** deletions of `public/brand/people/person-1…5.jpg`, replaced by untracked `public/brand/people/{amara,dana,jun,marco,omar,priya}.jpg`.
  - Untracked: `src/site/landing/home/AppScreens.jsx`, `KeniCard.jsx`, `screens.css`, `docs/marketing/landing-copy-v3.md` (the copy spec) and `.claude/homepage-full.jpg` (a screenshot).
  - About 941 insertions and 807 deletions.
- **Local branches:**
  - `main`: tracks origin.
  - `mac-menu-bar-revamp`: local only, no unique commits.
  - `claude/trusting-thompson-436960` and `claude/zealous-mendel-033222`: pushed, both equal to `main`.
  - `powerup-features`: pushed. It was already squash-merged into `main` as `123d740`. It has 11 commits not on `main` by hash, but its content is in `main`.
- **Worktree:** `.claude/worktrees/powerup-features`, which is clean. No stashes.
- **Tags** `v1.2.03`–`v1.2.06` are local; whether they are on the remote is unverified.

**What works.** Release 1.2.06 is live on the web (Vercel production), on the Mac (notarized DMG with the Sparkle feed) and on TestFlight (internal). The release checks passed: web tests 882 passed, typecheck and build passed, Swift package 82 tests, Mac tests 4.

**Half-done or unverified**

- The landing page v3 revamp is uncommitted and not reviewed.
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

0000000. **Performance follow-ups (from the 2026-11-25 pass).** (1) Every `touch()` re-renders the whole app from the controller (`setState rev`); memoized screens keyed on the objects `reconcile` now keeps would cut typing/drag render time. (2) `workspaceComments` reads up to 20,000 comment rows on every comment anywhere in the workspace; bound it to hot tasks (an index by task settledness, or per-board subscriptions). (3) `workspaceTasks` returns every hot task with fresh signed URLs on any task change; per-board subscriptions or a split of attachment URLs would shrink re-sends. (4) `smartSearch.processQueue` runs every 2 minutes even with nothing queued (~1,400 calls/day); schedule it from `markDirty` instead. (5) After a week on prod, check `npx convex insights --deployment intent-heron-742` again: the `rateLimits` and `apiTokens` OCC warnings should be gone.
000000. **Web for the shells: landed on `main` (`80b09d5`, 2026-11-24).** Left: the first real Android push on a device (needs the Android shell to register an FCM token); set `APP_STORE_URL`/`PLAY_STORE_URL` in `src/site/apps.ts` when the store listings are public; set `FCM_RELAY_SECRET` (owner's OK) to turn on Android push; a signed-in offline round trip on a real deployment (edit offline, reconnect, check the edit lands once); the local test could only use a placeholder session because setting auth keys on a throwaway local Convex deployment was refused by the permission classifier. Shells: implement the contract in `docs/CROSS_PLATFORM.md` › The bridge (send `platform`, the `fold` event on iPhone Duo/Android foldables, `features: ['oauth','oauthRedirect']` on Android). Known edges: switching to a workspace never opened on this device while offline keeps the old one on screen; a sign-out with unsent edits asks before discarding them.
000000. **Windows desktop app (`desktop/`), after the first publish.** Each release: `desktop/scripts/release-windows.sh --run <green run of the release commit> --publish`, then run "Desktop (Windows) upgrade check" (`gh workflow run desktop-windows-upgrade.yml` with `from_url` = the previous installer). Owner: try the installer from taskeni.app/download (or the Blob URL in `windows/latest.json`) on a real Windows PC: sign in, tray, `Ctrl+Alt+Space`, a notification and its click, the badge, sign-in with Google/Apple once the site offers it, and an update (needs a second release). Owner: submit the winget manifest (`desktop/packaging/windows/winget/README.md`) and back up the updater key (section 7). Web session: the Windows entry on the download page (reads `windows/latest.json`: `displayVersion`, `exe`, `msi`), the Tauri transport in `postNative()` and `windows`/`linux` in `devices.link`. Later: a Windows code-signing certificate (SmartScreen), an ARM64 build.
000000. **Linux desktop app.** Merge `claude/linux-shell-bf8811` into `main`. Owner: try the AppImage or .deb from taskeni.app/download on a real Linux desktop (GNOME and KDE: tray, `Ctrl+Alt+Space` (GNOME asks to allow it), a notification and its click, the badge, sign-in, and an update with the next release); submit to Flathub and the Snap Store with `desktop/packaging/linux/README.md` "Submitting to the stores" (Flathub PR text: `desktop/packaging/linux/flatpak/flathub-pr.md`; Snap listing and the dbus auto-connect request: `desktop/packaging/linux/snap/listing.md`), then send the web session the Flathub verification token for `public/.well-known/org.flathub.VerifiedApps.txt` and flip `LINUX_STORES_LIVE` in `src/site/linuxRelease.ts`. Web session: show `displayVersion` (not the SemVer `version`) from `linux/latest.json` on the download card. Each release: `desktop/scripts/release-linux.sh --publish` after `scripts/release.mjs`, then commit the AppStream and Flathub-manifest changes and hand the owner the new .snap files. Later: an apt/dnf repository, a Wayland-native tray fallback for GNOME without AppIndicator.

00000. **Cross-platform shells (2026-11-24), per `docs/CROSS_PLATFORM.md`.** Order: the web app first (responsive for phone, tablet, Duo and foldables; offline read and edit; the bridge generalized to `ios`/`android`/`windows`/`linux` in `NativeBridge.jsx` and `convex/devices.ts`), then in parallel: the iOS/iPadOS Swift WKWebView shell (widgets, Live Activity, push, share, Shortcuts/Siri), the Android Kotlin WebView shell (FCM push, Glance widgets, share target, shortcuts), and the Tauri Windows/Linux app (Windows unsigned; Linux AppImage, Flatpak, .deb/.rpm, Snap; Tauri updater). Owner's rules: web ships to main when tests pass; shells go to test channels (TestFlight, Play internal, the download page) automatically; store submissions, Firebase and store accounts wait for the owner. The native-rebuild items below are superseded by this plan except where they keep the current apps working.

0000. **iOS web-view shell (`Taskeni-iOSShell`, merged to main 2026-11-24 from `claude/ios-shell`).** Tested on iPhone, iPad and Duo simulators, signed out (app.taskeni.app) and signed in (local backend; `ShellSignedInUITests`). **On TestFlight: 1.4.07 build 721** (from `21688dd`, delivery `1ad20b64-aedf-404a-8db7-dd0d35232d5e`, 2026-11-24), with app links (`applinks:` and `webcredentials:app.taskeni.app`); it follows build 710 (delivery `8fd64777-…`, no app links). Both replace the native app for testers. Later uploads: `apple/scripts/testflight-ios.sh --shell --upload` (owner: tested shell builds go to TestFlight automatically). The `--shell` export signs manually with "Taskeni iOS App Store", "Taskeni iOS Share App Store" and "Taskeni iOS Widgets App Store" (expire 2027-10-22; downloaded with the owner's OK and installed in `~/Library/Developer/Xcode/UserData/Provisioning Profiles`). On a new Mac, download them from the portal or the export fails. Not verified: app icon badge, real push delivery, Shortcuts runs, widgets placed on a Home Screen. Web follow-up sent to the web session: on the Duo, its date-picker popover reaches under the side status column.

0000. **Android web-view shell (`android/shell`, merged to main 2026-11-24 from `claude/android-shell`, worktree `.claude/worktrees/android-native-app-17a807`).** Per `docs/CROSS_PLATFORM.md`: a new Gradle module `android/shell` (Kotlin, Android System WebView, applicationId `app.taskeni.android`, same upload key) around app.taskeni.app. Built and tested on emulators: the bridge (`TaskeniNative` with `platform: 'android'`, the `taskeniAndroid` web message listener, `taskeni-native` events), sign-in through a Custom Tab with the `taskeni://auth-callback` return, App Links, edge to edge with safe-area detection, back through web history, rotation without reloads, files and downloads, Glance Today and Timer widgets, share target, static and board shortcuts, timer and unread notifications, FCM scaffolding (off until `android/shell/google-services.json` exists). 26 unit tests; end-to-end checks with `android/shell/e2e/` (a stand-in web app). Signed release built (`:shell:bundleRelease`, 5.7 MB AAB, 1.3.07 build 655 on the branch; it depends on Fragment 1.9.1 because Firebase pulls an old one and release lint fails otherwise). Tested signed in against app.taskeni.app on 2026-11-24 (link, widgets, share, shortcuts, quick add, timer notification and Stop, Back, rotation; tablet and foldable sizes); two bugs fixed (WRAP_CONTENT collapsed the page; Back now closes dialogs first). Not covered: a real hinge, full Google sign-in in Chrome, push (no google-services.json yet). Merged into `main` on the owner's OK (2026-11-24, `39eab21`). Play internal testing waits for the release version (Taskeni Main session cuts it). Push turns on once `android/shell/google-services.json` (from the Firebase project the relay uses) is in place; the server side is live. How to build, test, set up Firebase and the assetlinks file: `android/shell/README.md`. Waits on the web session: `nativeShell()`/`postNative()` and `devices.link` accepting `android` (until then the real web app runs in the shell as a plain site), `/.well-known/assetlinks.json`, FCM sending. Waits on the owner: the Firebase project. The native `:app` stays until the owner confirms the shell replaces it. Emulator note: with several emulators from other sessions running, cold starts can hit ANRs from load; the shell starts WebView off the main thread to reduce this.

0000. **Native Android app (branch `claude/android-native-app-17a807`, worktree `.claude/worktrees/android-native-app-17a807`), started 2026-11-23.** Research, plan and the owner's 16 decisions are in `docs/ANDROID_NATIVE.md` (app id `app.taskeni.android`, min Android 12, M3 Expressive with Taskeni colours, rail + two panes on big screens, browser Google/Apple sign-in, FCM with a small server change later, Play internal testing first on the owner's personal Play account). Built and committed: the foundation (Gradle, data layer, Room 3 cache and offline queue, session, demo world, design system, adaptive shell, benchmark module), with 14 core unit tests and 41 parser tests passing. Merged: Home and My tasks, Inbox and Search, sign-in and Settings, the task page and Quick add (274 unit/Robolectric tests green on the merged branch). All phase-1 screens are merged, polished with the Android skills, and their dialogs, sheets and type follow the cross-platform scale (484 tests green). Polished with the Android skills (adaptive, edge-to-edge, Navigation 3/predictive back, Compose performance, R8, ANR, intent and permission security): 412 JVM tests green, release APK 6.2 MB. What's built, verified and how it behaves per platform: `docs/ANDROID_NATIVE.md` §9. In progress: the second Android 17 emulator screenshot tour (after the fixes), then the owner's review. Gotcha: run `scripts/tour.sh` with one emulator at a time when memory is short; `connectedDebugAndroidTest` runs the on-device tests. **On Play internal testing since 2026-11-24:** Taskeni (`app.taskeni.android`) exists in the owner's Play Console, Play App Signing is on, and release `1.3.06 (644)` (built from `main` 4d7642d, signed with the upload key) is available to the internal testers list (the owner's Google account). Opt-in link and the remaining store listing and content forms are in `docs/ANDROID_NATIVE.md` §10. A new upload needs a newer commit (versionCode = commit count). Next phases: Table/Timeline, board settings, Keni, Team, Reports, widgets, FCM push (server change, ask first), store listing and content forms (owner). The Android branch is merged into `main`. Gaps: push is APNs/Web Push only (FCM needs server work, owner approved the plan; ask before pushing it) and `devices:link` accepts only `ios`/`macos` (Android sends `ios` until then).

0000. **Native Mac app redesign (branch `claude/mac-native-redesign-0d11dc`, worktree `.claude/worktrees/mac-native-redesign-0d11dc`), in progress, not pushed.** Plan, the owner's 16 decisions (2026-11-23) and the inventory: `docs/MAC_NATIVE.md`, `docs/mac-native/`. The iOS engine and design system moved to `apple/Common` (shared by both apps; iOS builds). The branch contains `origin/main` up to `e560846` (the iOS design review and the owner's 2026-11-24 decisions); `apple/Common/Engine` and `Design` may be edited again. The Mac shell is built (windows and tabs, sidebar, inspector, toolbar, commands, Dock menu, links, Sparkle, hotkey); the screens are being built in parallel worktrees per `docs/mac-native/BUILD_GUIDE.md`, then merged here. The owner asked for one delivery at the end with the full screenshot set. Don't push or release without the owner. Also done on the branch: windows and tabs reopen after Quit (`WindowRestoration`; hidden at login), and the scripts `apple/scripts/mac-build.sh`, `mac-screenshot.sh` (PID-scoped, never touches an installed Taskeni) and `mac-screenshot-tour.sh`. Seven area branches were built in parallel; the Task panel and page (`TaskEngine` on the web's Convex queries, full task menu, keyboard) and Board settings (System Settings–style pages, `--boardsettings-page <page>`) are merged (2026-11-23), then Home, My Tasks, Search, the ⌘K palette and quick add, then Boards and the five board views (Board menu in the menu bar, ⌘1–5; Print Board in File › Print). then the Mail-style Inbox, the Keni panel and the workspace pages (Team, 1:1, Reports, Activity, Analytics, Timesheet, Workload). All seven areas are merged (2026-11-24), including sign-in, the Settings window, Workspace Settings, the menu bar panel and the quick-add bar (adds invitations to `TaskeniKit` `NativeAuth.swift`; iOS builds, TaskeniKit 82 tests pass). The old web-view Mac app (`apple/macOS/Taskeni/MainWindow`, `MenuBar`, `AppModel`, …) is deleted; `macOS/Taskeni` keeps the Info.plist, entitlements and resources. HIG audit fixed (Task menu, one key per command, Copy Link ⌥⌘C, priority not by colour alone, 22pt icon buttons via `.buttonStyle(.icon)`, Title Case empty states, sheets instead of text-field alerts, inline errors). Start Page and List Density from Settings apply in the main window; `--signed-out` shows the welcome screen. Screenshots: `apple/scripts/mac-screenshot-tour.sh <dir>` (light and dark; no large-text pass, macOS has no Dynamic Type). Full Mac suite 2026-11-24: 264/266; both failures (Inbox filters, Settings appearance) are another project's "Folevi Dev quit unexpectedly" dialog covering the window, not app bugs. Gotcha: the Debug build shares `app.taskeni.mac` defaults with the installed Taskeni, so UI tests write its prefs; `--demo-data` no longer saves the appearance choice or asks for notification permission, but other view prefs (`homeDueView`, `myTasksSort`, `nativeWindowState`, …) still land in that domain. The installed app's `appearance` was `dark` after the 2026-11-24 runs; the owner may need to set it back in Settings › Appearance. Left: the owner reviews the screenshots and the app, decides on large text (app text size) and on merging/pushing; then unifying duplicate copies (Board vs Board settings vs Task models, two CSV ports) into `apple/Common`. Menu bar: Go, then Board, Inbox, Workspace menus (always shown, disabled where they don't apply); Keni chat items in File. Open items for the audit: an endless-recursion crash in SwiftUI's `AccessibilityNode.accessibilityLabel` seen by the Inbox/Keni UI tests when the whole tree is read after Keni answers (a button-styled Toggle caused the same in Workspace); the shared `.prominent` style nearly vanishes when disabled in an inactive window; duplicate model types across areas (`BoardField` vs `BoardViewField`, `RecurrenceRule` vs `BoardRecurrenceRule`, two CSV ports) to unify; Timesheet and Workload untested against a live server. The View menu carries page commands (`Shell/SectionCommands.swift`: My Tasks sort and filters, Home's Cards/List); the Board menu is `Features/Board/BoardCommands.swift`. Mac tests pass after those merges (29 unit, 21 UI). The owner asked (2026-11-23) for four design skills on iOS and the Mac: apple-design (HIG), axiom:axiom-design, liquid-glass and liquid-glass-motion. They're in the build guide, the builders apply them, and the merged Mac UI gets an audit against them before delivery. Best-native pass (2026-11-24, owner: "the best native Mac app possible"): five reviews and a polish review in `docs/mac-native/reviews/`, four area builders merged, results in `docs/MAC_NATIVE.md` › "Best native Mac pass". Check by hand: the menu bar panel on macOS 27 (`usesExpandedInterfaceSession` is off), restoration with real saved state, attachment drag-out, Handoff to iPhone (iOS must declare `app.taskeni.task.view` and `app.taskeni.page.view`). Modals and type pass done (2026-11-24, `docs/MAC_NATIVE.md` › "Modals and type"); Release builds compile again (check with `xcodebuild -scheme Taskeni-macOS -configuration Release` before any DMG). Handoff is received on the Mac too. Deferred (shared code, agree with the iOS session): Spotlight `IndexedEntity` and `supportedModes` intents, Mac widgets/controls, animated `BoardStore.load`. Open question for the owner (in `docs/MAC_NATIVE.md`): macOS has no Dynamic Type, so `--type-size xxxLarge` changes nothing; large text on the Mac would need an app text size (View › Bigger/Smaller). The owner's design decisions of 2026-11-24 (from the iOS review) are applied to the Mac where they need no shared code (`1e69c43`: olive switches via `TaskeniSwitchStyle`, coloured tiles in Board Settings, toasts under the toolbar, no painted sheet backgrounds, Mark as Done / Remove Due Date names, separated chart segments); see `docs/MAC_NATIVE.md` › "Owner's design decisions of 2026-11-24". **Next, after the iOS session pushes its shared changes to `main`:** merge `origin/main`, then use `PriorityLook.icon` in `PriorityFlag`, `filled:` icons with `.isSelected` for star/bookmark/reminder, register toast Undo on the window's UndoManager (`ToastMessage.undoName`), and switch the throughput chart to `Palette.series`. Don't change `AccountStore` appearance logic (per-device appearance belongs to the iOS session).

000. **Build 391 (crash fixes) is on TestFlight, 2026-11-22. Owner to test it.** Build 408 (2026-11-24) adds the design review and the owner's decisions and is the one to test. The owner picked this rebuild. Run `StressUITests` on iPhone and iPad, fix what it and the crash reviews find, then a new TestFlight build with the owner's OK; merge into `main` only after the owner tests it.

00. **Native rebuild of the iPhone/iPad UI (branch `claude/ios-rebuild-5e4c0f`, worktree `.claude/worktrees/ios-rebuild-5e4c0f`), done and committed locally, not pushed or merged.** Read `docs/IOS_REBUILD.md` (owner's decisions, design system, navigation map, parity notes, what was verified). Next: the owner reviews the screenshot set and the app (TestFlight only with the owner's go-ahead), (build 385 is on TestFlight), then decides on merging into `main` (a push to `main` deploys the web too, though this branch changes no web or Convex code).

0. **iPhone/iPad overhaul (branch `ios-polish`, worktree `../taskeni-ios-polish`).** First pass done; everything on the branch was pushed and merged into `main` on 2026-11-21 (`31baa2f`, deployed to production). Read `docs/audits/2026-11-19-ios-overhaul.md` for what was fixed and the "Still open" list (board settings as a push, one token per text role, spacing and colour tokens, 44pt hit targets, segmented/tab crossfades, launch-time first tap, optimistic card identity). Simulators (fresh, one at a time): iPhone 17 and iPad Air 11" suites pass on `24f8cf0`. Not yet run on the owner's iPad. 
   - **Liquid Glass / native chrome (approved 2026-11-20), plan and status in `docs/IOS_NATIVE_GLASS.md`.** Phase 1 (system `TabView` shell in `App/Shell/AppShell.swift`, system navigation bars and toolbars, Settings pushed as a native form, Keni as an inspector) is committed on `ios-polish` (`2fbcd13`, not pushed). Suites green on fresh simulators: iPhone 17 12 unit + 10 UI; iPad Air 11" 12 unit + 16 UI (keyboard tests skip on this Mac). Screenshots were sent; the owner said "Start Phase 2". **Phase 2 (system sheets, alerts, menus and context menus) is committed** (see the doc's "Phase 2 as built"; suites green on both simulators). The owner said "Start Phase 3". **Phase 3 (native controls, system Lists, native swipes, task page as grouped sections) is committed**; see the doc's "Phase 3 as built". The owner said "Start iOS Phase 4". **Phase 4 (type: San Francisco text styles for UI, Geist for content, one scale at Apple's sizes on both devices) is committed**; see the doc's "Phase 4 as built". Suites green on both simulators. Screenshots taken on 2026-11-21 after a Mac restart (the simulator runtime had stopped loading) and sent; 23 of them are in the main checkout's `.claude/phase4-screens/`. The owner then asked for the bottom tab bar on iPad too (done, committed) and for corner radii to match the web on every platform (done, committed). Then an end-to-end pass (SwiftUI expert, HIG, interface polish, memory, energy and Swift performance) was done on 2026-11-21 and committed: `docs/audits/2026-11-21-end-to-end.md` lists every change, what was kept and why, and what's left. The leftovers were then handled the same day (its "Leftovers, second pass" section; Inbox paging adds a server change that deploys with the next push to main). Then a Liquid Glass motion pass on branch `claude/glass-motion-dc0419` (merged into `ios-polish` as `703ddb8` and `cba92a7`; both simulator suites green): one shared motion token set for iPhone, iPad and Mac (`apple/Shared/TKMotion.swift`), Quick add and Keni AI growing out of their toolbar buttons, velocity-aware swipe rows, spring-driven selection thumbs (and a sliding thumb in the Mac panel), Reduce Motion substitutes instead of cuts; `docs/audits/2026-11-21-glass-motion.md` lists every finding, fix and what was kept. Then an end-to-end iOS performance pass (`f9f5a54`, `docs/audits/2026-11-21-performance.md`) and a fix for the flaky Quick add UI test (`31baa2f`). On the owner's go-ahead, `ios-polish` was pushed and fast-forwarded into `main` on 2026-11-21; Vercel deployed the web app and the Convex backend (Inbox paging endpoint included). It was then uploaded to TestFlight as 1.2.06 build 347 (validated, delivery `d7421d03-13dc-415b-8eb0-ca6ee39e7874`); then the Mac DMG 1.2.06 build 348 (Developer ID, notarized and stapled) was published to Vercel Blob, with the Sparkle appcast and latest.json, live on taskeni.app/download. On 2026-11-23 the owner asked to fix the server leftovers from the performance pass: done and committed on `ios-polish` as `e978e59`, **not pushed** (pushing it to `main` deploys the web app and Convex, including a new `notifications.by_user_and_read` index; ask first). Inbox pages read from the index down instead of the newest 600 rows, the unread count reads only unread rows, Mark all read returns the ids it changed so Undo restores rows the app hadn't loaded, and the Mac fetches one page of 40. Details: `docs/audits/2026-11-21-performance.md` › "Server leftovers". The iOS/Mac app changes reach users with the next TestFlight and Mac builds. The owner's answers for "as native as possible, keeping our colours" (iPhone/iPad only, SF for UI with Geist for content, Lucide kept in content, native Lists, system button styles tinted ink, ink accent, task page as grouped sections, screenshots after each phase) are in the doc's "Owner's decisions" table.

1. **Ship the marketing site revamp** when the owner says so. It is on local branch `claude/revamp-merge` (`7ec787a`, to be fast-forwarded into `mac-menu-bar-revamp`), which merges `main` 1.4.07 (`e21de6e`) into it on 2026-11-25: the revamp's design with the live app data from `src/site/apps.ts` (platform-aware download buttons, apps marked Soon until out, live Mac/Windows/Linux/Android cards on /download). Shipping means pushing the branch and merging it into `main`, which deploys the site and the Convex backend. The revamp includes:
   - a card layout on every site page and a black footer with the call to action;
   - coded, animated app screens on the home page (`src/site/landing/home/`), with a pinned sideways tour, Keni AI docked in the app, real service logos and real avatar photos;
   - the iPad, iPhone and Mac line-up, and the pricing section.
   Before shipping, re-check the site in the browser, because `main` changed the web's corner radii on 2026-11-21. Then set `APP_STORE_URL` in `src/site/ui.tsx` and add real customer quotes once they exist.
2. **Mac menu bar revamp.** Guess: the branch name `mac-menu-bar-revamp` suggests this was the next planned piece of work, but there are no commits or notes for it yet. Ask the user.
3. **iOS App Store.** External TestFlight is READY_FOR_BETA_SUBMISSION but not submitted, and so is the App Store release. The user does both; ask before any upload.
4. **Fill the verification gaps** from the 2026-11-16 audit: iPad multitasking windows, dark mode, VoiceOver, iPhone landscape, and an end-to-end Sparkle update.
5. **Mac App Store channel.** The global convention says every Mac app gets both a Mac App Store build (sandboxed, no Sparkle) and a direct download. Taskeni ships direct-download only. Confirm with the user whether a sandboxed MAS configuration is wanted.
6. **Bundle-ID convention gap.** Taskeni uses `app.taskeni.mac` and `app.taskeni.ios`, while the global convention is `app.<appname>.<AppName>` (e.g. `app.taskeni.Taskeni`). The root `app.taskeni`, App Group `group.app.taskeni` and team 7K32QQ2FX8 already conform. Renaming would reset settings, keychain items and privacy permissions, and on the App Store it would create a new app. Ask before changing; probably leave it as is.
7. **Roadmap items** still open in `docs/strategy.md` and the README's "Known limits": Google sign-in, a GitHub App instead of a repo webhook, and an email-to-task outside-domain allow-list.
8. **Housekeeping:** delete the merged `powerup-features` branch and worktree, and the stale `claude/*` branches, but only with the user's OK.

## 11. Gotchas

- **`scripts/port-controller.py` is stale.** Running it rewrites `src/app-view/controller.jsx` and drops ~1,850 lines of later work. Edit the controller directly.
- **iOS rebuild:** `.borderedProminent`/`.glassProminent` draw a white label that vanishes on the near-white dark-mode tint; use `.buttonStyle(.prominent)`/`.prominentGlass` (Components/Surfaces.swift). The app applies its own appearance (Settings › Appearance), so the `-AppleInterfaceStyle` launch argument doesn't switch it; use `xcrun simctl ui <udid> appearance dark`. Sidebar-only tabs (boards, workspace pages) use `.hidden(!regular)`: `.defaultVisibility(.hidden, for: .tabBar)` still counted them on iPhone and produced a More tab. The extension UI tests add widgets through SpringBoard: run them on a freshly erased simulator (or set `TEST_RUNNER_TASKENI_WIDGETS_ADDED=1`); they skip on iPad.
- **Disk:** builds of several worktrees filled `/Volumes/Corsair` on 2026-11-21 and SIGKILLed xcodebuild (exit 137). Put derived data on the internal disk (`-derivedDataPath /private/tmp/...`) when several sessions build at once.

- **UI tests and the simulator's orientation.** A failed landscape test can leave the simulator turned; the next portrait tests then fail at odd coordinates. Reboot the simulator (`xcrun simctl shutdown/boot`) before a clean run, and don't run the iPhone and iPad suites in parallel on this Mac (timing flakes).
- **iPad inspector opens by itself** when the `sidebarAdaptable` sidebar shows and writes `true` into its binding. Keni's binding in `AppShell` ignores `true` from the system; keep it that way.
- **Home at accessibility text sizes:** its two-column row never finished measuring at those sizes (the iPad hung at launch). Keep the one-column branch for `isAccessibilitySize` in `WebHomeView`.
- **No state writes from `.onGeometryChange` inside the `TabView`** (Axiom `26-ref`: it breaks the search tab); Home reads width with a `GeometryReader`. The Search tab must stay the TabView's last tab.
- **Keep Keni's `.inspector` on the `TabView`,** not inside the tabs' `NavigationStack`s: there every push crashed on iPhone (`NavigationColumnState.boundPathChange`).
- **XCUITest can't drive** iOS 26's page-wide back swipe (`interactiveContentPopGestureRecognizer`) or a SwiftUI context menu on a `.draggable` card; check those by hand in the simulator.

- **The repo lives on an external drive.** If `/Volumes/Corsair` isn't mounted, `~/Documents/GitHub/Airly Studio/taskeni` is a dead symlink.
- **Offline and Next 16:** an app page's HTML is only a stub; its content arrives in `?_rsc` segment-prefetch requests right after load, so `public/sw.js` must cache those (by exact URL) or the app is blank offline. Clone a response before returning it from the worker, never inside a later `.then`. `/demo` must stay out of the app-shell cache (same origin in local dev). When testing a changed `sw.js`, unregister, reload once uncontrolled, then register, or the old worker is revived.
- **A worktree's `npx convex dev` (anonymous) makes its own empty local deployment** (`.convex/local` in the worktree), without the main checkout's data, test accounts or Convex Auth keys.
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

- 2026-11-27 — Branch `claude/site-app-shell` (local, not pushed; owner reviews before it goes live): the marketing site now looks like the app's Home. `src/site/SiteNav.tsx` is a sage sidebar card (mark, a Download for Mac pill where the app has its workspace switcher, Home/Features/Keni AI/Pricing/Compare/Teams, collapsible Apps and Resources groups with tinted tiles, the changelog version, Sign in and Start free) plus a white top bar card (search → /help, Download for Mac, Ask Keni AI, Start free). Under 1024px the sidebar is a sheet from the menu button. `site.css`: the shell is a grid on the light canvas; inside `main` the sections are white cards (`--s-page` → white, `--s-panel` → the app's grey rows). Home: the hero and apps card are white now, the hero facts became an at-a-glance row of four widgets (`Glance` in `Home.jsx`). **The site is light only** (owner): `data-theme="light"` on the site's `<html>`, `colorScheme: light`, and every dark media block removed from `site.css`, `home.css` and `mock.css`. Typecheck, lint (0 errors), 958 tests and `next build` pass; checked at 1440, 768 and 375 px and with the OS in dark mode. Known dev-only notice: Next.js warns about `params` outside Suspense on `/features/[slug]` (not from this change).

- 2026-11-25 — **Release 1.4.08 (Small Update)** on the owner's "push and deploy to main and release everything": the marketing site revamp (`mac-menu-bar-revamp` / `claude/revamp-merge`) is merged into `main` and live, plus the performance pass, Next.js 16.4.6, the account-deletion fix and the TestFlight beta link. Typecheck, lint (0 errors), 958 tests and `next build` pass. Native apps: no new builds. Each published 1.4.07 build (iOS TestFlight 721, Android APK 724, Mac 710, Windows 710, Linux 734) already has the shell code on `main`, and they all load app.taskeni.app, so they get 1.4.08 from the web. Their own version stays 1.4.07 until a shell change needs a new build (Settings shows both). Deploy: the push to `main` didn't trigger Vercel (no Git webhook deployment for `5e748f5`), so production was created from that commit through the Vercel API (`dpl_3S6MQtoB39Dttew58q2XyALTq7DP`, READY, aliased to taskeni.app and app.taskeni.app); no `convex/` changes since `8a3a23d`, so Convex prod was already current. Tags `v1.4.07` and `v1.4.08` pushed. If a push to `main` shows no Vercel deployment again, check the GitHub integration.

- 2026-11-25 — Deleting an account now also erases the user's `syncBatches` rows (`convex/lib/accountDeletion.ts`; they were left behind since offline edits added the table). Test: "deleting things removes what hangs off them" in `convex/platform.test.ts`. The fix had been sitting uncommitted in the main checkout.

- 2026-11-25 — `claude/revamp-merge` and `mac-menu-bar-revamp` synced with `main` `8a3a23d` (account-deletion fix, TestFlight link, iPhone/iPad shell copy, Apps feature page, performance pass, Next.js 16.4.6). One conflict in `Home.jsx`: the revamp's removal of the old `Apps` section wins, so main's one-line copy edit there was dropped (the revamp has its own apps block). Still local only and off `main` until the owner says to ship the site revamp.

- 2026-11-25 — Next.js security upgrade: `next` and `eslint-config-next` 16.4.3 → 16.4.6 (patch release; fixes the 7 moderate advisories `npm audit` listed for 16.0–16.4.4, including use-cache leaks, image-optimizer SVG bypass and Edge HttpOnly cookie exposure). `npm audit --omit=dev` now reports 0 vulnerabilities and `next build` no longer stops on the security advisory. Typecheck, lint (0 errors, 53 warnings) and 958 tests pass.

- 2026-11-25 — Performance pass, web + Convex (branch `claude/fervent-hypatia-b427fe`; see Current state). Baseline: prod Convex insights (OCC on `rateLimits` 229, `apiTokens` 111), Lighthouse on a local production build, a client sync benchmark and a Convex payload measurement. Changes: incremental save/ingest in `src/app-view/sync.js` (save 87–102 → 5–6 ms, server update 62–100 → 24–29 ms on 3,000 tasks); preferences moved to `userPrefs` + `app.myPrefs` (opening a task no longer re-runs every subscription: ~11 MB → ~0 for a 25-person team); task keys counted in `taskCounters` (creating a task no longer re-runs every member's bootstrap: ~8.7 MB → 0); `rest.authenticate` is a query + deferred `rest.touchToken`; `apiRead`/`apiWrite` sharded; secondary screens lazy-loaded with idle preload (app JS 470 → 414 KB gz); Geist self-hosted via `next/font` (no Google Fonts); landing CLS 0.09 → 0.01. New tests: `src/app-view/syncIncremental.test.js`, "write isolation" in `convex/platform.test.ts`; opt-in measurements `src/app-view/sync.perf.test.js`, `convex/perf.test.ts` (`PERF=1`). `.claude/launch.json` gained `taskeni-prod` (`next start` on :3410). Not measured: a signed-in load on a real deployment, and the native shells (they load app.taskeni.app, so the web and Convex wins reach them; no shell code changed).

- 2026-11-25 — Site copy for iPhone/iPad now describes the web-view shell, not the old native app: `/download` (#ios features, intro, FAQ "Is everything from the web in the apps?" → yes; updates via TestFlight during the beta), `/features/apps` (highlight, intro, iPhone and iPad section), the home page apps facts and the built-in features FAQ. Feature-page bullets now render `**bold**` instead of showing the asterisks (`inlineBold` in `src/site/FeatureTemplate.tsx`; this affected every feature page). Then `/features/apps` rewritten for every platform (`src/site/content/features/apps.ts`): title and h1 "Taskeni on every screen you work on.", highlights and sections for Windows and Linux (tray, Ctrl+Alt+Space, notifications, installers/AppImage/.deb/.rpm) and Android (APK, widgets, share, shortcuts), browsers last; FAQ: Android and Windows/Linux apps exist, iPhone is a TestFlight public beta (reads `TESTFLIGHT_URL`), offline = boards you've opened plus queued edits. Android push isn't claimed anywhere (no `google-services.json` yet). Owner's standing rule (2026-11-25): merge tested session branches into `main` without asking; uploads, releases and store submissions still need a go-ahead.

- 2026-11-25 — TestFlight public beta link back on the site (branch `claude/testflight-link`, cherry-pick of `be4acf3`, not pushed): https://testflight.apple.com/join/v23K6mRe now answers "Join the Taskeni beta", so Beta App Review passed. iPhone/iPad card, platform strip and apps links read "Join the beta on TestFlight". Lint, typecheck and 947 tests pass; checked on `/site/download` locally. Pushing to `main` deploys it. A code graph for this tree is in `graphify-out/` (git-ignored; `graphify extract . --code-only` rebuilds it).

- 2026-11-25 — `claude/revamp-merge` (`7ec787a`, local only, not pushed): merged `main` 1.4.07 into the site revamp. Revamp design kept; hero, apps section, footer and /download read the live apps from `src/site/apps.ts`; `IOS_HREF`/`IOS_LIVE` follow the App Store and TestFlight links. Typecheck, lint, 947 tests and `next build` pass; home and download checked at 1440 and 375 px.
- 2026-11-24 — `mac-menu-bar-revamp` synced: merged local `main` (`0ce26a1`) on top of the site revamp, so this branch = main + the site revamp. Not pushed; the site revamp stays off `main` until the owner says so.

- 2026-11-24 — Desktop Linux CI (`.github/workflows/desktop-linux.yml`) fixed and green on `claude/linux-shell-bf8811` (run 45441991506): Ubuntu 22.04's older desktop-file-validate accepts `SingleMainWindow`, .deb paths, and the smoke test waits for the app only. `main`'s first Linux run (584e898) failed on these; merge the branch to make it green. Windows CI on 584e898 passed with the Linux changes.

- 2026-11-24 — `claude/download-live` checked against the real feeds: Android 1.4.07 (versionCode 724, 4.1 MB APK) and Linux (AppImage 79 MB, ARM64, .deb, .rpm) render as live downloads; Android card copy from the Android session (daily in-app update check, different signing from Play). Still held for TestFlight Beta App Review.

- 2026-11-24 — Branch `claude/download-live`: the Android card and `/download/android` read `android/latest.json` on Blob (`src/site/androidRelease.ts`, direct APK until Play), and `TESTFLIGHT_URL` in `src/site/apps.ts` switches iPhone/iPad to "Join the beta on TestFlight". Checked locally with a sample feed (the real feed was 404). Owner's request via Taskeni Main: "update the download page with live links". `TESTFLIGHT_URL` = https://testflight.apple.com/join/v23K6mRe (commit `be4acf3`): reverted on the branch so Android ships first; **re-apply it with `git cherry-pick be4acf3` once Taskeni Main says Beta App Review passed**.

- 2026-11-24 — Taskeni Main merged the Linux app branch and the held HANDOFF notes into `main` (owner: "release everything when ready"); TestFlight public beta submitted for review; keyless FCM set up in Google Cloud.
- 2026-11-24 — Android APK direct download live (owner's OK): `android/b724/Taskeni-1.4.07.apk` (4,292,690 bytes, sha256 c796f215…1f75, upload key) and `android/latest.json` on the Blob store, from `main` 4a2da9a. New `android/scripts/release-apk.sh` (build, verify, `--publish`); sideloaded installs check the feed daily and offer newer APKs. APK and Play installs use different keys: switching means reinstalling.
- 2026-11-24 — Android push turned on (owner: "Set the secret"): `FCM_RELAY_SECRET` generated locally and set in Vercel production and Convex prod `intent-heron-742` without printing it; production redeployed (`taskeni-rlnq1ftt1` → new READY deployment, same commit `a236232`); the relay answered 200 and reached FCM. Not yet seen: a push on a real Android device.

- 2026-11-24 — `claude/site-apps` pushed to `main` as `6b80e8a` (owner: "Push to main"); 940 tests and the build green on the merged code. Live: app links on the home, download, pricing and features pages and the footer, Android `assetlinks.json` with both fingerprints, FCM data payload, Linux `displayVersion`, Android push registration defaulting to FCM. Android push still off until `FCM_RELAY_SECRET` is set.

- 2026-11-24 — iOS shell 1.4.07 build 721 uploaded to TestFlight with app links (delivery `1ad20b64-aedf-404a-8db7-dd0d35232d5e`); `testflight-ios.sh --shell` exports with the manual App Store profiles.
- 2026-11-24 — Linux desktop app on `claude/linux-shell-bf8811` (merged into `main` by Taskeni Main on the owner's "release everything when ready"): packaging for AppImage, .deb, .rpm, Flatpak (Flathub) and Snap, `platform/linux.rs`, Lima VM build/test scripts and CI. Published Taskeni for Linux 1.4.07 build 734 (both arches, signed, smoke-tested on 7 distros) to Blob `linux/`; store submissions ready for the owner.
- 2026-11-24 — Android shell 1.4.07 release bundle built from `main` 333c794 (versionCode 710, upload key, 5.7 MB, without push: no `google-services.json` yet), smoke-tested (R8 build, full-screen web view). Copy at `~/Downloads/Taskeni-1.4.07-710.aab` for the owner's manual Play upload.
- 2026-11-24 — Android web-view shell merged into `main` (`39eab21`, fast-forward, owner's OK). Native `android/app` unchanged.
- 2026-11-24 — iOS shell on the iPhone Duo, with the web's fixes on main `b7ccbc3`: a card tap opens its task (`test4CardTapOpensTask`) and the date picker stays clear of the side column (`test5DatePickerStaysInSafeArea`). Both tests are on local `claude/ios-shell` (rebased; the remote branch is older), not on main.
- 2026-11-24 — Branch `claude/safe-area-popovers`, pushed to `main` on the owner's "Push to main": popovers, pickers and context menus stay clear of `env(safe-area-inset-*)` (`src/ds/overlays/safeArea.js`), for the iPhone Duo's side status column found by the iOS shell. Checked in the browser with a simulated 120 px right inset (the date picker moved inside it). `2ef02e5` (slow tap, Back past sign-in) is live.

- 2026-11-24 — Released 1.4.07 (Big Update): Windows, iPhone/iPad and Android apps as web-view shells, responsive and offline web, keyless Android push, app links on the site.
- 2026-11-24 — iOS web-view shell merged to main: signed-in end-to-end tests pass on iPhone, iPad and iPhone Duo; fixes from them plus an HIG, motion, polish and performance pass (status bar follows the page, title + message alerts, throttled widget refresh, shared crossfade, OAuth return replaces history).
- 2026-11-24 — Branch `claude/ios-findings` (from the iOS shell's signed-in tests; on `main` as `2ef02e5`, live): a touch that lifts a card (240 ms hold) but is released without moving within 700 ms now opens the task, as a tap does (`pointerUp` in the controller); arriving on the sign-in page by Back while signed in keeps going back (`src/auth-view/backNav.ts`). The orange "Insight" pill they saw is the Next.js dev overlay, absent from production builds.

- 2026-11-24 — Android shell tested signed in against app.taskeni.app on the phone emulator (and tablet/foldable sizes); fixed the collapsed page (MATCH_PARENT web view) and Back with an open dialog. Branch `claude/android-shell`, rebased on `main` d290ae8.
- 2026-11-24 — Android web-view shell (`android/shell`, branch `claude/android-shell`, not pushed): bridge, sign-in hand-off, widgets, share, shortcuts, notifications, FCM scaffolding; 26 unit tests and emulator checks on phone and tablet. Details: `android/shell/README.md`.
- 2026-11-24 — Branch `claude/site-apps`: `POST /api/v1/devices/push` treats `platform: android` without `provider` as FCM (the Android app sends no provider).

- 2026-11-24 — Branch `claude/site-apps`: Android App Links (`assetlinks.json` with Play's signing key and the upload key, `src/site/appLinks.ts`), FCM messages data-only with `title`/`body`/`path`/`badge` as the Android app reads them, and the Linux card shows `displayVersion` (the feed's `version` is SemVer for the Tauri updater). Not on `main` yet.

- 2026-11-24 — Branch `claude/site-apps` (from `80b09d5`, not on `main`): every app linked on the landing page, footer, download, pricing and features pages from one config (`src/site/apps.ts`), coming-soon store links, platform detection. Requested by Taskeni Main for the owner's "release all apps when ready, link them on the landing page and marketing pages".

- 2026-11-24 — `claude/web-everywhere-33966d` pushed to `main` as `80b09d5` on the owner's go-ahead (merged with the desktop commits; 935 tests, build green). Vercel production READY; Convex prod deployed with it. App links, Windows/Linux downloads, offline and layout are live. Not done: `FCM_RELAY_SECRET` (owner's OK), the signed-in offline round trip.

- 2026-11-24 — On `claude/web-everywhere-33966d` (not on `main`): keyless FCM sending. Relay `src/app/api/push/fcm/route.ts` (Vercel OIDC → Google STS → `fcm-sender` → FCM v1), Convex `pushNode` sends Android notifications through it and drops unregistered tokens. Inactive until `FCM_RELAY_SECRET` is set in Vercel production and Convex prod (owner's OK pending). OIDC issuer checked: team mode (`https://oidc.vercel.com/faisalibnislam`), matching the pool provider.

- 2026-11-24 — On `claude/web-everywhere-33966d` (not on `main`): Windows download card and `/download/windows` read the desktop feed `windows/latest.json` at request time (1.3.07 build 653 today), with the MSI for IT and a SmartScreen note.

- 2026-11-24 — On `claude/web-everywhere-33966d` (not on `main`): Linux card and `/download/linux` from Blob `linux/latest.json` (shows "Coming soon" until the first Linux release), app-link files on both hosts (iOS universal links on app.taskeni.app, password sharing on both; Android's assetlinks is `[]` until its fingerprints are added), and `app.taskeni.app` named as the URL every shell loads. Requested by the Linux, Windows and iOS shell sessions.

- 2026-11-24 — Web made ready for the shells on `claude/web-everywhere-33966d` (pushed; not on `main`, the push to `main` was blocked by the session's permission classifier): shared bridge for five platforms, `devices.link` platforms and push `provider`, size classes 600/1024 with safe areas, touch targets and folds, offline open from IndexedDB with a persistent outbox and server-side `batchId` de-duplication, download page placeholders. Checked at 375×812, 600×900, 768×1024, 900×1100 folded and desktop, and offline in a production build with the servers stopped.

- 2026-11-24 — Released Taskeni for Windows 1.4.07, build 710 (download page and update feed); upgrade from 1.3.07 checked in CI; winget manifest for 1.4.07 committed, not submitted.
- 2026-11-24 — Windows app tested against the live web bridge in CI (live site, sign-in hand-off, deep links, shortcut, close to tray, update download); app log added; WebView2 now honours `WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS`. Reported READY to Taskeni Main; the next publish waits for the version release.
- 2026-11-24 — Windows/Linux desktop core (Tauri 2, `desktop/`) and the Windows CI build pushed to `main`; release script, winget manifest and updater key added (key outside the repo, see section 7). Taskeni for Windows 1.3.07 published (build 656 replaced 653 the same day after the identifier became `app.taskeni.Taskeni` for the Linux/Flathub work): `windows/b656/Taskeni-1.3.07-Setup.exe` and `.msi` plus `windows/latest.json` on Vercel Blob; winget manifest committed, not submitted. Platform hooks for Linux (`before_build`, `updater_allowed`, `tray_icon_dir`, `notify`, `register_quick_add`, `on_message`) and `TaskeniNative.features = ['oauth']` added.
- 2026-11-24 — Strategy change: one web codebase in thin web-view shells on every platform (`docs/CROSS_PLATFORM.md`). Code graph of main rebuilt (15,346 nodes) in `.claude/worktrees/graph-main`.
- 2026-11-24 — Android on Google Play internal testing: created the Taskeni app in Play Console (owner's OK, declarations accepted), internal testers = the owner's list, published `1.3.06 (644)` built from `main` 4d7642d with the upload key. Build 643 (1.2.06) was uploaded, then removed from the release. Details: `docs/ANDROID_NATIVE.md` §10.
- 2026-11-24 — Released 1.3.06 (Big Update, build 644): `main` pushed as `4d7642d` (web deployed), Mac DMG + Sparkle feed live, iOS uploaded to TestFlight. Android bundle still to rebuild at 1.3.06 and upload by the owner.
- 2026-11-24 — All branches synced and ready to push; nothing pushed yet. `claude/ios-rebuild-5e4c0f` merges in the native Mac redesign (`3feea15`) and the native Android app (`1227838`). Local `main`, `claude/mac-native-redesign-0d11dc` and `claude/android-native-app-17a807` are fast-forwarded to it, so all four agree. `mac-menu-bar-revamp` (the site revamp) has the same merged in on top and stays off `main`, as the owner decided.
  Checks on the merged code:
  - iPhone 73 passed, iPad 69 passed, 0 failed;
  - Mac unit 128 passed, and the Mac Release build compiles;
  - TaskeniKit 82 passed;
  - Android unit 484 passed.
  Web and Convex code are identical to `origin/main`. Left out on purpose: `ios-polish` (superseded, one handoff note), and `claude/glass-motion-dc0419`, whose extra commit only adds screen recordings and images.
- 2026-11-24 — iOS modal and type pass committed, not pushed. Pickers are popovers on iPad, text-entry alerts became sheets, confirmations attach to their source, unsaved edits ask before discarding, and semibold dropped from 69 uses to 14 with no bold. Tests: iPhone UI 60 passed, iPad 69 passed. Before and after screenshots are in the main checkout's `.claude/type-screens-before` and `.claude/type-screens-after`. Waiting for the Mac session's DONE report before the merge and releases.
- 2026-11-24 — The Android session reported DONE. Its tip is `a3e7591` on `claude/android-native-app-17a807`, rebased on `e560846`, not pushed. 484 tests pass, the release AAB builds (versionCode 468), and an emulator tour of 75 screens is clean.
  Google Play internal testing still needs the owner to:
  - approve creating the upload key `~/.android-keys/taskeni-upload.jks`, with its password in the Keychain;
  - create the Play Console app `app.taskeni.android` and fill in its declarations;
  - do the first upload by hand.
  Details are in `docs/ANDROID_NATIVE.md` §10. Still running: the Mac session's modal and type pass, and the iOS modal and type pass here (uncommitted in this worktree).
- 2026-11-24 — Owner: Mac modals feel undesigned and fonts are too bold; build a font hierarchy and apply it on every platform. `docs/TYPE_SCALE.md` is the cross-platform type scale: text roles mapped to iOS, macOS and Android M3 styles, with weight rules. On macOS, `.headline` is Bold, so don't use it for headings there. It's uncommitted in this worktree, and the Mac and Android sessions have the path. In progress: the Mac session redesigns its modals and applies the scale; the Android session audits dialogs and sheets and applies the scale; an iOS modal and type pass runs here.
- 2026-11-24 — Owner: "Push everything when all the sessions are done." Answers to the follow-up questions:
  - **Merge all into `main`:** the Mac redesign (`claude/mac-native-redesign-0d11dc`), the Android app (`claude/android-native-app-17a807`) and iOS Handoff (`c5a4c48` on `claude/ios-rebuild-5e4c0f`), after running all their tests on the merged code.
  - **Site revamp:** `mac-menu-bar-revamp` stays separate.
  - **Then release:** an iOS TestFlight build, the Mac download (notarized DMG plus Sparkle) and Android internal testing.
  Both sessions have been asked to finish, rebase onto `e560846`, report DONE and not push.
- 2026-11-24 — Committed (not pushed, not on TestFlight; unit tests 32 passed including 3 HandoffTests, Board and Task UI suites passed): Handoff on iPhone and iPad, on the owner's OK ("Yes, add it"). It uses the Mac app's types `app.taskeni.task.view` and `app.taskeni.page.view`, declared in the iOS `NSUserActivityTypes` (`project.yml`). Received with `.onContinueUserActivity` on the main window; advertised from the task page and the board through the `Handoff` helper in `EngineSupport.swift`. Covered by `Tests/HandoffTests.swift`.
- 2026-11-24 — Shipped on the owner's go-ahead ("Yes, ship it"): `main` pushed to `e560846` (iOS design review fixes and the owner's seven decisions); Vercel production deploy for `e560846` (web and server code unchanged). iOS 1.2.06 build 408 uploaded to TestFlight, delivery `b43397ed-1da6-41c2-9bdb-23c961579d8a`. The Mac session was told to rebase onto `e560846`.
- 2026-11-24 — Mac native: modals and type done on the branch (not pushed). Every sheet, popover and dialog is on `Components/Dialogs.swift` (title top-left, Cancel then the default button at bottom right, sizes 440/520/680), before/after shots and `compare-*.jpg` in `.claude/mac-native-screens/modals/`, `ModalTourUITests` with the Debug-only `--modal`. No `.headline` (bold on macOS) in the Mac app; semibold only for headings; Medium for chips, counts, totals. Handoff receiving committed. The Release build had stopped compiling (Debug-only `AppState.isDemo`/`demoBoardTasks`, `DebugModal.once`): fixed with `Support/ReleaseDemoStubs.swift`; Release compiles. Two UI tests updated to the menu-bar Task menu and ⌘F-in-Inbox behaviour. Details: `docs/MAC_NATIVE.md` › "Modals and type". Final run on `be22baf`: Mac unit + UI 218 passed, 10 failed with "Failed to activate application" (another app held focus) and all 14 tests of those two classes pass on rerun; iOS builds; Release compiles; screenshot tour in `.claude/mac-native-screens/2026-11-24-final/`.
- 2026-11-24 — Mac native: owner feedback "modals look badly designed; fonts too bold" (via Taskeni Main). A modals builder is redesigning every sheet, popover, alert and panel with before/after screenshots (`.claude/mac-native-screens/modals/`); the font-weight sweep (`.headline` is bold on macOS) and the cross-platform `docs/TYPE_SCALE.md` follow. Handoff receiving on the Mac (`onContinueUserActivity` for both types, `MacAppDelegate.continueActivity`) is written, to build and commit after the running test pass. Release check: `release-mac.sh` needs no changes (same scheme, bundle id, Keychain session, Sparkle key and feed, macOS 26 minimum).
- 2026-11-24 — Mac native: best-native pass complete on the branch (not pushed): Shell builder merged (Check for Updates, cold-launch link queue, ⌘F/⌥⌘F, non-activating menu bar panel, Services, Handoff `app.taskeni.page.view`, notification Reply, restoration without sleeps, Keni answer); lead added named Edit › Undo/Redo (`UndoCommands.swift`, tested), ⌘F for board/Inbox fields, 11 pt secondary text, toolbar groups, 960×600 window minimum, two Settings heights, ⌘/ Keyboard Shortcuts, Shortcuts pane update. Results and what to check by hand: `docs/MAC_NATIVE.md` › "Best native Mac pass". Full Mac test run and screenshot tour (`.claude/mac-native-screens/2026-11-24-best-native/`) running.
- 2026-11-24 — Mac native: Task builder follow-up merged (⌘↩/⌘⌫ act on My Tasks/Search multi-selections; Inbox keeps ⌘⌫). Polish from `docs/mac-native/reviews/2026-11-24-polish.md` applied so far: Mac-only text greys and dark board columns/cards (`Palette.card`), single-initial small avatars, compact Table rows, ⌘K palette hugs its results, contrast-aware hover, Home card links (`.cardLink`, link pointer), Analytics sheet on system material, Inbox chip fade, About credits (`Credits.rtf`), denser task panel properties. Waiting for the Shell builder before the type-size sweep (10 → 11 pt secondary text) and the window/toolbar/Settings rows.
- 2026-11-24 — Mac native: Board builder merged: every task drag is a `TaskDragItem` (`BoardTransfer.swift`), cards dropped on sidebar boards move there (⌥ = Also Show On), undo for moves and edits, ⌘C/⌘X/⌘V on the board, instant single clicks, Equatable cards/days/timeline rows, selection vs focus look, insertion line, ⇧⌘A Deselect All, filled stars, 1–4 tasks to Trash without a question. All 16 Board UI tests pass. Left for `apple/Common`: animate `BoardStore.load`, optimistic `moveList`. `WorkloadDrag` is unused (delete with its test in `MacTests/WorkspaceTests.swift`).
- 2026-11-24 — Mac native: Task builder merged (`2aad0be`): the Task menu acts on the focused task (panel vs page) and gains Due Date, Priority, Labels, Move, Also Show On, Timer, Follow, Share, Copy Key/Brief, Open in New Tab; undo for every task edit (toasts carry `undoName`); no single-task trash confirmation; Quick Look (Space) and file drag-out for attachments; Handoff `app.taskeni.task.view`; Writing Tools on description/comments; template checklist identity fix. Mac `NSUserActivityTypes` lists `app.taskeni.task.view` and `app.taskeni.page.view`; the iOS app should declare and continue them too (iOS session).
- 2026-11-24 — Mac native: Lists builder merged (`629a706`): My Tasks and Search multi-select (⌘/⇧-click) with bulk actions and undo (`TaskListActions.swift`), ⌘C/drag as `TaskDragItem`, keyboard-reachable Home rows, Inbox Delete/⌘⌫ archives, filled bookmark/reminder icons, cached Activity and My Tasks, day-change refresh (`DayClock.swift`). Home 9/9, Inbox 7/7 and Workspace UI tests pass. Board, Task and Shell builders still running.
- 2026-11-24 — Mac native: polish review done (`docs/mac-native/reviews/2026-11-24-polish.md`, 23 rows). To apply after the four builders merge; rows 3 (olive accent) and 7 (monochrome Keni in the toolbar) are set aside because they go against the owner's ink accent and colour-Keni decisions.
- 2026-11-24 — Mac native: merged `origin/main` `e560846` (iOS design review, owner's 2026-11-24 decisions) as `6c5bc74`. Mac keeps its settings routing (`Router.openSettings` under `#if os(macOS)`), maps `.admin` to Workspace Settings, uses `PriorityLook.icon` and `Palette.series`, and toasts with `undoName` go on ⌘Z through `MacUndo`. Filled icons (`filled:`) now draw on the Mac too. A polish review (macos-app-design, axiom-macos) is running into `docs/mac-native/reviews/2026-11-24-polish.md`.
- 2026-11-24 — Mac native, best-native pass: five reviews kept in `docs/mac-native/reviews/`; groundwork `63be750` (`TaskDragItem`, `MacUndo`, Services entry); four builders (Board, Lists/Inbox/Home, Task, Shell) working in their own worktrees, to merge here. Plan and deferred items in `docs/MAC_NATIVE.md` › "Best native Mac pass".
- 2026-11-24 — Mac native: screenshots of the 2026-11-24 decision changes in `.claude/mac-native-screens/2026-11-24-decisions/` (untracked). A HIG, macOS-platform, SwiftUI, motion and research review of the Mac app is running for a "best native Mac app" pass (owner's request, 2026-11-24).
- 2026-11-24 — Mac native: Analytics board sparklines draw Done solid, Open dashed, Overdue dotted (legend matches), so they don't rely on colour. Mac unit tests 109/109, UI tests 75/75 (performance tests not rerun). The UI runner times out or hangs while other sessions run iOS UI tests on this Mac; run it after they finish.
- 2026-11-24 — Mac native: owner's 2026-11-24 design decisions, Mac-only part (`1e69c43`, not pushed): olive switches, Board Settings tiles, toasts under the toolbar, system sheet material for the palette and quick add, Mark as Done naming, separated throughput segments. Glyphs, filled icons, toast ⌘Z and `Palette.series` wait for the iOS push.
- 2026-11-24 — Mac native: Instruments (Time Profiler, `--demo-scale 2000`) shows the board, table, list, Inbox and My Tasks idle once drawn, no hangs, windows up in about 1.4 s at scale 0 and 2000; headless scrolling couldn't be driven, so `PerformanceUITests` scrolls them under XCTHitchMetric and CPU metrics: 0 hitches on every screen.
- 2026-11-24 — Mac native: screenshot tour done (72 shots, light and dark, in `.claude/mac-native-screens/` in this worktree, untracked); `docs/MAC_NATIVE.md` has the plan status, verified results and known gaps. Instruments run in progress.
- 2026-11-24 — Mac native: full Mac suite 264/266 (two failures from another app's crash dialog); `--demo-data` no longer saves the appearance choice (`AccountStore`).
- 2026-11-24 — Mac native: Settings/sign-in/menu bar merged; HIG fixes (`b436da1`, `a205dac`, `5e62b03`); old web-view Mac code removed (`bcc13c8`); Start Page/density applied; screenshot tour covers every window (not pushed).
- 2026-11-24 — Mac native: HIG audit (apple-design, axiom-design) done; fixes in progress in the worktree. Settings/menu bar branch finished, not yet merged.
- 2026-11-24 — Mac native: Liquid Glass and motion audit (liquid-glass, liquid-glass-motion) fixed: no fades on glass, no materials on content, `safeAreaBar` for the comment and filter bars, every animation through `Motion`. HIG audit still running.
- 2026-11-24 — Mac native: ⌘O opens the selected Inbox card's task when the panel shows none.
- 2026-11-24 — Mac native: the one failing Mac UI test (`InboxUITests.testTabsChipsAndFilters`) fails only because another app's crash dialog ("Folevi Dev quit unexpectedly") covers the window's right edge on this Mac; not an app bug.
- 2026-11-24 — Mac native: full Mac suite on the merged branch 217/218; the failure was the notification prompt covering the Inbox window, so `--demo-data` no longer asks for notification permission.
- 2026-11-23 — Mac native: Inbox/Keni and workspace pages merged; Board, Inbox, Workspace and Keni commands wired into the menu bar; Board type clashes renamed and Board fields read `expr` as the web stores it (not pushed).
- 2026-11-23 — Mac native: Boards page and board views merged; Board menu wired into the menu bar (not pushed; Board/Shell UI tests running).
- 2026-11-23 — Mac native: View-menu commands for the page in front (My Tasks sort and filters, Home's Cards/List), with a UI test.
- 2026-11-23 — Mac native: Home, My Tasks, Search, palette and quick add merged (not pushed).
- 2026-11-23 — Mac native: the owner's four design skills added to `docs/mac-native/BUILD_GUIDE.md` and sent to the builders; audit of the merged Mac UI against them still to do.
- 2026-11-23 — Mac native: tests green after the Task and Board settings merges; large-text question recorded in `docs/MAC_NATIVE.md`.
- 2026-11-23 — Mac native: merged `origin/main` (`a098d0b`, the iOS UI consistency pass) into the Mac branch; no conflicts in `apple/Common`.
- 2026-11-23 — Mac native: Board settings merged (not pushed).
- 2026-11-23 — Mac native: Task panel and page merged into `claude/mac-native-redesign-0d11dc` (not pushed); `TaskMenuItems` gains Assign to Me and the full web task menu.
- 2026-11-23 — Coordination with the iOS session: the Mac branch already contains `origin/main` (`b43c119`). Until the iOS consistency pass is pushed to `main`, the Mac work makes no content edits in `apple/Common/Engine` or `Design` and moves nothing out of `apple/iOSApp` (feature logic is copied into `apple/macOSApp`); rebase onto that pass when it lands.
- 2026-11-23 — Mac native: windows and tabs reopen after Quit, stay hidden at login; screenshot tour script (`05f42e0`, not pushed).
- 2026-11-23 — Mac native redesign started (`claude/mac-native-redesign-0d11dc`): owner decisions and inventory in `docs/MAC_NATIVE.md`; engine and design system moved from `apple/iOSApp` to `apple/Common` (iOS builds); new SwiftUI Mac shell in `apple/macOSApp` with Mac unit and UI test targets (passing). Not pushed.
- 2026-11-24 — Android Play upload key created on the owner's go-ahead ("Yes. Do it."): `~/.android-keys/taskeni-upload.jks` (alias `taskeni-upload`), password in the login Keychain item `taskeni-upload`; a signed `bundleRelease` verifies (signer CN=Taskeni, SHA-256 52:CC:43…B9:EA, full fingerprints in `docs/ANDROID_NATIVE.md` §10). Owner to back up the .jks and password off this Mac.
- 2026-11-24 — Android phase 1 DONE on `claude/android-native-app-17a807` (rebased on `origin/main` e560846, not pushed): final Android 17 tour clean on phone, tablet and desktop (75 screens, light and dark, no crashes); screenshot sheets in this worktree's `.claude/android-screens/` (git-ignored) and sent to the owner. Waiting for the main session to merge into `main`; Play internal testing needs the owner's steps in `docs/ANDROID_NATIVE.md` §10.
- 2026-11-24 — Android, owner's feedback on modals and bold fonts (all platforms): cross-platform type scale applied (`docs/TYPE_SCALE.md` Android column: Geist headlineMedium 28 / headlineSmall 24 Medium, displaySmall 36 Light, M3 default weights; 28 heavy weight overrides removed or lowered); every dialog and sheet rebuilt on shared `designsystem/Modals.kt` (bounded 280–560dp dialogs, sheets on phones become centred dialogs on wide windows, M3 title/supporting text/actions, destructive confirms in the danger colour). 484 tests green; release APK 6.2 MB, AAB 8.5 MB; keep check clean.
- 2026-11-24 — Android Play release prep: version name from `VERSION`, version code = commit count (`-PversionCode` overrides); release signs with the upload key `~/.android-keys/taskeni-upload.jks` (alias `taskeni-upload`, password in `TASKENI_UPLOAD_PASSWORD`, Involets convention) when present — the key does NOT exist yet (owner's OK needed). `bundleRelease` builds (8.5 MB AAB, versionCode 468). Checklist and owner steps: `docs/ANDROID_NATIVE.md` §10.
- 2026-11-24 — Android branch rebased onto `origin/main` (`e560846`) for the owner's "merge everything, then release" plan; Android tree unchanged by the rebase (verified byte-identical), main's iOS changes kept. Backup of the pre-rebase branch: local `backup/android-pre-rebase`.
- 2026-11-24 — Android: second emulator tour clean on phone and desktop (all 12 screens, light and dark, plus sign-in); demo launch now opens the requested section before the sample data loads (tablet shots had caught Home loading).
- 2026-11-24 — Android emulator tour found and fixed: Quick add crashed on devices (Android's ICU regex rejects `UNICODE_CHARACTER_CLASS`; JVM tests passed) — now guarded, with an on-device instrumented test (`app/src/androidTest/.../OnDeviceTest.kt`, 2/2 on Android 17); list pages were squeezed beside an empty pane on tablets/desktop — `shell/PaneStrategy.kt` (`SplitWhenUseful`) splits only when there's a task or a placeholder list; Search autofocuses only with a hardware keyboard. 413 JVM tests green. Tour re-running.
- 2026-11-24 — Android: last polish branch merged (boards, task page, Quick add, sign-in, Settings: column sizing, cross-app text drops, mouse drag, no back arrow in the detail pane, IME-safe fields, predictive-back sign-in, notification permission in context); avatar initials fixed at 200% text; screen shortcuts listed in the system helper; `docs/ANDROID_NATIVE.md` §9 and `android/README.md` updated. 412 tests green.
- 2026-11-24 — Android platform polish merged: no `configChanges` (state survives recreation), resizable list/detail panes split at a book-posture hinge, working shortcuts (`shell/Shortcuts.kt`: Ctrl+N, Ctrl+K/F, Ctrl+1–5, Ctrl+,, Ctrl+R/F5, Esc), tooltip and cursor helpers (`designsystem/Desktop.kt`), validated launch intents (`shell/LaunchIntents.kt`), backups exclude session and cache, HTTPS-only network config (cleartext only to the emulator/localhost in Debug), Keystore and avatar decoding off the main thread, Room on the platform SQLite, release APK 10.96 → 6.12 MB, `scripts/check-release-keeps.sh`.
- 2026-11-24 — Android polish (skills: adaptive, edge-to-edge, Compose performance, navigation-event) merged for Home, My tasks, Inbox and Search: adaptive columns (1/2/3), saveable state across recreation, FAB-safe insets, calmer progress ring, tooltips, hand cursors, F5/Ctrl+R/Ctrl+F/Esc. Platform and Boards/task polish still running.
- 2026-11-24 — Android: Boards/board views merged (321 tests); M3 Expressive navigation (short bar, wide rail with New task) and full-width dashboards; polish pass with the Android skills started. Note: the Mac's swap was full (other projects' Xcode builds and simulators); Android builds now run with `--no-daemon` and emulators only for the tour.
- 2026-11-23 — Android: sign-in (email, Google/Apple via Custom Tabs, 2FA, workspace pick/create), Settings (profile, appearance, notifications, workspace switch, security, advanced server), the task page (every property, checklist, time/timer, comments, files) and Quick add (live parsing, offline queue) merged; Lucide `<line>` icons fixed; 274 tests green.
- 2026-11-23 — Android: Inbox (per-task cards, tabs, filters, swipe read/archive with Undo, reminders, paging) and Search (debounced, recent searches, Go to places, highlighted matches, keyboard) merged.
- 2026-11-23 — Android: Home and My tasks merged (all iOS Home cards, grouped My tasks with filters); shared fixes for avatar initials at large text and edits reaching My work's done list.
- 2026-11-23 — Android: owner answered all 16 plan questions (`docs/ANDROID_NATIVE.md` §8). Installed the Android 17 system image and platform 37.2 and created three emulators (with the owner's OK). Built the foundation in `android/` (toolchain verified: AGP 9.5.2, Kotlin 2.4.21, compileSdk 37.2) and the quick-add parser port (41 tests). Phase-1 screens in progress.
- 2026-11-23 — Android app started on `claude/android-native-app-17a807`: `docs/android/api-contract.md` (REST + Convex calls, sign-in, push, offline, gaps) written from the iOS app and Convex sources. Nothing built yet; no server changes.
- 2026-11-24 — iOS design review fixes and the owner's seven design decisions committed (`6301030`, not pushed, not on TestFlight). Tests: iPhone 70 passed, iPad 66 passed, 0 failed.
  Notes for the owner:
  - Quick Add opens at full height because its field takes focus and brings up the keyboard, so it shows opaque, not glass. Glass shows at half height once the keyboard is down.
  - The Increase Contrast light-mode switch is a deeper olive (#3A4F20) instead of black.
- 2026-11-24 — In progress (working tree, uncommitted): a full iOS design review using the owner's four skills (apple-hig, axiom-design, liquid-glass, liquid-glass-motion). Changes so far:
  - Review fixes, implemented and passing the unit and UI suites:
    - priority glyphs, filled on-states and separated chart segments;
    - Inbox action menu;
    - Undo through UndoManager;
    - Title Case naming;
    - a Boards "+" menu;
    - dark-mode elevation and Increase Contrast values;
    - safeAreaBar scroll edges, user-action-only haptics, the Keni composer and Welcome buttons;
    - smaller fixes.
  - Owner decisions (2026-11-24), being implemented:
    - toasts just under the top bar;
    - half-height sheets in system glass;
    - the Keni colour mark kept;
    - appearance per device (no web sync);
    - workspace admin moved out of Settings into the Workspace section;
    - olive switches;
    - coloured tiles on settings-type rows.
  The Mac session has been told about the decisions.
- 2026-11-23 — Shipped on the owner's go-ahead ("Yes, ship it"): `main` pushed to `a098d0b` (the UI consistency pass, widget spacing and always-expanded tab bar); Vercel production `READY` (web and server code unchanged). iOS 1.2.06 build 404 uploaded to TestFlight. The session ended mid-upload; a re-upload confirmed App Store Connect already has 404 ("bundle version must be higher… 404"). The Mac session was told to rebase onto `a098d0b`.
- 2026-11-23 — UI consistency pass, roomier widgets and an always-expanded tab bar committed (`f5bc88c`, not pushed to `main`, not on TestFlight). Shared components added in `Components/Surfaces.swift` and `Components/Pickers.swift`: `pageScopeBar`, `ScopePicker`, `CardSegmentedPicker`, `CardHeader`, `PageSectionHeader`, `.cardAction`, `KeniActionButton`, `MetaLine.join`.
  Left for the owner to decide:
  - the near-black switch colour in light mode (`Palette.toggle`);
  - one icon style for settings-type rows (Settings uses coloured tiles, while Board Settings and Task Details use bare icons);
  - Search's title stays inline, because a large title would hide the search field until you pull down.
- 2026-11-23 — **The native iOS redesign is merged into `main`** (owner: "merge the redesign into main"). Fast-forward `2ee4603..b43c119` pushed. Checks on the merged tree: iPhone suite 67 passed (1 known Lock Screen gallery failure), iPad suite 63 passed / 0 failed, TaskeniKit 82, and the Mac app builds. Web and Convex code are identical to the deployment already live; Vercel production deploy started for `b43c119`. From now on, iPhone/iPad work happens on `main` (or branches from it); `ios-polish` is superseded.
- 2026-11-23 — Owner: keep the tab bar always expanded with every label, never minimized while scrolling. Set to `.tabBarMinimizeBehavior(.never)` in `MainView.swift` (working tree, uncommitted) and recorded in `docs/IOS_REBUILD.md`.
- 2026-11-23 — In progress, after the merge (`51784c9`, not yet pushed to `main`):
  - the owner's feedback: widgets look compressed. Their spacing is being loosened in the working tree, uncommitted;
  - the owner's feedback: the Boards Active/Archived segmented control is cramped, with the Starred header clipped under it;
  - a full UI consistency audit of every screen (from the screenshot tour) is running, and its fixes follow;
  - `main` gets pushed once the merged tree's iPhone and iPad suites pass.
- 2026-11-23 — Owner: "merge the redesign into main". `origin/main` (with the polish session's Inbox server change `e978e59`) merged into `claude/ios-rebuild-5e4c0f`. Git carried `e978e59`'s `AppState` change into the moved `apple/iOSApp/Engine/AppState.swift`; the old `apple/App/Inbox/InboxView.swift` stays deleted, and its Undo change is ported to `iOSApp/Features/Inbox/InboxActions.swift`.
- 2026-11-23 — iOS 1.2.06 build 395 (the native rebuild with the crash fixes and the Liquid Glass motion pass, from `ee22bd0`) archived, validated and uploaded to TestFlight on the owner's go-ahead ("Yes, upload it"); delivery `27a04e82-68f7-45c0-8bb1-ff95752e12c3`. No version change. Build 391's archive is kept in `apple/build/testflight-391/`.
- 2026-11-23 — Liquid Glass motion pass committed (`2b346ad`), iPhone/iPad and Mac. Checks:
  - the iOS and Mac builds compile;
  - iPhone suite: 64 passed;
    - the board-column and Safari-share tests passed on re-run, so their first failures were load timeouts;
    - the home-screen widget test passed after a simulator reboot;
    - `testLockScreenWidgets` fails as it did before (it needs the simulator's Lock Screen gallery to show a "News" row);
  - 400-step iPad stress walk (seed 31): no crash.
  Not run:
  - the Mac unit tests: the test runner hung before connecting, signed and unsigned, probably the known Keychain prompt on Debug builds;
  - the new motion hasn't been seen on a real device or with a pointer.
  The screenshot tour (276 shots, iPhone and iPad in 4 modes) is in the main checkout's `.claude/rebuild-screens/`, which git ignores, with contact sheets in `sheet-*.png`.
- 2026-11-22 — Liquid Glass motion pass in progress (owner's request; installed skills: liquid-glass, liquid-glass-motion, apple-motion-feel, swiftui-expert-skill, swiftui-animation and the tucarmd pack). Audits are done for iOS (10 findings) and Mac (8 findings). Fixes are being made in the working tree, uncommitted until they build and the suites pass.
  - iOS:
    - one success haptic on completing a task;
    - a morphing glass send button in the comment composer;
    - per-button Quick Add zoom sources;
    - a materializing toast, with Reduce Motion respected;
    - animated Quick Add chips;
    - a Reduce-Motion-aware `Binding.motion`;
    - a press token and iPad pointer hover;
    - a directional calendar month change;
    - phase-animated pulses.
  - Mac:
    - Quick add no longer jolts the panel;
    - one persistent tab thumb;
    - animated timer card, rows and done state;
    - window Fill respects Reduce Motion;
    - Increase Contrast fills;
    - timer tolerances.
- 2026-11-22 — iOS 1.2.06 build 391 (the native rebuild with the crash fixes, from `1aed051`) archived, validated and uploaded to TestFlight on the owner's go-ahead ("once tests pass, upload a new TestFlight build"); delivery `df5f6d57-750e-434e-8a03-58b6bd431be8`. No version change. Build 385's archive is kept in `apple/build/testflight-385/` for symbolicating its crash reports.
- 2026-11-22 — Crash fixes and `StressUITests` committed (`ea3666b`). Results:
  - every-screen stress at scale passed on iPhone 17 and iPad Air 11";
  - three 700-step random walks passed (iPhone seeds 7 and 23, iPad seed 11) after the Keni fix;
  - full suites: iPad 63 passed / 0 failed; iPhone 67 passed / 1 failed;
  - the one failure is `ExtensionsUITests.testLockScreenWidgets`. It drives SpringBoard's Lock Screen widget gallery, which couldn't find the system "News" row, so it depends on the simulator's state, not app code;
  - TaskeniKit 82 tests passed, and the Mac app builds.
  Next: a TestFlight build (owner said to upload once the tests pass).
- 2026-11-22 — The stress walk found a real crash: Keni AI's New Chat (and any clear of the conversation) trapped at `KeniView.swift:233`, where a stale row index read `store.messages[i - 1]` out of range (3 crash reports on the iPhone simulator). Fixed in the working tree: each row carries the previous message's day. The every-screen pass at `--demo-scale 1500` passed on iPhone. Not committed yet.
- 2026-11-22 — Crash fixes from two code reviews applied in the working tree (uncommitted until the stress runs pass; they compile). The changes:
  - a safe `Double.safeInt` and `uniquedByID()` in TaskeniKit, with `JSONValue.int` made trap-free;
  - Log Time / Estimate parsing no longer traps on `inf`, `nan` or huge numbers (the one confirmed crash);
  - boards are de-duplicated before they become iPad sidebar tabs, and members, search results, blocked-by refs, the Analytics "Waiting on" list, time entries without ids and id-less developer rows get unique ids;
  - the sign-in continuation is resumed only once, and there is no `preconditionFailure` when no window scene exists;
  - export uses `uniquingKeysWith`, the import force unwrap is gone, and Quick Add's date and time display has bounds checks;
  - timer ranges are clamped, the Analytics sheets are attached once, and NWPathMonitor and ASWebAuthenticationSession handlers are marked `@Sendable`.
- 2026-11-22 — Owner picked the native rebuild (this branch) over `main`'s iOS app. Build 385 crashes on their iPhone and iPad (at launch, on some screens, at random, after sign-in); no crash logs were collected (the owner chose to reproduce instead). Crash hunt in progress: the Release build launches signed out on the simulator; `StressUITests` added (uncommitted; opt-in with `TEST_RUNNER_TASKENI_STRESS=1`: every screen at `--demo-scale 1500`, plus a seeded random walk); code reviews for threading and data-driven crashes running.
- 2026-11-22 — iOS 1.2.06 build 385 (the native rebuild, from `claude/ios-rebuild-5e4c0f` at the commit after `f592691`, not merged into `main`) archived, validated and uploaded to TestFlight on the owner's request ("release to testflight"); delivery `b6f80328-11a3-4067-868a-4c699a39772d`. No version change. The first attempt failed on a Release-only compile error (Reports/Team read the Debug-only `AppState.isDemo`), fixed before the upload. Adding testers and submitting stay with the owner (the API key has the Developer role).

- 2026-11-21 — Native rebuild of the iPhone/iPad UI on `claude/ios-rebuild-5e4c0f`: new engine layer (stores and AppState moved to `apple/iOSApp/Engine`, data contracts unchanged), design system (sage palette with Increase Contrast, SF + Geist with Bold Text, Lucide template icons in tab bar/sidebar/toolbars/menus, system motion), `sidebarAdaptable` TabView (tab bar on iPhone, sidebar with Boards and Workspace sections on iPad), every screen rebuilt at parity (inventory in `docs/ios-rebuild/inventory/`), widgets / Live Activity / share extension redesigned, Live Activity Stop now stops the timer, old `apple/App` UI deleted, UI tests rewritten. Details and verification in `docs/IOS_REBUILD.md`. Not pushed; no version change; no uploads.

- 2026-11-23 — Inbox server leftovers on `ios-polish` (`e978e59`, pushed to `main` and deployed by the polish session): index-driven pages, unread index, full Undo after Mark all read, Mac pages its notifications.
- 2026-11-21 — Mac 1.2.06 build 348 (from `47ea913`, same app code as `main`) built, notarized, stapled and published with `release-mac.sh --publish`: `mac/b348/Taskeni-1.2.06.dmg`, `mac/appcast.xml`, `mac/latest.json`. taskeni.app/mac/appcast.xml and /download/mac served build 348 after the site's few-minute cache. The worktree's `.env.local` is a symlink to the main checkout's (gitignored).
- 2026-11-21 — iOS 1.2.06 build 347 (from `aecca57`) validated and uploaded to TestFlight with the owner's go-ahead. App Store submission is the owner's (the API key has the Developer role).
- 2026-11-22 — `mac-menu-bar-revamp` was pushed with commit `cb2cd43`, which added 90 MB of iOS review screenshots. On the owner's OK, that commit was dropped and the branch force-pushed. The screenshots stay on this Mac in `.claude/*-screens/`, which `.gitignore` now ignores. The branch, including the site revamp, is on GitHub but not merged into `main` or deployed.
- 2026-11-22 — Synced this Mac: local `main` fast-forwarded to `origin/main` (`aecca57`), and `main` merged into `mac-menu-bar-revamp` (the only conflict was HANDOFF.md). The site revamp `1920fbc` is still unpushed.
- 2026-11-21 — `ios-polish` pushed and merged into `main` (fast-forward to `31baa2f`) on the owner's go-ahead; production deploy READY on taskeni.app. Checks before the push: 885 web tests, typecheck, lint (0 errors), production build, 296 Convex tests, both simulator suites. No version change and no TestFlight or Mac release.
- 2026-11-21 — End-to-end iOS performance pass: memory, energy, Swift and SwiftUI audits; Inbox and Home derive once per change, Inbox paging capped at 3 automatic pages, board Table and Timeline rows cached and windowed (Timeline grid draws only visible days), task-page geometry no longer redraws the page, memoised Geist fonts and due dates, capped board details and Inbox, old cache files pruned, fewer widget writes. `--demo-scale N` (Debug) for profiling long lists. `docs/audits/2026-11-21-performance.md`.
- 2026-11-21 — Liquid Glass motion pass (branch `claude/glass-motion-dc0419`): shared `TKMotion` tokens (iOS `TK.Motion`, Mac `MacTheme.Motion`), toolbar → sheet zoom for Quick add and Keni AI, swipe release with the finger's velocity and decay projection, spring thumbs and knob, one press modifier with a Reduce Motion dim, scoped row highlights and repeating animations, info-tip open/close, toast with one animation source, Mac panel sliding tab thumb. See `docs/audits/2026-11-21-glass-motion.md`.
- 2026-11-21 — Leftovers from the end-to-end pass: Bold Text for Geist, lazy board rows, Timeline day numbers at large sizes, swipe and info-tip rework, 44pt hit areas, Quick add layout, iOS 26 drop API, all soft-deprecated overlay/background calls, Inbox paging (`GET /api/v1/notifications?page_size=&before=`, not deployed), cards at 8 on web and apps. See "Leftovers, second pass" in `docs/audits/2026-11-21-end-to-end.md`.
- 2026-11-21 — End-to-end pass: six audits (SwiftUI, HIG, polish, memory, energy, Swift performance) and the fixes on iPhone, iPad, Mac native views, widgets, Live Activity and share extensions; web concentric corners. `docs/audits/2026-11-21-end-to-end.md`. Tests green on both simulators; simulator profiling clean.
- 2026-11-21 — Corner radii match the web on iPhone, iPad, Mac menu bar and the share extension (buttons, fields, segmented, checkbox, sheets, lists via `TKWebList`, forms via `WebFormStyle`); web `InfoTip` radius fixed. See "Corner radii match the web" in `docs/IOS_NATIVE_GLASS.md`.
- 2026-11-21 — iPad gets the bottom tab bar (owner's request), replacing the sidebar; workspace pages pushed as on iPhone; Settings is the native form on iPad too. See "After Phase 4" in `docs/IOS_NATIVE_GLASS.md`. Tests green on both simulators.
- 2026-11-21 — Phase 4 committed on `ios-polish`: San Francisco text styles for UI, Geist for headings, numbers and task titles, Apple's sizes on iPhone and iPad, `Appearance.swift` deleted; tests green. Then the Timeline's titles and the board composer's draft in Geist; screenshots sent.
- 2026-11-20 — Phase 3 committed on `ios-polish`: native controls, system lists with native swipes, task page as grouped sections; tests green.
- 2026-11-20 — Phase 2 committed on `ios-polish`: system sheets, alerts, menus and context menus; tests green.
- 2026-11-20 — Phase 1 committed on `ios-polish` (`2fbcd13`): TabView shell, system bars and toolbars, old shell deleted; push crash, iPad large-text hang, Team link and board-title fixes; tests updated and green.
- 2026-11-20 — iPhone/iPad Phase 1 of native iOS 26 chrome on `ios-polish`: system TabView shell (tab bar / iPad sidebar), system nav bars and toolbars, old custom shell deleted. Plan and status: `docs/IOS_NATIVE_GLASS.md`.
- 2026-11-20 — iPhone/iPad overhaul, first pass on branch `ios-polish` (board composer, back swipe, Settings sheet and top bars, type scale, motion, board drag and menus; `PhonePolishUITests`). Audit: `docs/audits/2026-11-19-ios-overhaul.md`.

- 2026-11-19 — Handoff created.
- 2026-11-18 — Landing page v3 work started (uncommitted on this Mac).
- 2026-11-16 — 1.2.06 released: web, Mac (notarized DMG with Sparkle) and TestFlight build 313.
- 2026-11-15 — 1.2.03, 1.2.04 and 1.2.05 released. Marketing site revamp.
