# Home page copy, v3 (draft)

*Output of the `marketing:draft-content` skill, 2026-11-18. Content type: landing page copy. Voice: `docs/site-brief.md` and `brand-review.md` (plain, specific, no hype words, no invented proof; competitor claims carry a date and a source). Facts from `src/shared/plans.ts`, the changelog and `landing-copy.md`. Replaces the section order in `landing-copy.md`; its per-feature lines still stand.*

Audience: team leads of cross-functional teams of 3 to 50 (development, design, marketing, agencies) who outgrew one Trello board or find Asana too heavy.
Goal: sign-ups. Primary CTA **Start free** (repeated in the hero, after the tour, in pricing and at the close). Secondary **Get the apps**.

## Structure and copy

| # | Section | Layout | Copy |
|---|---|---|---|
| 1 | Hero | Ink card. Headline top left, sub and CTAs to its right, a row of four facts, the coded desktop board with the iPhone app over it. | **H1:** All the work. Every view. Every screen. **Sub:** Boards, a home dashboard and five views for teams of 3 to 50, with Keni AI to clear the busywork. **Facts:** Free for up to 10 people · Every view on every plan · Native iPhone, iPad and Mac apps · No card to start |
| 2 | Product tour | Feature list on the left (auto-advances, click to pick), the coded app on the right. | **H2:** See Taskeni at work. 1 **Home:** Your day on one screen: what's overdue, what's next, who needs you. 2 **Board:** Drag cards from list to list. Labels, dates and owners at a glance. 3 **List and Table:** Sort, filter and total like a sheet. 4 **Calendar:** Plan the month. Drag to reschedule. 5 **Timeline:** See how the work lines up, and what's late. 6 **Tasks:** Owners, dates, checklists, files and comments in one place. CTA: Start free |
| 3 | Before / after | Two columns: the tool pile, struck through; the one workspace. | **H2:** One place instead of five. **Sub:** Small teams end up running their work across a pile of tools. Taskeni puts it on one board. Today: a board plus add-ons for timelines and totals · a spreadsheet for estimates and hours · a shared calendar for deadlines · chat threads for incoming requests · a separate app for time tracking. With Taskeni: every view on every board · estimates, totals and time tracking on the card · due dates on a calendar view, synced to iPhone and Mac · request forms, email and Slack straight into a list · timesheets and reports (Pro). |
| 4 | Keni AI | Existing animated band. | **H2:** Keni AI reads your boards, then waits for your OK. |
| 5 | Work comes in | Sources on the left, a Requests list filling on the right. | **H2:** Requests go straight onto a board. **Sub:** Set up a form, an email address or Slack once, and new requests land in a list your team can see. Six sources, one line each. |
| 6 | Apps | iPhone and Mac menu bar side by side, three short facts, buttons. | **H2:** Native apps for iPhone, iPad and Mac. |
| 7 | Trio | Three cards. | **Only the notifications you want.** A daily digest at 8:00 in your time zone. · **Bring your Trello boards.** Lists, cards, checklists, labels, dates and assignees. · **Keep boards private and export any time.** Guests see only the boards you add them to. |
| 8 | Pricing | Three plans. | **H2:** Free for up to 10 people. **Sub:** After that, Pro and Business are priced per member. Guests are free on every plan, and every plan includes Keni AI credits. |
| 9 | Questions | Heading and a contact button on the left, answers on the right. | **H2:** Common questions. **Sub:** If yours isn't here, write to us. A person reads every message. Same FAQ as `page.tsx`. |
| 10 | Close | Ink card. | **H2:** Your team's next board starts here. |

## Notes

- **Removed after review (2026-11-18):** the platforms strip and the Power-Ups grid. The built-in features stay on `/features/built-in`.

- **Social proof:** none invented. The hero's facts and the changelog version are checkable.
- **SEO:** meta title and description unchanged (`page.tsx`); primary keyword "task management for small teams".
- **Next steps:** add real customer quotes once there are some; set `APP_STORE_URL`.
