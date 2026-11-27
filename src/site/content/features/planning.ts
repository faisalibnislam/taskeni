import type { FeaturePage } from "../types";

const page: FeaturePage = {
  slug: "planning",
  kind: "feature",
  nav: "Planning",
  icon: "calendar-days",
  title: "Recurring tasks, reminders and calendar views | Taskeni",
  metaDescription:
    "Plan dates in Calendar and Timeline views, repeat routine work on a schedule, and send reminders before deadlines. On every Taskeni plan.",
  eyebrow: "Planning",
  h1: "Dates you can plan around",
  intro:
    "See the month in Calendar and the next four weeks in Timeline. Routine work creates itself, and reminders reach the task's owner before the date.",
  mock: "timeline",
  highlights: [
    { title: "Recurring tasks", body: "Daily, weekdays, weekly on chosen days, monthly or a custom interval." },
    { title: "Reminders", body: "On the due date, or one day, two days or a week before." },
    { title: "Calendar and Timeline", body: "Month, week and agenda views, plus a four-week timeline." },
    { title: "Calendar feed", body: "Your assigned tasks in Apple Calendar, Google Calendar or Outlook." },
  ],
  sections: [
    {
      title: "Recurring work",
      body:
        "A repeating task creates each occurrence as its own task, a week ahead, in the list you choose. Each occurrence keeps its own comments and activity.",
      bullets: [
        "Daily, every weekday, weekly on chosen days, monthly, or every few days, weeks or months.",
        "End on a date, after a number of occurrences, or never.",
        "Skip one occurrence, or pause the series and resume it later.",
        "Calendar view shows upcoming occurrences as dashed entries.",
      ],
      mock: "calendar",
    },
    {
      title: "Reminders",
      body:
        "Pick a reminder on the due date, or one day, two days or a week before. It goes to the assignees, or to followers if nobody is assigned. They get it in the app, by push if they turned push on, and by email if they asked for email.",
    },
    {
      title: "Calendar and Timeline",
      body:
        "Calendar has month, week and agenda layouts. Drag a task to another day to reschedule it, or drop one in from the Unscheduled tray.\n\nTimeline shows four weeks of bars from start date to due date, with a line for today. Overdue work is marked and finished work is shaded.",
    },
    {
      title: "Quick add reads dates",
      body:
        "Type “Send the report friday 3pm @lena #reporting !high” and quick add sets the due date, time, assignee, label and priority, each shown as a chip. Write “every monday” and the repeat schedule opens once the task is created.",
    },
  ],
  related: ["views", "notifications", "tasks", "marketing"],
  faq: [
    {
      q: "Can recurring tasks repeat on several days of the week?",
      a: "Yes. Choose Weekly on selected days, for example Monday and Thursday. Quick add understands “every mon and thu” too.",
    },
    {
      q: "Can I see my tasks in Google Calendar?",
      a: "Yes. Settings → Integrations → Calendar feed gives you a private link to your assigned tasks by due date, for Apple Calendar, Google Calendar or Outlook. Calendars refresh on their own schedule, often every few hours.",
    },
    {
      q: "Is any of this limited on the Free plan?",
      a: "No. Recurring tasks, reminders, Calendar, Timeline and the calendar feed are on every plan. See [pricing](/pricing).",
    },
  ],
};

export default page;
