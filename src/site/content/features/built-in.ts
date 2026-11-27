import type { FeaturePage } from "../types";

const page: FeaturePage = {
  slug: "built-in",
  kind: "feature",
  nav: "Built in",
  icon: "layout-grid",
  title: "Trello Power-Ups built in: snooze, totals, votes | Taskeni",
  metaDescription:
    "Stale-work signals, snooze, number totals, roll-ups, formula fields, votes, swimlanes, timesheets and backups are built into Taskeni, with nothing to install.",
  eyebrow: "Built in",
  h1: "The Power-Ups are already in the box",
  intro:
    "Teams on Trello add Power-Ups for the same handful of jobs. Taskeni builds them in, and most are on the Free plan.",
  mock: "board",
  highlights: [
    { title: "Mostly on Free", body: "Stale-work signals, snooze, totals, roll-ups, the board guide, votes and swimlanes." },
    { title: "Pro adds", body: "Formula fields, one task on several boards, timesheets and public voting on request forms." },
    { title: "Business adds", body: "Nightly backups, kept 30 days, with restore." },
    { title: "Works with Keni AI", body: "Keni AI reads board guides, formulas and votes when it answers." },
  ],
  sections: [
    {
      title: "Stale-work signals",
      body:
        "Turn on Flag idle tasks for a list and pick how many days counts as idle. Cards that sit longer fade and show an idle chip. Reports add time in each column, so you can see where work waits.",
      bullets: [
        "The idle in list automation trigger can move, label or assign a task after a set number of idle days (automations are on Pro).",
      ],
    },
    {
      title: "Snooze and the board guide",
      body:
        "Snooze a task until a date. It comes back that morning with a Back from snooze note in your Inbox.\n\nEach board can have a short Markdown guide with a legend of its lists and labels. New members see it the first time they open the board. It can go on a client share link, and Keni AI reads it.",
    },
    {
      title: "Totals, roll-ups and formulas",
      body:
        "Pick one number for a board and every list header shows its sum or average, with a totals row in Table view. A parent task rolls up how many of its subtasks are done, and their hours.",
      bullets: [
        "Formula fields calculate a value from other number fields on the task, like `{Hours} * {Rate}`. New formula fields are on Pro and Business.",
      ],
      mock: "table",
    },
    {
      title: "Several boards, votes and swimlanes",
      body:
        "Also show on… puts one task in a column of another board. Each board moves it through its own columns, and comments, checklists and time stay on the one task. A task from a private board stays hidden from people who can't see that board. On Pro and Business.\n\nWith votes on, people vote on tasks and any view sorts by votes. On Pro, visitors to a public request form can vote too and get an email when the task is done. Swimlanes group Board view rows by assignee, priority, label or a dropdown field.",
    },
    {
      title: "Timesheets, export and backups",
      body:
        "Timesheets in Reports show each person's week, estimate against actual and billable time, with CSV download (Pro and Business). Any board can be exported as JSON or printed. Owners and admins can export the whole workspace and import it again as new boards.\n\nBusiness adds a backup every night, kept 30 days, which owners and admins can download or restore.",
    },
  ],
  related: ["views", "tasks", "reports", "automations"],
  faq: [
    {
      q: "Do I need to install anything?",
      a: "No. Turn each one on where you want it: idle flags per list, votes and totals per board, swimlanes from Board view.",
    },
    {
      q: "Which of these are free?",
      a: "Stale-work signals, snooze, totals, roll-ups, the board guide, votes, swimlanes, JSON export and print are on every plan. Formula fields, one task on several boards, timesheets and public voting need Pro or Business. Nightly backups are on Business. See [pricing](/pricing).",
    },
    {
      q: "I use a Power-Up that isn't here. What then?",
      a: "Check [integrations](/features/integrations) for Slack, GitHub, email-to-task, request forms, webhooks, the REST API and the [MCP server](/features/mcp), or [tell us](/contact) what you need.",
    },
  ],
};

export default page;
