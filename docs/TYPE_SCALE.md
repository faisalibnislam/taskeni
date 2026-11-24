# Taskeni type scale (iPhone, iPad, Mac, Android)

One hierarchy for every native app, so a screen reads the same on each platform. The owner asked for it on 2026-11-24
("some of the fonts are too bold for macOS … create a good font hierarchy too, and apply all of these to other
platforms as well").

Sources: Apple HIG `typography.md` (the iOS Dynamic Type table at the Large size, and the macOS built-in text styles),
the apple-hig and axiom-design skills, and the Material 3 type scale for Android. Sizes are points on Apple (pt) and
density-independent sp on Android.

## Rules

1. **Two faces.** The system face (SF Pro on Apple, Roboto Flex/system on Android) for everything you operate:
   controls, labels, rows, metadata, buttons and bars. **Geist** only for content people read as theirs: page titles,
   task names, the task page's title, and big numbers.
2. **Regular is the default weight.** Use Medium for emphasis inside content, and Semibold only for headings and
   the one primary action on a screen. Never use Bold, Heavy or Black in app UI. (Apple's own navigation large titles
   are the only bold text, and they come from the system.)
3. **At most three weights on a screen**, and at most four sizes in a card.
4. **Hierarchy comes from size and colour first, weight second.** Secondary text uses the secondary colour at the same
   weight. Don't make it smaller and bolder.
5. **macOS headline is bold by default** (13pt Bold). Don't use `.headline` on the Mac for row or card titles. Use
   `.body` with `.fontWeight(.semibold)` for headings and `.body` with `.medium` for emphasis.
6. **Minimums:** iOS 11pt, macOS 10pt, Android 11sp, but body copy never below iOS 15, macOS 13 or Android 14.
   Text scales with Dynamic Type on iOS and font scale on Android; macOS has no Dynamic Type.
7. **Numbers** in tables and counters use monospaced digits (`.monospacedDigit()`, `tnum`).

## Roles

| Role | iOS / iPadOS | macOS | Android (M3) | Face and weight |
| --- | --- | --- | --- | --- |
| Page title (a tab's or window's main title) | Large Title 34 (nav bar large title) | Title 1 22 | headlineMedium 28 | Geist Medium |
| Task page title | Title 2 22 | Title 2 17 | headlineSmall 24 | Geist Medium |
| Big number (gauges, counts in cards) | Large Title 34 | Large Title 26 | displaySmall 36 | Geist Light |
| Sheet / dialog title | Headline 17 (inline nav title) | Title 3 15 | titleLarge 22 | System Semibold (Android: Regular, M3 default) |
| Section and card heading | Headline 17 | Body 13 | titleMedium 16 | System Semibold (Android Medium) |
| Task name in lists and cards | Body 17 | Body 13 | bodyLarge 16 | Geist Regular (Medium when unread or emphasised) |
| Row title (settings, menus, people) | Body 17 | Body 13 | bodyLarge 16 | System Regular |
| Body text (descriptions, comments, Keni answers) | Body 17 | Body 13 | bodyLarge 16 | System Regular |
| Secondary line (board name, metadata, subtitles) | Subheadline 15 | Callout 12 | bodyMedium 14 | System Regular, secondary colour |
| Field label, list section header | Footnote 13 | Subheadline 11 | labelLarge 14 | System Regular (Apple section headers stay as the system draws them) |
| Caption, timestamp, helper text | Caption 1 12 | Subheadline 11 | bodySmall 12 | System Regular, secondary or tertiary colour |
| Badge, chip, tag | Caption 1 12 | Subheadline 11 | labelMedium 12 | System Medium |
| Button: primary (one per screen) | Body 17 | Body 13 | labelLarge 14 | System Semibold on Apple (system default), Medium on Android |
| Button: secondary, bordered, menu | Body 17 / Subheadline 15 | Body 13 | labelLarge 14 | System Regular (Android Medium, the M3 default) |
| Tab bar and sidebar labels | system | system (Body 13) | labelMedium 12 | System, as the platform draws it |
| Toast | Subheadline 15 | Body 13 | bodyMedium 14 | System Medium for the message, Semibold for the action |

## Dialogs and sheets (all platforms)

- **Title:** one short noun phrase in Title Case on Apple and sentence case on Android (each platform's own
  convention), in the "Sheet / dialog title" role.
- **Message:** Body, Regular, secondary colour when it explains.
- **Actions:**
  - iOS: Cancel on the leading side of the sheet's bar, the confirming action trailing.
  - macOS: Cancel then the default button at the bottom right, so Return and Esc work.
  - Android: text buttons at the bottom end, with the confirming action last.
- **Forms:** labels Regular, values Regular, helper text in the Caption role. Never bold labels.

## Per platform

- **iOS/iPadOS:** the tokens live in `apple/iOSApp/Design/Shared/Typography.swift` (`taskName`, `taskTitle`, `bigTitle`,
  `bigNumber`, `geist(...)`). Everything else uses system text styles. Bold Text maps Geist one weight up, with
  SemiBold as the heaviest.
- **macOS:** use system text styles at macOS sizes. Avoid `.headline` (rule 5); set weights explicitly; Geist sizes
  follow the macOS column.
- **Android:** use the M3 `Typography` with Geist set as the display and headline family, and Geist Regular for task
  names in body roles. Keep M3's weights; don't raise them.

## iOS notes (applied 2026-11-24)

How the scale maps onto the iPhone/iPad code (`apple/iOSApp`, `apple/iOS/TaskeniWidgets`):

- **Page titles:** the navigation bar's large title is Geist **Medium** (was SemiBold), set app-wide by
  `GeistTitlesAppearance` (`Shell/TaskeniApp.swift`). Bold Text draws it SemiBold.
- **Headings** keep `.headline` (17 Semibold). Analytics panel titles moved from Subheadline Semibold to
  `.headline`, like every other card heading (`CardHeader`).
- **Names in identity headers** (Settings' profile, the workspace, the plan, a board's name field, a person's
  Analytics sheet) are Title 3 **Regular**, as in the system Settings app's account header.
- **Names leading a multi-line card row** (a board or person in Analytics, Team and Home) are Medium; plain
  list rows are Regular.
- **Counts in cards** (Home's stats and glance wells, the workspace stats, a task's tracked time, the Live
  Activity's timer) use `.bigNumber(style)`, Geist Light, at their existing size.
- **Figures at the end of a row** (rates, counts, totals) are Regular with monospaced digits; colour carries
  good/bad. Totals that sum a row may be Medium.
- **Buttons:** bordered, menu and borderless buttons are Regular. Toolbar confirm buttons use
  `role: .confirm` (the system draws them prominent); no `.buttonStyle(.prominent)` in bars.
- **Badges and chips** (`HomeTag`, `TeamTag`, `LabelChip`, Quick add's chips, the filter count) are Caption 1
  Medium (Quick add's chips moved from Footnote).
- **Allowed Semibold outside headings:** the toast's action, the one primary button (sign-in submit, the
  Live Activity's Stop), and the Welcome screen's Google and Email buttons, which match the system's Sign in
  with Apple button beside them. Avatar initials are drawn graphics and keep their weight.
- **Widgets:** Lock Screen accessory counts are System Medium (Geist Light is too thin in vibrant
  rendering); everything else follows the table.
- **Three weights per screen** counts the system face: Regular, Semibold for headings, and Medium for
  emphasis. The Geist display roles (page title, big numbers) are fixed by the table.
- No Bold, Heavy or Black remains in app UI code (`Typography.swift` maps any of them to Geist SemiBold).
