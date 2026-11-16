# iPad and iPhone UI review and the 1.2.06 release (2026-11-16)

The user reported, from a real iPad Air (4th generation, iPadOS 27.2), that the keyboard hid what they were typing and that the iPad app was "a mess". Three screenshots followed: the Inbox card's actions wrapping onto a second row, a blank band in the Team › Boards sheet, and the task page's sidebar and comment bar in landscape. This records the fixes, how they were checked and the 1.2.06 release (build **313**).

## Fixes

Commits on `main`, all landed in 1.2.06: `1830175`, `aa9c558`, `5e1152f`, `c01cecc`, `e03c63c`, `43f12e9`, `34e2a72`; release `64cef77`.

| Area | Problem | Fix |
| --- | --- | --- |
| Board, landscape | A list's Add task field sat completely behind the keyboard: the board header took all but a sliver of the height above it. | While that field has the keyboard and the lists have less than two cards of room, the header steps aside, and the composer scrolls back into view (`BoardScreen`, `BoardColumnsView`, `BoardStore.composingInList`). |
| Board header, portrait | The name read "Conten…" and the buttons "Invi…" and "Ne…". | `ViewThatFits`: the people go first, then the button labels. |
| Quick Add (iPad) | 620pt tall with a ~255pt blank band; the Board field cut by the buttons in landscape. | The dialog ends where its form does; the form scrolls under the buttons, with a hairline, when the keyboard leaves too little room. |
| Settings forms | A focused row was half behind the keyboard. | A bottom margin kept clear of the content (`WebFormStyle`). |
| Search, Reports | Title shown twice in the sidebar layout. | `webPageChrome()` for pages that draw their own title. |
| Top bar | "Sear…" beside the sidebar in portrait; "As…"/"Ad…" and a badge over the inbox icon at accessibility sizes; "Task / eni" in the sidebar. | The search label shortens, the actions become icon buttons at accessibility sizes, the badge's text size is capped, the brand stays on one line. |
| Inbox card (reported) | Actions wrapped into a second, right-aligned row; the time sat alone at the card's far edge. | One row: Mark read and Archive drop to icon buttons first (labels to VoiceOver and the pointer); the time follows its line and keeps its words together. |
| Sheets (reported) | Team › Boards had a blank band above "Find a board"; on iPad every sheet was a full-width strip around a 560pt column. | The height cap only shrinks to short content and waits for the content's height; in regular width sheets are centred cards (HIG `sheets.md`: "Prefer using the page or form sheet presentation styles in an iPadOS app"). |
| Task page (reported) | The sidebar stopped above the home indicator on a cut-off row; the comment bar started at the sidebar's edge; content was sliced under Back. | The sidebar runs to the screen's foot with a fade; the comment field floats in the content column on a fade of the page; content fades under the Back bar. |
| Team pages | 16pt from the sidebar, running almost to the edge. | The 32pt iPad margins of every other page. |
| Large text (iPhone, iPad) | Task property labels broke mid-word; "At a glance" and "All boards" broke a letter at a time; the task key wrapped. | Labels stack above values; buttons move under titles at accessibility sizes; the key is `fixedSize`. |
| Board timeline | One-day bars showed a lone "…". | Bars narrower than 64pt show no title (it's in the list and in VoiceOver). |
| Debug sample data | `--demo-data` still read the device's real token: on a device signed in to production, the sample screens queried the real account, and a failed bootstrap could sign it out. | Sample data uses a token store detached from the Keychain; push registration is skipped. Release builds don't contain this code. |

## Verification

- **New UI tests:** `IPadLayoutUITests` (11, iPad only, screenshots kept) and an opt-in `ScreenTourUITests` (`TEST_RUNNER_TASKENI_TOUR=1`) that photographs every section, board view and task sheet in both orientations. Each new layout test was run against the code before its fix and failed there.
- **iPad Air 11" (M4) simulator, iOS 27.2:** all 16 iPad UI tests (11 layout + 5 local interaction) and 10 unit tests pass.
- **iPhone 17 simulator:** the full suite passes; the 6 signed-in `TaskeniUITests` passed against the local backend with local accounts.
- **Real iPad ("Priya's iPad Air"):** all 16 iPad UI tests pass, including the four on-screen keyboard checks (board Add task in landscape and portrait, Quick Add in landscape, Settings › Job title in landscape). Two tests first failed from test timing (a tap while the dialog was still moving; the Inbox opening on the device's remembered Archive tab) and were fixed in `34e2a72`. While a Mac's developer tools are connected iPadOS treats it as a hardware keyboard, so the keyboard tests skip rather than fail when only the shortcut bar shows.
- **Release checks:** web 882 passed, 1 skipped (55 files); typecheck pass; lint 0 errors (53 warnings, unchanged); `next build` pass; `release:check` "1.2.06 everywhere"; Swift package 82 passed; Mac tests 4 passed; xcodegen reproduces the project.

## Release 1.2.06

- `node scripts/release.mjs patch` → **1.2.06**, release commit `64cef77`, build **313**, tag `v1.2.06` (local only). Pushed `6076d19..64cef77` to `origin/main` as a fast-forward; local `main` matches.
- **Web:** Vercel production deployment `dpl_3EFKsdXHbYPAYgaozmLVFkgY5s2i` is READY and aliased to taskeni.app and app.taskeni.app. The home page and changelog show 1.2.06. No runtime errors in the following hour.
- **Mac (direct download):** `release-mac.sh --publish` built 1.2.06 (313): Developer ID (7K32QQ2FX8), hardened runtime, production APNs, App Group, share extension 1.2.06 (313), no test bundles. Notarization accepted the app and the DMG; both are stapled, and `spctl` reports "Notarized Developer ID". Published to Vercel Blob as `mac/b313/Taskeni-1.2.06.dmg` (SHA-256 `406a5d5d…1ac2fb`, 3,687,243 bytes), `mac/appcast.xml` (build 313) and `mac/latest.json`. The downloaded DMG matches the checksum and its EdDSA signature verifies with the "taskeni" key; the new app carries the same `SUPublicEDKey` as the installed one. `/download/mac` redirects to the new DMG and /download shows 1.2.06. The app launched from the mounted DMG, stayed up and quit cleanly. The Mac app has no functional changes in this release (notes say so).
- **iPhone/iPad:** `testflight-ios.sh --upload` validated ("VERIFY SUCCEEDED") and uploaded 1.2.06 (313), delivery `5f4e86a3-e70e-4d7b-9b36-edb1396fbd65`. Universal (device families 1, 2), app and both extensions 1.2.06 (313), production APNs. App Store Connect: **VALID**, not using non-exempt encryption, minimum iOS 26.1, internal **IN_BETA_TESTING**; "Internal TestFlight" has access to all builds. External state READY_FOR_BETA_SUBMISSION, not submitted; nothing submitted to the App Store.

## Not verified

- Split View, Slide Over and Stage Manager narrow windows (no way to resize iPad windows in the simulator here).
- Dark mode and VoiceOver.
- iPhone landscape only partly: XCUITest screenshots come out cropped in landscape.
- Keni AI, Reports and Team charts have no sample data, so only their layout was checked.
- Sparkle's in-app update from the installed Mac app wasn't run, to avoid replacing it; the feed, signature and key were verified instead.
