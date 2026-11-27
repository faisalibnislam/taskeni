import type { Compare } from "../types";

const page: Compare = {
  slug: "notion",
  name: "Notion",
  titleSuffix: "a ready-made task manager instead of a Notion setup",
  metaDescription:
    "Taskeni vs Notion: a ready-made task manager with time tracking, workload, and reminders, versus building one from databases. Where Notion is stronger.",
  intro:
    "Notion is a flexible workspace for docs and databases that teams can shape into a task tracker. Taskeni is task management from the start: boards, views, time tracking, and notifications without building the system first.",
  chooseTaskeni: [
    "You want a task manager that works on day one, without designing databases and templates",
    "You track time against estimates (Notion has no built-in timer)",
    "You want workload, My tasks, reminders, and a weekly review built for tasks",
    "You want automations, reports, and client share links on one plan at $6 per member (Pro, billed yearly)",
    "You want Keni AI on every plan, metered in credits, rather than tied to a Business plan",
  ],
  chooseThem: [
    "Your team writes a lot: specs, wikis, and meeting notes belong next to the work",
    "You want to design your own databases, properties, and views for many kinds of data",
    "You want Notion Agent, AI meeting notes, and Custom Agents (Business and up, or Notion credits)",
    "You publish pages or sites to the web",
    "You need desktop and mobile apps with offline access today",
  ],
  same:
    "Boards, tables, calendars, and timelines over the same tasks; subtasks and dependencies; custom properties; repeating work; comments and @mentions; guests; and an MCP server for AI assistants.",
  rows: [
    { feature: "Built for", taskeni: "Task management for teams of any size", them: "Docs, wikis, and databases you shape into a tracker" },
    {
      feature: "Views",
      taskeni: "Board, List, Table, Calendar, and Timeline on every plan",
      them: "Table, Board, Timeline, Calendar, List, Gallery, and Chart database views",
    },
    { feature: "Subtasks and dependencies", taskeni: "Every plan", them: "Every plan (database subtasks and dependencies)" },
    { feature: "Custom fields", taskeni: "Every plan", them: "Custom properties on every plan" },
    { feature: "Time tracking with estimates", taskeni: "Built in, with timers", them: "No built-in timer" },
    { feature: "Recurring tasks", taskeni: "Built in", them: "Repeating database templates" },
    { feature: "Automations", taskeni: "Pro plan", them: "Buttons on Free; database automations on Plus and up" },
    { feature: "Guests", taskeni: "3 per board on Free; unlimited on Pro", them: "10 on Free; unlimited on paid plans" },
    {
      feature: "Reports",
      taskeni: "Cycle time, throughput, and overdue trend on Pro",
      them: "Charts: 1 on Free, unlimited on Plus and up",
    },
    { feature: "Docs and wikis", taskeni: "Task descriptions and comments in Markdown; no wiki", them: "Yes, the core of the product" },
    {
      feature: "Built-in AI",
      taskeni: "Keni AI on every plan, off by default; metered in credits (100 a month on Free)",
      them: "Notion Agent on Business and up (trial on Free and Plus); Custom Agents use credits at $10 per 1,000",
    },
    {
      feature: "MCP server and API",
      taskeni: "MCP server, REST API, and webhooks on every plan",
      them: "Hosted MCP server (OAuth), public API, and webhooks",
    },
    { feature: "Two-step verification", taskeni: "Yes, with ten backup codes", them: "Yes" },
    {
      feature: "Apps",
      taskeni: "Native iPhone, iPad, and Mac apps; any browser elsewhere (no Android app)",
      them: "Desktop and mobile apps with offline access",
    },
  ],
  pricing: {
    taskeni: "Free for up to 10 members with every view; Pro $6 and Business $12 per member/month billed yearly, with a 14-day Pro trial.",
    them: "Free (limited blocks for teams of 2+); Plus $10 and Business $20 per member/month billed yearly; Enterprise custom. Custom Agents use Notion credits at $10 per 1,000.",
  },
  asOf: "October 2026",
  sources: [
    { label: "Notion pricing and plan comparison", url: "https://www.notion.com/pricing" },
    { label: "Notion Help: Views, filters, and sorts", url: "https://www.notion.com/help/views-filters-and-sorts" },
    {
      label: "Notion Help: Automate work with repeating database templates",
      url: "https://www.notion.com/help/guides/automate-work-repeating-database-templates",
    },
    { label: "Notion Developers: Notion MCP", url: "https://developers.notion.com/docs/mcp" },
  ],
  switchSteps: [
    {
      title: "Decide what moves",
      body: "Keep docs and wikis in Notion. Move the task databases: the ones with a status, an owner, and a due date.",
    },
    {
      title: "Create a board per task database",
      body: "Sign up, add a board for each task database, and turn its status options into lists and its tags into labels. Add custom fields for the properties you still use. Taskeni doesn't connect to Notion directly, so this part is by hand.",
    },
    {
      title: "Bring tasks over with CSV",
      body: "Export the database from Notion as Markdown & CSV and use the CSV file with Import CSV on the matching Taskeni board. Taskeni matches columns by name: Title (or Name or Task), List (or Status), Assignee or Assignee email, Start date, Due date, Labels (or Tags), Priority, and Description (or Notes). You see what will be skipped before you confirm.",
    },
    {
      title: "Invite the team and link back",
      body: "Invite teammates by email and add guests to the boards they need. Paste Notion links into task descriptions where a spec lives in Notion.",
    },
  ],
  faq: [
    {
      q: "Is Taskeni a good Notion alternative?",
      a: "For task management, yes: you get boards, five views, time tracking, workload, reminders, and notifications without building them from databases. Taskeni doesn't replace Notion as a place for docs and wikis, and many teams keep both.",
    },
    {
      q: "Can I import from Notion?",
      a: "Not directly. Export a task database from Notion as Markdown & CSV, then use Import CSV on a Taskeni board. Titles, status, assignees, dates, tags, priority, and descriptions come across when the column names match. Page content inside each task stays in Notion.",
    },
    {
      q: "How much does Notion cost compared to Taskeni?",
      a: "Notion Plus is $10 and Business is $20 per member/month billed yearly, and Notion's AI agent is included from Business. Taskeni is free for up to 10 members with every view; Pro is $6 per member/month billed yearly and Business is $12, and Keni AI on every plan uses metered credits. See [pricing](/pricing).",
    },
    {
      q: "Can I use Taskeni and Notion together?",
      a: "Yes. Link Notion pages in task descriptions, and connect both to your AI assistant through their MCP servers so it can read a spec in Notion and create tasks in Taskeni.",
    },
  ],
};

export default page;
