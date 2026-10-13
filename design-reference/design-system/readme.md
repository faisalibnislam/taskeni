# Taskeni Design System

Taskeni is a public, web-based task management app for teams that work across
development, design, and marketing. Boards, task detail, list, table, and calendar
views; comments, checklists, attachments, and assignees. It is meant to feel
carefully designed, simple, approachable, and affordable — a tool people sit in for
a full working day without friction, not a status-reporting layer for managers.

This repository is the design system behind it: tokens, reusable React components,
foundation specimens, and a full UI kit.

---

## Sources

The only source material provided was five screenshots of the author's own design
work, uploaded to `uploads/`:

- `uploads/IMG_2834.jpg` — desktop dashboard on a monitor, in perspective
- `uploads/IMG_2835.jpg` — mobile dashboard, in hand
- `uploads/IMG_2836.jpg` — flat presentation board: survey cards, quote card, range scale
- `uploads/IMG_2838.jpg` — mobile energy screen with the gradient panel, plus a flat card
- `uploads/IMG_2839.jpg` — mobile dashboard, flat, with the floating nav

No Figma file, no codebase, no repository, and no brand guidelines were supplied.
There is no design-system definition to import from and no production code to read.

**Important caveat about the references.** They show an EV-charging dashboard, not a
task manager. They were provided as a *visual* reference — colors, typography
character, spacing, surfaces, icons, controls, atmosphere. Every task-domain layout in
this system (board columns, task cards, property rows, checklists, comment threads) is
an original application of that visual language, not a recreation of an existing
screen. Where this system invents, it says so.

The screenshots also carry perspective, screen glow, and photographic lighting.
Sampled colors were treated as starting points and normalized; text and border values
were adjusted where needed to clear WCAG AA. Phone frames, hands, and presentation-board
backgrounds were not carried into the UI.

### No logo

The references contain an orange circular "waves" mark, but it belongs to the
EV-charging product shown, not to Taskeni. **No Taskeni logo was provided, and none was
invented.** Wherever a mark would go, the system renders the wordmark "Taskeni" in the
display face, optionally paired with a plain watermelon rounded square holding a "T". If a
real mark exists, drop it in `assets/` and replace `Wordmark` in
`ui_kits/taskeni_app/Shell.jsx` and the tile in `thumbnail.html`.

---

## Observed vs. inferred

Everything below is labeled so you know what is evidence and what is judgment.

**Observed in the screenshots**

- Warm light-gray page ground, roughly `#F3F1EF`.
- Pure-white cards and panels floating on it, ~16–20px radii, very soft wide shadow,
  no visible border.
- Hairline borders only on controls — search pills, select pills, icon buttons.
- One geometric sans throughout. Double-story `a`, wide round bowls, tall x-height.
  Headings are large and **light**; labels are small and tight.
- Near-black primary text; mid-gray secondary text.
- Orange as the single accent, ~`#EE5B2B`. **Superseded** — see the Watermelon palette note below.
- Teal, blue, lavender-gray, and gray used only as legend dots and chart series.
- One featured surface per screen carries a vertical lavender-gray → orange gradient.

> **Palette update (Sept 2026).** The color system has since been replaced wholesale by
> the client-supplied *Watermelon Palette System* (`uploads/Watermelon Palette System.pdf`,
> palette 01). The observations above still describe the reference screenshots; the live
> tokens in `tokens/colors.css` follow the watermelon palette. Structure — one accent,
> flat ground, white cards, data colors kept off chrome — is unchanged.
- Icons are thin outline with rounded caps, sitting inside rounded-square ghost buttons.
- Mobile nav floats as a translucent pill; the active item is a dark rounded square.
- Notification badge is a small orange bubble with a count.
- Metrics are set as a large light figure with a small gray unit label beside it
  (`413 Drivers`, `983 kW`, `18,832 MWh`).

**Inferred — not readable from the references**

