import type { FeaturePage } from "../types";

const page: FeaturePage = {
  slug: "development",
  kind: "team",
  nav: "Development teams",
  icon: "code",
  title: "Task management for development teams: sprints without the spreadsheet | Taskeni",
  metaDescription:
    "Subtasks, blocked-by links, estimates, timers, task limits, GitHub pull requests, and an MCP server for Claude Code and Cursor. Free for up to 10 people.",
  eyebrow: "For development teams",
  h1: "Sprints without the spreadsheet",
  intro:
    "Break features down, mark what's blocked, estimate and track time, and see pull requests on the task they close. Your coding assistant can read and update the same board.",
  mock: "table",
  highlights: [
    { title: "Dependencies", body: "Blocked-by links show what's waiting on what." },
    { title: "Estimates and timers", body: "Track time against an estimate without a separate tool." },
    { title: "GitHub pull requests", body: "Mention TSK-12 in a PR and it shows on the task." },
    { title: "MCP and REST API", body: "Claude Code, Cursor, and your scripts work from the same tasks." },
  ],
  sections: [
    {
      title: "The challenge",
      body:
        "Standups ran long because nobody could see what was blocked, estimates lived in a spreadsheet that drifted from the board, and nobody could tell which pull request closed which ticket without asking.",
    },
    {
      title: "Plan the sprint on the board",
      body:
        "Start from the **Development sprint** template (Backlog, To do, In progress, In review, Done) with Frontend, Backend, Bug, and Chore labels. Every task gets a key like TSK-128, so it can be referenced in commits, pull requests, and chat.",
      bullets: [
        "Subtasks for each piece of a feature, each with its own owner.",
        "Blocked-by links: open a task to see what it's waiting on and what it's holding up.",
        "A task limit on In progress turns the count red when the team takes on too much.",
        "Table view shows assignees, priority, due dates, tracked time against estimates, and custom fields such as story points.",
      ],
      mock: "table",
    },
    {
      title: "Pull requests on the task",
      body:
        "Add Taskeni's webhook to a repository and mention a task key in a pull request's title, branch, or description. The pull request shows on that task with its state. Turn on **Mark tasks done when a linked PR merges** and merged work moves to the completion list by itself.",
    },
    {
      title: "Your coding assistant, on the same board",
      body:
        "Connect Claude Code or Cursor to Taskeni's [MCP server](/features/mcp) and ask it to read the task it's working on, tick off checklist items, or file the follow-up bugs it found. It acts as you, sees only what you can see, and can't delete anything. For scripts and CI, use the REST API with a personal token, or subscribe to signed webhooks.",
    },
    {
      title: "Keyboard first",
      body:
        "Press ? for the shortcut sheet and ⌘K for the command palette. Select several tasks with X or ⇧-click and move, assign, label, or reschedule them in one go. ⌘Z undoes it.",
    },
    {
      title: "The standup, without the meeting",
      body:
        "[Team monitoring](/features/team-monitoring)'s Today tab lists what each engineer finished since the last working day, what's due, what's overdue and what's blocked, plus unassigned or undated tasks to fix on the spot. Leads see on-time rates per person and board health, and keep private 1:1 notes.",
    },
  ],
  workflow: [
    { title: "Break work down", body: "Each feature gets subtasks and blocked-by links, so waiting work is written down before standup." },
    { title: "Estimate and track", body: "Engineers log time against an estimate with the built-in timer. Table view shows tracked against estimated." },
    { title: "Cap work in progress", body: "A task limit on In progress turns the count red when the team takes on too much." },
    { title: "Link pull requests", body: "Branch names like tsk-128-fix-login link the PR to the task; merging can close it." },
    { title: "Let the assistant help", body: "Claude Code or Cursor reads the task over MCP and files follow-up bugs on the board." },
    { title: "Review the sprint", body: "Home's This week review shows what was done, what went overdue, and what's due next; reports add cycle time (Pro)." },
  ],
  related: ["tasks", "mcp", "integrations", "time-tracking"],
  faq: [
    {
      q: "Does Taskeni integrate with GitHub?",
      a: "Yes. A repository webhook links pull requests to tasks whose key (like TSK-12) appears in the PR's title, branch, or description, and can mark tasks done when the PR merges. See [integrations](/features/integrations).",
    },
    {
      q: "Can I use Claude Code or Cursor with Taskeni?",
      a: "Yes. Add Taskeni's MCP server with `claude mcp add --transport http taskeni <server URL>` or in `.cursor/mcp.json`. Setup steps are in Settings → API & agents. See [MCP](/features/mcp).",
    },
    {
      q: "Does Taskeni support story points?",
      a: "There's no built-in story point field, but you can add a number custom field to any board and see it in Table view. Time estimates are built in.",
    },
    {
      q: "Is there a GitLab or Bitbucket integration?",
      a: "Not yet. The REST API and webhooks work with any tool that can make HTTP requests.",
    },
    {
      q: "Is it free for a small engineering team?",
      a: "Yes. The Free plan covers up to 10 members with subtasks, dependencies, time tracking, GitHub, the MCP server, the REST API, and webhooks. Automations and reports are on Pro and Business. See [pricing](/pricing).",
    },
  ],
};

export default page;
