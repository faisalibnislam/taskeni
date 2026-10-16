import type { Compare } from "../types";

const page: Compare = {
  slug: "clickup",
  name: "ClickUp",
  titleSuffix: "a simpler ClickUp alternative",
  metaDescription:
    "Taskeni vs ClickUp: five views, custom fields, time tracking, and dependencies on the free plan, with fewer settings to learn. Where ClickUp is stronger.",
  intro:
    "Taskeni is a smaller, focused alternative to ClickUp for teams that want the task-management core without the docs, chat, and whiteboards around it. ClickUp covers more ground; Taskeni keeps fewer moving parts.",
  chooseTaskeni: [
    "You want boards, timelines, and time tracking, not a full workspace suite",
    "You want custom fields, Timeline, and time tracking on the free plan rather than as trials",
    "You prefer two paid plans with a fixed Keni AI allowance over add-ons and higher tiers",
    "You want Keni AI, which stays off until a workspace owner turns it on",
    "You want fewer settings for new teammates to learn",
  ],
  chooseThem: [
    "You want tasks, docs, chat, whiteboards, goals, and sprints in one app",
    "Your free plan needs unlimited members (Taskeni Free is up to 10)",
    "You use many view types, dashboards, or advanced reporting",
    "You want AI features like Super Agents, AI fields, and a notetaker inside the tool",
    "You need SAML, SCIM, audit logs, or HIPAA options on an enterprise plan",
    "You need native iOS and Android apps today",
  ],
  same:
    "Boards, lists, and calendars; tasks with assignees, due dates, subtasks, checklists, dependencies, custom fields, and time tracking; comments with @mentions; recurring tasks; and an MCP server for AI assistants.",
  rows: [
    { feature: "Free plan", taskeni: "Up to 10 members; unlimited boards and tasks", them: "Unlimited members; 60 MB of storage" },
    { feature: "List, Board, Calendar, and Table views", taskeni: "Every plan", them: "Every plan" },
    {
      feature: "Timeline and Gantt",
      taskeni: "Timeline on every plan",
      them: "Gantt on paid plans (trial on Free); Timeline view on Business and up",
    },
    { feature: "Custom fields", taskeni: "Every plan", them: "Paid plans (trial on Free)" },
    { feature: "Subtasks and dependencies", taskeni: "Every plan", them: "Every plan" },
    {
      feature: "Time tracking",
      taskeni: "Built in with estimates, every plan",
      them: "Paid plans (trial on Free); timesheets on Business and up",
    },
    { feature: "Recurring tasks", taskeni: "Every plan", them: "Every plan" },
    {
      feature: "Automations",
      taskeni: "Pro plan",
      them: "100 actions a month on Free, more on each paid plan",
    },
    {
      feature: "Guests",
      taskeni: "3 per board on Free; unlimited on Pro",
      them: "Free: guests get full edit access; paid plans include set guest seats plus unlimited read-only guests",
    },
    {
      feature: "Reports and dashboards",
      taskeni: "Cycle time, throughput, and overdue trend on Pro",
      them: "Dashboards on Business and up (trial on lower plans)",
    },
    {
      feature: "Built-in AI",
      taskeni: "Keni AI: optional, off by default; metered in credits (100 a month on Free)",
      them: "Credits on every plan (500 per workspace on Free; pooled per user on paid plans); more sold separately",
    },
    {
      feature: "MCP server",
      taskeni: "Every plan, plus a REST API and webhooks",
      them: "Every plan, OAuth only; daily call limits by plan (100 on Free)",
    },
    {
      feature: "Two-step verification",
      taskeni: "Yes, with ten backup codes",
      them: "Authenticator app on every plan; SMS and required 2FA on Business and up",
    },
    {
      feature: "Mobile apps",
      taskeni: "Install from the browser today; iPhone, iPad, and Mac apps coming soon",
      them: "iOS and Android apps",
    },
  ],
  pricing: {
    taskeni: "Free for up to 10 members with every view; Pro $6 and Business $12 per member/month billed yearly, with a 14-day Pro trial.",
    them: "Free Forever; paid plans from $7–$9 per user/month billed yearly (ClickUp's pricing page shows both an Unlimited/Business lineup and a Core/Business/Max lineup, up to $100 for Max).",
  },
  asOf: "October 2026",
  sources: [
    { label: "ClickUp pricing and plan comparison", url: "https://clickup.com/pricing" },
    {
      label: "ClickUp Developer: Connect an AI assistant to ClickUp's MCP server",
      url: "https://developer.clickup.com/docs/connect-an-ai-assistant-to-clickups-mcp-server",
    },
    { label: "ClickUp Help: Use recurring tasks", url: "https://help.clickup.com/hc/en-us/articles/6309885016471-Recurring-Tasks" },
  ],
  switchSteps: [
    {
      title: "Map your Spaces to boards",
      body: "Sign up and create one board for each ClickUp List or project you still work in. Recreate its statuses as lists and add the labels and custom fields you actually use. Taskeni doesn't connect to ClickUp directly, so this part is by hand.",
    },
    {
      title: "Invite the team",
      body: "Invite teammates by email before importing so assignees can be matched. Add clients and freelancers as guests to the boards they need.",
    },
    {
      title: "Bring open tasks over with CSV",
      body: "Export your tasks from ClickUp to a spreadsheet (which exports you can use depends on your ClickUp plan) and save it as CSV, then use Import CSV on the matching Taskeni board. Taskeni matches columns by name: Title (or Name or Task), List (or Status), Assignee or Assignee email, Start date, Due date, Labels (or Tags), Priority, and Description. You see what will be skipped before you confirm.",
    },
    {
      title: "Rebuild what a spreadsheet can't carry",
      body: "Add blocked-by links, estimates, recurring schedules, and checklists on the tasks that need them. Comments, docs, and time entries stay in ClickUp.",
    },
  ],
  faq: [
    {
      q: "Is Taskeni a good ClickUp alternative?",
      a: "If your team uses ClickUp mainly for tasks, boards, timelines, and time tracking, Taskeni covers that core with fewer settings, and those features are on the free plan. If you also run docs, chat, whiteboards, and goals in ClickUp, Taskeni won't replace all of that.",
    },
    {
      q: "Can I import from ClickUp?",
      a: "Not directly. Export your tasks from ClickUp to a spreadsheet (the exports available depend on your ClickUp plan), save it as CSV, and use Import CSV on a Taskeni board. Titles, lists, assignees, dates, labels, priority, and descriptions come across when the column names match.",
    },
    {
      q: "How much does ClickUp cost compared to Taskeni?",
      a: "ClickUp has a free plan and paid plans from about $7–$9 per user/month billed yearly, with higher tiers and extra AI credits on top. Taskeni is free for up to 10 members with every view; Pro is $6 per member/month billed yearly, with a 14-day free trial, and Business is $12. See [pricing](/pricing).",
    },
    {
      q: "How is AI charged in each?",
      a: "Both meter AI use in credits. ClickUp includes credits for ClickUp Brain on every plan and sells more separately. Keni AI is off until a workspace owner turns it on; Free includes 100 credits per workspace a month, Pro 300 and Business 1,000 per member a month, pooled.",
    },
    {
      q: "Does Taskeni have docs or chat?",
      a: "No. Taskeni is task management: tasks hold descriptions and comments in Markdown, files, and image feedback pins, and it connects to Slack for conversation.",
    },
  ],
};

export default page;
