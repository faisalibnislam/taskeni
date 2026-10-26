import type { FeaturePage } from "../types";

const page: FeaturePage = {
  slug: "time-tracking",
  kind: "feature",
  nav: "Time tracking",
  icon: "clock",
  title: "Time tracking with estimates, built into every task | Taskeni",
  metaDescription:
    "Start a timer on any task or log time by hand, set an estimate, and see tracked against estimated. Built in on every Taskeni plan, no Power-Up needed.",
  eyebrow: "Time tracking",
  h1: "Track time where the work is",
  intro:
    "Start a timer from the task you're working on, or log the time afterwards. Set an estimate and Taskeni shows how much of it you've used, on the task, in Table view, and in your exports.",
  mock: "table",
  highlights: [
    { title: "One-click timer", body: "Start and stop from the task. Starting a new timer stops your last one." },
    { title: "Log time by hand", body: "Type 45m, 1h 30m, or 2h for work you did away from the screen." },
    { title: "Estimates", body: "Tracked against estimated, with a progress bar on the task." },
    { title: "On every plan", body: "Time tracking is part of the product on Free, Pro, and Business." },
  ],
  sections: [
    {
      title: "A timer that stays out of the way",
      body:
        "Press **Start timer** on a task and it keeps running while you work, even if you close the task. You can only run one timer at a time: starting another logs the time on the first and switches over, so you never end up with two clocks running by accident.",
      bullets: [
        "Stopping the timer logs the minutes against you, on that task.",
        "Forgot to start it? **Log time** takes a duration like 45m or 1h 30m.",
        "Every entry appears in the task's activity, so the history is clear.",
      ],
      mock: "task",
    },
    {
      title: "Estimates that keep plans honest",
      body:
        "Add an estimate to any task. The task then shows time tracked against the estimate as a progress bar, and Table view shows both numbers in a Tracked column. When a task runs well past its estimate, you see it before the invoice or the sprint review does.",
      mock: "table",
    },
    {
      title: "Workload by week",
      body:
        "Members → Workload shows each person's open tasks due in each week, with the estimated hours behind them. Click a cell to see the tasks, or drag a task to another person to rebalance the week.",
    },
    {
      title: "Get the numbers out",
      body:
        "Export a workspace's tasks to CSV with **Estimate** and **Tracked** columns (hours and minutes), ready for a spreadsheet or an invoice. The [REST API](/features/integrations) and [MCP server](/features/mcp) return task details for your own scripts and assistants.",
    },
  ],
  related: ["tasks", "views", "reports", "agencies"],
  faq: [
    {
      q: "Is time tracking included on the Free plan?",
      a: "Yes. Timers, manual time logs, and estimates are on every plan. See [pricing](/pricing).",
    },
    {
      q: "Can two people track time on the same task?",
      a: "Yes. Each person runs their own timer and their time is logged under their name.",
    },
    {
      q: "Can I export time for billing?",
      a: "Yes. Settings → Data & Trash → **Export CSV** includes estimated and tracked time for every task, which opens in Excel, Numbers, or Google Sheets.",
    },
    {
      q: "Does the timer keep running if I close the tab?",
      a: "Yes. The timer is saved with the task, not the browser tab, so it keeps counting until you stop it.",
    },
    {
      q: "Is there a timer on iPhone?",
      a: "The iPhone app, coming soon, shows the running timer as a Live Activity on the Lock Screen. Today you can [install Taskeni from the browser](/features/apps) and use the same timer.",
    },
  ],
};

export default page;