- All exact hex values. See the caveat above.
- The typeface. Substituted (see Visual Foundations → Type).
- The entire spacing scale, radius scale, and elevation scale. Derived to match the
  observed proportions.
- Focus rings, disabled treatments, pressed states, loading states — none appear.
- Semantic red and amber. The references have no error or warning state.
- The priority ramp, due-date status colors, and label tints.
- Motion durations and easing. Nothing in the references is animated.
- Every task-management layout.

---

## Content fundamentals

How Taskeni writes.

**Voice.** Plain, direct, and specific. Taskeni tells you what happened or what to do,
then stops. It does not cheerlead, apologize at length, or explain its own reasoning.

**Person.** Second person for the user's own things and actions ("You don't have access
to this board", "Your unsaved changes are still here"). First person only when the
product is doing something on the user's behalf ("Email me about mentions" — because
the user is the one setting it). Never "we".

**Casing.** Sentence case everywhere — buttons, headings, menu items, tabs, dialog
titles, column names. The only uppercase is the eyebrow/section label
(`--type-eyebrow` + `--tracking-caps`), used for group headings in the sidebar, menus,
and specimen labels.

**Length.** Buttons are one or two words: "New task", "Filter", "Request access",
"Mark complete". Dialog titles are one line. Empty-state descriptions are one sentence
that says what belongs here and how to start. Tooltips are a phrase with no period.

**Punctuation.** No exclamation marks. No em-dash pile-ups. Periods on sentences, not
on labels or single-phrase button text. The ellipsis in a placeholder is a real `…`
("Write a comment…"). Middot `·` separates metadata runs ("PNG · 1.2 MB · Dana Fisk").

**Numbers and dates.** US English. Dates are `Sep 18` on chips, `Sep 18, 2026` in
property rows, and relative ("2 hours ago", "41 minutes ago") in activity and comments.
Times are 12-hour with AM/PM. Counts are written as "3 of 5", not "3/5", except inside
the smallest chips where space forces `3/5`.

**Errors.** Name what failed, then what the user can do. "Couldn't load this board. The
connection dropped. Your unsaved changes are still here." Contractions are fine and
preferred — they keep failure messages human.

**Permissions are not errors.** A permission message is neutral and gray, never red,
and always names who to ask: "Ask the workspace owner to add you as a member.
Workspace owner: Dana Fisk."

**Emoji.** None. Not in UI copy, not in empty states, not in labels. The icon set
covers everything that needs a glyph.

**Examples of the house style**

| Good | Not this |
| --- | --- |
| No tasks in this column yet | Nothing to see here! 🎉 |
| Drag a card over, or create one to get the column started. | Get started by creating your very first task and unlock your team's potential |
| Couldn't save your comment | Oops! Something went wrong. |
| Task moved to In review | Success! Your task has been successfully moved. |
| Ask the workspace owner to add you as a member. | Access Denied — Insufficient Permissions |
| Type @ to mention a teammate | Pro tip: use @ to mention! |

---

## Visual foundations

### Color

The palette is the **Watermelon palette system** (`uploads/Watermelon Palette System.pdf`,
palette 01): one watermelon accent on green-tinted neutrals. Watermelon `#F43F5E` is the
only brand color and it appears sparingly — the primary button, the selected state, the
focus ring, the accent dot. Everything else is sage gray.

- **Page** is `--surface-page` (`#FAFCF8`) — the palette's app background, a near-white
  with a green cast; never a cool `#F5F5F5`.
- **Tinted surface** is `--surface-muted` / `--surface-sunken` (`#F3F8EF`) — the
  palette's card/surface value, used for wells, chips and board columns.
- **Cards** are pure white with `--shadow-card`. They separate from the ground by
  elevation, not by stroke.
- **Sunken** surfaces (`--surface-sunken`) hold board columns and progress tracks.
- **Inverse** (`#1D2520`) is the active nav item, the tooltip, and nothing else.
- Rind green `#58C56B`, blue `#5B6FD6`, amber `#F2B441` and red `#D92648` — the
  palette's chart/status row — are **data colors**: legend dots, label tints, chart
  series, calendar event pills. They never become chrome.
