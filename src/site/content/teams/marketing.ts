import type { FeaturePage } from "../types";

const page: FeaturePage = {
  slug: "marketing",
  kind: "team",
  nav: "Marketing teams",
  icon: "megaphone",
  title: "Task management for marketing teams | Taskeni",
  metaDescription:
    "Plan campaigns on a timeline, repeat weekly content on a schedule, take requests through a form and send reminders before each date. Free for up to 10 people.",
  eyebrow: "Marketing teams",
  h1: "Plan campaigns and launches on one board",
  intro:
    "Campaign dates, content and requests from the rest of the company on one board. Timeline shows launch week before it arrives.",
  mock: "timeline",
  highlights: [
    { title: "Timeline view", body: "Four weeks of campaign work, with overlaps visible early." },
    { title: "Recurring content", body: "Weekly posts and monthly reports create themselves." },
    { title: "Request forms", body: "Sales and product ask for work through a form." },
    { title: "Reminders", body: "The owner hears about a date a day or a week ahead." },
  ],
  sections: [
    {
      title: "Plan the campaign on a board",
      body:
        "Start from the **Marketing campaign** template, with Planning, In progress, Needs review and Published lists and Email, Social, Content and Launch labels. Give each task a start and due date, then open Timeline to see four weeks at once, or Calendar to drag a post to another day.",
      bullets: [
        "Custom fields for channel, audience or budget show in Table view.",
        "Set Published as the completion list and finished work closes itself.",
      ],
      mock: "timeline",
    },
    {
      title: "Routine work on a schedule",
      body:
        "Set the newsletter or the weekly social batch to repeat. Each occurrence lands on the board a week ahead, in the right list, with its checklist. You can skip a holiday week and leave the rest of the series alone.",
    },
    {
      title: "Requests through a form",
      body:
        "Your board gets a public request form. Colleagues describe the work, pick a date, attach a brief and fill in your fields. Each request becomes a task in your intake list, and the requester gets an email when it's done.",
    },
    {
      title: "Share the plan and the results",
      body:
        "On Pro and Business, send leadership or a client a read-only link to the campaign board. After launch, reports show throughput and cycle time for planning the next one.",
    },
    {
      title: "See who's on track for launch",
      body:
        "[Team monitoring](/features/team-monitoring) shows each person's standup, every deadline in the next 14 days and who needs support. A digest arrives every Monday, and an alert when a campaign board is at risk.",
    },
  ],
  related: ["planning", "views", "client-sharing", "reports"],
  faq: [
    {
      q: "Can I see campaigns on a calendar?",
      a: "Yes. Every board has a Calendar view (month, week or agenda) and a Timeline view. You can also subscribe to your assigned tasks in Google Calendar, Apple Calendar or Outlook.",
    },
    {
      q: "How do recurring posts work?",
      a: "Set a task to repeat, for example every Tuesday. Taskeni creates each occurrence as its own task a week ahead, so comments and approvals stay with the right week. See [planning](/features/planning).",
    },
    {
      q: "Can people outside marketing send requests?",
      a: "Yes. Anyone with the link can use a request form without an account. Workspace members can also email tasks to the board's address.",
    },
    {
      q: "Is Taskeni free for marketing teams?",
      a: "The Free plan covers up to 10 members with every view, recurring tasks, reminders and request forms. Share links and reports are on Pro and Business, and Pro has a 14-day free trial. See [pricing](/pricing).",
    },
    {
      q: "Can we move from Trello?",
      a: "Yes. Import a Trello board's JSON export from Settings → Data & Trash or the Boards page, one board at a time, with its lists, cards, checklists, labels and due dates. Other tools come over through CSV import. See [Taskeni vs Trello](/compare/trello).",
    },
  ],
};

export default page;
