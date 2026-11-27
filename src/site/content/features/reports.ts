import type { FeaturePage } from "../types";

const page: FeaturePage = {
  slug: "reports",
  kind: "feature",
  nav: "Reports",
  icon: "chart-column",
  title: "Reports: cycle time, throughput and overdue trend | Taskeni",
  metaDescription:
    "See how long work takes, how much gets done each week and whether overdue work is growing. Per board or workspace, with CSV download. On Pro and Business.",
  eyebrow: "Reports",
  h1: "Three numbers that show how work is moving",
  intro:
    "Cycle time, throughput and the overdue trend for one board or the whole workspace, over the last 4, 12 or 26 weeks. They come from the tasks you already track.",
  mock: "home",
  plan: "Included on Pro and Business. Pro has a 14-day free trial.",
  highlights: [
    { title: "Cycle time", body: "Median and 85th percentile days from start to done." },
    { title: "Throughput", body: "Tasks completed per week." },
    { title: "Overdue trend", body: "Open overdue tasks at the end of each week." },
    { title: "CSV download", body: "Take any chart's numbers into a spreadsheet." },
  ],
  sections: [
    {
      title: "Cycle time",
      body:
        "The days from when work started to when it was done. A task starts when it leaves its board's first list, or on its start date. Reports show the median, a typical task, and the 85th percentile, how long the slow ones take.",
    },
    {
      title: "Throughput and the overdue trend",
      body:
        "Throughput counts tasks completed each week. Over 12 or 26 weeks it shows whether a new process, a hire or a busy season changed what the team finishes.\n\nThe overdue trend counts open overdue tasks at the end of each week. When the line keeps climbing, dates are being set faster than work gets done.",
    },
    {
      title: "Filter and export",
      body:
        "Every report covers one board or the whole workspace, filters by board, assignee and label, and downloads as CSV.",
    },
  ],
  related: ["views", "time-tracking", "automations", "agencies"],
  faq: [
    {
      q: "Which plans include reports?",
      a: "Pro and Business. Owners and admins upgrade in Settings → Plan & billing, and Pro starts with a 14-day free trial. See [pricing](/pricing).",
    },
    {
      q: "Why median and 85th percentile instead of an average?",
      a: "A few very slow tasks pull an average up and hide what's typical. The 85th percentile shows how long the slow ones take, which helps when promising dates.",
    },
    {
      q: "Can I export the data?",
      a: "Yes. Download any chart as CSV. For task-level data, Settings → Data & Trash → Export CSV exports every task, on every plan.",
    },
  ],
};

export default page;
