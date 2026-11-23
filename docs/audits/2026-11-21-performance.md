# End-to-end iOS performance pass (2026-11-21, evening)

Branch `ios-polish`, after the leftovers, the dark-mode fix and the Liquid Glass motion pass (`cba92a7`). This covers the iPhone and iPad app: memory, energy, Swift and SwiftUI performance. No device was connected (the iPad Air showed as unavailable), so everything was profiled on the iOS 27.2 simulator, as the owner chose for the earlier pass.

## How it was done

1. **Audits.** Four read-only audits ran on the current code: memory, energy, Swift performance and SwiftUI performance. Each skipped what `2026-11-21-end-to-end.md` had already fixed or kept.
2. **Fixes.** Three parallel fix streams worked on separate files:
   - Inbox, Home and `AppState`;
   - the board views;
   - the kit, the task page and the smaller stores.
3. **Profiling.** Time Profiler and App Launch traces were recorded with `xctrace` on the simulator before and after the fixes. The interaction runs repeated the same steps each time: fling the list up and down, then type a search and delete it. A new `--demo-scale N` launch argument (Debug only) fills the demo Inbox and the Marketing board with about N rows, so long lists can be profiled.

## What the audits found

No leaks or retain cycles. The findings were repeated work, unbounded growth and wasted rendering.

| Area | Finding | Severity |
| --- | --- | --- |
| Inbox | `groups`, `tabCounts` and reminders were re-derived on every body pass (each search keystroke, the reply toggle, each page append), with a lowercase haystack built per row per keystroke | High |
| Inbox | The paging footer's `.task(id: next)` chained page after page while a filter showed few rows (each page is a 600-row server read) | Medium |
| Inbox | A cancelled "load more" (footer scrolled away, tab changed) showed as "Couldn't load more" and stopped paging | Medium |
| Inbox | `loadMoreInbox` copied the whole list, rebuilt an id set and rewrote the full offline cache on every page | Medium |
| Inbox | Every card read the shared `replying` binding, so toggling Reply redrew every card | Low |
| Home | `HomeInboxCard` grouped and sorted every loaded Inbox row on each pass to show 5 | Medium |
| Shell | `TKRootToolbar` read `home` and the account store in its body, so each Home refresh rebuilt every tab's toolbar | Low |
| Board | Table and Timeline filtered, sorted and date-parsed every task on every body pass, including every 12-row scroll step | Medium |
| Board | The Timeline grid `Canvas` was up to about 13,600pt wide and redrew on each row-window step | Low |
| Board | Each list row drew a shadow its own clip hid | Low |
| Task page | `viewportH` and `focusYs` were `@State` written from geometry, so keyboard frames and layout shifts re-ran the whole page about 60 times a second | Medium |
| Type and dates | `Font.geist` took a lock and built a font per token access; `DueText` built a locale and format style per call | Low |
| Memory | `boardDetails` kept every opened board until sign-out; the paged Inbox grew without a cap and was written to disk on every page | Medium |
| Memory | Offline cache files for old session keys were never deleted | Low |
| Memory | `waitForWorkspace` (Activities, Keni) didn't cancel its child tasks; a closed info-tip could still present | Low |
| Energy | The widget snapshot was rewritten on each refresh; `flushQueue` ran twice on every return to the app | Low |
| Other | The spinner and skeleton ignored a mid-animation Reduce Motion change; `TeamStore` reloads could overlap; Quick add's hairline could flicker near its height cap | Low |

## What changed

- **Inbox:**
  - **Derived data:** one non-observed cache derives cards, counts and the unread total. It's keyed by an `inboxRevision` counter, the tab, the filters and the search words, which are debounced 150 ms. Each row's lowercase search text is built once. Tab values are static.
  - **Paging:** the footer loads at most 3 pages on its own, then shows "Load more". Cancellation is ignored. `loadMoreInbox` appends in place behind a seen-id set, runs in a task `AppState` owns, and no longer rewrites the cache.
  - **Cards:** `InboxCard` takes `isReplying` and a setter, and is `Equatable`.
- **Home:** `HomeInboxCard` reads `AppState.homeInbox`, a digest updated only when the Inbox changes. The toolbar's workspace tile and account menu are their own views.
- **Board:**
  - `BoardStore` caches the sorted Table rows and a `BoardTimeline` (each date parsed once), keyed by a counter that `refilter()` bumps.
  - The row window lives in a small observable object that only the cells read, so a scroll step redraws only the visible rows.
  - The Timeline grid draws only the visible days, in blocks of 16. The calendar is static, and priority labels come from a dictionary.
  - List rows no longer draw a hidden shadow.
- **Task page:** the geometry used only for scroll-to-and-flash lives in a non-observed `FocusGeometry` object.
- **Type and dates:**
  - Geist fonts are memoised by size, weight, style and Bold Text, and `Geist.name` by weight.
  - `DueText` keeps a static locale and static styles, plus a bounded parse cache.
- **Memory:**
  - At most 8 board details are kept.
  - `trimMemory()` clears board details and cuts the Inbox back to 60 rows.
  - The offline cache keeps only the first 60 Inbox rows.
  - Sign-out recreates the cache folder, so writes after signing in again work. Before, they failed silently.
  - Other keys' cache files older than 30 days are deleted at launch.
  - `waitForWorkspace` cancels its children, and the info-tip presents only if it's still wanted.
