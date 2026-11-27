import type { FeaturePage } from "../types";

const page: FeaturePage = {
  slug: "views",
  kind: "feature",
  nav: "Views",
  icon: "columns-3",
  title: "Board, List, Table, Calendar and Timeline views | Taskeni",
  metaDescription:
    "See the same tasks as a Kanban board, a list, a sortable table, a calendar or a four-week timeline. Every view is on every plan, Free included.",
  eyebrow: "Views",
  h1: "Five views of the same tasks",
  intro:
    "Every board opens as a board, list, table, calendar or timeline. Switch views and the tasks stay the same.",
  mock: "board",
  highlights: [
    { title: "Five views per board", body: "Board, List, Table, Calendar and Timeline on every board." },
    { title: "On every plan", body: "Free workspaces get all five views." },
    { title: "Remembered per board", body: "Each board reopens in the view and filters you last used." },
    { title: "My tasks and activity", body: "Your assigned work across boards, and a daily record of changes." },
  ],
  sections: [
    {
      title: "Board view",
      body:
        "Lists are columns and tasks are cards. Drag a card to move it. Cards show labels, due dates, assignees, checklist progress and a cover image.",
      bullets: [
        "A completion list closes tasks when they land in it.",
        "A task limit per list turns the count red when the list is over.",
      ],
    },
    {
      title: "List and Table",
      body:
        "List view groups tasks by list and sorts them by due date, priority, title or last update. Select several tasks with X or ⇧-click to move, assign, label or reschedule them at once.\n\nTable view gives each task a row with its key, title, list, assignees, priority, due date, time tracked against the estimate and a column per custom field.",
      mock: "table",
    },
    {
      title: "Calendar and Timeline",
      body:
        "Calendar shows a month, a week or an agenda. Drag a task to another day to reschedule it. Recurring work shows its next dates as dashed entries, and undated tasks wait in an Unscheduled tray.\n\nTimeline shows four weeks of bars from start date to due date, with a line for today and overdue work marked.",
      mock: "timeline",
    },
    {
      title: "Across boards",
      body:
        "My tasks collects everything assigned to you, split into overdue, today and upcoming. Home shows what's overdue, what's due this week and how each board is moving. Team activity lists every move, edit and comment by day.",
      mock: "home",
    },
  ],
  related: ["tasks", "planning", "time-tracking", "reports"],
  faq: [
    {
      q: "Are all views on the Free plan?",
      a: "Yes. All five views are on every plan, with unlimited boards and tasks. See [pricing](/pricing).",
    },
    {
      q: "Can I filter a view?",
      a: "Yes. Filter by assignee, label, priority, due date or done state, or use the Mine, Due this week and Hide done chips. Saved filters can be applied by everyone on the board.",
    },
    {
      q: "How far ahead does Timeline show?",
      a: "Four weeks, starting a week before today. The arrows move two weeks at a time. Tasks need a start or due date to appear.",
    },
  ],
};

export default page;
