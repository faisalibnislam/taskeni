import type { Compare } from "../types";

const page: Compare = {
  slug: "monday",
  name: "monday.com",
  titleSuffix: "a monday.com alternative for small teams",
  metaDescription:
    "Taskeni vs monday.com: Timeline, Calendar, time tracking, and dependencies free for up to 10 members. Where monday.com is stronger, and how to switch.",
  intro:
    "Taskeni is an alternative to monday.com for teams of 3 to 50 who want timelines, time tracking, and dependencies without moving up to Standard or Pro. monday.com goes further on dashboards, portfolios, and enterprise scale.",
  chooseTaskeni: [
    "Your team is more than two people and you want to start free (monday.com Free is up to 2 seats and 3 boards)",
    "You want Timeline and Calendar views without the Standard plan",
    "You track time and dependencies and don't want to move up to Pro for them",
    "You want private boards on every plan",
    "You want Keni AI, which stays off until a workspace owner turns it on",
  ],
  chooseThem: [
    "You run many teams and need portfolio and resource management (Enterprise)",
    "You want unlimited free read-only viewers on every paid plan",
    "You need high automation volume: 25,000 actions a month on Pro",
    "You want a CRM, service desk, or custom apps on the same platform",
    "You need native iOS and Android apps today",
  ],
  same:
    "Boards your team shapes to its process, with status, owners, dates, and labels; a table of work and a Kanban view; comments and @mentions; files; guests for clients; and an MCP server for AI assistants.",
  rows: [
    { feature: "Free plan", taskeni: "Up to 10 members; unlimited boards and tasks", them: "Up to 2 seats and 3 boards" },
    { feature: "Table view", taskeni: "Every plan", them: "Every plan" },
    { feature: "Timeline, Gantt, and Calendar", taskeni: "Timeline and Calendar on every plan", them: "Standard plan and up" },
    { feature: "Time tracking", taskeni: "Built in with estimates, every plan", them: "Pro plan" },
    { feature: "Dependencies", taskeni: "Blocked-by links on every plan", them: "Pro plan (advanced dependency columns)" },
    { feature: "Private boards", taskeni: "Every plan", them: "Pro plan" },
    {
      feature: "Automations",
      taskeni: "Pro plan",
      them: "250 actions a month on Standard; 25,000 on Pro",
    },
    { feature: "Guests", taskeni: "3 per board on Free; unlimited on Pro", them: "Standard plan and up" },
    {
      feature: "Read-only access for clients",
      taskeni: "Client share links on Pro (no sign-in needed)",
      them: "Unlimited free viewers on Basic and up",
    },
    {
      feature: "Portfolios and workload",
      taskeni: "Workload view; reports on Pro",
      them: "Portfolio and resource management on Enterprise",
    },
    {
      feature: "Built-in AI",
      taskeni: "Keni AI: optional, off by default; metered in credits (100 a month on Free)",
      them: "AI credits from Basic, scaled by plan; buy more any time. Not on Free",
    },
    {
      feature: "MCP server",
      taskeni: "Every plan, plus a REST API and webhooks",
      them: "Every plan, OAuth; for admins and members (not viewers)",
    },
    { feature: "Two-step verification", taskeni: "Yes, with ten backup codes", them: "Every plan (app or SMS)" },
    {
      feature: "Mobile apps",
      taskeni: "Install from the browser today; iPhone, iPad, and Mac apps coming soon",
      them: "iOS and Android apps on every plan",
    },
  ],
  pricing: {
    taskeni: "Free for up to 10 members with every view; Pro $6 and Business $12 per member/month billed yearly, with a 14-day Pro trial.",
    them: "Free for up to 2 seats; Basic $9, Standard $12, Pro $19 per seat/month billed yearly (monthly billing costs more); paid plans start at 3 seats; Enterprise custom.",
  },
  asOf: "October 2026",
  sources: [
    { label: "monday.com pricing (work management)", url: "https://monday.com/pricing" },
    { label: "monday.com Support: Get started with monday MCP", url: "https://support.monday.com/hc/en-us/articles/28515034903314" },
    { label: "monday.com Support: Two-factor authentication", url: "https://support.monday.com/hc/en-us/articles/360000787745" },
    { label: "monday.com Support: Export from monday to Excel", url: "https://support.monday.com/hc/en-us/articles/26989749858578-Export-from-monday-to-Excel" },
  ],
  switchSteps: [
    {
      title: "Recreate your boards",
      body: "Sign up and add one board for each monday.com board you still use. Turn its status values into lists, its tags into labels, and the columns you rely on into custom fields. Taskeni doesn't connect to monday.com directly, so this part is by hand.",
    },
    {
      title: "Invite the team",
      body: "Invite teammates by email before importing so owners can be matched to assignees. Add clients as guests to the boards they need.",
    },
    {
      title: "Bring items over with CSV",
      body: "Export each board from monday.com to Excel (board menu → More actions → Export board to Excel) and save the table as CSV, then use Import CSV on the matching Taskeni board. Taskeni matches columns by name: Title (or Name or Task), List (or Status), Assignee or Owner, Start date, Due date, Labels (or Tags), Priority, and Description. You see what will be skipped before you confirm.",
    },
    {
      title: "Add the tracking",
      body: "Set estimates, link blocked-by tasks, and turn repeating items into recurring tasks. Open the Timeline to check the next few weeks.",
    },
  ],
  faq: [
    {
      q: "Is Taskeni a good monday.com alternative?",
      a: "For small and mid-size teams that want boards, timelines, time tracking, and dependencies without seat minimums on the free plan, yes. If you need portfolios, resource management, high automation volume, or other monday.com products like CRM, monday.com fits better.",
    },
    {
      q: "Can I import from monday.com?",
      a: "Not directly. Export a board to Excel, save it as CSV, and use Import CSV on a Taskeni board. Item names, status, owners, dates, tags, priority, and descriptions can come across when the column names match. Updates, files, and subitems stay in monday.com.",
    },
    {
      q: "How much does monday.com cost compared to Taskeni?",
      a: "monday.com Basic is $9, Standard $12, and Pro $19 per seat/month billed yearly, starting at 3 seats, and time tracking and dependencies are on Pro. Taskeni is free for up to 10 members with every view, time tracking, and dependencies. Pro ($6 per member/month billed yearly) adds automations, reports, and client share links, and comes with a 14-day free trial. See [pricing](/pricing).",
    },
    {
      q: "Can clients see progress without an account?",
      a: "On Taskeni Pro, anyone who can edit a board can create a read-only share link. Visitors see lists and tasks without signing in, never comments, files, or time logs, and the link can expire or be revoked. See [client sharing](/features/client-sharing).",
    },
    {
      q: "How is AI charged in each?",
      a: "Both meter AI use in credits. monday.com includes AI credits from Basic and sells more. Keni AI is off until a workspace owner turns it on; Free includes 100 credits per workspace a month, and paid plans add a pooled allowance per member.",
    },
  ],
};

export default page;
