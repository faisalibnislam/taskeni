import type { FeaturePage } from "../types";

/*
 * Team monitoring (the app's /team page, src/app-view/features/team). Every claim here is something
 * the page does today (checked 2026-11-27 against TeamPage.jsx, PersonPage.jsx, convex/team.ts and
 * src/shared/team.ts). It's on every plan; Timesheets (Reports) and the audit log are not.
 */
const page: FeaturePage = {
  slug: "team-monitoring",
  kind: "feature",
  nav: "Team monitoring",
  icon: "eye",
  title: "Team monitoring: see how every person on your team is doing",
  metaDescription:
    "One page for owners and admins: who's on track, who needs support, what's overdue or blocked, hours against estimates, alerts and a Monday digest. Every plan.",
  eyebrow: "Team monitoring",
  h1: "Full visibility into your team, without asking for updates.",
  intro:
    "Owners and admins get one page for the whole team: who's on track and who needs support, what's overdue, blocked or due today, and where the hours went. It's built from the work itself, so nobody has to fill in a status report.",
  mock: null,
  visual: "team",
  highlights: [
    { title: "Everyone, sorted", body: "Each person in a band, Needs support, On track or Doing great, from on-time rate and overdue work." },
    { title: "Today's standup", body: "Done since the last working day, due today, overdue and blocked, for each person." },
    { title: "Alerts and a digest", body: "A heads-up when someone's overloaded or a board falls behind, and a summary every Monday at 8:00." },
    { title: "On every plan", body: "Free included. Only owners and admins see the whole team." },
  ],
  sections: [
    {
      title: "Know who's on track and who needs support",
      body:
        "Team monitoring sorts everyone into bands over the last 30 days, 90 days, 6 months or year, from their tasks' due dates and when they were finished. Pin the people and boards you watch most to a watchlist at the top.",
      bullets: [
        "**Doing great:** 90% or more on time, with nothing overdue.",
        "**On track:** delivering, with the odd late task.",
        "**Needs support:** under 60% on time, or 3 or more tasks overdue now.",
        "**Not enough to judge:** too few tasks due in the period to say.",
      ],
    },
    {
      title: "Open anyone's page for the full picture",
      body: "Click a person to see the numbers behind their band and act on them from the same page.",
      bullets: [
        "**On-time rate**, tasks finished late, overdue now, open, blocked and finished.",
        "**Hours logged against estimates**, so you see who's over before the invoice does.",
        "**Reassign or nudge** any of their tasks without opening the board.",
        "**Private 1:1 notes:** only you can read what you write, not the person and not other admins.",
      ],
    },
    {
      title: "Today's standup, already written",
      body:
        "The Today tab replaces the morning round of \"what are you working on?\". For each person: what they finished since the last working day, what's due today, what's overdue and what's blocked. Below it, every deadline in the next 14 days, the work that's blocked or waiting for review, and the tasks with no owner or no date, which you can fix right there.",
    },
    {
      title: "Every board's health at a glance",
      body:
        "The Boards tab shows how each board is doing and a grid of people by boards with their open and overdue tasks, so you can see where one person is stretched across too many projects. The Insights tab puts logged time next to estimates for the whole team.",
    },
    {
      title: "Alerts before things slip, and a Monday digest",
      body: "You don't have to keep the page open. Taskeni checks every hour and tells you when something needs you.",
      bullets: [
        "**High load:** a notification and email when someone has at least 1.5× the team's average open work.",
        "**Board at risk:** a heads-up when a board starts falling behind.",
        "**Monday 8:00 digest** in your workspace's time zone: what got done last week, how many people need support, boards at risk, and hours logged and billable.",
      ],
    },
    {
      title: "Ask Keni for a briefing",
      body:
        "Press **Brief me** and [Keni AI](/features/ai) writes a short summary of the page for you: who needs attention, what's at risk and what to do first. It's built only from the numbers on the page.",
    },
    {
      title: "More ways to see the work",
      body: "Team monitoring sits alongside the rest of Taskeni's reporting.",
      bullets: [
        "**Workload** on the Members screen: everyone's open tasks and estimated hours, week by week.",
        "**Timesheets** in [Reports](/features/reports): hours per person per day, with a drill-down (Pro and Business).",
        "**Audit log:** who changed members, boards, tasks, integrations and billing, kept for a year (Business).",
      ],
    },
  ],
  related: ["reports", "time-tracking", "ai", "notifications"],
  faq: [
    {
      q: "Who can see Team monitoring?",
      a: "Owners and admins see the whole team and each person's page. A member who opens it sees only their own numbers for the last 30 days.",
    },
    {
      q: "Which plan includes it?",
      a: "Every plan, Free included. Timesheets in Reports are on Pro and Business, and the audit log is on Business. See [Pricing](/pricing).",
    },
    {
      q: "Where do the numbers come from?",
      a: "From the work itself: task due dates, when tasks were finished, what's marked blocked, and the time people log on tasks against their estimates. Nobody fills in a report.",
    },
    {
      q: "Can I get alerts instead of checking the page?",
      a: "Yes. Owners and admins get a notification and an email when someone is at high load or a board is at risk, and a digest every Monday at 8:00.",
    },
    {
      q: "Can the person see my 1:1 notes?",
      a: "No. 1:1 notes are private to whoever writes them. The person and other admins can't read them.",
    },
  ],
};

export default page;
