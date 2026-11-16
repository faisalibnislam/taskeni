# Cross-platform reliability follow-up — 15 November 2026

Local changes for Claude to review. No commit, push, deployment, version change, archive upload, or release was performed.

Baseline: `f64c3cff5fa98633cb921d70c4e3212e0458f7bc`, version **1.2.04**, local branch `mac-menu-bar-revamp`. A live `git ls-remote` check confirmed remote `main` and remote `HEAD` still pointed to that baseline. The previous release audit is `2026-11-15-app-quality.md` in this directory.

## Fixes

| Area | Failure | Change |
| --- | --- | --- |
| Mac account changes | Boards, tasks, inbox errors, and optimistic completion rollbacks could arrive after switching accounts and restore old state. | Session revisions invalidate old responses; changing credentials clears account-specific lists, default board, timer and badge. Quick Add also discards old results and drafts. |
| Mac polling and completion | An older refresh could overwrite a newer refresh or undo an optimistic task completion. Repeated clicks using an old row could double-count completion. | Per-resource request ordering, edit revisions, pending-write guards, and comparison with the current task state. Daily summaries use the guarded task refresh rather than assigning lists directly. |
| Native sign-out | Revoking an old token could finish after a new link and unlink the newly signed-in account. | Revocation checks the original server and token before unlinking; callers abandon obsolete cleanup. Pasting a manual token forgets old account labels while retaining the configured API endpoint. |
| iPhone/iPad offline tasks | The global queue could send another user's tasks with the next account's token, including another member of the same workspace. | Queue records now include API URL, user ID, and workspace ID. Display and automatic sends are scoped to that identity; token renewal does not orphan owned drafts. Unknown account identity retains the editor draft instead of claiming it was queued. |
| Offline storage | An unsuccessful file write still reported a task as “Saved offline.” | Enqueue now reports persistence failure and rolls back the in-memory insert, so Quick Add keeps the editor draft and shows the error. |
| Existing offline drafts | Older queue records have no trustworthy owner. | Preserve them, exclude them from automatic sends, and require a per-draft confirmation before sending with the current account. Failed writes during an account switch retain their original owner. |
| iPhone/iPad caches | A cache keyed only by workspace could expose a previous user's snapshot to another member of that workspace. | Cache files use a hash of the API URL and credential, never the raw token. Legacy snapshots are not displayed automatically. Legacy failed board-add drafts are recovered only after the server confirms matching user and workspace IDs; original retry keys are preserved. |
| Native Quick Add | Large text pushed actions out of reach; scrolling input could intercept a tap intended for Cancel. Token chips also overlapped at large text sizes. | Keep header and actions outside the scrolling fields and above their touch region. Stack actions at accessibility sizes, let chips/board controls grow with text, bound the multiline input, and retain the existing visual styling. Ignore cancelled label loads and account-obsolete create results. |
| Web and Mac web content | A later edit could overtake the remaining chunks of an earlier large save, e.g. editing the last task of a 401-task import before its creation had been submitted. | Queue whole saves in order, preserve immediate optimistic state, and keep the queue usable after a rejection. Stop remaining chunks when the account's controller unmounts; remount the controller when the user changes. |

The iPhone large-text failure was reproduced by XCTest, inspected in screenshots, and fixed in the form layout and hit testing. A scrim-layout experiment did not resolve it and was reverted. The final patch does not change the shared sheet implementation.

## Verification

| Check | Result |
| --- | --- |
| Web/backend Vitest | **882 passed, 1 skipped**, 55 files. Includes real controller tests for a 401-task import followed by an edit, and unmounting with queued saves. |
| TypeScript | `npm run typecheck` passed. |
| ESLint | Passed with **0 errors, 53 warnings (no lint errors introduced)**. |
| Production web build | `npm run build` passed. The restricted-sandbox attempt stalled; the ordinary local build completed. |
| Browser smoke test | Local production build, sample-data demo: Quick Add typing, natural-language date/priority, keyboard board selection, create, open created task, verify board/date/priority. No browser console errors. This does not prove authenticated server writes. Screenshot: `/private/tmp/taskeni-web-smoke.jpg`. |
| Version consistency | `npm run release:check` passed: 1.2.04 everywhere. |
| Shared Swift package | **82 tests passed**, including account/workspace/server isolation, legacy queue recovery, persistence failure, retained idempotency keys, concurrent flushes and mid-flush enqueue. |
| Mac app | Debug build and **4 hosted regression tests passed**: old-session replies/errors, reverse-order replies, stale polling/duplicate completion, and late failed edits. New target: `Taskeni-macOSTests`. |
| iPhone 17, iOS 27.2 | **8 unit + 5 UI tests passed**, including three large-text dismissal cycles. |
| iPad Pro 11-inch M5, iOS 27.2 | **8 unit + 5 UI tests passed**, including draft migration coverage and three large-text dismissal cycles. |
| Final iOS compile | Debug simulator build passed after the final shared-session metadata cleanup. Shared Swift and Mac tests were also rerun after that cleanup. |

