import type { FeaturePage } from "../types";

/*
 * Team monitoring (the app's /team page, src/app-view/features/team). Every claim here is something
 * the page does today (checked 2026-11-27 against TeamPage.jsx, PersonPage.jsx, convex/team.ts,
 * convex/lib/emailTemplates.ts and src/shared/team.ts). It's on every plan; Timesheets (Reports)
 * and the audit log are not.
 *
 * /features/team-monitoring has its own layout (src/site/landing/home/team-feature.jsx), which
 * shows one live screenshot per section below, in this order. Keep the order when editing.
 */
const page: FeaturePage = {
  slug: "team-monitoring",
  kind: "feature",
  nav: "Team monitoring",
  icon: "eye",
  title: "Team monitoring: see how every person is doing",
  metaDescription:
    "One page for owners and admins: who's on track, who needs support, what's overdue or blocked, hours against estimates, alerts and a Monday digest. Every plan.",
  eyebrow: "",
  h1: "See who’s on track and who has too much.",
  intro:
    "One page for owners and admins, built from due dates, finished tasks and logged time.",
  mock: null,
  visual: "team",
  highlights: [
    { title: "No more chasing updates", body: "The answer to “where are we on this?” is already on the page." },
    { title: "Late work, the day it’s late", body: "Overdue tasks show up the day they slip." },
    { title: "Overload you can see", body: "You get an alert when someone has too much open work." },
  ],
  sections: [
    {
      title: "Everyone sorted by how they’re doing",
      body: "Each person lands in a band from their own on-time rate and overdue work, over 30 days, 90 days, 6 months or a year.",
      bullets: [
        "Doing great means 90% or more on time and nothing overdue.",
        "On track means delivering, with the odd late task.",
        "Needs support means under 60% on time, or 3 or more overdue now.",
      ],
    },
    {
      title: "Open anyone for the full picture",
      body: "Click a name for the numbers behind their band, and act on them from the same page.",
      bullets: [
        "On time, late, overdue, open, blocked and finished work.",
        "Hours logged against estimates.",
        "Reassign or nudge any of their tasks.",
        "Private 1:1 notes that only you can read.",
      ],
    },
    {
      title: "The standup, already written",
      body: "What each person finished since the last working day, what’s due today and what’s in their way. Below it, every deadline in the next two weeks and the work that’s blocked or waiting for review.",
    },
    {
      title: "Spot the board that’s slipping",
      body: "Every board’s open, overdue and blocked work in one table. The people by boards grid shows who’s spread across too many projects.",
    },
    {
      title: "Hours against estimates",
      body: "Logged time next to each person’s estimates, so you see who’s over before the invoice goes out. Below it, who has the most open and overdue work.",
    },
    {
      title: "Ask Keni for a briefing",
      body: "Press **Brief me** and [Keni AI](/features/ai) sums up who needs attention and what to do first, using only the numbers on the page.",
    },
    {
      title: "Alerts, and a digest every Monday",
      body: "Taskeni checks every hour and tells you when something needs you.",
      bullets: [
        "A notification and an email when someone has 1.5× the team’s average open work.",
        "A heads-up when a board starts falling behind.",
        "Every Monday at 8:00, what got done, who needs support, boards at risk, and hours logged and billable.",
      ],
    },
  ],
  related: ["reports", "time-tracking", "ai", "notifications"],
  faq: [
    {
      q: "Who can see Team monitoring?",
      a: "Owners and admins see the whole team. A member sees only their own numbers for the last 30 days.",
    },
    {
      q: "Which plan includes it?",
      a: "Every plan, Free included. Timesheets in Reports are on Pro and Business, and the audit log is on Business. See [Pricing](/pricing).",
    },
    {
      q: "Where do the numbers come from?",
      a: "From the work itself: due dates, when tasks were finished, what's marked blocked, and logged time against estimates.",
    },
    {
      q: "Can I get alerts instead of checking the page?",
      a: "Yes. Owners and admins get a notification and an email when someone is at high load or a board is at risk, plus a digest every Monday at 8:00.",
    },
    {
      q: "Can the person see my 1:1 notes?",
      a: "No. 1:1 notes are private to whoever writes them, so neither the person nor other admins can read them.",
    },
  ],
};

export default page;
