# Landing and marketing page copy (draft)

*Output of the `marketing:draft-content` skill, 2026-11-06. Content type: landing page copy. Voice: `docs/site-brief.md` (plain, specific, no hype words, no fake proof), pushed sharper and bolder as the user asked. Facts checked against `src/shared/plans.ts`, the changelog and the Power-Ups build log. Reviewed afterwards with `marketing:brand-review` (see `brand-review.md`).*

Audience: team leads of cross-functional teams of 3 to 50 (development, design, marketing, agencies) who outgrew one Trello board or find Asana too heavy.

Primary CTA everywhere: **Start free** → `https://app.taskeni.app/signup`. Secondary: **Get the apps** → `/download`.

---

## Home

**Meta title (≤60):** Taskeni: task management for small teams
**Meta description (≤160):** Boards, five views, Keni AI and native iPhone, iPad and Mac apps. Every view on every plan, free for up to 10 members. Start free.

### Hero

- Eyebrow: **Now on iPhone, iPad and Mac**
- H1 options:
  1. **All the work. Every view. Every screen.** *(recommended)*
  2. Everything your team plans, on every plan.
- Sub: **Boards, lists, tables, calendars and timelines for teams of 3 to 50, with Keni AI to clear the busywork. Free for up to 10 people, on the web and on your iPhone, iPad and Mac.**
- CTAs: **Start free** · **Get the apps**
- Under the CTAs: *No card. Every view on Free. Version 1.2.02, shipped October 23, 2026.* (version and date come from the changelog, never typed by hand)
- Visual: animated web app board with the iPhone app overlapping it.

### Apps-live strip

**iPhone · iPad · Mac — available now.** Native apps, same boards, in sync with the web. On the Mac, Taskeni lives in your menu bar.

### Section 1: Views — "Five views. Zero upgrades."

Board, List, Table, Calendar and Timeline sit side by side on every board, on every plan. Trello puts Table and Timeline on Premium; Asana puts Timeline on Starter. Taskeni puts them on Free. *As of November 2026, see the comparisons.*

### Section 2: Built in — "The Power-Ups are already in the box."

Stop stacking add-ons. Taskeni ships the things teams usually bolt on:

| Feature | Line |
|---|---|
| Stale-work signals | See how long a task has sat in a column. Idle cards fade and get a chip. |
| Snooze | Hide a task until Monday. It comes back with a note in your Inbox. |
| Number totals | Sum or average estimates, logged time or any number field on every list. |
| Subtask roll-ups | Parent tasks add up their subtasks. |
| Formula fields *(Pro)* | `{Hours} * {Rate}` on any card. |
| Board guide | A short how-we-work page per board, with a label and list legend. |
| One task, several boards *(Pro)* | Put the same task in another team's column. One task, no copies. |
| Votes | Let people vote on tasks, and on your public request form. |
| Swimlanes | Group board rows by assignee, priority, label or a dropdown field. |
| Timesheets *(Pro)* | People × days for a week, estimate against actual, billable time. |
| Nightly backups *(Business)* | Kept 30 days, with restore. Plus full JSON export on every plan. |

### Section 3: Keni AI — "Keni does the busywork. You make the calls."

Ask in plain language: "What's overdue for Priya this week?" Keni answers, or proposes the moves, dates and assignments. Nothing changes until you click Apply, one Undo reverts the batch, and Keni never deletes anything. It's off until an owner or admin turns it on, and every request is metered in credits, and you see the count.

Chips: ⌘J to ask · Notes to tasks · Catch me up · Search by meaning

### Section 4: Work comes in — "Work arrives on its own."

- **Request forms:** a public form drops tasks into the right list.
- **Email to task:** forward an email to the board's address; it becomes a task.
- **Slack:** file a message as a task with a shortcut; channel updates and link previews.
- **GitHub:** pull requests show up on the task they mention, with their state.
- **MCP:** connect Claude, ChatGPT or Cursor to your boards. Every plan.
- **Automations** *(Pro)*: one trigger, up to three actions, no loops.

