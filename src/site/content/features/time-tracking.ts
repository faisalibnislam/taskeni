import type { FeaturePage } from "../types";

const page: FeaturePage = {
  slug: "time-tracking",
  kind: "feature",
  nav: "Time tracking",
  icon: "clock",
  title: "Time tracking with estimates on every task | Taskeni",
  metaDescription:
    "Start a timer on any task or log time by hand, set an estimate, and compare tracked time against it. Time tracking is included on every Taskeni plan.",
  eyebrow: "Time tracking",
  h1: "Track time where the work is",
  intro:
    "Start a timer from the task, or log the time afterwards. Set an estimate and Taskeni shows how much of it you've used.",
  mock: "task",
  highlights: [
    { title: "One-click timer", body: "Starting a new timer stops your last one." },
    { title: "Log time by hand", body: "Type 45m, 1h 30m or 2h for work done away from the screen." },
    { title: "Estimates", body: "Tracked against estimated, with a progress bar on the task." },
    { title: "On every plan", body: "Included on Free, Pro and Business." },
  ],
  sections: [
    {
      title: "A timer that keeps running",
      body:
        "Press Start timer and it runs while you work, even with the task closed. Only one timer runs at a time: starting another logs the first and switches over.",
      bullets: [
        "Stopping the timer logs the minutes to you, on that task.",
        "Every entry appears in the task's activity.",
        "On iPhone the timer shows as a Live Activity on the Lock Screen. On Mac it sits in the menu bar.",
      ],
    },
    {
      title: "Estimates and workload",
      body:
        "Add an estimate and the task shows tracked time against it as a progress bar. Table view shows both numbers in a Tracked column.\n\nMembers → Workload shows each person's open tasks due each week, with the estimated hours behind them. Drag a task to another person to rebalance the week.",
      mock: "table",
    },
    {
      title: "Export for billing",
      body:
        "Settings → Data & Trash → Export CSV includes Estimate and Tracked columns for every task, ready for a spreadsheet or an invoice. The [REST API](/features/integrations) and [MCP server](/features/mcp) return task details too.",
    },
  ],
  related: ["tasks", "views", "reports", "agencies"],
  faq: [
    {
      q: "Is time tracking on the Free plan?",
      a: "Yes. Timers, manual logs and estimates are on every plan. See [pricing](/pricing).",
    },
    {
      q: "Can two people track time on the same task?",
      a: "Yes. Each person runs their own timer, and the time is logged under their name.",
    },
    {
      q: "Does the timer keep running if I close the tab?",
      a: "Yes. The timer is saved with the task, so it keeps counting until you stop it.",
    },
  ],
};

export default page;
