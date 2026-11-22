# iPhone and iPad overhaul: audit and first pass (2026-11-19)

The owner reported that the iPhone and iPad apps feel buggy and unfinished: the board is "really finicky", swiping from the left doesn't go back in Settings, the Settings title bar cuts content off, there is no animation, and text sizes have no hierarchy. Evidence: a 5.6-second screen recording of the board on iPhone and a screenshot of Settings.

This is the first pass: the audit, the fixes made so far, and what is left. The work is on branch `ios-polish`, cut from `main` at `2b5d560`. Nothing is pushed or released.

## What the recording and screenshot show

- **Board (recording).**
  1. Tapping "Add task" on a list opens the composer.
  2. The keyboard comes up for one frame, then the board jumps: the header slides up, the composer moves and its focus drops.
  3. The board snaps back without the keyboard, and the composer sits there unfocused.
  4. It happens on almost every attempt.
- **Settings (screenshot).** The large "Settings" title and the close button sit over the profile card. The card scrolls under them and is sliced at the edge of a solid band, so its email line is cut in half.

## Method

- Played the recording frame by frame, at four frames a second.
- Read the code of every shell, sheet, top bar and board file; a separate reviewer did a static pass across navigation, type, spacing, motion and the board.
- Drove the iPhone 17 and iPad Air 11" simulators (iOS 27.2) by hand on the built-in sample data, and with a screenshot tour of every section, board view and task sheet in both orientations (`ScreenTourUITests`).
- Measured against Apple's Human Interface Guidelines (`sheets.md`, `layout.md`, `typography.md`) and the interface-polish rules: hierarchy, motion restraint, hit areas.

## Findings and fixes, by priority

### P0: broken

| Problem | Cause | Fix | Commit |
| --- | --- | --- | --- |
| Board composer flickers, the page jumps and focus drops (the recording) | The composer lived inside the list's lazy scroll stack. When the keyboard shrank the list, the composer could be thrown away, taking the field's focus with it. On top of that, the header was removed from the page's inset by *measuring* the room left, and that measurement fed back into the layout. | The composer sits under the cards, outside the scroll view. While typing, the header folds to its title row by a fixed rule. | `68482d1` |
| Every Add task tap dropped the keyboard | A window-wide tap recogniser called `endEditing` on every touch outside a text field, buttons included. The composer's Add task button resigned the field, and the next one brought the keyboard back. Quick Add's chips did the same. | Removed. Drag-to-dismiss stays. | `5046f87` |
| Swiping back from the middle of a page did nothing | With the system bar hidden, UIKit turns off both back swipes. The app re-enabled only the 20pt edge swipe, not iOS 26's page-wide swipe that people use. | Both are enabled on every pushed page. The page-wide swipe only starts on a rightward pan, so scrolling and row swipes keep working. | `68482d1`, `75a00c6` |
| Settings (iPhone) couldn't be swiped away | It was a full-screen cover, so only the X button closed it. After moving it to a sheet, its pull-to-refresh still caught the pull. | A full-height sheet with no pull-to-refresh: a swipe down closes it. | `5046f87`, `75a00c6` |
| Pages opened from Settings had a Back button but ignored swipes | Change password, Invite, New workspace, tokens, board settings and others were full-screen covers. On iPad they filled the screen for a three-field form. | `tkPageCover` presents a sheet: full height on iPhone, page-sized on iPad. A swipe down closes it. | `5046f87` |
| A back swipe over a task row marked it done | Row swipe actions started on any sideways drag, including one from the screen's edge, and Done is a row's leading action. | Rows ignore swipes that start at the leading edge, or that go toward a side with no actions. The page-wide back swipe waits for a row's swipe to fail, as in Mail. | `5046f87` |
| Settings' title sliced the content under it (the screenshot) | The title sat on a solid band in `safeAreaInset`. Content scrolled under it and was cut at the band's edge. | One header for every page (`tkHeaderBar`): `safeAreaBar` with the iOS 26 hard scroll-edge effect. Used for Settings and its pages, the task page, iPad page titles and the phone top bar. | `68482d1` |
| No type hierarchy on iPhone | `TypeScale` mapped 11.5–14pt to 15pt. Meta, labels and secondary text were all 15pt, one point under body (16pt), so a task's details read as loud as its title. The root font was also a separate, larger scale. | One step per role, after the system text styles: 28 / 22 / 17 / 16 / 15 / 13 / 12. The root font is the body token. | `5046f87` |