### Section 5: Apps — "Native on iPhone, iPad and Mac. Live now."

- **iPhone:** Home with overdue, today and the next 7 days; swipe to complete; quick add; Keni in the bottom bar.
- **iPad:** the sidebar, your boards, and Keni beside your work.
- **Mac:** a real Mac app with windows and tabs. The menu bar holds quick add (⌃⌥Space), Today, Upcoming and your Inbox, so you can tick off work without opening a window.

CTAs: **Download on the App Store** · **Download for Mac**

### Section 6: Stay in the loop — "Fewer pings. Better ones."

Notifications for what you asked for. A daily digest at 8:00 in your time zone with what's overdue, due today and unread. Every email shares one clean layout, with the task and the next step up top. If you've already read it in the app, we don't email it.

### Section 7: Proof without the logos — "We ship in the open."

We don't have customer logos to show you yet, and we won't fake them. Here's what we do have: a public changelog with a version number on every release, pricing with the math shown, and comparison pages with dates and sources.

- Latest: **v1.2.02 · October 23, 2026** (live from `CHANGELOG`)
- Link: **Read the changelog**

### Section 8: Switch — "Bring your Trello boards. Keep your habits."

Export a Trello board as JSON and import it in one go: lists, cards, checklists, labels, dates and matched assignees. Coming from Asana or anywhere else? CSV import. Compare: **Taskeni vs Trello** · **Taskeni vs Asana** · all comparisons.

### Section 9: Pricing teaser — "Free for 10. Fair after that."

Free up to 10 members with every view. Pro $6 and Business $12 per member a month billed yearly. Guests are free. (Live from `plans.ts`.)

### Final CTA

**Your team's next board starts here.** Start free · Get the apps

### FAQ (refreshed)

1. **Is Taskeni a good Trello alternative?** Same boards and cards, plus Table, Calendar and Timeline, subtasks, time tracking and the features Trello sells as Power-Ups, on the free plan. Import a Trello board from its JSON export.
2. **Are there iPhone, iPad and Mac apps?** Yes. Native apps for iPhone, iPad and Mac are available now, and Taskeni works in any browser.
3. **Is Keni AI on by default?** No. (as today)
4. **How much does it cost?** Free for up to 10 members; Pro and Business per member. Guests are free.
5. **Can I invite clients?** Yes, as guests to single boards, or share a read-only link (Pro).
6. **Is my data secure?** Two-step verification, private boards, signed webhooks, export any time. No certifications claimed.

---

## Other page headlines

| Page | H1 | Intro |
|---|---|---|
| /features | Everything a small team runs on. | Views, tasks, planning, Keni AI and the integrations, on every plan unless marked. |
| /features/built-in (new) | Power-Ups, built in. | Stale work, snooze, totals, roll-ups, formulas, votes, swimlanes, timesheets and more. No add-ons to install or pay for. |
| /pricing | Free for 10. Fair after that. | Every view on every plan. Pay for room, automations, reports and more Keni AI. |
| /compare | Taskeni next to the tools you know. | Fair, dated, sourced. Where they're stronger, we say so. |
| /download | Taskeni for iPhone, iPad and Mac. | Native apps, live now. Same boards, synced with the web. |
| /changelog | What's new in Taskeni. | Every release, numbered and dated. |
| /teams | Built for teams that ship together. | Development, design, marketing and agencies on one workspace. |
| /security | Security, stated plainly. | What we do, what we don't claim. |
| /help | Help center | (unchanged) |
| /blog | Notes from the team. | How we build and price Taskeni, and how teams use it. |

## Notes

- **Brand voice applied:** site brief rules; sharper headlines (short declaratives, contrast with competitors stated as sourced facts).
- **Social proof:** none invented. Section 7 uses verifiable product facts.
- **SEO:** primary keyword "task management for small teams"; secondary "Trello alternative", "Trello power-ups alternative", "team task app for iPhone and Mac".
- **Open item:** the iOS App Store URL is not in the repo. One constant (`APP_STORE_URL`) holds it.
