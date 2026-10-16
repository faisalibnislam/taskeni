import type { Compare } from "../types";

const page: Compare = {
  slug: "linear",
  name: "Linear",
  titleSuffix: "a Linear alternative for teams beyond engineering",
  metaDescription:
    "Taskeni vs Linear: one tool for development, design, and marketing, with time tracking, a calendar, and Timeline on every plan. Where Linear is stronger.",
  intro:
    "Linear is built for software teams: issues, cycles, triage, and code review in one fast tool. Taskeni is for mixed teams where developers, designers, and marketers share the same boards.",
  chooseTaskeni: [
    "Designers and marketers work on the same boards as developers and need it to feel familiar to them",
    "You track hours against estimates (Linear estimates effort in points; time tracking comes from integrations)",
    "You plan content and launches on a calendar and a task-level timeline, and share an iCal feed",
    "You collect requests through forms and email and want them on a board",
    "You want guests on the free plan (Linear guests are on Business)",
  ],
  chooseThem: [
    "Your team is mostly engineers and lives in issues, cycles, triage, and SLAs",
    "You want deep code workflows: Diffs, guided reviews, and coding agents that open pull requests",
    "You want unlimited members on the free plan (Linear Free has a 250-issue limit; Taskeni Free is up to 10 members)",
    "You plan across projects and initiatives with Insights and dashboards (Business)",
    "You work from the keyboard all day and value Linear's speed",
    "You need native iOS and Android apps today",
  ],
  same:
    "Board and list layouts, statuses you define, priorities, labels, sub-tasks, recurring work, Markdown descriptions, a command menu, GitHub pull request links, Slack, and an MCP server for AI assistants.",
  rows: [
    {
      feature: "Built for",
      taskeni: "Teams across development, design, and marketing",
      them: "Software teams: issues, cycles, projects, initiatives",
    },
    { feature: "Free plan", taskeni: "Up to 10 members; unlimited tasks", them: "Unlimited members; 250 issues; 2 teams" },
    { feature: "Board and list views", taskeni: "Every plan", them: "Every plan" },
    {
      feature: "Timeline",
      taskeni: "Task timeline on every plan",
      them: "Timeline of projects and initiatives",
    },
    {
      feature: "Time tracking",
      taskeni: "Built in with estimates, every plan",
      them: "Effort estimates; time tracking through integrations",
    },
    { feature: "Recurring tasks", taskeni: "Every plan", them: "Recurring issues" },
    { feature: "Guests", taskeni: "3 per board on Free; unlimited on Pro", them: "Business plan" },
    {
      feature: "Intake",
      taskeni: "Request forms and email-to-task on every plan",
      them: "Triage; Linear Asks on Business",
    },
    {
      feature: "Reports",
      taskeni: "Cycle time, throughput, and overdue trend on Pro",
      them: "Insights and dashboards on Business",
    },
    {
      feature: "Code workflows",
      taskeni: "GitHub pull request links",
      them: "Diffs and guided reviews; coding sessions (AI credits) open pull requests",
    },
    {
      feature: "Built-in AI",
      taskeni: "Optional, off by default; metered in credits (100 a month on Free)",
      them: "Linear Agent on every plan; coding sessions and Loops draw on prepaid AI credits",
    },
    {
      feature: "MCP server and API",
      taskeni: "MCP server, REST API, and webhooks on every plan",
      them: "Remote MCP with a read-only endpoint; API and webhooks",
    },
    {
      feature: "Mobile apps",
      taskeni: "Install from the browser today; iPhone, iPad, and Mac apps coming soon",
      them: "iOS and Android apps",
    },
  ],
  pricing: {
    taskeni: "Free for up to 10 members with every view; Pro $6 and Business $12 per member/month billed yearly, with a 14-day Pro trial.",
    them: "Free (unlimited members, 250 issues); Basic $10 and Business $16 per user/month billed yearly; Enterprise custom. Coding sessions and Loops use prepaid AI credits.",
  },
  asOf: "October 2026",
  sources: [
    { label: "Linear pricing and plan comparison", url: "https://linear.app/pricing" },
    { label: "Linear Docs: AI credits", url: "https://linear.app/docs/ai-credits" },
    { label: "Linear Docs: MCP server", url: "https://linear.app/docs/mcp" },
    { label: "Linear Docs: Board layout", url: "https://linear.app/docs/board-layout" },
    { label: "Linear Docs: Issue properties (estimates)", url: "https://linear.app/docs/issue-properties" },
    { label: "Linear Docs: Exporting data", url: "https://linear.app/docs/exporting-data" },
    { label: "Linear Mobile", url: "https://linear.app/mobile" },
  ],
  switchSteps: [
    {
      title: "Set up boards for each team",
      body: "Sign up and add a board for each Linear team or project you're moving. Recreate its workflow statuses as lists and its labels. Taskeni doesn't connect to Linear directly, so this part is by hand.",
    },
    {
      title: "Invite the team",
      body: "Invite teammates by email before importing so assignees can be matched, and add contractors as guests on the boards they need.",
    },
    {
      title: "Bring open issues over with CSV",
      body: "In Linear, export a CSV from an issue view or project (members can export up to 250 issues at a time). Use Import CSV on the matching Taskeni board. Taskeni matches columns by name: Title, Status (to a list with the same name), Assignee or Assignee email, Start date, Due date, Labels, Priority, and Description. You see what will be skipped before you confirm.",
    },
    {
      title: "Connect GitHub and Slack",
      body: "Link pull requests to tasks with the GitHub integration and send board updates to Slack. Then add estimates and blocked-by links where you need them.",
    },
  ],
  faq: [
    {
      q: "Is Taskeni a good Linear alternative?",
      a: "For a mixed team where developers share boards with designers and marketers, yes: Taskeni adds time tracking, a calendar, request forms, and a task timeline that non-engineers find familiar. For an engineering team that wants cycles, triage, SLAs, and code review in one tool, Linear is the stronger choice.",
    },
    {
      q: "Can I import from Linear?",
      a: "Not directly. Export issues from Linear as CSV and use Import CSV on a Taskeni board. Titles, status, assignees, dates, labels, priority, and descriptions come across when the column names match; comments and attachments stay in Linear.",
    },
    {
      q: "How much does Linear cost compared to Taskeni?",
      a: "Linear Basic is $10 and Business is $16 per user/month billed yearly, and its free plan allows 250 issues. Taskeni is free for up to 10 members with unlimited tasks; Pro is $6 per member/month billed yearly, with a 14-day free trial, and Business is $12. See [pricing](/pricing).",
    },
    {
      q: "Does Taskeni have something like Linear's command menu?",
      a: "⌘K opens search from anywhere, and ⌘J opens the assistant when AI helpers are on. The assistant proposes changes like moving, assigning, or rescheduling tasks, and nothing changes until you click Apply.",
    },
    {
      q: "Can AI coding tools work with Taskeni?",
      a: "Yes. Taskeni has an MCP server for AI assistants and a REST API with personal tokens, on every plan. See [MCP](/features/mcp).",
    },
  ],
};

export default page;
