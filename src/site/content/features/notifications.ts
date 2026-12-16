import type { FeaturePage } from "../types";

const page: FeaturePage = {
  slug: "notifications",
  kind: "feature",
  nav: "Notifications",
  icon: "bell",
  title: "Notifications: in-app, push and daily email | Taskeni",
  metaDescription:
    "Hear about assignments, mentions, comments on tasks you follow and deadlines, in the app, as push notifications or in one email digest at 8:00.",
  eyebrow: "Notifications",
  h1: "Hear about what needs you",
  intro:
    "Taskeni notifies you about assignments, mentions, comments on tasks you follow and deadlines. You pick which of them reach you, and how.",
  mock: "home",
  highlights: [
    { title: "Four kinds, each optional", body: "Assignments, mentions, comments on followed tasks and deadlines." },
    { title: "Daily digest at 8:00", body: "One email with what's overdue, due today and unread, in your time zone." },
    { title: "Push notifications", body: "In the browser or the installed app, with Taskeni in the background." },
    { title: "One alert per thing", body: "A single email is skipped if you already read it in the app." },
  ],
  sections: [
    {
      title: "Choose what you hear about",
      body:
        "Settings → Notifications has a switch for each kind. You follow a task automatically when you comment on it or are assigned to it.",
      bullets: [
        "Someone assigns you a task.",
        "Someone mentions you in a comment.",
        "Someone comments on a task you follow.",
        "A task assigned to you is due, or reaches a reminder set on it.",
      ],
    },
    {
      title: "Choose how much email you get",
      body:
        "Choose a daily digest at 8:00 in your time zone (the default), every notification, or off. The digest lists what's overdue, due today and unread, and it isn't sent on days with nothing to report. Single emails wait two minutes and are skipped if you've read the notification in the app. Every email has a one-click unsubscribe.",
    },
    {
      title: "Push and the inbox",
      body:
        "Desktop notifications arrive when you're mentioned, assigned or something is due, even with the tab in the background. Every notification also lands in the in-app inbox, linked to its task. An installed app shows your unread count on its icon.",
    },
  ],
  related: ["planning", "apps", "integrations", "tasks"],
  faq: [
    {
      q: "Can I turn off email completely?",
      a: "Yes. Set Email me to Off in Settings → Notifications, or use the unsubscribe link in any notification email. Account emails such as password reset codes still arrive.",
    },
    {
      q: "Do push notifications work on iPhone?",
      a: "Yes. The [iPhone and iPad app](/download) sends them for mentions, assignments and deadlines. In Safari, Taskeni can send them once it's on the Home Screen and notifications are allowed.",
    },
    {
      q: "Can I get notifications in Slack?",
      a: "Taskeni can post board updates (new tasks, moves, completions and comments) to a Slack channel. See [integrations](/features/integrations).",
    },
  ],
};

export default page;
