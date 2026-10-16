import type { Compare } from "../types";

const page: Compare = {
  slug: "plane",
  name: "Plane",
  titleSuffix: "a hosted Plane alternative with tracking on the free plan",
  metaDescription:
    "Taskeni vs Plane: custom fields, dependencies, time tracking, and recurring tasks on the free plan. Where Plane is stronger, including self-hosting.",
  intro:
    "Plane is an open-source project tool for software teams, available in the cloud or on your own servers. Taskeni is a hosted task manager for mixed teams, with tracking features on the free plan.",
  chooseTaskeni: [
    "You want custom fields, dependencies, and time tracking without moving up to Plane Pro",
    "You want recurring tasks and simple automations without Plane Business",
    "Designers and marketers use the same boards as developers",
    "You want Keni AI on the free plan (Plane's AI credits start on Pro)",
    "You'd rather not run or maintain servers",
  ],
  chooseThem: [
    "You need to self-host and keep all data on your own infrastructure",
    "You want open-source software you can inspect and change",
    "Your team works in cycles, modules, estimates, and initiatives",
    "You want a built-in wiki and pages next to the work",
    "You want importers from Jira, Asana, ClickUp, and Notion",
    "Your free plan needs up to 12 users (Taskeni Free is up to 10 members)",
  ],
  same:
    "Board, list, calendar, timeline, and spreadsheet-style views; work items with sub-items, labels, priorities, and comments; intake for requests; guests; and an MCP server for AI assistants.",
  rows: [
    { feature: "Hosting", taskeni: "Hosted (US region)", them: "Cloud, or self-hosted on your own servers" },
    { feature: "Free plan", taskeni: "Up to 10 members; guests don't count", them: "Up to 12 users" },
    {
      feature: "Views",
      taskeni: "Board, List, Table, Calendar, and Timeline on every plan",
      them: "List, Board, Calendar, Gantt, and Spreadsheet on every plan",
    },
    { feature: "Custom fields", taskeni: "Every plan", them: "Pro plan and up (custom properties, work item types)" },
    { feature: "Dependencies", taskeni: "Blocked-by links on every plan", them: "Dependencies in timeline on Pro and up" },
    { feature: "Time tracking", taskeni: "Built in with estimates, every plan", them: "Worklogs on Pro and up" },
    { feature: "Recurring tasks", taskeni: "Every plan", them: "Business plan" },
    {
      feature: "Automations",
      taskeni: "Pro plan",
      them: "Business plan (trigger-and-action, one workflow)",
    },
    { feature: "Guests", taskeni: "3 per board on Free; unlimited on Pro", them: "5 per paid member on Pro and Business" },
    {
      feature: "Intake",
      taskeni: "Request forms and email-to-task on every plan",
      them: "In-app intake on every plan; forms and email on Business",
    },
    {
      feature: "Docs and wiki",
      taskeni: "Task descriptions and comments in Markdown; no wiki",
      them: "Project pages on Free; wiki on Pro and up",
    },
    {
      feature: "Built-in AI",
      taskeni: "Keni AI on every plan, off by default; metered in credits (100 a month on Free)",
      them: "500 credits per seat on Pro, 1,000 on Business; none on Free",
    },
    {
      feature: "MCP server",
      taskeni: "Every plan, plus a REST API and webhooks",
      them: "Open-source MCP server: hosted with OAuth or token, or run locally",
    },
  ],
  pricing: {
    taskeni: "Free for up to 10 members with every view; Pro $6 and Business $12 per member/month billed yearly, with a 14-day Pro trial.",
    them: "Free for up to 12 users; Pro $6 and Business $13 per seat/month billed yearly ($8 and $15 monthly); Enterprise Grid on request. Self-hosting available.",
  },
  asOf: "October 2026",
  sources: [
    { label: "Plane pricing and plan comparison", url: "https://plane.so/pricing" },
    { label: "Plane Developers: MCP server", url: "https://developers.plane.so/dev-tools/mcp-server" },
  ],
  switchSteps: [
    {
      title: "Create a board per project",
      body: "Sign up and add a board for each Plane project you're moving. Recreate its states as lists and its labels. Taskeni doesn't connect to Plane directly, so this part is by hand.",
    },
    {
      title: "Invite the team",
      body: "Invite teammates by email before importing so assignees can be matched, and add guests to the boards they need.",
    },
    {
      title: "Bring open work items over with CSV",
      body: "Export work items from Plane as CSV (which export options you have depends on your Plane plan), then use Import CSV on the matching Taskeni board. Taskeni matches columns by name: Title (or Name), List (or Status or State), Assignee or Assignee email, Start date, Due date, Labels, Priority, and Description. You see what will be skipped before you confirm.",
    },
    {
      title: "Add estimates and links",
      body: "Set time estimates, link blocked-by tasks, and turn repeating work into recurring tasks.",
    },
  ],
  faq: [
    {
      q: "Is Taskeni a good Plane alternative?",
      a: "If you want a hosted tool where custom fields, dependencies, time tracking, and recurring tasks are on the free plan, and your team includes non-engineers, yes. If you need to self-host, want open-source code, or work in cycles and modules, Plane fits better.",
    },
    {
      q: "Can I import from Plane?",
      a: "Not directly. Export work items from Plane as CSV and use Import CSV on a Taskeni board. Titles, states, assignees, dates, labels, priority, and descriptions come across when the column names match.",
    },
    {
      q: "How much does Plane cost compared to Taskeni?",
      a: "Plane Pro is $6 and Business is $13 per seat/month billed yearly, and its free plan allows 12 users. Taskeni Pro is also $6 per member/month billed yearly, with a 14-day free trial, but Taskeni's free plan already includes custom fields, dependencies, time tracking, and recurring tasks. See [pricing](/pricing).",
    },
    {
      q: "Can I self-host Taskeni?",
      a: "No. Taskeni is hosted only. Data is stored with Convex in the US region and served by Vercel; you can export workspace and personal data at any time. See [security](/security).",
    },
  ],
};

export default page;
