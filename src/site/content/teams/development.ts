import type { FeaturePage } from "../types";

const page: FeaturePage = {
  slug: "development",
  kind: "team",
  nav: "Development teams",
  icon: "code",
  title: "Task management for development teams | Taskeni",
  metaDescription:
    "Subtasks, blocked-by links, estimates, timers, task limits, GitHub pull requests and an MCP server for Claude Code and Cursor. Free for up to 10 people.",
  eyebrow: "Development teams",
  h1: "Sprints without the spreadsheet",
  intro:
    "Break features down, mark what's blocked, track time against estimates and see pull requests on the task they close. Your coding assistant works on the same board.",
  mock: "table",
  highlights: [
    { title: "Dependencies", body: "Blocked-by links show what's waiting on what." },
    { title: "Estimates and timers", body: "Track time against an estimate on the task." },
    { title: "GitHub pull requests", body: "Mention TSK-12 in a PR and it shows on the task." },
    { title: "MCP and REST API", body: "Claude Code, Cursor and your scripts use the same tasks." },
  ],
  sections: [
    {
      title: "Plan the sprint on the board",
      body:
        "Start from the **Development sprint** template (Backlog, To do, In progress, In review, Done) with Frontend, Backend, Bug and Chore labels. Every task gets a key like TSK-128 to use in commits, pull requests and chat.",
      bullets: [
        "Subtasks have their own owners, and blocked-by links show what a task waits on and holds up.",
        "A task limit on In progress turns the count red when the team takes on too much.",
        "Table view shows assignees, priority, due dates, tracked time against estimates and custom fields such as story points.",
      ],
      mock: "table",
    },
    {
      title: "Pull requests on the task",
      body:
        "Add Taskeni's webhook to a repository and mention a task key in a pull request's title, branch or description. The pull request shows on that task with its state. Turn on **Mark tasks done when a linked PR merges** to close merged work automatically.",
    },
    {
      title: "Your coding assistant on the same board",
      body:
        "Connect Claude Code or Cursor to the [MCP server](/features/mcp) to read a task, tick off checklist items or file follow-up bugs. It acts as you, sees only what you can see and can't delete anything. Scripts and CI can use the REST API with a personal token, or signed webhooks.",
    },
    {
      title: "Keyboard first",
      body:
        "Press ? for the shortcut sheet and ⌘K for the command palette. Select tasks with X or ⇧-click to move, assign, label or reschedule them together. ⌘Z undoes it.",
    },
    {
      title: "The standup from the board",
      body:
        "The Today tab in [Team monitoring](/features/team-monitoring) lists what each engineer finished since the last working day and what's due, overdue or blocked. Leads also see on-time rates, board health and their private 1:1 notes.",
    },
  ],
  related: ["tasks", "mcp", "integrations", "time-tracking"],
  faq: [
    {
      q: "Does Taskeni integrate with GitHub?",
      a: "Yes. A repository webhook links pull requests to tasks whose key (like TSK-12) appears in the PR's title, branch or description, and can mark tasks done when the PR merges. See [integrations](/features/integrations).",
    },
    {
      q: "Can I use Claude Code or Cursor with Taskeni?",
      a: "Yes. Add Taskeni's MCP server with `claude mcp add --transport http taskeni <server URL>` or in `.cursor/mcp.json`. Setup steps are in Settings → API & agents. See [MCP](/features/mcp).",
    },
    {
      q: "Does Taskeni support story points?",
      a: "There's no built-in story point field. Add a number custom field to the board and it shows in Table view. Time estimates are built in.",
    },
    {
      q: "Is there a GitLab or Bitbucket integration?",
      a: "Not yet. The REST API and webhooks work with any tool that can make HTTP requests.",
    },
    {
      q: "Is it free for engineering teams?",
      a: "The Free plan covers up to 10 members with subtasks, dependencies, time tracking, GitHub, the MCP server, the REST API and webhooks. Automations and reports are on Pro and Business. See [pricing](/pricing).",
    },
  ],
};

export default page;
