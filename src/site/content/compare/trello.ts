import type { Compare } from "../types";

const page: Compare = {
  slug: "trello",
  name: "Trello",
  titleSuffix: "a Trello alternative with every view built in",
  metaDescription:
    "Taskeni vs Trello: the same boards, plus Table, Calendar, Timeline, time tracking, and dependencies on the free plan. Import Trello boards from JSON.",
  intro:
    "Taskeni is a Trello alternative for teams that like working on boards and want more views and tracking without adding Power-Ups. Here is how the two compare.",
  chooseTaskeni: [
    "You plan launches and need Table, Calendar, and Timeline views without a Premium upgrade",
    "You track hours against estimates",
    "Work depends on other work and you want blocked-by links and subtasks",
    "You want custom fields and recurring tasks on the free plan",
    "You want to bring a Trello board over as it is and keep going",
  ],
  chooseThem: [
    "One personal board covers everything",
    "You rely on a specific Power-Up",
    "Your company already runs on Atlassian products like Jira and Confluence",
    "You want automation on the free plan: Trello's Butler includes 250 command runs a month, while Taskeni's automations are on Pro",
    "You need native iOS and Android apps today",
  ],
  same:
    "Boards, lists, cards, labels, checklists, due dates, comments, and dragging work from one column to the next. If your team knows Trello, it already knows most of Taskeni.",
  rows: [
    { feature: "Kanban boards with drag and drop", taskeni: true, them: "Yes, every plan" },
    { feature: "Boards", taskeni: "Unlimited on every plan", them: "10 per Workspace on Free; unlimited on Standard and up" },
    { feature: "Free plan team size", taskeni: "Up to 10 members; guests don't count", them: "Up to 10 collaborators per Workspace" },
    { feature: "Table, Calendar, and Timeline views", taskeni: "Every plan, alongside Board and List", them: "Premium plan" },
    { feature: "Custom fields", taskeni: "Every plan", them: "Standard plan and up" },
    { feature: "Subtasks and blocked-by links", taskeni: "Built in", them: "Checklists; dependencies need add-ons" },
    { feature: "Time tracking with estimates", taskeni: "Built in", them: "Through Power-Ups" },
    {
      feature: "Recurring tasks",
      taskeni: "Built in",
      them: "Through Butler calendar commands or Power-Ups",
    },
    {
      feature: "Automations",
      taskeni: "Pro plan",
      them: "Butler: 250 runs a month on Free, 1,000 on Standard, unlimited on Premium",
    },
    {
      feature: "Guests",
      taskeni: "3 per board on Free; unlimited on Pro",
      them: "Single-board guests on Standard and up; multi-board guests are billed as members",
    },
    {
      feature: "Built-in AI",
      taskeni: "Keni AI: optional, off by default; metered in credits (100 a month on Free)",
      them: "Included on Standard and up",
    },
    {
      feature: "MCP server for AI assistants",
      taskeni: "Every plan, plus a REST API and webhooks",
      them: "Trello MCP, available to all users since July 2026",
    },
    { feature: "Two-step verification", taskeni: "Yes, with ten backup codes", them: "Yes, every plan" },
    {
      feature: "Mobile apps",
      taskeni: "Install from the browser today; iPhone, iPad, and Mac apps coming soon",
      them: "iOS and Android apps",
    },
  ],
  pricing: {
    taskeni: "Free for up to 10 members with every view; Pro $6 and Business $12 per member/month billed yearly, with a 14-day Pro trial.",
    them: "Free (10 collaborators, 10 boards); Standard $5, Premium $10, Enterprise $17.50 per user/month billed yearly ($6 and $12.50 billed monthly).",
  },
  asOf: "October 2026",
  sources: [
    { label: "Trello pricing and plan comparison", url: "https://trello.com/pricing" },
    {
      label: "Atlassian: Connect Trello to your favorite AI assistants with Trello MCP (July 22, 2026)",
      url: "https://www.atlassian.com/blog/trello/connect-trello-to-your-favorite-ai-assistants-with-trello-mcp",
    },
    {
      label: "Atlassian: Trello workflow automation with Butler",
      url: "https://www.atlassian.com/blog/trello/butler-power-up-trello-automation",
    },
  ],
  switchSteps: [
    {
      title: "Create your workspace",
      body: "Sign up, name the workspace, and pick a board template or start blank.",
    },
    {
      title: "Invite the team first",
      body: "Invite teammates by email before you import. Taskeni matches Trello members to workspace members by email or full name, so cards keep their assignees.",
    },
    {
      title: "Import each board",
      body: "In Trello, open the board menu, choose Print, export and share, then Export as JSON. In Taskeni, go to Settings → Data & Trash → Import from Trello (or Import from Trello on the Boards page) and choose the file. Lists, cards, descriptions, checklists, labels, start and due dates come across; file attachments, comments, custom fields, Power-Ups, and archived lists stay in Trello.",
    },
    {
      title: "Add what Trello didn't have",
      body: "Set estimates, link blocked-by tasks, and open the Timeline to see the next few weeks. Add clients and freelancers as guests to the boards they need.",
    },
    {
      title: "Keep Trello as your archive",
      body: "Once the open work is moving in Taskeni, leave finished boards in Trello for reference.",
    },
  ],
  faq: [
    {
      q: "Is Taskeni a good Trello alternative for small teams?",
      a: "If your team likes Trello boards but needs Table, Calendar, and Timeline views, time tracking, or subtasks and dependencies, Taskeni keeps the board workflow and adds those in the product itself, on the free plan. If one board and a couple of Power-Ups cover what you do, Trello may be all you need.",
    },
    {
      q: "Can I import my Trello boards?",
      a: "Yes, one board at a time. Export the board from Trello as JSON (board menu → Print, export and share → Export as JSON), then choose the file in Taskeni under Settings → Data & Trash → Import from Trello. Lists, cards, descriptions, checklists, labels, dates, and matched assignees come across. Attachments, comments, custom fields, and Power-Up data stay in Trello.",
    },
    {
      q: "How much does Trello cost compared to Taskeni?",
      a: "Trello Standard is $5 and Premium is $10 per user/month billed yearly; Table, Calendar, and Timeline views need Premium. Taskeni's Free plan includes every view for up to 10 members. Taskeni Pro ($6 per member/month billed yearly) adds automations, reports, and client share links, and comes with a 14-day free trial. See [pricing](/pricing).",
    },
    {
      q: "Will my team need training?",
      a: "Very little. Boards, lists, and cards behave the way they do in Trello: drag a card to move it, open it for details, tick items on a checklist.",
    },
    {
      q: "Does Taskeni have something like Butler?",
      a: "Automations are part of Taskeni Pro, which has a 14-day free trial. On the free plan, recurring tasks are built in, so you don't need a rule to recreate weekly work.",
    },
  ],
};

export default page;
