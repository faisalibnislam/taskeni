import type { FeaturePage } from "../types";

const page: FeaturePage = {
  slug: "integrations",
  kind: "feature",
  nav: "Integrations",
  icon: "plug",
  title: "Integrations: Slack, GitHub, webhooks and API | Taskeni",
  metaDescription:
    "Connect Taskeni to Slack, GitHub pull requests, email, request forms, signed webhooks, a REST API and your calendar. Every integration is on every plan.",
  eyebrow: "Integrations",
  h1: "Connect the tools your team already uses",
  intro:
    "Taskeni posts updates out and takes work in through Slack, GitHub, email, request forms, webhooks, a REST API and a calendar feed. All of it is on every plan.",
  mock: "activity",
  highlights: [
    { title: "Slack", body: "Channel updates, link previews and a shortcut that files a task." },
    { title: "GitHub", body: "Pull requests show on the task they mention, with their state." },
    { title: "Work comes in", body: "Email-to-task and public request forms create tasks for you." },
    { title: "Build your own", body: "A REST API with personal tokens and HMAC-signed webhooks." },
  ],
  sections: [
    {
      title: "Slack",
      body:
        "Connect a Slack workspace in Settings → Integrations, pick a channel and choose which updates to post for which boards. Private boards are posted only if you select them.",
      bullets: [
        "Task links unfurl with the title, status, assignee and due date.",
        "The Create task in Taskeni shortcut turns a Slack message into a task.",
      ],
    },
    {
      title: "GitHub",
      body:
        "Mention a task key like TSK-12 in a pull request's title, branch or description, and the pull request shows on that task with its state. You can also have a merge move the task to the board's completion list.",
    },
    {
      title: "Email and request forms",
      body:
        "Each board can have a private email address. Mail sent to it becomes a task, with attachments as files. It's accepted only from workspace members who can see the board, and only when it passes sender checks (DMARC, or SPF and DKIM).\n\nA request form is a public page that anyone with the link can fill in. The requester gets a receipt, and an email when the task is done.",
    },
    {
      title: "REST API and webhooks",
      body:
        "Create a personal token in Settings → API & agents. A token works in one workspace, is read or read & write, has your permissions and can be revoked at any time. Taskeni stores only a hash of it.",
      bullets: [
        "Endpoints list boards, read board summaries, search and read tasks, create and update tasks, and post comments.",
        "Webhooks send HMAC-SHA256 signed JSON for task and comment events, retry failed deliveries for about 15 hours and keep a delivery log.",
      ],
    },
    {
      title: "Calendar feed",
      body:
        "Subscribe to your assigned tasks, by due date, in Apple Calendar, Google Calendar or Outlook. The link is private. If you lose it, create a new one and the old one stops working.",
    },
  ],
  related: ["mcp", "automations", "notifications", "development"],
  faq: [
    {
      q: "Who can connect Slack or GitHub?",
      a: "Workspace owners and admins connect integrations and set up webhooks. Anyone can create their own API token and calendar link.",
    },
    {
      q: "Can the REST API delete tasks?",
      a: "No. The API reads, creates and updates tasks and posts comments. Deleting stays in the app, where tasks go to Trash for 30 days.",
    },
    {
      q: "Is there a Zapier integration?",
      a: "Not a dedicated one. Webhooks and the REST API work with any tool that can send and receive HTTP requests.",
    },
  ],
};

export default page;
