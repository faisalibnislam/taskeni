import type { Compare } from "../types";

const page: Compare = {
  slug: "basecamp",
  name: "Basecamp",
  titleSuffix: "a Basecamp alternative with boards, timelines, and time tracking",
  metaDescription:
    "Taskeni vs Basecamp: boards with Table and Timeline views, custom fields, dependencies, and time tracking, versus Basecamp's flat price per project.",
  intro:
    "Basecamp keeps a project's messages, chat, to-dos, files, and schedule in one calm place at a flat price. Taskeni goes deeper on the tasks themselves: views, fields, dependencies, estimates, and reports.",
  chooseTaskeni: [
    "Your work lives in tasks that need views: Table, Timeline, and Calendar over the same board",
    "You want custom fields, blocked-by links, and estimates on tasks",
    "You track time on every plan, not only from Basecamp Pro ($99 a month) up",
    "You have more than one active project and want to start free (Basecamp Free is one project)",
    "You want Keni AI, optional and built into the app, alongside an MCP server",
  ],
  chooseThem: [
    "You want a flat monthly price with no per-user fees: for a large team, Basecamp Studio ($59 a month for 10 projects) can cost less than per-member pricing",
    "Projects need message boards, group chat, docs, and automatic check-ins next to the to-dos",
    "You work with many clients and want them inside the project",
    "You'd rather not have built-in AI and prefer to bring your own assistant",
    "You need native apps on every platform today",
  ],
  same:
    "Projects (boards in Taskeni) with to-dos and subtasks, a Kanban board, calendars, files, comments, @mentions, clients as guests, reports, two-step sign-in, and an MCP server for AI assistants.",
  rows: [
    {
      feature: "How you pay",
      taskeni: "Per member; Free for up to 10 members",
      them: "Flat monthly price by number of active projects; no per-user fees",
    },
    { feature: "Kanban board", taskeni: "Board view on every board", them: "Card Tables" },
    { feature: "Calendar", taskeni: "Calendar view and iCal feed", them: "Account and project calendars" },
    { feature: "Subtasks", taskeni: "Subtasks and checklists", them: "Subtasks on to-dos" },
    { feature: "Time tracking", taskeni: "Built in with estimates, every plan", them: "Pro and Unlimited plans" },
    {
      feature: "Clients and guests",
      taskeni: "3 guests per board on Free; unlimited on Pro; read-only share links on Pro",
      them: "Everyone counts toward the user cap on Free (5) and Freelancer (20); unlimited from Studio",
    },
    {
      feature: "Team communication",
      taskeni: "Comments on tasks, @mentions, Slack integration",
      them: "Message boards, Campfire chat, pings, and automatic check-ins",
    },
    {
      feature: "Reports",
      taskeni: "Cycle time, throughput, and overdue trend on Pro",
      them: "Reports on every plan",
    },
    {
      feature: "Built-in AI",
      taskeni: "Keni AI: optional, off by default; metered in credits (100 a month on Free)",
      them: "None built in; connect your own assistant",
    },
    {
      feature: "MCP server and API",
      taskeni: "MCP server, REST API, and webhooks on every plan",
      them: "Hosted MCP server with a read-only option on every account; CLI and API",
    },
    { feature: "Two-step verification", taskeni: "Yes, with ten backup codes", them: "Yes, with recovery codes and security keys" },
    {
      feature: "Apps",
      taskeni: "Native iPhone, iPad, and Mac apps; any browser elsewhere (no Android app)",
      them: "Apps for every platform",
    },
  ],
  pricing: {
    taskeni: "Free for up to 10 members with every view; Pro $6 and Business $12 per member/month billed yearly, with a 14-day Pro trial.",
    them: "Free (1 project, 5 users); Freelancer $25/mo (3 projects), Studio $59/mo (10), Pro $99/mo (25), Unlimited $299/mo billed yearly. No per-user fees.",
  },
  asOf: "October 2026",
  sources: [
    { label: "Basecamp pricing", url: "https://basecamp.com/pricing" },
    { label: "Basecamp 5: what's new", url: "https://basecamp.com/5" },
    { label: "Basecamp and AI", url: "https://basecamp.com/ai" },
    { label: "Basecamp Help: Password and two-factor authentication", url: "https://3.basecamp-help.com/article/443-two-factor-authentication-2fa" },
  ],
  switchSteps: [
    {
      title: "Create a board per active project",
      body: "Sign up and add one board for each Basecamp project you're still working in. Turn to-do lists or Card Table columns into lists. Taskeni doesn't connect to Basecamp, so this part is by hand.",
    },
    {
      title: "Invite the team and clients",
      body: "Invite teammates by email. Add clients as guests to their boards, or on Pro, send them a read-only share link instead.",
    },
    {
      title: "Move the open to-dos",
      body: "Add open to-dos as tasks with their assignees and due dates. If you have them in a spreadsheet, Import CSV on a board matches columns by name: Title, List, Assignee, Start date, Due date, Labels, Priority, and Description.",
    },
    {
      title: "Decide where conversation lives",
      body: "Keep discussions on the tasks they're about, and connect Slack for anything wider. Leave finished projects and message history in Basecamp as your archive.",
    },
  ],
  faq: [
    {
      q: "Is Taskeni a good Basecamp alternative?",
      a: "If your team needs more from its tasks, such as Table and Timeline views, custom fields, dependencies, and time tracking, yes. If you value message boards, chat, and check-ins in each project and a flat price for a large group, Basecamp suits that better.",
    },
    {
      q: "Can I import from Basecamp?",
      a: "Not automatically. Recreate your active projects as boards and move the open to-dos. If you can get to-dos into a spreadsheet, Taskeni's CSV import adds them to a board in one step.",
    },
    {
      q: "How much does Basecamp cost compared to Taskeni?",
      a: "Basecamp charges a flat monthly price by active projects: $25 for 3, $59 for 10, $99 for 25, and $299 for unlimited, with no per-user fees. Taskeni is free for up to 10 members; Pro is $6 per member/month billed yearly, with a 14-day free trial. For a large team, Basecamp's flat price can be lower; for a small team with many projects, Taskeni can be. See [pricing](/pricing).",
    },
    {
      q: "Does Taskeni have built-in AI?",
      a: "Yes, Keni AI. It's optional, off until a workspace owner turns it on, and metered in credits. Basecamp has no built-in AI and connects to the assistant you already use; Taskeni also has an MCP server for that. See [Keni AI](/features/ai).",
    },
  ],
};

export default page;
