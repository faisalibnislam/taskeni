import type { Compare } from "../types";

const page: Compare = {
  slug: "asana",
  name: "Asana",
  titleSuffix: "an Asana alternative for small teams",
  metaDescription:
    "Taskeni vs Asana: Timeline, custom fields, dependencies, and time tracking free for up to 10 members. Where Asana is stronger, and how to switch.",
  intro:
    "Taskeni is a lighter alternative to Asana for teams of 3 to 50 who want timelines, dependencies, and time tracking without moving up a plan. Asana goes further on portfolios, goals, and enterprise controls.",
  chooseTaskeni: [
    "Your team is more than two people and you want to start free (Asana's free Personal plan is for 2 users)",
    "You want Timeline, custom fields, and dependencies without a Starter upgrade",
    "You track time against estimates and don't want to move up to Asana Advanced for it",
    "You'd rather not plan seat purchases in increments",
    "You want an MCP server, REST API, and webhooks on the free plan",
  ],
  chooseThem: [
    "You manage portfolios, company goals, and resource capacity across many projects",
    "You need approvals and proofing, forms with branching, or a critical path",
    "Your IT team needs SAML, audit logs, data residency, or a vendor with SOC 2 Type II",
    "You connect project data to Salesforce, Tableau, or Power BI",
    "You want ready-made AI agents (AI Teammates) working inside your projects",
    "You need native iOS and Android apps today",
  ],
  same:
    "Projects (boards in Taskeni) with list, board, and calendar views, sections or lists, assignees, due dates, subtasks, comments with @mentions, attachments, and a personal My tasks page.",
  rows: [
    { feature: "Free plan", taskeni: "Up to 10 members; guests don't count", them: "Personal plan: 2 users" },
    { feature: "List, board, and calendar views", taskeni: "Every plan", them: "Every plan" },
    { feature: "Timeline and Gantt", taskeni: "Timeline on every plan", them: "Starter plan and up" },
    { feature: "Custom fields", taskeni: "Every plan", them: "Starter plan and up" },
    { feature: "Task dependencies", taskeni: "Blocked-by links on every plan", them: "Starter plan and up" },
    { feature: "Time tracking", taskeni: "Built in with estimates, every plan", them: "Advanced plan (integrations on lower plans)" },
    { feature: "Recurring tasks", taskeni: "Every plan", them: "Every plan" },
    { feature: "Automations", taskeni: "Pro plan", them: "Unlimited rules on Starter and up" },
    {
      feature: "Guests",
      taskeni: "3 per board on Free; unlimited on Pro",
      them: "Unlimited free guests on Starter and up",
    },
    {
      feature: "Portfolios, goals, and workload",
      taskeni: "Workload view and reports (Pro); no portfolios or goals",
      them: "Portfolios, goals, and resource management on Advanced and up",
    },
    {
      feature: "Built-in AI",
      taskeni: "Keni AI: optional, off by default; metered in credits (100 a month on Free)",
      them: "Paid plans include 5 AI requests per user a month (capped per account); extra requests $0.50–$0.60 each",
    },
    {
      feature: "MCP server and API",
      taskeni: "MCP server, REST API, and webhooks on every plan",
      them: "Official MCP server (V2, OAuth) and API",
    },
    { feature: "Two-step verification", taskeni: "Yes, with ten backup codes", them: "Multi-factor authentication on every plan" },
    {
      feature: "Mobile apps",
      taskeni: "Install from the browser today; iPhone, iPad, and Mac apps coming soon",
      them: "iOS and Android apps",
    },
  ],
  pricing: {
    taskeni: "Free for up to 10 members with every view; Pro $6 and Business $12 per member/month billed yearly, with a 14-day Pro trial.",
    them: "Personal free for 2 users; Starter $10.99 and Advanced $24.99 per user/month billed yearly ($13.49 and $30.49 monthly); Enterprise custom. Seats are added in increments above 5 users.",
  },
  asOf: "October 2026",
  sources: [
    { label: "Asana pricing and plan comparison", url: "https://asana.com/pricing" },
    {
      label: "Asana Forum: New V2 MCP server now generally available",
      url: "https://forum.asana.com/t/new-v2-mcp-server-now-generally-available/1122647",
    },
    {
      label: "Asana Developers: Integrating with Asana's MCP server",
      url: "https://developers.asana.com/docs/integrating-with-asanas-mcp-server",
    },
  ],
  switchSteps: [
    {
      title: "Create your workspace and boards",
      body: "Sign up and add one board for each Asana project you still use. Recreate its sections as lists, and add the labels and custom fields you rely on. Taskeni doesn't connect to Asana directly, so this part is by hand.",
    },
    {
      title: "Invite the team",
      body: "Invite teammates by email before you import, so assignees can be matched. Add clients and contractors as guests to the boards they need.",
    },
    {
      title: "Bring open tasks over with CSV",
      body: "Export a project from Asana as CSV, then use Import CSV on the matching Taskeni board. Taskeni matches columns by name: Title (or Name or Task), List (or Status), Assignee or Assignee email, Start date, Due date, Labels (or Tags), Priority, and Description (or Notes). Rename a column to List if you want tasks placed in the right list. You see what will be skipped before you confirm.",
    },
    {
      title: "Rebuild the rest",
      body: "Add blocked-by links, estimates, and recurring schedules on the tasks that need them. Comments, attachments, and subtasks don't come across in a CSV, so copy over only what's still active.",
    },
    {
      title: "Keep Asana as your archive",
      body: "Leave finished projects in Asana for reference until you no longer need them.",
    },
  ],
  faq: [
    {
      q: "Is Taskeni a good Asana alternative?",
      a: "For teams of 3 to 50 who mostly need boards, timelines, dependencies, and time tracking, yes, and those are on Taskeni's free plan. If you rely on portfolios, goals, approvals, proofing, or enterprise security controls, Asana is the stronger fit.",
    },
    {
      q: "Can I import from Asana?",
      a: "Not directly. Export each Asana project as CSV and use Import CSV on a Taskeni board. Titles, lists, assignees, dates, labels, priority, and descriptions can come across when the column names match; comments, attachments, and subtasks don't.",
    },
    {
      q: "How much does Asana cost compared to Taskeni?",
      a: "Asana Starter is $10.99 and Advanced is $24.99 per user/month billed yearly, and its free plan is for 2 users. Taskeni is free for up to 10 members with every view, custom fields, dependencies, and time tracking. Taskeni Pro ($6 per member/month billed yearly) adds automations, reports, and client share links, and comes with a 14-day free trial. See [pricing](/pricing).",
    },
    {
      q: "Can I get my data back out of Taskeni later?",
      a: "Yes. You can export tasks to CSV from a board or the whole workspace, and export workspace and personal data at any time from settings.",
    },
    {
      q: "How does Keni AI compare with Asana AI?",
      a: "Asana's paid plans include a small number of AI requests per user each month and charge per request after that. Taskeni's Keni AI is off until a workspace owner turns it on, and uses metered credits: 100 per workspace a month on Free, more on paid plans. See [Keni AI](/features/ai).",
    },
  ],
};

export default page;