### P1: clearly wrong

| Problem | Fix | Commit |
| --- | --- | --- |
| A card dropped on the card below it never moved: the drop always inserted *before* the target. | The card takes the target's place, after it when coming from above. | `5046f87` |
| Only a list's footer row took a drop. | The whole list takes it: header, gaps and empty lists included. | `5046f87` |
| Lists after the first snapped flush against the screen's edge. | Content margins instead of padding in the snapping layout. | `5046f87` |
| Board cards had no actions; moving one on iPhone meant dragging through a 40pt sliver of the next list. | Press and hold for Mark done, Move to a list, top or bottom. The same hold still lifts the card to drag it, and the drag preview lifts. | `5046f87` |
| The iPhone board header stacked seven rows, about 330pt, before the first card. | No visibility chip (private boards show a lock) and no quick-filter row (those filters are under Filter), so cards start about 100pt higher. | `5046f87` |
| No motion where iOS users expect it: tab switches cut over, completed tasks and archived Inbox cards vanished, custom sheets disappeared mid-slide. | Tabs crossfade. Completing, rescheduling, archiving and marking read animate the rows that change, with row transitions in My tasks and the Inbox. Sheets finish their exit (0.2s). All of it honours Reduce Motion, and the board's animations now do too. | `5046f87` |
| Launching or linking straight to a board on iPhone opened All boards. | The board-in-tabs mapping runs at launch too. | `68482d1` |

### Still open

These are from the audit and haven't been done yet.

- **Board settings** opens as a sheet containing its own navigation stack, with nested sheets for list and label edits. It should be pushed onto the board's stack.
- **Row titles.** About 150 call sites use the secondary size for row and card titles. The scale fix restores a clear step from meta (13pt), but a pass that gives one role one token, and deletes the twelve unused token aliases, is still to do.
- **Spacing.** Section spacing varies between 12, 16, 20 and 24pt, and card padding has five variants. The task page uses 12pt side margins on iPhone where every other page uses 16pt.
- **Two colour systems** (`Theme` and `TK`) and three Keni yellows should collapse into `TK`.
- **Hit targets under 44pt:** the stepper buttons (40×34), settings disclosure rows (36pt) and the board's "Add task" row (40pt). The quick-filter pills have a fixed height that clips at large text sizes.
- **Motion:** segmented controls and tabs swap content with animation disabled. The iPad sidebar's section switch has no transition.
- **Launch:** the first tap after launch sometimes takes over half a second. The phone shell builds the three other tab pages in the background, one every 0.7 seconds, after launch.
- **Optimistic board cards** change identity when the server's id arrives (a flash), and stay disabled until then.

## Verification

- **New UI tests** (`PhonePolishUITests`, iPhone):
  - The board composer keeps its keyboard across two adds, by Return and by the Add task button.
  - An edge swipe goes back.
  - Settings closes with a swipe down and keeps its title readable when scrolled.
  - A task row's meta is smaller than its title.
  - Run against the code before this work (`2b5d560`), the composer, Settings swipe-down and type tests fail; the edge-swipe test passes, as the edge swipe already worked.
- **Checked by hand on the iPhone simulator** (XCUITest's synthetic drags don't drive these two gestures):
  - The page-wide back swipe: Profile and Members in Settings, inside the sheet.
  - The card press-and-hold menu.
- **Suites on the final code** (fresh simulators, one at a time):
  - iPhone 17: unit tests, `LocalInteractionUITests` 5/5 and `PhonePolishUITests` 5/5 pass. The same Quick Add tests also pass on the old code; the composer test fails there.
  - iPad Air 11": 26 tests, 0 failures (10 unit, 11 iPad layout, 5 local interaction; phone-only tests skip). One iPad test needed a fix for the composer move: it picked an off-screen list's Add task.
  - Running the iPhone and iPad suites in parallel on this Mac, or on a simulator a failed landscape test had left turned, gave timing failures that a clean run doesn't. See HANDOFF.md › Gotchas.
- **Not run on the owner's iPad** in this pass: it showed as paired but not connected.

## Not verified

- Physical iPhone and iPad (the owner's iPad wasn't connected for this pass).
- Dark mode.
- VoiceOver.
- iPad Split View, Slide Over and Stage Manager.
- Signed-in flows against real data. The sample data has no server, so saving a task shows "Couldn't add the task", as designed.
