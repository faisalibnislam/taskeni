# Taskeni interaction audit and local fixes — 15 November 2026

Scope: iPhone, iPad and the app portion of the web client. Preserve Taskeni's sage palette, Geist type, cards, sidebar and floating navigation. Existing marketing-site changes belong to other work and were left intact. The audit pass itself made no production change, push, deployment, signing change or TestFlight upload; the release review that followed is recorded in [Release review and 1.2.03](#release-review-and-1203) at the end.

## Assessment

The visual system is coherent. The higher-impact weaknesses are in interaction and state handling: quick capture is buried on iPhone; custom sheet gestures compete with content; stale requests and whole-board rollbacks can undo what the person just did; navigation can carry a task from one board into another. The iOS app now uses native screens under `apple/App`, despite the older `apple/README.md` describing a web-shell architecture.

This was a source audit with local build, synthetic network regression tests, sample-data simulator tests and a browser check. It is not a claim of complete Things/Trello feature parity or production release certification.

## Research and acceptance criteria

- [Things gestures](https://culturedcode.com/things/support/articles/2803582/) and [moving items](https://culturedcode.com/things/support/articles/9651894/): capture and moving work should be direct; scrolling must not accidentally dismiss an editing surface.
- [Things keyboard shortcuts](https://culturedcode.com/things/support/articles/2939808/): iPad keyboard navigation must reach the intended screen, with predictable Quick Find and New Task actions.
- [Trello iOS troubleshooting](https://support.atlassian.com/trello/docs/troubleshooting-for-the-ios-app/): offline edits and synchronization state matter; a UI that appears saved must not quietly lose work. This is a reliability benchmark, not evidence that Trello never has sync failures.
- [Apple touch guidance](https://developer.apple.com/design/tips/) and [adaptive layout](https://developer.apple.com/design/human-interface-guidelines/layout): preserve readable content, safe areas and usable touch targets. The added phone capture control has a 44-point hit area.
- [WAI modal dialog pattern](https://www.w3.org/WAI/ARIA/apg/patterns/dialog-modal/): focus enters the dialog, remains inside, and returns to the opener; Escape dismisses one layer.

## Fixes

| Severity | Evidence and impact | Local change |
| --- | --- | --- |
| High | `BoardStore.load` replaced optimistic tasks with every polling response; `move`/`setDone` restored the entire old array after any failure. | Reject stale loads using request/edit revisions, suppress polling replacement while edits are pending, and roll back only the affected task. Block duplicate writes to the same pending task. |
| High | Failed inline task creation removed its temporary card after the composer had cleared. | Keep the original text, list and explicit due date in a visible Retry panel; persist failed drafts in the workspace cache. |
| High | `clearData` left task-detail cache and task-focus/draft state behind; earlier requests could populate a newly switched account. | Clear task/draft/navigation state, reject obsolete home/boards/inbox/people/task reads, clear disk cache on web sign-out, and prevent old board stores from publishing failed drafts into a new session. |
| High | Task-property saves could overlap, and a reload after failure could erase an unsaved title. | Serialize property writes; distinguish the last server title from the current text; deduplicate pending title saves and submit when leaving detail. |
| Moderate | `openBoard` on iPad changed the root board but retained the old task path. | Clear the board stack before opening another sidebar board. |
| Moderate | Search left old results tappable during new requests; a cancelled request's defer could clear the next request's spinner. | Clear obsolete hits immediately, debounce cancellably, and apply results/errors only to the current query. |
| Moderate | The entire sheet had a downward dismissal gesture; cancelled row swipes could execute an armed completion action. | Restrict sheet dismissal to the grabber and make gesture cancellation close the row without running its action. |
| High | Expanding Quick Add board selection and choosing Website froze the iPhone app at 100% CPU. A process sample showed repeated SwiftUI layout; the parent sheet resized an already bounded form while its inline picker collapsed. | Quick Add now owns its bounded scroll area and opts out of the parent sheet’s competing auto-sizing. |
| Moderate | iPhone capture required opening a board. | Add a matching plus control to the existing top bar; keep the workspace label flexible so it fits. |
| Moderate | Closing Quick Add discarded unfinished text. Its full-screen backdrop was exposed as another “Close” accessibility button overlapping the panel; the original test tapped it instead of the visible close control. | Retain draft text and board as they change; hide the decorative backdrop from accessibility, identify the real Close/Cancel/board controls, end editing before dismissal, and use a single presentation binding. |
| Moderate | Drag/drop indices came from filtered cards, but moves used the unfiltered list. Drops accepted unrelated text. | Resolve the destination against actual sibling IDs and reject unknown/pending task IDs. |
| Moderate | BoardStore displayed subtasks as independent board cards. | Filter child tasks from board-level views, matching the existing parent-task model. |
| Moderate | iPad displayed a ⌘K search hint without a matching command; commands could leave old stacks open. | Add Quick Find on ⌘K, route compact search to its sheet, and use root navigation for Home/Inbox/Boards. |
| Moderate | Web dialogs had no focus trap or height limit; task modal used an inline drawer that bypassed dialog behavior. Global Escape could close a dialog before its picker. | Shared modal focus stack and scroll lock, dynamic viewport height, task-modal integration, portal ownership, and one-layer Escape handling. |

## Quick Add follow-up correction

The earlier diagnosis of an invisible presentation layer was not confirmed. A screenshot captured immediately after the alleged dismissal showed Quick Add still visible. The test had chosen the full-screen backdrop's “Close” accessibility element; its activation point overlapped the panel. The final implementation removes that overlapping accessibility element and the regression targets the actual controls. The test now checks opening from Home, typing, Close/reopen, changing boards, Cancel/reopen, draft retention, and board retention. Final device results are recorded below.

## Verification

- Web: **877 passed, 1 skipped** across 53 test files (`npm test -- --run`).
- Web: `npm run typecheck` and `npm run build` passed. Targeted ESLint reported no errors; 16 existing controller warnings remain.
- Shared Swift package: **75 tests passed** (`swift test --package-path apple/TaskeniKit --scratch-path /private/tmp/taskeni-kit-tests`).
- Native final build and UI checks: **3 UI tests passed on iPhone 17 and 3 on iPad Pro 11-inch (M5)**, using iOS 27.2. They verify opening Quick Add from Home, typing, Close/reopen, changing boards, Cancel/reopen, retained text and board, plus task-detail/date-picker behavior. No failures remain in this sample-data suite.
- Native state regressions: **all 6 passed on both devices**, including filtered reordering, stale-poll protection, independent rollback, failed-create draft retention, and navigation.
- Browser: verified focus enters Quick Add, Shift-Tab wraps, a board picker remains usable, Escape closes the picker first and the dialog second, and focus returns to the opener. At 390 × 844, the dialog remains within the viewport. This was the sample-data app, not a live account.
- `git diff --check` passes for the changed app, design-system and audit files. A pre-existing marketing CSS whitespace warning is outside this scope.

Evidence: [iPhone Quick Add](2026-11-15-evidence/iphone-quick-add.png), [iPad Quick Add](2026-11-15-evidence/ipad-quick-add.png), [web phone dialog](2026-11-15-evidence/web-phone-dialog.jpg), [iPhone date picker](2026-11-15-evidence/iphone-date-picker.png), [iPad date picker](2026-11-15-evidence/ipad-date-picker.png).

Final native logs: `/private/tmp/taskeni-quickadd-iphone-final.log` (3 UI tests), `/private/tmp/taskeni-quickadd-iphone-verified.log` (6 state regressions passed before the board-picker freeze was reproduced), and `/private/tmp/taskeni-quickadd-ipad-final.log` (6 state regressions and 3 UI tests on the final build). The board-selection layout sample is `/private/tmp/taskeni-quickadd-board-sample.txt`.

Final result bundles:
- iPhone: `/private/tmp/taskeni-audit-build/Logs/Test/Test-Taskeni-iOS-2026.11.15_11-49-27-+0600.xcresult`
- iPad: `/private/tmp/taskeni-audit-build/Logs/Test/Test-Taskeni-iOS-2026.11.15_11-51-13-+0600.xcresult`

Earlier web/package logs: `/private/tmp/taskeni-web-tests-final.log`, `/private/tmp/taskeni-typecheck-final.log`, `/private/tmp/taskeni-web-build.log`, `/private/tmp/taskeni-kit-tests-final.log`.

## Release handoff for Claude

1. Read this report and inspect the diff. Preserve all unrelated marketing-site changes already present in the checkout; stage only the intended app changes or coordinate with their owner.
2. Local `next dev` also appended its generated Next.js guidance block to root `AGENTS.md`; review that tooling-generated addition separately. The Xcode project and shared iOS scheme were regenerated from `apple/project.yml` to include `Taskeni-iOSTests`. The new regression tests use a controlled transport and require no token.
3. Run the existing authenticated `TaskeniUITests` against a local/staging backend with `TEST_RUNNER_TASKENI_TOKEN` supplied securely. These are distinct from `LocalInteractionUITests`, which use sample data.
4. Before TestFlight, verify real sign-in, create/edit/move/complete with a second client, offline/reconnect, switching accounts/workspaces, keyboard dismissal, rotation/narrow iPad windows, accessibility text sizes and VoiceOver. Confirm the lowest supported iOS version (26.1), since available simulator runtime here is 27.2.
5. Build a signed Release archive and perform the normal release/version checks. This audit did not change version numbers or invoke the TestFlight script.

### Repeatable simulator check

```sh
xcodebuild -project apple/Taskeni.xcodeproj -scheme Taskeni-iOS \
  -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:Taskeni-iOSTests \
  -only-testing:Taskeni-iOSUITests/LocalInteractionUITests \
  CODE_SIGNING_ALLOWED=NO test
```

Repeat on an iPad destination. The sample-data tests make no production writes. The Quick Add interaction blocker is cleared by the passing runs above. These tests do not replace authenticated create/sync checks or a signed release archive.

## Remaining limitations

- Board collaboration still polls every 20 seconds. No realtime subscription redesign was attempted.
- Failed board-create drafts are explicitly retried. Ambiguous network timeouts still need server idempotency work before promising exactly-once delivery.
- This is not a complete offline mutation system: quick-add has its existing queue, while other mutations need connectivity. Full offline board editing remains a larger feature.
- Some Inbox flag/undo paths still use `try?` and need a dedicated reconciliation pass; this report does not claim every mutation in the app has been hardened.
- Global `AppState`/router sharing across multiple iPad windows remains an architectural constraint. This pass fixes within-window board navigation; independent multiwindow navigation requires a separate change.
- Full accessibility certification, physical-device performance, APNs, widgets, share extension behavior and production authentication were not validated by sample-data tests.

## Release review and 1.2.03

A second, independent review before TestFlight. It re-read the diff rather than trusting the report above, ran every suite again on the final commit, used the local backend for authenticated and smoke checks, and then released.

### Additional findings and fixes

| Severity | Finding | Fix | Coverage |
| --- | --- | --- | --- |
| High (duplicates) | `OfflineQueue` is an actor, so it is re-entered at every `await`. Two overlapping flushes (coming back online while the app becomes active, a retry, a re-link) each iterated the same pending item and created it twice. Verified: the old code sent 2 requests for 1 queued task. | One flush at a time; the running flush also picks up items added or retried meanwhile; the queue is saved after every sent task so a crash mid-flush can't resend it. | `overlappingFlushesSendEachTaskOnce`, `flushPicksUpItemsAddedWhileSending` (both fail on the old code) |
| Moderate (web regression from the audit) | The task modal's new focus trap pulled focus out of anything rendered beside it: the file preview, the ⌘K palette, context menus. Escape with a file preview open closed the task underneath and left the preview on screen. | The file preview is now a modal layer (Escape and Tab stay in it, focus returns to the attachment). `modalFocus` leaves focus and keys alone inside other dialog, menu, picker and Keni layers, and ignores the Escape that ends an IME composition. | Browser check on `/demo`: preview Tab stays inside, Escape closes only the preview, focus returns to the opener; ⌘K over an open task keeps typing in the palette, Escape closes only the palette. |
| Moderate (isolation) | After a workspace switch the old workspace's default board name stayed in preferences. A new, empty workspace showed Quick Add's board as "Product roadmap" from the previous workspace; the share extension reads the same value. | Clearing the default board also clears its stored name. | `testClearingDefaultBoardForgetsItsName`; re-checked in the simulator. |
| Low (isolation) | The hidden "Paste a token" setting replaced the token but kept the previous account's home, inbox, boards, cache and open board stores. | It now clears data and the cache and starts a new session revision, as switching workspace does. | Code review. |
| Low (duplicates) | After a successful create, Quick Add relied on an `onChange` to forget the draft; if the sheet closed first, reopening could offer the sent text again. | The draft is cleared explicitly on success. | Smoke check: create, Add another, close, reopen. |
| Test only | `testSearchFindsTasks` tapped `buttons["Search"]`, which matches every alive tab page's top bar. The authenticated suite drives the phone tab bar, so it failed on iPad instead of skipping. | Tap the on-screen `topbar.search`; skip the token suite on iPad with a reason. | Both devices below. |

Reviewed without change: stale-poll protection and per-task rollback in `BoardStore`, pending-edit blocking, failed-add drafts, data revisions on account switch, serialized task-property saves and title preservation, filtered drop positions, sidebar board navigation, ⌘K/⌘F routing, cancellable search, swipe cancellation, the single-binding Quick Add cover, and the web dialog/picker Escape order.

### Verification on the release commit (`300d10f`)

Web checks ran in a clean worktree of the release commit, so the uncommitted marketing changes in the main checkout were not part of them.

- Web: `vitest run` **877 passed, 1 skipped** (53 files); `tsc --noEmit` passed; `next build` passed; ESLint on the changed files **0 errors** (16 existing warnings in `controller.jsx`); `git diff --check 3fb3e77..300d10f` clean.
- `swift test --package-path apple/TaskeniKit --scratch-path …`: **77 passed** (75 before plus the 2 queue tests).
- iPhone 17, iOS 27.2 simulator, signed Debug build:
  - `Taskeni-iOSTests`: **7 passed**.
  - `TaskeniUITests` (authenticated, local backend at `127.0.0.1:3213`, dedicated local test workspace "Rui's team", token passed through `TEST_RUNNER_TASKENI_TOKEN` from a private file, never printed; logs contain no token): **6 executed, 6 passed**, none skipped.
  - `LocalInteractionUITests`: in the full final run all 3 failed with "Critical process xctest crashed" while a production build ran beside them (test-runner crash, not an app crash). Rerun alone: 2 passed, and `testQuickAddRetainsDismissedDraft` failed once (see Known intermittent). Then `-test-iterations 3`: **9 of 9 passed**.
- iPad Pro 11-inch (M5), iOS 27.2: `Taskeni-iOSTests` **7 passed**, `LocalInteractionUITests` **3 passed**, `TaskeniUITests` **6 skipped** (phone navigation).
- `npm run release:check`: ✓ 1.2.03 everywhere. `xcodegen generate` reproduces the checked-in project and scheme byte for byte, so `Taskeni-iOSTests` is in the shared scheme; test bundles are not in the archive.
- An earlier run built with `CODE_SIGNING_ALLOWED=NO` left the app on Welcome, because the debug `--token` can't be stored in the Keychain without entitlements. The suites above use simulator signing.

### Known intermittent

`testQuickAddRetainsDismissedDraft` failed once in 7 runs on iPhone. Right after typing, one tap on ✕ ended editing but left Quick Add open (screenshot in `iphone-local-final.xcresult`). Single taps by hand closed it every time, and the draft is kept either way. It is recorded here rather than blocking the release; if testers see it, the next step is to look at the tap arriving while the keyboard is still settling.

### Release smoke checks (simulator, local backend)

These were run in the iPhone 17 simulator against the local Convex backend (Debug build, `--server local`). None of them ran on a physical device.

| Check | Result |
| --- | --- |
| Email sign-in (local test account from `scripts/dev-test-accounts.json`, pasted from the pasteboard, never typed into the transcript) | Passed; landed in the account's workspace with no data from the previous account. |
| Sign-out | Passed; the device token is revoked on the server (old token → HTTP 401), and the on-device cache folder is removed. |
| Workspace switch | Passed; created a local "Release smoke" workspace, switched to it and back. No boards, Quick Add board or drafts leaked across (after the default-board fix). |
| Quick Add from the top-bar + | Passed; "tomorrow !high" parsed to Tomorrow + High; the server shows exactly one TSK-17 due 2026-11-16, priority high. |
| Add another; close/reopen with draft and board | Passed. |
| Offline capture, reconnect, retry | Passed; stopped the backend, "Saved offline", restarted it and foregrounded the app; the server shows exactly one TSK-18. |
| Create, edit, move, complete with a second client (REST API) | Passed; a rename made through the API showed on the board. A drag to "Doing", a title edit followed immediately by Mark complete: the server has the new title, done, in "Done". |
| Search, navigation, keyboard dismissal | Passed via `testSearchFindsTasks`, task open/back tests and Quick Add (Return submits; dragging down dismisses the keyboard). |
| Rotation | Passed; landscape Home lays out in two columns with the top bar intact. |
| Larger text (accessibility XL) | Usable but imperfect: Quick Add grows taller than the space above the keyboard, its title runs under the status bar, and Cancel/Create sit behind the keyboard until it is dismissed. The 620-pt fixed-size cap predates this work. Follow-up. |
| Push | Partly checked: a simulated APNs payload is delivered and shown after allowing notifications. Opening it from the cover sheet couldn't be driven with injected taps; the same `/b/…/t/…` route opened via `taskeni://open?path=…` shows the right task (TSK-2338). |
| Widgets, share extension | Not exercised interactively. Their identifiers, App Group and signing are checked in the archive below. |
| VoiceOver | Accessibility tree only: the real Close/Cancel/board controls and tab buttons are labelled and the Quick Add backdrop is hidden. No VoiceOver session was run. |
| Narrow iPad windows, iPad keyboard shortcuts | Not driven; iPad covered by the automated suites only. ⌘K/⌘F routing is covered by unit tests. |
| Minimum iOS 26.1 | Not tested: only iOS 27.2 simulator runtimes are installed. App Store Connect reports min OS 26.1 for the builds. |

### Release

- **Version 1.2.03, build 296** (Small Update via `node scripts/release.mjs patch`; the build number is the commit count; App Store Connect's previous latest was 1.2.02 (282)). `npm run release:check` passes.
- Commits on `main`: `99ef3ec` (fixes and tests) and `300d10f` (`1.2.03`: VERSION, package files, Apple MARKETING_VERSION, changelog). Pushed `3fb3e77..300d10f` to `origin/main` as a fast-forward. This push triggers the usual Vercel deploy of the web fixes. It contains no `convex/` changes, and the deploy itself was not checked here. Tag `v1.2.03` points at `300d10f` and stays local, per the project's versioning rule that tags are never pushed.
- Archive and IPA: `apple/build/testflight/Taskeni-iOS.xcarchive` and `apple/build/testflight/Taskeni.ipa`, built by `bash apple/scripts/testflight-ios.sh` from `300d10f` (validated, then rebuilt and uploaded by `--upload` from the same commit).
- Checked in the IPA: `app.taskeni.ios`, `.share` and `.widgets`, all 1.2.03 (296), signed "Apple Distribution: Abu Mohammad Faisal (7K32QQ2FX8)" with App Store profiles (no device lists). App Group `group.app.taskeni` and keychain group `7K32QQ2FX8.app.taskeni.shared` on all three; `aps-environment` production on the app; `get-task-allow` false; minimum iOS 26.1; production endpoints (`app.taskeni.app`, `intent-heron-742.convex.site`); the Debug-only demo data is compiled out.
- App Store Connect: validation "VERIFY SUCCEEDED with no errors"; upload "UPLOAD SUCCEEDED", delivery `9edf86ad-7a23-4f40-8ef0-40daa991ec17`. Processing finished in about 2 minutes: build 296 is **VALID**, `usesNonExemptEncryption` false (from `ITSAppUsesNonExemptEncryption` in the project, so no compliance question is pending), internal state **IN_BETA_TESTING**. The only tester group, "Internal TestFlight", is internal with access to all builds and auto-notify on, so its testers have the build. External testing and App Store submission were not touched.

### Remaining limitations and follow-ups

- Quick Add at accessibility text sizes is taller than the space above the keyboard (pre-existing 620-pt fixed-size cap); Return and keyboard dismissal keep it usable.
- Intermittent: one Close tap right after typing sometimes only ends editing (1 in 7 automated runs).
- Not run: physical device, iOS 26.1, a VoiceOver session, narrow iPad windows, iPad hardware-keyboard shortcuts, widgets and the share extension interactively, opening a real push from the lock screen.
- Ambiguous network failures (timeouts after the server received a create) can still duplicate a task on retry: the API has no idempotency key. The flush race above is fixed; this needs server work.
- Tasks queued offline stay on the device across sign-out (as the sign-out dialog says). They are sent with whichever account is signed in next; a board in another workspace is refused and stays listed as failed.
- The earlier limitations above (20-second board polling, partial offline support, shared iPad multiwindow state) still apply.
- Local test data: the local backend now has a "Release smoke" workspace (Priya), TSK-17/TSK-18 in "Rui's team" and the UI tests' tasks. None of this is in production.

## 1.2.04: retry-safe creates and the all-platform release

Follow-up to the limitations above, released the same day as 1.2.04.

### Changes

- **Retry-safe task creates** (`571ddaa`). `POST /api/v1/tasks` accepts `client_key` (or an `Idempotency-Key` header). `agent.createTask` records each key in a new `createKeys` table (per user, kept 7 days, pruned nightly by the `prune task create keys` cron). A repeat returns the task it already made; a repeat after that task was deleted is refused instead of recreating it.
  - The apps pick one key per task and resend it on every retry: Quick Add's strict retry, a Quick Add that timed out and was queued (the queue item's id is the key), the offline queue flush, Retry on a board's failed add, and pressing Return again on the same text in the Mac menu bar.
  - Share extensions and Siri make a single attempt; each gets its own key.
- **Marketing site revamp** (`17bfdc6`), from the earlier site session, committed after the build and tests passed. Plus `.gitignore` and the Next.js block in `AGENTS.md`.
- **Truthful app availability** (`6915804`). The iPhone/iPad app isn't on the App Store yet (App Store Connect: version 1.0 "Prepare for Submission"). The new site said "Live now" and "search Taskeni in the App Store". Those claims now follow `APP_STORE_URL` in `src/site/ui.tsx`: until it's set, the site says Mac is available and iPhone/iPad are coming soon. The install help article is plain text and needs a manual edit when the app goes live.

### Verification

- **Backend:** new convex-test case (same key → same task; another person's key → new task; deleted → refused; bad key → refused; pruning). Fails on the old code.
- **Local end to end:** two `POST /tasks` with one `client_key` returned the same TSK-2339; the header form returned it too; a create without a key made TSK-2340.
- **Swift package:** 79 passed. New: one key for both Quick Add attempts, a queued item keeps the timed-out create's key, and the same create can't be queued twice.
- **Web:** 878 passed, 1 skipped; typecheck and `next build` pass with the site revamp; ESLint 0 errors; `git diff --check` clean.
- **iPhone 17 / iPad Pro 11" (iOS 27.2 simulators):** Taskeni-iOSTests 7/7 and LocalInteractionUITests 3/3 on each. The 6 signed-in TaskeniUITests passed on iPhone against the local backend.
- **Mac:** Debug build compiles.
- Local backend note: in this app's sessions the default temp folder is too long for the Convex local backend's Node socket ("listen EINVAL … .executor.sock"). Start it with a short `TMPDIR` (the `convex` entry in `.claude/launch.json` already sets `/tmp`).

### Release

- `node scripts/release.mjs patch`: **1.2.04**, release commit `0a02c9a`, build number 301. Tag `v1.2.04` is local only.
- Pushed `9e8da57..0a02c9a` to `origin/main`; the local `main` branch now matches.
- **Web and backend:** Vercel production deployment `dpl_2o1biCNsf8J4B8R1AX7BxSJw1PYY` is READY and aliased to taskeni.app and app.taskeni.app. Its build deployed Convex production (`intent-heron-742`) and added the two `createKeys` indexes. The site serves 1.2.04 with the "coming soon" copy.
- The earlier 1.2.03 deploys (`300d10f`, `9e8da57`) were checked as READY too.
- **iOS:** `bash apple/scripts/testflight-ios.sh --upload` from `0a02c9a` validated ("VERIFY SUCCEEDED") and uploaded 1.2.04 (301), delivery `f8b66ddd-ea4a-4d2f-9661-29077bd3ac6c`. App Store Connect reports it **VALID**, encryption exempt, minimum iOS 26.1, internal **IN_BETA_TESTING**; "Internal TestFlight" has access to all builds. No external testing or App Store submission.
- **Mac (direct download):** `bash apple/scripts/release-mac.sh --publish` built 1.2.04 (301) with Developer ID (team 7K32QQ2FX8) and hardened runtime. Notarization accepted the app and then the DMG; both are stapled and `spctl` reports "Notarized Developer ID". The DMG is EdDSA-signed for Sparkle and published to Vercel Blob (`mac/b301/Taskeni-1.2.04.dmg`, `mac/appcast.xml`, `mac/latest.json`). After the site's one-minute cache, taskeni.app/mac/appcast.xml offers build 301, taskeni.app/download/mac redirects to the 1.2.04 DMG, and /download shows "Version 1.2.04". Installed copies update on their next daily check.
- **Mac App Store:** none. The project has no App Store (sandboxed) Mac configuration or app record; the Mac app ships only as the direct download.

### Remaining limitations and follow-ups

- The Mac menu bar redesign (`3fb3e77`) reaches Mac users for the first time in this release. It was built and signed here but not driven by hand in this review.
- The iOS app isn't submitted to the App Store. When it's live, set `APP_STORE_URL` in `src/site/ui.tsx` and update `src/site/content/help/getting-started/install-taskeni-as-an-app.md`.
- Other limitations from the 1.2.03 list still apply, except the duplicate-create one, which this release fixes. Physical device, iOS 26.1, VoiceOver, Quick Add at accessibility text sizes and the intermittent Close tap are unchanged.

## 1.2.05

The reliability review and the 1.2.05 release (build 304, web, Mac, TestFlight) are recorded in `2026-11-15-cross-platform-reliability.md` → "Review and 1.2.05 release".

## 1.2.06

The iPad and iPhone UI review and the 1.2.06 release (build 313, web, Mac, TestFlight) are recorded in `2026-11-16-ipad-iphone-ui.md`.