- Semantic red and amber exist for errors and warnings only.
- Priority has its own ramp (`--priority-*`) so a priority color can never be confused
  with a label color.

Text contrast: `--text-primary` (`#1D2520`) on white is 15.8:1; `--text-secondary`
(`#667069`) is 5.2:1; `--text-tertiary` (`#7F8A82`) is 3.9:1 and is reserved for meta
labels at 12px+ on white. Watermelon-on-white (`--text-accent` = `#D92648`) is 5.1:1.
The palette's `#9AA49D` is too light for body text, so it lives as `--sage-500` for
dots, rules and icon strokes rather than as a text token.

### Gradients

One gradient, `--gradient-featured`: light watermelon `#FF8998` to deep `#D92648`,
running roughly 168°. `--gradient-featured-soft` runs pink `#FFEFF2` into rind green
`#DDF3D2`. It appears on **at most one surface per screen** — the hero metric panel.
`--gradient-featured-soft` is the pale version for backdrops. Gradients never appear on
buttons, cards, headers, or text.

### Type

**Substitution flagged:** the reference face could not be identified. **Outfit**
(Google Fonts) is the closest match — geometric, double-story `a`, wide bowls, a
200–600 variable range that reaches the light display weights the references use. It is
loaded as a variable woff2 from Google's CDN in `tokens/fonts.css`. **If the real font
files exist, please send them** — swapping the two `@font-face` blocks is the only
change needed.

`JetBrains Mono` carries task keys (`TSK-214`) and nothing else.

Two registers:

- **Display** (`--type-display` → `--type-h2`): 200–300 weight, `-0.028em` to `-0.014em`
  tracking, used for page titles and hero metrics. Generous line height, lots of room
  around it. This is where the references spend their space.
- **UI** (`--type-card-title` → `--type-eyebrow`): 400–500 weight at 11–15px, tight and
  compact. Nothing in the UI register goes above 600.

Metrics follow the reference pattern exactly: large light figure, small gray unit label
sitting on the baseline beside it.

### Spacing and density

2px base scale. `8 / 12 / 16 / 24` carry almost every layout. The system deliberately
runs at **two densities**:

- **Compact** (`--pad-card-compact`, 12px) for board cards and list rows, so a column
  shows five or six cards without scrolling. List rows are a fixed 44px.
- **Roomy** (`--pad-card-roomy`, 24px; `--pad-page-y`, 28px) for page headers and
  overview sections — this is where the references' generous spacing lives.

### Backgrounds and imagery

No photography, no illustration, no patterns, no textures, no noise. The ground is flat
warm gray. Depth comes from white cards and soft shadow. The only decorative surface in
the whole system is the single featured gradient panel.

There is no imagery in this system because none was provided. If Taskeni adds
photography, it should read warm and lightly desaturated to sit with the ground.

### Shadows

Wide, soft, very low opacity — always a near-black `rgba(29,37,32,…)` at 4–14%, never a
hard offset drop. Shadow expresses distance from the page, not weight:
`xs` resting → `sm` hover → `card` → `popover` → `dialog` → `drag`. There are no inner
shadows except `--shadow-inset-track` on progress tracks.

### Borders

Hairline, 1px, on **controls only**. Cards use shadow instead. Three steps:
`--border-subtle` for dividers, `--border-default` for inputs at rest,
`--border-strong` for input hover. Focus replaces the border color with
`--border-accent` and adds a 3px `--focus-ring` halo — the border is never simply
swapped for an outline.

### Corner radii

Rounded rectangles everywhere. Nothing sharp; nothing circular except avatars, presence
dots, legend dots, and pills. Role aliases: `--radius-control` 10px,
`--radius-icon-button` 10px, `--radius-card` 16px, `--radius-panel` 20px,
`--radius-sheet` 24px, `--radius-nav-item` 12px.