- **Energy:**
  - The widget snapshot is written only when its content changed, or when it's over 5 minutes old.
  - `flushQueue` returns at once when nothing is queued.
- **Other:**
  - The spinner and skeleton react to Reduce Motion changes.
  - `TeamStore` applies only the latest reload.
  - Quick add's hairline has hysteresis: it turns off at 16pt below the cap.

## Measurements (simulator)

| Run | Before | After |
| --- | --- | --- |
| Inbox, demo data, Release, 25 s scroll and search | 323 ms CPU, 0 hangs | 287 ms CPU, 0 hangs |
| Inbox, 400 rows, Debug, 30 s fling and search | (no `--demo-scale` before) | 665 ms CPU (about 2%), 0 hangs, no app frame among the top samples |
| Board, 400 cards, Debug, 40 s Table and Timeline scrolling both ways | (no `--demo-scale` before) | 420 ms CPU (about 1%), 0 hangs |

- **Launch:** the simulator doesn't fill the App Launch template's lifecycle table. Its CPU samples are dominated by the dynamic loader and Swift protocol-conformance lookups (`mach_o::Header::forEachLoadCommand`, `swift_conformsToProtocol…`), which are much cheaper on a device with the shared cache. Main-thread windows were 3.1 to 3.5 s from run to run, so launch time needs a device to measure.
- **Protocol conformance:** the same lookups are the largest single item in the interaction traces too (18 to 28% of a small total). That's the simulator's runtime, not app code.
- **Not available on the simulator:** SwiftUI update counts, hitches, and the SwiftUI cause graph.

## Found while verifying, and fixed

- **Timeline alignment on long boards:**
  - **The fault:** on the 400-card board, scrolling sideways to the start of the range left the day header about 136pt low, and the grid and bars about 6 rows low.
  - **The cause:** the lazy names column estimates the height of rows it hasn't built, and the header row skews that estimate. The sideways scroll view stretched to match, and its day header centred itself in the extra height.
  - **The fix:** both columns and the sideways scroll view now take an explicit height (header plus rows × row height), and the header is pinned to the top. Table uses the same sizing.
- **Timeline grid after long jumps:** the grid `Canvas` stopped drawing partway down. The grid is now drawn with filled shapes.
- **Swipes on empty days:** the bars area has a full-rectangle hit area again, as the old canvas gave, so a sideways swipe can start on an empty day.
- **How it was checked:** by hand on the simulator, and by the fix stream with real touches from a throwaway XCUITest harness, logging scroll offsets and bar frames. At launch on the 400-card board, TSK-1280's bar sits on its due day (Nov 17) beside its row.

## Tests

- **iPad Air 11":** the suite passes, 33 tests including the tour.
- **Mac app and widgets:** they build.
- **Swift package:** 82 tests pass.
- **iPhone 17:** the suite passes. `testQuickAddAtLargestAccessibilityTextSize` was flaky before this pass: it failed 2 of 5 runs on `cba92a7`.
  - **The cause:** the test's upward swipes, which reveal Cancel, also dragged the sheet to its taller detent and dropped the keyboard. That move starts a beat after the gesture. The old "still" check (two equal frames of the button 0.25 s apart) passed before the move began, so the tap on the X landed on the text field.
  - **The fix:** `waitUntilStill(_:sheet:)` now waits until the button, the sheet's scroll view and the keyboard have stayed the same for three samples in a row (0.6 s).
  - **Result:** 8 of 8 runs pass at the largest text size, and 2 of 2 in landscape.
- **Found while checking that test:** the Quick add hysteresis first compared against the iPad's 490pt cap even on iPhone, which would have left the hairline stuck on at the largest text sizes. It now compares against the room the form actually has.

## Not done, and why

- **Device profiling:** launch time, SwiftUI updates and hitches, and energy (Power Profiler) all need a connected device.

## Server leftovers (2026-11-23)

- **Inbox pages read their own rows.** `lib/inbox.ts › inboxPage` walks `notifications.by_user` from the cursor down (`_creationTime < before`) and stops once the page is full, instead of reading the newest 600 notifications and slicing them for every page. A page also stops after reading 1,000 notifications, returning short with a cursor, so a long stretch of hidden rows can't run away. The older apps' one-shot list (`?limit=`) uses the same reader.
- **The unread count reads only unread rows,** through a new `notifications.by_user_and_read` index (the newest 600 unread). That covers the Inbox, Home's badge and the push badge (`inboxUnread`).
- **Undo after Mark all read restores every row it marked.** `setInboxFlag` / `markRead` return the ids they changed (`ids`, alongside `changed`); "Mark all read" now reads its rows from the unread index. The iPhone and iPad app keeps those ids, and Undo turns back the rows it hadn't loaded too.
- **Mac:** the menu bar's notifications are one page of 40 (`page_size=40`) instead of the one-shot list.
- **Tests:** `convex/inbox_paging.test.ts` adds a 900-row Inbox (a first page reads its own rows; a deep page starts at its cursor) and Mark all read's ids and Undo.
- **Deploy note:** the new index is added in the same deploy that uses it. The notifications table is small today; if it grows large, add indexes `staged` first (Convex guidelines).
