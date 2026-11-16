import type { FeaturePage } from "../types";

const page: FeaturePage = {
  slug: "built-in",
  kind: "feature",
  nav: "Built in",
  icon: "layout-grid",
  title: "Trello Power-Ups, built in: stale work, snooze, totals, formulas, votes | Taskeni",
  metaDescription:
    "Stale-work signals, snooze, number totals, roll-ups, formula fields, votes, swimlanes, timesheets and backups, built into Taskeni. No add-ons to install.",
  eyebrow: "Built in",
  h1: "The Power-Ups are already in the box.",
  intro:
    "Teams on Trello add Power-Ups for the same handful of jobs. Taskeni builds them in, and most of them are on the free plan. Nothing to install, nothing extra to pay per add-on.",
  mock: "board",
  highlights: [
    { title: "Mostly on Free", body: "Stale-work signals, snooze, totals, roll-ups, the board guide, votes and swimlanes are on every plan." },
    { title: "Pro adds", body: "Formula fields, one task on several boards, timesheets and public voting on request forms." },
    { title: "Business adds", body: "Nightly backups, kept 30 days, with restore." },
    { title: "Works with Keni AI", body: "Keni AI reads board guides, formulas and votes when it answers about your work." },
  ],
  sections: [
    {
      title: "Stale-work signals: see what's sitting still",
      body:
        "Turn on **Flag idle tasks** for a list and pick how many days counts as idle. Cards that have sat in that list longer fade a little and show an idle chip, and every task records how long it spent in each column. Reports add **time in each column**, so you can see where work waits.",
      bullets: [
        "An automation trigger, **idle in list**, can move, label or assign a task once it's been idle for a number of days (automations are on Pro).",
        "Opt in per list, so only the columns where waiting matters show it.",
      ],
      mock: "board",
    },
    {
      title: "Snooze: out of sight until it matters",
      body:
        "Snooze a task until a date (tomorrow, next Monday, or any day you type). It steps out of your way, then comes back on that morning with a **Back from snooze** note in your Inbox. Unsnooze any time.",
    },
    {
      title: "Number totals, roll-ups and formula fields",
      body:
        "Pick one number for a board (estimates, logged time, or any number field) and every list header shows its sum or average; the Table view adds a totals row. A parent task rolls up its subtasks: how many are done, and their hours.",
      bullets: [
        "**Formula fields** work out a value from other number fields on the same task, like `{Hours} * {Rate}`. Values are calculated, never typed, and Keni AI sees the result. New formula fields are on Pro and Business.",
      ],
      mock: "table",
    },
    {
      title: "Board guide: how this board works, written down",
      body:
        "Every board can have a short guide in Markdown, with a legend of its lists and labels. New members see it once, the first time they open the board, and anyone can open it later from the board's views. You can include it on a client share link, and Keni AI reads it when it answers about the board.",
    },
    {
      title: "One task on several boards",
      body:
        "Use **Also show on…** to put the same task in a column of another board, so design and marketing can both track the launch email without copies. Each board moves it through its own columns; comments, checklists and time stay on the one task. A task from a private board stays private: people who can't see its home board see only what's on their board. On Pro and Business.",
    },
    {
      title: "Votes and swimlanes",
      body:
        "Turn on **votes** for a board and people can vote on tasks; sort any view by most votes. On Pro, visitors to your public request form can vote too, and they get an email when the task they voted for is done.",
      bullets: [
        "**Swimlanes** group the Board view's rows by assignee, priority, label or a dropdown field. Drag a card between rows to change it.",
      ],
    },
    {
      title: "Timesheets, export, print and backups",
      body:
        "**Timesheets** in Reports show people by days for any week, estimate against actual, and billable time, with CSV download (Pro and Business). Any board can be exported as JSON or printed, and owners and admins can export the whole workspace and import it again as new boards.",
      bullets: [
        "**Nightly backups** on Business: a copy of the workspace every night, kept 30 days, which owners and admins can download or restore.",
      ],
    },
  ],
  related: ["views", "tasks", "reports", "automations"],
  faq: [
    {
      q: "Do I need to install anything?",
      a: "No. These are part of Taskeni. Turn each one on where you want it: idle flags per list, votes and totals per board, swimlanes from the Board view.",
    },
    {
      q: "Which of these are free?",
      a: "Stale-work signals, snooze, number totals, subtask roll-ups, the board guide, votes on tasks, swimlanes, JSON export and print are on every plan. Formula fields, one task on several boards, timesheets and public voting need Pro or Business. Nightly backups are on Business. See [pricing](/pricing).",
    },
    {
      q: "Do they work in the iPhone, iPad and Mac apps?",
      a: "You'll see your tasks and boards everywhere. Some of the newest board features, like swimlanes, totals, formulas and the board guide, are on the web for now.",
    },
    {
      q: "I use a Trello Power-Up that isn't here. What then?",
      a: "Check [integrations](/features/integrations): Slack, GitHub, email-to-task, request forms, webhooks, a REST API and an [MCP server](/features/mcp) cover a lot of the rest. Or [tell us](/contact) what you need.",
    },
  ],
};

export default page;