A card is: white fill, 12–16px radius, 1px `--border-subtle`, `--shadow-xs` at rest
rising to `--shadow-card` on hover. No colored left border. Ever.

### Motion

Quick and damped. `--ease-standard` is `cubic-bezier(.2,.8,.3,1)` — fast out, soft
landing, no overshoot and no bounce anywhere in the system. Durations: 80ms for
instant feedback, 140ms for control transitions, 200ms for surfaces, 280–400ms for
panels and progress fills. All durations collapse to 0 under `prefers-reduced-motion`.

These are long work sessions. Motion confirms an action and gets out of the way; it
never performs.

### Interaction states

- **Hover** lightens the surface one step (`--surface-default` → `--surface-subtle`, or
  transparent → `--surface-hover`) and darkens the text. Never an opacity change.
- **Press** scales to `--press-scale` (0.985) and deepens the fill one step.
- **Selected** goes near-black (`--surface-inverse` + `--text-inverse`) for nav and
  toggles, or `--surface-accent-subtle` + `--border-accent` for list selection.
- **Focus** is always the watermelon halo, independent of hover.
- **Disabled** drops to `--surface-disabled` / `--text-disabled` — a real color change,
  not a blanket opacity.
- Card and row **actions appear on hover** (opacity 0 → 1 over 140ms) rather than
  sitting permanently in the layout. This is what keeps the board quiet.

### Transparency and blur

Used in exactly two places: the floating mobile nav
(`--surface-translucent` + `--blur-nav`) and modal scrims
(`--surface-scrim` + `--blur-overlay`). Nothing else in the system is translucent —
white cards are opaque white.

### Layout rules

`--sidebar-width` 248px, `--topbar-h` 60px, `--board-column-width` 296px,
`--detail-pane-width` 420px, `--container-max` 1440px, prose capped at
`--content-measure` (68ch). The board scrolls horizontally; columns never shrink.
Breakpoints: 480 / 768 / 1024 / 1280 / 1600. Below 1024 the sidebar collapses and the
floating mobile nav takes over; below 768 drawers become full-width sheets.

---

## Iconography