The final native suite covers Quick Add from Home, retained draft and selected board across Close/Cancel, largest accessibility text size with a software keyboard, landscape, and task detail/date-picker presentation. The largest-text test repeats three times and exercises both Close and Cancel with one tap.

Local logs:

- `/private/tmp/taskeni-reliability-web-tests.log`
- `/private/tmp/taskeni-reliability-typecheck.log`
- `/private/tmp/taskeni-reliability-lint.log`
- `/private/tmp/taskeni-reliability-web-build.log`
- `/private/tmp/taskeni-reliability-kit.log`
- `/private/tmp/taskeni-reliability-mac-final.log`
- `/private/tmp/taskeni-reliability-iphone-verified.log`
- `/private/tmp/taskeni-reliability-ipad-verified.log`
- `/private/tmp/taskeni-reliability-ios-final-build.log`

Final simulator screenshot attachments are exported under `/private/tmp/taskeni-iphone-verified-screens` and `/private/tmp/taskeni-ipad-verified-screens`; each directory's `manifest.json` maps images to tests. Normal Quick Add and largest-text screenshots were inspected after the passing runs.

## Review and release handoff

1. Review the local diff, including the new tests and regenerated Xcode project. Version remains 1.2.04; use the existing release scripts only when a release is authorized.
2. Review account isolation and upgrades specifically: same-workspace account changes, token renewal, legacy offline-draft confirmation, and failed-draft migration. The first launch after this cache-format change needs an online refresh to rebuild the private snapshot and recover identifiable legacy failed drafts. Unowned offline tasks are preserved for manual recovery.
3. Before release, run signed builds and authenticated create/edit/retry tests on the intended test account. The authenticated local-backend UI suite was not rerun in this pass. No production data was created for verification.
4. Check physical iPhone/iPad on the minimum supported OS and current OS; VoiceOver, real keyboard/focus behavior, narrow iPad windows, and multiple windows. The simulator runs used iOS 27.2, not the minimum iOS 26.1. Shared iPad navigation state remains a separate area to validate; this patch does not refactor scene ownership.
5. Exercise Mac global Quick Add/hotkey, native menus and signed permissions; widgets, share extensions, push notifications and background delivery on real devices. The Mac tests validate the state model in the app host, not a complete menu-bar UI traversal.
6. Then follow the existing release process for signing, archive/export validation, version/build increment, TestFlight processing, and any web/Mac deployment. These steps were intentionally left to Claude.

This audit establishes the tested boundaries above; it is not evidence that every workflow or physical-device configuration is bug-free. The existing UI was preserved, with targeted accessibility and interaction corrections in Quick Add.

