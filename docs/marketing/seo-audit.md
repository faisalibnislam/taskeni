# SEO audit: taskeni.app marketing site

*Output of the `marketing:seo-audit` skill, run 2026-11-06 against the local build (http://localhost:3101/site, commit 3fb3e77). No SEO tool (Ahrefs, Semrush) is connected, so volume and difficulty are relative estimates from the keyword landscape, not measured data. Connecting Ahrefs via MCP would replace them with real numbers.*

## Executive summary

The technical foundation is strong: every page has one H1, a unique title and description, a canonical URL, Open Graph images, JSON-LD on home, pricing, features, compare and teams pages, a generated sitemap and a robots file. The content is the problem, not the plumbing. The site still says the iPhone, iPad and Mac apps are "coming soon", the home FAQ says Trello boards must be recreated by hand (there is an importer now), the home title is too long, and nothing ranks-ready exists for the apps, the Power-Up-style features shipped in PR #2, or integrations like Slack and GitHub.

**Top 3 priorities**
1. Fix outdated claims (apps live, Trello importer) in home FAQ, compare rows and JSON-LD. *Critical for trust and for rich results.*
2. Add an apps page (`/apps`, iPhone, iPad, Mac) and point `/download` at it; the brief already lists `/apps` but it 404s.
3. Rewrite the home title and description around "task management for small teams" + "Trello alternative" and add the new features as indexable sections and feature pages.

**Overall:** strong foundation, needs content work.

## Keyword opportunities

| Keyword | Est. difficulty | Opportunity | Current page | Intent | Recommended content |
|---|---|---|---|---|---|
| trello alternative | Hard | High | /compare/trello, blog | Commercial | Keep compare page; refresh rows, add "Power-Ups built in" section |
| trello alternative for small teams | Moderate | High | blog post | Commercial | Blog + compare internal links |
| task management for small teams | Moderate | High | / | Commercial | Home title/H1 |
| asana alternative for small teams | Moderate | High | /compare/asana | Commercial | Refresh compare page |
| free kanban board with timeline view | Easy | High | /features/views | Commercial | Feature page section |
| trello power-ups alternative / trello without power-ups | Easy | High | none | Commercial | New feature page "Built-in Power-Ups" |
| trello time in list / card aging | Easy | Medium | none | Informational | Feature page section (stale-work signals) |
| kanban formula fields / roll-up fields | Easy | Medium | none | Informational | Feature page section |
| task manager mac menu bar | Easy | High | /download | Commercial | Apps page (Mac section) |
| team task app iphone ipad | Moderate | High | none | Commercial | Apps page |
| email to task / create tasks from email | Moderate | Medium | features/integrations | Commercial | Feature section |
| slack task management integration | Moderate | Medium | features/integrations | Commercial | Integrations page section |
| github pull request task tracking | Moderate | Medium | features/integrations | Commercial | Integrations section |
| mcp server task management / claude task manager | Easy | High | /features/mcp | Commercial | Keep, strengthen |
| request form to kanban board | Easy | Medium | features/automations? | Commercial | Forms section |
| kanban swimlanes | Moderate | Medium | none | Informational | Views page section |
| ai task management small team | Hard | Medium | /features/ai | Commercial | AI page, pricing honesty angle |
| project management changelog / versioned releases | Easy | Low | /changelog | Navigational | Changelog page |
| how to snooze a task | Easy | Low | none | Informational | Help article |
| client share link project board | Easy | Medium | /features/client-sharing | Commercial | Keep |
| timesheets kanban | Easy | Medium | /features/time-tracking | Commercial | Add timesheets section |
| trello import json | Easy | Medium | help | Transactional | Help + compare |

## On-page issues

| Page | Issue | Severity | Fix |
|---|---|---|---|
| / | FAQ says "recreate your lists… move cards over" — Trello JSON import exists | Critical | Rewrite FAQ answer around the importer |
| /compare/trello, /compare/asana (+6 others) | Mobile row: "iPhone, iPad, and Mac apps coming soon" | Critical | "Native iPhone, iPad and Mac apps"; drop "need native iOS apps today" from chooseThem (keep Android) |
| / | Title is 76 characters | High | ≤60: "Taskeni: task management for small teams" |
| / | Description 192 characters | Medium | ≤160, add "iPhone, iPad and Mac" |
| / | og:title "the Trello alternative…" differs from title | Low | Align |
| /download | Title "Download Taskeni for Mac" only | High | "Taskeni for iPhone, iPad and Mac" + iOS section |
| /apps, /mac | 404, but the site brief lists /apps | High | Add /apps (or redirect to /download) |
| /changelog | Description 80 characters, no JSON-LD | Medium | Longer description; latest version in copy |
| /blog | Description 97 characters | Low | Expand |
| /features, /compare, /teams | No ItemList / BreadcrumbList JSON-LD | Low | Add BreadcrumbList |
| Home JSON-LD | `operatingSystem: "Web, iOS, macOS"` fine; no `downloadUrl`/iOS app link | Medium | Add MobileApplication entity with App Store URL once set |

## Content gaps

| Topic | Why | Format | Priority | Effort |
|---|---|---|---|---|
| Built-in Power-Ups (stale work, snooze, totals, roll-ups, formulas, votes, swimlanes, board guide, one task on several boards, timesheets) | Direct Trello switching query space; nothing indexed yet | Feature page | High | Moderate |
| iPhone, iPad and Mac apps | Apps live; zero coverage | Apps page | High | Moderate |
| Mac menu bar quick add | Distinctive, low competition | Section on apps page | High | Quick win |
| Forms, email-to-task, Slack, GitHub | Capture queries Trello now owns | Integrations page sections | Medium | Moderate |
| Digests and emails | Notification fatigue is a top complaint in the category | Notifications page section | Low | Quick win |
| Templates gallery | Competitors win "template" queries | Template pages | Medium | Substantial |
| Changelog as proof | Freshness signal | Home strip + changelog | Medium | Quick win |

## Technical checklist

| Check | Status | Details |
|---|---|---|
| One H1 per page | Pass | All sampled pages |
| Unique titles + descriptions | Pass | Lengths flagged above |
| Canonicals | Pass | taskeni.app paths |
| Sitemap | Pass | Generated from content; add /apps when built |
| robots.txt | Pass | Allows all on taskeni.app, blocks raw /site/ path |
| Structured data | Pass/Warning | Org, WebSite, SoftwareApplication, FAQPage, Product; FAQ content stale |
| Image alt text | Pass | No `<img>` without alt; mocks are HTML |
| Open Graph images | Pass | Generated per page |
| Mobile | To verify | Checked in the browser during the revamp |
| Motion / CLS | Warning | Animated mocks must reserve space to avoid layout shift and respect reduced motion |
| 404s | Warning | /apps referenced in docs/site-brief.md but missing |

## Competitor comparison (qualitative)

| Dimension | Taskeni | Trello | Asana | Winner |
|---|---|---|---|---|
| Comparison content | 8 dated, sourced pages | Few | Some | Taskeni |
| Content depth | ~13 feature, 4 team, 4 blog pages | Very large | Very large | Competitors |
| Publishing frequency | Low (blog), high (changelog) | High | High | Competitors |
| Backlinks | New domain, few | Very strong | Very strong | Competitors |
| Technical | Clean, fast, SSR | Good | Good | Even |
| SERP features | FAQ schema present | Many | Many | Competitors |

## Action plan

**Quick wins (this revamp)**
- Fix stale claims: apps live, Trello importer (high impact, 1 hour).
- New home title/description/OG (high, 15 min).
- Add /apps page and sitemap entry; retitle /download (high, half day).
- Add "Built in" features page for the Power-Ups set and link it from home, Trello compare and features hub (high, half day).
- Expand changelog and blog descriptions (low, 10 min).

**Strategic (this quarter)**
- Templates gallery with one indexed page per template.
- Blog cluster: "Trello Power-Up alternatives" (one post per job: time in list, card aging, voting, formulas).
- Help articles for every new feature (snooze, formulas, board guide).
- Earn links: publish the AI pricing method and changelog cadence as shareable posts.
