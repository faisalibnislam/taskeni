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
    "Keni AI summarizes, suggests, and searches. Every change it proposes waits for you to review it. It's metered in Keni AI credits, and it's off until a workspace owner or admin turns it on.",
  mock: "task",
  highlights: [
    { title: "Off by default", body: "While Keni AI is off, no workspace data is sent to the model provider." },
    { title: "You review first", body: "Suggestions and proposed changes wait for your click. One Undo reverts a batch." },
    { title: "Never deletes", body: "Keni AI can't delete anything. It archives instead, and only proposes what your role allows." },
    { title: "Metered openly", body: "Keni AI credits follow what each request actually costs. You can see the count." },
  ],
  sections: [
    {
      title: "Keni AI where you already work",
      body: "Each helper sits next to the thing it helps with and shows its result for review.",
      bullets: [
        "**Catch me up** on a task: a short summary of what changed since you last looked, with every point linked to the comment or event it came from.",
        "**Catch me up** on Home: a briefing of what moved on your boards while you were away, most important first, with links to the tasks.",
        "**Suggest steps:** three to eight concrete steps for a task. Tick the ones you want and add them as checklist items or subtasks.",
        "**Find action items with Keni AI:** paste meeting notes or an email into quick add and get a list of action items with suggested owners, dates, and labels. Edit or untick any of them before anything is created.",
        "**Weekly recap:** on Home's This week review, add a one-paragraph summary written from the week's numbers.",
      ],
      mock: "home",
    },
    {
      title: "Ask Keni AI anything about your work",
      body:
        "Press **⌘J** (or the Keni AI button) and Keni AI opens beside the page. Ask in plain language: it answers questions about work you can see (“what's overdue for Priya this week?”), remembers the earlier messages in the chat for follow-ups, and keeps your chats so you can come back to them on any device.\n\nIt can propose changes to tasks (move, reschedule, assign, label, describe, checklists, subtasks, blockers, estimates and time, custom fields, repeating schedules, new tasks), to boards, lists, and labels, and, on Pro and Business, board rules and share links. Owners and admins can also have it invite people, change roles, and update workspace settings.\n\nNothing changes until you review the list and click **Apply**, and one **Undo** reverts the batch. Invitations, role changes, settings, rules, and share links are marked in the list because Undo can't take them back. It never deletes anything (it archives instead, and archived items can be restored), never changes billing or ownership, and only sees what you can see. It's on every plan and uses Keni AI credits.",
    },
    {
      title: "Keni AI search finds what you meant",
      body:
        "With Keni AI on, search finds tasks and comments by meaning as well as by words: “reset link lands on sign-in” finds the task called “Password redirect bug”. It works in ⌘K and on the search page, on every plan. While Keni AI is off, search stays keyword-only and nothing is sent to the model provider.",
    },
    {
      title: "Keni AI credits: what they are and how they're counted",
      body:
        "Keni AI use is measured in credits that follow what each request actually costs the model provider. A quick helper, like turning notes into tasks or a short catch-up, uses a fraction of a credit. A long recap or a question with lots of context uses several. Owners and admins see how many credits the workspace has used this month in Settings → Workspace.",
      bullets: [
        "**Free:** 100 Keni AI credits per workspace per month, as a trial.",
        "**Pro:** 300 Keni AI credits per member per month, pooled across the workspace.",
        "**Business:** 1,000 Keni AI credits per member per month, pooled.",
        "Allowances renew on the 1st. Top-ups of 1,000 credits for $4 are sold on every plan, Free included; they’re used after the monthly allowance and never expire.",
      ],
    },
    {
      title: "What gets sent, and what doesn't",
      body:
        "A request sends only the text it needs: for a task catch-up, the task's title, description, and recent comments and activity; for notes into tasks, the notes you pasted plus the board's member names and labels. Content from your workspace is passed to the model as data to analyze, with instructions not to follow anything written inside it. Results that point at tasks or comments are checked against real ones before you see them. Read more in [how we price Keni AI](/blog/how-we-price-ai).",
    },
  ],
  related: ["mcp", "tasks", "notifications", "integrations"],
  faq: [
    {
      q: "Is Keni AI on by default?",
      a: "No. Keni AI is off until a workspace owner or admin turns it on in Settings → Workspace. While it's off, no workspace data is sent to the model provider.",
    },
    {
      q: "Which model does Keni AI use?",
      a: "Keni AI runs on hosted models from a third-party provider: a fast, light model for short helpers, a larger one for longer jobs, and an embeddings model for Keni AI search. The provider is listed on our [subprocessors](/legal/subprocessors) page.",
    },
    {
      q: "Is Keni AI unlimited on any plan?",
      a: "No. Every request has a real cost, so every plan has a monthly allowance of Keni AI credits. When it runs out, Keni AI pauses until the 1st or until an owner adds a top-up (top-ups arrive with paid plans). The rest of Taskeni keeps working as usual.",
    },
    {
      q: "Can Keni AI delete tasks or change who has access?",
      a: "It never deletes anything: when you ask, it can archive tasks, lists, or boards instead, and you can restore them. Only owners and admins can have it invite people or change roles, the same as in Settings, and it can never change billing or who owns the workspace. Nothing happens until you click Apply.",
    },
    {
      q: "Can I use my own AI assistant instead?",
      a: "Yes. Connect Claude, ChatGPT, Cursor, or Claude Code through the [Taskeni MCP server](/features/mcp). That uses your assistant's own subscription, not Keni AI credits. You can also use **Copy as brief** on any task to paste its details into a chat.",
    },
    {
      q: "Who can see the credit count?",
      a: "Owners and admins see the numbers. Everyone sees a notice if the workspace has used its Keni AI credits for the month.",
    },
  ],
};

export default page;
