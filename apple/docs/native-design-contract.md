# Taskeni native design contract (iPhone and iPad)

Decided 2026-10-31 from the [native UX brief](claude-code-native-ux-prompt.md) and the
[audit](native-ux-audit-2026-10-31.md). The web and Mac apps are unchanged; this governs the
SwiftUI app in `apple/App` and `apple/iOS/Taskeni` only.

## Character

Calm, warm and fast. The work leads every screen; chrome is native and quiet. Taskeni's own
expression lives in the content: Geist, the sage page, board colour tiles, terracotta for
"needs attention", and Keni yellow only on Keni.

## Navigation

| | iPhone (compact width) | iPad (regular width) |
| --- | --- | --- |
| Container | `TabView`: Home, My Tasks, Boards, Inbox (badge), More | `NavigationSplitView`: sidebar + detail |
| Stacks | One `NavigationStack` and path per tab (`homePath`, `myTasksPath`, `boardsPath`, `inboxPath`, `morePath`) | One path per sidebar section; a board is a sidebar selection |
| Secondary areas | More is a real list: Search, Team, Activities, Reports, Members, Settings, Ask Keni | Sidebar rows: Home, My tasks, Inbox, Search, Reports, Team, Activities; Starred; categories; Boards; Members, Settings |
| Actions | Toolbar on tab roots: Search, Keni, New task (+) | Detail toolbar: Search (⌘K), Keni (⌘⇧K), New task (⌘N) |
| Keni | Sheet | Panel over the right of the page (a system inspector crashed task pushes on iOS 27) |
| Reselect a tab | System behaviour: pops to the root, then scrolls to top | — |

Switching tabs or sidebar rows never clears a stack. `Router.go(_:)` (start a section at its
root) is used only for explicit "open X" actions; `Router.show(_:)` keeps the stack. Crossing
compact ↔ regular converts state: a board on the phone's Boards stack becomes the sidebar
selection and back; a More page becomes its sidebar section and back. Nothing jumps to Home.

Native navigation bars, titles and the interactive back gesture are used everywhere a screen
has migrated. The retroactive `UINavigationController` back-gesture override is removed once no
screen hides the bar.

## Type: Geist on native roles

One semantic scale for both devices (Dynamic Type and Bold Text apply; Geist is used wherever
the system lets an app set the font, including navigation titles and tab labels):

| Role | Size | Weight | Use |
| --- | --- | --- | --- |
| Large title | 34 | Light | Navigation large titles |
| Title | 28 | Light | Page and hero titles inside content |
| Title 2 | 22 | Regular | Section heroes, sheet titles |
| Headline | 17 | Medium | Row titles that lead, card titles |
| Body | 17 | Regular | Task titles in lists, descriptions, fields |
| Subheadline | 15 | Regular | Secondary lines, board · due |
| Footnote | 13 | Regular / Medium | Metadata, group headers |
| Caption | 12 | Medium | Badges, keys |

Legacy call sites that ask for a web size are mapped onto these roles in `TypeScale.scaled`
(one table, both devices) until each screen is migrated to the named roles in `TK.Font`.

## Surfaces and spacing

- Page ground: `TK.page` (sage). Content groups: inset grouped sections on `TK.surface` with
  10pt continuous corners and hairline separators inset to the text. No shadows on lists.
- One hero surface per screen at most (Home's summary).
- Spacing steps: 4, 8, 12, 16, 20, 28. Page margins: system readable margins (16 on iPhone,
  20+ on iPad); iPad content is width-limited to a readable column where text leads.
- Rows: 44pt minimum, usually 52–60 with two lines. Completion target 44×44 even when the drawn
  circle is 22pt.

## Controls and states

- Primary action: one filled ink button (or the toolbar `+`) per screen. Everything else is
  plain, bordered or in a menu.
- Pressed: system highlight on rows and buttons; custom controls dim to 0.6 at once and return
  with a short spring. Selected: ink fill (sidebar uses the system selection).
- Disabled: 45% opacity, never colour alone. Loading: redacted placeholders for first load,
  the cached content stays during refresh. Failure: inline message with Try again.
- Status is never colour alone: overdue text says "Overdue" or "2 days late"; priority carries
  a label for VoiceOver.
- Haptics: success on completion, selection on picker changes, nothing on navigation.

## Presentation

System sheets with detents (`.medium/.large`), popovers on iPad from their source, native
`Menu`, `confirmationDialog` and `alert`. Quick add is a sheet with the field focused on
appear and Create pinned above the keyboard. Drafts survive dismissal (quick add restores the
draft) and failed requests keep the typed text.

## Home

1. Navigation title "Home" with the workspace as subtitle; toolbar actions.
2. Summary row: Overdue · Today · Next 7 days (tap → My Tasks). Catch me up beside it.
3. Up next: the first tasks (overdue, then today, then soon) as complete rows with completion,
   then "All my tasks". At default text size at least one full task is in the first viewport
   on every supported iPhone and an 11-inch iPad in portrait.
4. Notification education: one compact row after the tasks, only while undetermined.
5. Progress (the gauge, smaller), Inbox, and the remaining Home cards below.

## Sequence

1. Router (separate stacks, show vs go, size-class conversion) and shells. Done.
2. Home and My Tasks on the new type and list styles. Done (checkpoint approved).
3. Task detail, quick add (system sheet), boards and board modes, Inbox. Done.
4. Search, Settings, Team, reports, the rest; superseded styles and the back-gesture override
   removed; a router per window. Done.
5. Fixture UI tests, the verification matrix, measurements. Done; see
   [the delivery record](native-ux-redesign/README.md) for results and what's still unverified.
