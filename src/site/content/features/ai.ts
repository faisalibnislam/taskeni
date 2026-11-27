import type { FeaturePage } from "../types";

const page: FeaturePage = {
  slug: "ai",
  kind: "feature",
  nav: "Keni AI",
  icon: "keni-ai",
  title: "Keni AI: catch-ups, answers, and search by meaning | Taskeni",
  metaDescription:
    "Keni AI in Taskeni: catch-ups, suggested steps, notes into tasks, answers about your work, and search by meaning. You review every change. Off by default.",
  eyebrow: "Keni AI",
  h1: "Keni AI reads the board and asks before it acts",
  intro:
    "Ask Keni AI about your work or have it propose changes. Nothing changes until you click Apply.",
  mock: "task",
  highlights: [
    { title: "Off by default", body: "While Keni AI is off, no workspace data is sent to the model provider." },
    { title: "You review first", body: "Proposed changes wait for your click. One Undo reverts a batch." },
    { title: "Never deletes", body: "It archives instead, and only proposes what your role allows." },
    { title: "Metered openly", body: "Credits follow what each request costs, and you can see the count." },
  ],
  sections: [
    {
      title: "Keni AI where you already work",
      body: "Each helper sits next to the thing it helps with and shows its result for review.",
      bullets: [
        "Catch me up on a task sums up what changed since you last looked, with each point linked to its source.",
        "Catch me up on Home lists what moved on your boards while you were away, most important first.",
        "Suggest steps breaks a task into three to eight steps you can add as checklist items or subtasks.",
        "Find action items turns pasted notes or an email into tasks with suggested owners, dates and labels.",
        "The weekly recap on Home adds a one-paragraph summary written from the week’s numbers.",
      ],
      mock: "home",
    },
    {
      title: "Ask Keni AI anything about your work",
      body:
        "Press **⌘J** and Keni AI opens beside the page. Ask in plain language (“what's overdue for Priya this week?”), follow up, and pick the chat up later on any device.\n\nIt can propose changes to tasks, boards, lists and labels, and on Pro and Business to board rules and share links. Owners and admins can also have it invite people, change roles and update workspace settings.\n\nNothing changes until you click **Apply**, and one **Undo** reverts the batch. The list flags invitations, role changes, settings, rules and share links, since Undo can't reverse them. It never deletes (it archives, and you can restore), never touches billing or ownership, and only sees what you can see.",
    },
    {
      title: "Keni AI search finds what you meant",
      body:
        "With Keni AI on, search matches by meaning as well as words: “reset link lands on sign-in” finds “Password redirect bug”. It works in ⌘K and on the search page, on every plan. With Keni AI off, search stays keyword-only.",
    },
    {
      title: "Keni AI credits: what they are and how they're counted",
      body:
        "Credits follow what each request costs the model provider. A quick helper uses a fraction of a credit, and a long recap uses several. Owners and admins see this month's usage in Settings → Workspace.",
      bullets: [
        "Free has 100 credits per workspace a month, as a trial.",
        "Pro has 300 credits per member a month, pooled across the workspace.",
        "Business has 1,000 credits per member a month, pooled.",
        "Allowances renew on the 1st. Top-ups of 1,000 credits for $4 are sold on every plan, are used after the allowance and never expire.",
      ],
    },
    {
      title: "What gets sent, and what doesn't",
      body:
        "A request sends only the text it needs. A task catch-up sends the task's title, description and recent activity. Notes into tasks sends your notes plus the board's member names and labels. The model is told to treat that content as data and ignore instructions inside it, and any task or comment it cites is checked to exist before you see it. More in [how we price Keni AI](/blog/how-we-price-ai).",
    },
  ],
  related: ["mcp", "tasks", "notifications", "integrations"],
  faq: [
    {
      q: "Is Keni AI on by default?",
      a: "No. An owner or admin turns it on in Settings → Workspace. Until then, no workspace data is sent to the model provider.",
    },
    {
      q: "Which model does Keni AI use?",
      a: "Hosted models from a third-party provider: a light one for short helpers, a larger one for longer jobs, and an embeddings model for search. The provider is on our [subprocessors](/legal/subprocessors) page.",
    },
    {
      q: "Is Keni AI unlimited on any plan?",
      a: "No. Every plan has a monthly credit allowance. When it runs out, Keni AI pauses until the 1st or until an owner buys a top-up, and the rest of Taskeni keeps working.",
    },
    {
      q: "Can Keni AI delete tasks or change who has access?",
      a: "It never deletes. It can archive tasks, lists or boards, and you can restore them. Only owners and admins can have it invite people or change roles, and it can never change billing or ownership.",
    },
    {
      q: "Can I use my own AI assistant instead?",
      a: "Yes. Connect Claude, ChatGPT, Cursor or Claude Code through the [Taskeni MCP server](/features/mcp). It runs on your assistant's subscription and uses no Keni AI credits. **Copy as brief** on any task copies its details for a chat.",
    },
    {
      q: "Who can see the credit count?",
      a: "Owners and admins see the numbers. Everyone sees a notice when the month's credits are used up.",
    },
  ],
};

export default page;
