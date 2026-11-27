import type { FeaturePage } from "../types";

const page: FeaturePage = {
  slug: "tasks",
  kind: "feature",
  nav: "Tasks",
  icon: "list-checks",
  title: "Subtasks, dependencies and custom fields | Taskeni",
  metaDescription:
    "Break work into subtasks and checklists, mark what is blocked by what, and add custom fields to each board. All of it is on every Taskeni plan.",
  eyebrow: "Tasks",
  h1: "Tasks that hold the whole piece of work",
  intro:
    "A task carries its subtasks, checklists, blockers, custom fields, files and comments. All of it is on every plan, Free included.",
  mock: "task",
  highlights: [
    { title: "Subtasks", body: "Each with its own owner and due date." },
    { title: "Blocked-by links", body: "See what is waiting on what, from either task." },
    { title: "Checklists", body: "Several named checklists per task, with progress on the card." },
    { title: "Custom fields", body: "Text, number, date, URL, select and checkbox, per board." },
  ],
  sections: [
    {
      title: "Subtasks and checklists",
      body:
        "A subtask is a real task with its own key, assignee and due date, grouped under its parent. For smaller steps, add named checklists such as QA or Handoff.",
      bullets: [
        "Task templates keep subtasks and checklists, so repeat work starts set up.",
        "With Keni AI on, Suggest steps proposes three to eight steps. Nothing is added until you pick them.",
      ],
    },
    {
      title: "Dependencies",
      body:
        "Mark a task as blocked by another task on the same board. It shows what it's waiting on and whether that work is done, and the blocking task lists what it holds up.",
    },
    {
      title: "Custom fields",
      body:
        "Each board defines its own fields, for a client name, a budget, story points or a link to the design file. They show in Table view, export to CSV and can go on the board's request form.",
      mock: "table",
    },
    {
      title: "Comments and files",
      body:
        "Comments support Markdown and @mentions of people who can see the board. Paste a screenshot, drop files on the task, or pin feedback to a spot on an image as a numbered comment you can resolve.",
      bullets: [
        "Task keys like TSK-12 link automatically.",
        "Move or copy a task to another board.",
        "Deleted tasks stay in Trash for 30 days, and ⌘Z undoes most changes.",
      ],
    },
  ],
  related: ["views", "time-tracking", "planning", "ai"],
  faq: [
    {
      q: "Are subtasks and dependencies on the Free plan?",
      a: "Yes. Subtasks, blocked-by links, checklists and custom fields are on every plan. See [pricing](/pricing).",
    },
    {
      q: "Can a task be blocked by a task on another board?",
      a: "Not yet. Blocked-by links connect tasks on the same board.",
    },
    {
      q: "Can I bring my Trello cards over?",
      a: "Yes. Import from Trello reads a board's JSON export, one board at a time, with its lists, cards, checklists, labels and due dates. Attachments and comments stay in Trello. From other tools, import a CSV. See [Taskeni vs Trello](/compare/trello).",
    },
  ],
};

export default page;