**Set:** [Lucide](https://lucide.dev) (ISC license), 24×24 grid, 1.5px stroke, round
caps and joins. This is a **flagged substitution** — the references show a thin outline
set with rounded terminals, but the actual set is unidentifiable from screenshots.
Lucide matches the stroke weight and geometric character closely.

**How it's delivered.** The path geometry for all 50 icons is copied verbatim into
`components/icon/Icon.jsx` as the `ICONS` map, so there is no runtime fetch and no CDN
dependency. The same 50 SVG files are also in `assets/icons/` for design tools and for
anything outside React.

**Rules**

- Render icons only through `<Icon name="…" />`. Never paste an inline `<svg>`.
- Stroke stays **1.5 at every size**. Do not thicken an icon to add emphasis — change
  its color or size instead.
- Sizes come from `--icon-*`: 12 / 14 / 16 / 18 / 20 / 24. 16px is the default.
- Icons inherit `currentColor` by default. They are `--text-tertiary` at rest and
  `--text-primary` or `--accent-primary` when active.
- Icons in buttons are decorative and hidden from screen readers; pass `title` only
  when the icon is the sole carrier of meaning.
- **No emoji.** Not as icons, not in copy.
- **No unicode glyphs as icons.** The one exception is the keyboard-shortcut chip,
  which prints real symbols (`⌘K`, `⌥`, `⇧`) because those are the keys themselves.
- If a needed icon is missing, add it to `ICONS` from Lucide — do not draw one.

**Icons in use:** `arrow-left` `arrow-right` `arrow-up-right` `bell` `calendar`
`calendar-days` `check` `chevron-down` `chevron-left` `chevron-right` `chevron-up`
`circle-alert` `circle-check` `clock` `columns-3` `copy` `download` `ellipsis`
`ellipsis-vertical` `eye` `flag` `folder` `funnel` `grip-vertical` `house` `inbox`
`info` `layout-grid` `link` `list` `loader-circle` `lock` `maximize-2` `message-square`
`paperclip` `pencil` `plus` `repeat` `search` `settings` `sliders-horizontal` `star`
`table-2` `tag` `trash` `triangle-alert` `upload` `user` `users` `x`

---

## Index

### Root

| File | What |
| --- | --- |
| `styles.css` | The single entry point. `@import` lines only — link this one file. |
| `readme.md` | This document. |
| `SKILL.md` | Agent-skill front matter for use in Claude Code. |
| `thumbnail.html` | Homepage tile. |

### `tokens/`

`fonts.css` · `colors.css` · `typography.css` · `spacing.css` · `radii.css` ·
`elevation.css` · `motion.css` · `layout.css` · `base.css`

Every `--*` custom property lives here, base ramps plus semantic aliases. `base.css`
carries the minimal element resets and the default link colors.

### `components/`

| Directory | Components |
| --- | --- |
| `buttons/` | `Button`, `IconButton` |
| `icon/` | `Icon`, `ICONS`, `ICON_NAMES` |
| `forms/` | `Input`, `Textarea`, `SearchField`, `FieldMessage`, `Select`, `MultiSelect`, `Checkbox`, `Switch`, `SegmentedControl`, `DatePicker`, `TimePicker` |
| `menus/` | `DropdownMenu`, `CommandSearch` |
| `navigation/` | `Tabs`, `ViewSwitcher`, `SideNav`, `MobileNav` |
| `people/` | `Avatar`, `AvatarGroup`, `MemberPicker` |
| `metadata/` | `Tag`, `PriorityBadge`, `DueDateBadge`, `RecurrenceIndicator` |
| `overlays/` | `Tooltip`, `Popover`, `Dialog`, `Drawer`, `Toast`, `ToastStack` |
| `task/` | `TaskCard`, `BoardColumn`, `PropertyRow`, `EditableDescription`, `Checklist`, `ProgressBar`, `ProgressRing`, `CommentThread`, `Comment`, `MentionSuggest`, `AttachmentTile`, `FilePreviewOverlay` |
| `calendar/` | `CalendarCell`, `TaskEvent`, `OverflowIndicator` |
| `data/` | `DataTable`, `TaskListRow` |
| `feedback/` | `Spinner`, `EmptyState`, `Skeleton`, `SkeletonCard`, `ErrorState`, `PermissionMessage` |

Each component has a sibling `.d.ts` (props contract) and `.prompt.md` (what & when,
plus a usage example). Each directory has one `@dsCard`-tagged `.card.html` showing its
states.

### `ui_kits/`

`taskeni_app/` — board, task detail, list/table/calendar, mobile, and the no-access
state, wired together in `index.html`. See its `README.md`.

### `guidelines/`

Eighteen foundation specimen cards covering colors, type, spacing, radii, elevation,
borders, control sizing, motion, interaction states, and layering.

### `assets/`

`icons/` — the 50 Lucide SVGs. No logo (see above). No imagery was provided.

---

## Intentional additions

The brief named the component families directly, so there is no external inventory to
match. Three components were added beyond the brief's list because the rest of the
system depends on them:

- **`Icon`** — a wrapper around the glyph set. Without it, every component would inline
  raw SVG.
- **`Spinner`** — required by `Button` and `IconButton` loading states, which the brief
  did ask for.
- **`ProgressRing`** — a compact counterpart to `ProgressBar` for card corners and
  detail-pane headers, where a full-width bar doesn't fit.

## Known gaps

- No logo or brand mark (none provided).
- No product imagery or illustration (none provided).
- Dark theme not built — the brief asked for light first.
- The typeface is a substitution pending the real files.
- The icon set is a substitution pending confirmation.
