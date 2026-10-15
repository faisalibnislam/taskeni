import type { FeaturePage } from "../types";

const page: FeaturePage = {
  slug: "views",
  kind: "feature",
  nav: "Views",
  icon: "columns-3",
  title: "Board, List, Table, Calendar, and Timeline views | Taskeni",
  metaDescription:
    "See the same tasks as a Kanban board, a list, a sortable table, a calendar, or a four-week timeline. Every view is on every plan, Free included.",
  eyebrow: "Views",
  h1: "Five views of the same plan",
  intro:
    "Every board in Taskeni can be read as a board, a list, a table, a calendar, or a timeline. Switch views and the tasks stay the same, so each person can work the way the job needs.",
  mock: "board",
  highlights: [
    { title: "Five views per board", body: "Board, List, Table, Calendar, and Timeline sit side by side on every board." },
    { title: "On every plan", body: "No view is held back for a paid tier. Free workspaces get all five." },
    { title: "Remembered per board", body: "Each board reopens in the view and filters you last used." },
    { title: "Plus My tasks and activity", body: "Your assigned work across boards, and a day-by-day record of what changed." },
  ],
  sections: [
    {
      title: "Board view: Kanban the way you expect",
      body:
        "Lists are columns and tasks are cards. Drag a card to move it, or open it for the details. Two board settings keep the flow honest.",
      bullets: [
        "A **completion list** closes tasks when they land in it, so Done always means done.",
        "A **task limit** per list shows the count against the limit and turns it red when the list is over.",
        "Cards show labels, due dates, assignees, checklist progress, and a cover image.",
      ],
      mock: "board",
    },
    {
      title: "List view: every task in rows",
      body:
        "List view groups tasks by list and lets you sort by due date, priority, title, or most recently updated. It is the quickest way to scan a long board or tidy up a backlog with bulk actions: select several tasks with X or ⇧-click and move, assign, label, or reschedule them at once.",
      mock: "list",
    },
    {
      title: "Table view: one row per task, one column per field",
      body:
        "Table view lays out key, title, list, assignees, priority, due date, time tracked against the estimate, and a column for each custom field. Sort by title, priority, or due date, or by recently updated. Development teams scan it at standup; agencies use it to check client and budget fields at a glance.",
      mock: "table",
    },
    {
      title: "Calendar and Timeline: see dates before they collide",
      body:
        "Calendar shows a month, a week, or an agenda. Drag a task onto another day to reschedule it, and recurring work shows its upcoming dates as dashed entries. Tasks without a date wait in an Unscheduled tray.\n\nTimeline shows four weeks at a time as bars from start date to due date, with a line for today and overdue work marked. Step back or forward two weeks at a time to plan a launch or spot overlaps.",
      mock: "timeline",
    },
    {
      title: "Across boards: My tasks, Home, and team activity",
      body:
        "My tasks collects everything assigned to you on every board, split into overdue, today, and upcoming. Home shows what's overdue, what's due this week, and how each board is moving. Team activity lists every move, edit, and comment by day, filtered by person or board.",
      mock: "mytasks",
    },
  ],
  related: ["tasks", "planning", "time-tracking", "reports"],
  faq: [
    {
      q: "Are all views included on the Free plan?",
      a: "Yes. Board, List, Table, Calendar, and Timeline are on every plan, with unlimited boards and tasks. See [pricing](/pricing) for what the paid plans add.",
    },
    {
      q: "Does Taskeni have a Kanban board?",
      a: "Yes. Board view is a Kanban board with drag and drop, task limits per list, and a completion list that closes tasks when they land in it.",
    },
    {
      q: "Can I filter a view?",
      a: "Yes. Filter a board by assignee, label, priority, due date, or done state, or use the one-click chips for Mine, Due this week, and Hide done. Save a filter to reuse it, and everyone on the board can apply it from Saved filters.",
    },
    {
      q: "How far ahead does Timeline show?",
      a: "Four weeks at a time, starting a week before today. Use the arrows to move two weeks back or forward. Tasks need a start or due date to appear; the view tells you how many undated tasks it is leaving out.",
    },
    {
      q: "Can I change a due date from Calendar view?",
      a: "Yes. Drag a task onto another day in month or week view to reschedule it. Undo (⌘Z) puts it back.",
    },
  ],
};

export default page;
