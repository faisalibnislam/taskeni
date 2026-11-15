import type { FeaturePage } from "../types";

const page: FeaturePage = {
  slug: "notifications",
  kind: "feature",
  nav: "Notifications",
  icon: "bell",
  title: "Calm notifications: in-app, push, and a daily email digest | Taskeni",
  metaDescription:
    "Hear about assignments, mentions, comments on tasks you follow, and deadlines. In the app, as push notifications, or in one email digest at 8:00.",
  eyebrow: "Notifications",
  h1: "Hear about what needs you, and little else",
  intro:
    "Taskeni notifies you about four things: tasks assigned to you, mentions, comments on tasks you follow, and deadlines. You choose which of them reach you, and whether by push, by email as they happen, or in one digest each morning.",
  mock: "home",
  highlights: [
    { title: "Four kinds, each optional", body: "Assignments, mentions, comments on followed tasks, and deadlines." },
    { title: "Daily digest at 8:00", body: "One email with what's overdue, due today, and unread, in your time zone." },
    { title: "Push notifications", body: "In the browser or the installed app, even when Taskeni is in the background." },
    { title: "No double alerts", body: "Per-notification emails are skipped if you've already read it in the app." },
  ],
  sections: [
    {
      title: "Only the notifications you asked for",
      body:
        "Settings → Notifications has a switch for each kind. Following happens automatically when you comment on a task or get assigned to it, so you hear about the conversations you're part of without following everything.",
      bullets: [
        "**Assignments:** someone assigns you a task.",
        "**Mentions:** someone types your name in a comment.",
        "**Comments on tasks I follow.**",
        "**Deadlines:** on the day a task assigned to you is due, plus any reminder set on the task.",
      ],
    },
    {
      title: "Email on your terms",
      body:
        "Pick one of three email settings: a **daily digest at 8:00** in your own time zone (the default), **every notification**, or **off**. The digest lists what's overdue, what's due today, and notifications you haven't read, and it isn't sent on days with nothing to report. Per-notification emails wait two minutes and are skipped if you've read the notification in the app by then. Every email has a one-click unsubscribe.",
    },
    {
      title: "Push notifications and the app badge",
      body:
        "Turn on desktop notifications and Taskeni sends a system notification when you're mentioned, assigned, or something is due, even when the tab is in the background. If you've installed Taskeni as an app, its icon shows your unread count.",
    },
    {
      title: "One inbox inside the app",
      body:
        "Every notification lands in the in-app inbox, linked to its task. Home adds the bigger picture: what's overdue, what's due this week, and how each board is moving.",
      mock: "home",
    },
  ],
  related: ["planning", "apps", "integrations", "tasks"],
  faq: [
    {
      q: "Can I turn off email completely?",
      a: "Yes. Set **Email me** to **Off** in Settings → Notifications, or use the unsubscribe link in any notification email. Account emails such as password reset codes still arrive.",
    },
    {
      q: "What time does the daily digest arrive?",
      a: "At 8:00 in your personal time zone. If nothing is overdue, due, or unread, no digest is sent.",
    },
    {
      q: "Do push notifications work on iPhone?",
      a: "Yes. The [iPhone and iPad app](/download) sends push notifications for mentions, assignments, and deadlines. In Safari, Taskeni can also send them once it's added to the Home Screen and notifications are allowed.",
    },
    {
      q: "Can I get notifications in Slack instead?",
      a: "Taskeni can post board updates (new tasks, moves, completions, and comments) to a Slack channel. See [integrations](/features/integrations).",
    },
    {
      q: "How do reminders fit in?",
      a: "Set a reminder on a task (on the due date, or one day, two days, or a week before) and it arrives as a deadline notification for the task's assignees. See [planning](/features/planning).",
    },
  ],
};

export default page;
