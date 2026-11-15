# Marketing site strategy and page plan (for approval)

*2026-11-06. Built from the user's answers and the four skill outputs in this folder: `competitive-brief.md`, `seo-audit.md`, `landing-copy.md`, `brand-review.md`.*

## Decisions from the user

| Question | Answer |
|---|---|
| Audience | Small cross-functional teams of 3–50 |
| Positioning | Calm, complete, everywhere |
| Competitors up front | Trello and Asana |
| Primary CTA | Start free → app.taskeni.app/signup; secondary "Get the apps" |
| App links | Mac: notarized DMG at /download/mac. iPhone/iPad: App Store link (one `APP_STORE_URL` constant; **URL still needed**) |
| Pricing | As in `src/shared/plans.ts` |
| Tone | Sharper and bolder, inside the site-brief voice rules |
| Social proof | None yet; use verifiable product facts |

## Strategy in one line

**Everything a small team plans, with every view on every plan, on the web, iPhone, iPad and Mac.** Trello is drifting to personal capture and Asana to enterprise agents; we take the middle they're leaving, and prove it with live product, not logos.

## Message pillars (in page order)

1. **Complete:** five views on Free; the Power-Ups built in.
2. **Everywhere:** native iPhone, iPad and Mac apps, live now; the Mac menu bar.
3. **Helpful AI, honestly priced:** Keni AI proposes, you apply; credits you can see.
4. **Work comes in on its own:** forms, email-to-task, Slack, GitHub, MCP, automations.
5. **Calm:** fewer, better notifications; daily digest; redesigned emails.
6. **Built in the open:** versioned changelog, open pricing, sourced comparisons.

## Home page (new structure)

| # | Section | Visual (HTML/CSS, animated, reduced-motion safe) |
|---|---|---|
| 1 | Hero: "All the work. Every view. Every screen." + Start free / Get the apps + live version line | Web app board window with cards moving; iPhone frame overlapping with Home list |
| 2 | Apps-live strip: iPhone · iPad · Mac — available now | Device glyphs |
| 3 | Five views, zero upgrades (dated Trello/Asana note) | View switcher cycling Board → Table → Timeline → Calendar |
| 4 | Power-Ups, built in (11 tiles) | Mini UI per tile: idle chip, snooze chip, list total, formula cell, swimlane, vote count… |
| 5 | Keni AI (existing mark motion from `keni.css`) | Ask panel typing a question, proposed changes, Apply |
| 6 | Work arrives on its own | Form → card, email → card, Slack message → card, GitHub PR chip |
| 7 | Native on iPhone, iPad and Mac | iPhone Home screen, Mac menu bar popover (Today / Upcoming / Inbox) |
| 8 | Fewer pings, better ones | Digest email card |
| 9 | We ship in the open | Live changelog strip (latest 3 releases from `CHANGELOG`) |
| 10 | Switch from Trello / Asana | Import progress mock |
| 11 | Pricing teaser (live prices) | — |
| 12 | FAQ (refreshed) + final CTA | — |

Existing story components (`ProblemStory`, `SolutionsStory`, `AnalyticsStory`, `Templates`) are retired from home; their CSS stays only where other pages use it.

## Other pages

| Page | Plan |
|---|---|
| /features | **Keep**, new hub layout grouped by pillar; add **/features/built-in** (Power-Ups set) |
| /features/apps | **Update**: apps live, Mac menu bar, iPhone/iPad sections |
| /features/notifications, integrations, ai | **Update** copy: digests and emails, Slack/GitHub/MCP, Keni |
| /pricing | **Keep** structure, new hero and a "What Free includes vs Trello Free vs Asana Personal" table (dated) |
| /compare | **Keep**, lead with Trello and Asana; update all 8 pages' mobile rows (apps live) |
| /teams | **Keep** |
| /download | **Expand** into "Taskeni for iPhone, iPad and Mac" (App Store + DMG); add **/apps** redirecting to it |
| /changelog | **Keep**, new header with latest version and release-type legend |
| /security, /help, /blog | **Keep**, refreshed headers only |
| Nav | Features · Pricing · Compare · Apps · Changelog; CTA "Start free" |

## SEO changes

New home title/description, /download retitled, /apps + /features/built-in in the sitemap, MobileApplication JSON-LD, refreshed FAQ JSON-LD, longer changelog and blog descriptions, `docs/site-brief.md` updated (apps live).

## Out of scope / follow-ups

Templates gallery, Android, real customer stories, App Store badge until the URL exists.
