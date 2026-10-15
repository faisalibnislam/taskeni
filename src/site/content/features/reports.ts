import type { FeaturePage } from "../types";

const page: FeaturePage = {
  slug: "reports",
  kind: "feature",
  nav: "Reports",
  icon: "chart-column",
  title: "Reports: cycle time, throughput, and overdue trend | Taskeni",
  metaDescription:
    "See how long work takes, how much gets done each week, and whether overdue work is growing. Per board or workspace, with CSV download. On Pro and Business.",
  eyebrow: "Reports",
  h1: "Three numbers that tell you how work is moving",
  intro:
    "Reports show cycle time, throughput, and the overdue trend for one board or the whole workspace, over the last 4, 12, or 26 weeks. They're built from the tasks you already track, so there's nothing extra to fill in.",
  mock: "home",
  plan: "Included on Pro and Business. Paid plans are coming soon; until then, email support@taskeni.app if your team needs reports.",
  highlights: [
    { title: "Cycle time", body: "Median and 85th percentile days from start to done." },
    { title: "Throughput", body: "Tasks completed per week." },
    { title: "Overdue trend", body: "Open overdue tasks at the end of each week." },
    { title: "CSV download", body: "Take any chart's numbers into a spreadsheet." },
  ],
  sections: [
    {
      title: "Cycle time: how long work really takes",
      body:
        "Cycle time counts the days from when work started to when it was done. A task counts as started when it leaves its board's first list, or on its start date. Reports show the **median** (a typical task) and the **85th percentile** (how long the slow ones take), which is a fairer answer to “when will this be done?” than an average.",
    },
    {
      title: "Throughput: how much gets finished",
      body:
        "Throughput is the number of tasks completed each week. Watch it over 12 or 26 weeks to see whether a new process, a hire, or a busy season changed what the team can finish.",
    },
    {
      title: "Overdue trend: is the backlog of late work growing?",
      body:
        "The overdue trend counts open overdue tasks at the end of each week. A line that keeps climbing means dates are being set faster than work is being finished, and it's time to re-plan, not push harder.",
    },
    {
      title: "Filter, compare, and export",
      body: "Every report works the same way.",
      bullets: [
        "Look at one board or the whole workspace.",
        "Choose the last 4, 12, or 26 weeks.",
        "Filter by board, assignee, and label.",
        "Download any chart as CSV.",
      ],
    },
  ],
  related: ["views", "time-tracking", "automations", "agencies"],
  faq: [
    {
      q: "Which plans include reports?",
      a: "Pro and Business. Paid plans aren't on sale yet; if your team needs reports before then, email [support@taskeni.app](mailto:support@taskeni.app). See [pricing](/pricing).",
    },
    {
      q: "When does a task count as started?",
      a: "When it leaves its board's first list, or on its start date if it has one. Cycle time runs from that moment to when the task is done.",
    },
    {
      q: "Why median and 85th percentile instead of an average?",
      a: "A few very slow tasks pull an average up and hide what's typical. The median shows a normal task; the 85th percentile shows how long the slow ones take, which helps when promising dates.",
    },
    {
      q: "Can I see reports for one person?",
      a: "Yes. Filter by assignee, and by board and label, to narrow any report.",
    },
    {
      q: "Can I export the data?",
      a: "Yes. Download any chart as CSV. For task-level data, Settings → Data → **Export CSV** exports every task, on every plan.",
    },
  ],
};

export default page;
