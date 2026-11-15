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