Reference consulted for the layout investigation: [Apple — Adding a background to your view](https://developer.apple.com/documentation/swiftui/adding-a-background-to-your-view), which explains how background and stack sizing differ and how safe areas protect controls from system UI.

## Review and 1.2.05 release — 15 November 2026

An independent review of the changes above, the fixes it made, and the release of **1.2.05** (build **304**) on web, Mac (direct download) and iPhone/iPad (TestFlight). Commits: `2d22dba` (reviewed changes plus review fixes), `d052355` ("1.2.05", tag `v1.2.05`, local only, per `scripts/release.mjs`). Remote `main` was still `f64c3cf` before the push.

### Review findings fixed

| Area | Problem found | Fix |
| --- | --- | --- |
| iPhone/iPad re-link | The cache key is now a hash of server + token, and `link()` clears data whenever it changes. "Link again" (`requestLink`) mints a new token for the same account, so unsent failed board drafts stayed in the previous token's snapshot file and were never shown again. | Snapshots record their server (`apiBase`). After the server confirms the user, recovery scans the other snapshot files and merges drafts only from files with the same user, workspace and server (or the old `host-workspace.json` name for caches without a server). It retires those files once the current snapshot is written, at most once per data revision. Tests: `testLegacyDraftRecoveryRequiresMatchingUserAndWorkspace` and `testRelinkedAccountRecoversDraftsFromItsPreviousTokenSnapshot`. |
| Default board on re-link | iOS `link()` and the Mac's new `refreshTokenState()` reset cleared the chosen default board on any token change. Before this patch it was kept for the same workspace. | Keep it when the workspace is unchanged. `refreshBoards` still replaces it if the account can't see it. Mac and iOS. |
| iPhone/iPad Quick Add retry | A create that failed with no verified account to queue under (or with a server error after reaching the server) used a fresh client key on the next tap, so a duplicate was possible. The Mac bar already reused its key. | `QuickAddView` keeps `(line, board, key)` and passes it to `AppState.add(_:boardID:clientKey:)` for an identical retry. Cleared on success. |
| Legacy offline drafts | The "Send with this account" button used icon `send`, which isn't in `TKIcons.json`, so it drew nothing. It was tappable but invisible. Found while driving the flow in the simulator. | Uses `upload`. New test `testEveryIconNameInTheAppIsDrawn` scans the app sources for `TKIcon`/`TKIconButton` names. It was confirmed to fail on `send` and pass on the fix. |

Reviewed without changes: offline queue ownership, owner-scoped flush and concurrent flush guard, persistence-failure rollback, credential-partitioned cache, sign-out revocation guard, Mac session/request/edit revisions and pending-edit guards, Quick Add session guards, web save queue (optimistic `_pendingOps` kept, rejection doesn't block later saves, unmount stops sends, `key={boot.userId}` exists). xcodegen regenerated `project.pbxproj` byte-for-byte, and the shared schemes are unchanged. `Taskeni-macOSTests` is only in the scheme's test action, and neither the Mac app nor the IPA contains an `.xctest`.

### Final checks (on the release candidate)

| Check | Result |
| --- | --- |
| `npm test` | 882 passed, 1 skipped (55 files), also rerun after the version bump |
| `npm run typecheck` / `npm run lint` | pass / 0 errors, 53 warnings (unchanged) |
| `npm run build` / `npm run release:check` | pass / "1.2.05 everywhere" |
| TaskeniKit `swift test` | 82 passed |
| `Taskeni-macOSTests` | 4 passed |
| iPhone 17 and iPad Pro 11" (M5), iOS 27.2 simulators | `Taskeni-iOSTests` **10 passed** and `LocalInteractionUITests` **5 passed** on each, final code |
| Authenticated `TaskeniUITests` (signed simulator build, local backend) | **6 passed** on iPhone |

Authenticated local-backend checks (local Convex, `TMPDIR=/private/tmp/claude-501/`; tokens for two users in `ws_seed_show` and one in another workspace, minted with `devSeed:appToken` and deleted afterwards):

- REST, two clients. The same `client_key` (body or `Idempotency-Key`) returned one task, TSK-400, three times. Another user with the same key got their own task. B saw A's edit, A saw B's move (list "Published"), B saw A's completion. A user in another workspace got 404.
- iPhone app, backend stopped. Quick Add showed "Saved offline", and the queue record carried server, user and workspace. A 1.2.04-style record without an owner was added to the file. After a restart, the owned task was sent **exactly once** (TSK-407) and the unowned one stayed. It was sent only after "Send with this account" → confirm (TSK-408), and the queue ended empty.
- Account change offline. Launching as user B (same workspace) with the backend down showed the offline state, not A's cached tasks. Relaunching as A offline showed A's own snapshot.

### Release

- **Web:** `d052355` pushed to `main` (fast-forward). Vercel production deployment `dpl_4D2pdwvoLaEDd8baZvi27UJbao3G` is READY; its build deployed Convex to `intent-heron-742` with no index deletions. taskeni.app and app.taskeni.app both serve it. Changelog and download pages show 1.2.05, and there were no runtime errors in the following hour. app.taskeni.app loaded Home, tasks and Inbox in an existing signed-in session with no console errors. Read-only: no production test account was available, so no production writes were made.
- **Mac:** `release-mac.sh --notes` (no `--publish`) built, notarized and stapled the app and DMG. Then the same files were uploaded with the script's own `vercel blob put` commands, so the published DMG is the validated one. Developer ID (7K32QQ2FX8), hardened runtime, production APNs, App Group, share extension 1.2.05 (304). `spctl` reports "Notarized Developer ID". The Sparkle signature verifies, and the signing key matches `SUPublicEDKey` in both the new and the installed app. The downloaded DMG matches SHA-256 `5e520b17…5f3a8` (3,711,251 bytes). The appcast at taskeni.app reports version 304 / 1.2.05; `/download/mac` → `mac/b304/Taskeni-1.2.05.dmg` after the 1-minute cache. The notarized app launched from the mounted DMG, stayed up and quit cleanly.
- **iPhone/iPad:** `testflight-ios.sh` (validate only) passed ("VERIFY SUCCEEDED with no errors"). The same IPA was uploaded with the script's `altool --upload-app` command (delivery `dc4105d0-9912-4708-be18-cb6baa963961`). It's universal (device families 1, 2), 1.2.05 (304) for the app, share extension and widgets, with production APNs. App Store Connect: **VALID**, not using non-exempt encryption, minimum iOS 26.1, internal state **IN_BETA_TESTING**. The "Internal TestFlight" group has access to all builds. Nothing was submitted to external testing or the App Store.

### Not verified

- Physical iPhone/iPad, minimum OS (no iOS 26.1 simulator runtime installed), VoiceOver, hardware keyboard, narrow iPad windows and multiple windows. Simulator evidence only, on iOS 27.2.
- Mac global Quick Add hotkey, native menus and the menu bar UI by hand. No desktop-control tool was available, so only launch, stability and quit were checked. Sparkle's in-app update from the installed 1.2.02 wasn't run, to avoid replacing the installed app. The feed, signature and key match were verified instead.
- Widgets, share extension, deep links, push and background delivery weren't exercised.
- Token renewal on a real device, and sign-out racing a new sign-in, are covered by unit tests and review only.
- Production sign-in with a dedicated test account. There isn't one, and the local credentials must not be used in production.
