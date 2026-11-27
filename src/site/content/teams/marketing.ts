import type { FeaturePage } from "../types";

const page: FeaturePage = {
  slug: "marketing",
  kind: "team",
  nav: "Marketing teams",
  icon: "megaphone",
  title: "Task management for marketing teams: campaigns and launches | Taskeni",
  metaDescription:
    "Plan campaigns on a timeline, repeat weekly content on a schedule, take requests through a form, and send reminders before each date. Free for up to 10 people.",
  eyebrow: "For marketing teams",
  h1: "Launches that land on time",
  intro:
    "Campaign dates, content, and requests from the rest of the company, on one board everyone reads. Timeline shows launch week before it arrives, and routine work creates itself.",
  mock: "timeline",
  highlights: [
    { title: "Timeline view", body: "Four weeks of campaign work, with overlaps visible weeks ahead." },
    { title: "Recurring content", body: "Weekly posts and monthly reports appear on the board on their own." },
    { title: "Request forms", body: "Sales and product ask for work through a form, not a DM." },
    { title: "Reminders", body: "A nudge to the owner a day or a week before each date." },
  ],
  sections: [
    {
      title: "The challenge",
      body:
        "Campaign dates lived in a calendar, tasks lived on a board, and weekly posts had to be recreated by hand every Monday. Requests arrived in chat and email, and nobody could say what launch week actually looked like until it was already here.",
    },
    {
      title: "Plan the whole campaign in one place",
      body:
        "Start from the **Marketing campaign** template (Planning, In progress, Needs review, Published) with Email, Social, Content, and Launch labels ready. Give each task a start and due date and switch to Timeline to see four weeks at once, or Calendar to drag a post to another day.",
      bullets: [
        "Custom fields for channel, audience, or budget, visible in Table view.",
        "Checklists for each asset: copy, design, links checked, scheduled.",
        "Set **Published** as the completion list so finished work closes itself.",
      ],
      mock: "timeline",
    },
    {
      title: "Let routine work create itself",
      body:
        "The newsletter, the weekly social batch, the monthly report: set them to repeat once and each occurrence arrives on the board a week ahead, in the right list, with its checklist. Skip a holiday week without touching the rest of the series.",
    },
    {
      title: "Take requests without the back-and-forth",
      body:
        "Give your board a public request form. Colleagues describe what they need, pick a date, attach a brief, and fill in the fields you ask for. Each request becomes a task in your intake list, and the requester gets an email when it's done.",
    },
    {
      title: "Show stakeholders the plan, then show what happened",
      body:
        "On Pro and Business, send leadership or a client a read-only share link to the campaign board. After the launch, reports show throughput and cycle time so the next plan starts from real numbers.",
    },
    {
      title: "Know who's on track for launch",
      body:
        "[Team monitoring](/features/team-monitoring) gives leads one page for the whole team: today's standup per person (done, due, overdue, blocked), every deadline in the next 14 days, and who needs support. A Monday digest sums up last week, and an alert comes in when a campaign board is at risk.",
    },
  ],
  workflow: [
    { title: "Plan on a timeline", body: "Every campaign task gets a start and due date, so overlaps show up in Timeline view weeks ahead." },
    { title: "Take requests through a form", body: "Sales and product submit requests on the board's form; each one lands in Planning with the requester's email attached." },
    { title: "Automate the routine", body: "Weekly posts and monthly reports repeat on their own schedule and land on the board on time." },
    { title: "Never miss a date", body: "Reminders go out a day or a week before each deadline to whoever owns the task." },
    { title: "Review in one column", body: "Drafts move to Needs review; reviewers comment with @mentions and pin feedback on images." },
    { title: "Report after launch", body: "Share a read-only link with stakeholders and check throughput and the overdue trend (Pro)." },
  ],
  related: ["planning", "views", "client-sharing", "reports"],
  faq: [
    {
      q: "Can I see campaigns on a calendar?",
      a: "Yes. Each board has a Calendar view (month, week, or agenda) and a Timeline view. You can also subscribe to your own assigned tasks in Google Calendar, Apple Calendar, or Outlook.",
    },
    {
      q: "How do recurring posts work?",
      a: "Set a task to repeat (for example, every Tuesday). Taskeni creates each occurrence as a separate task a week ahead, so comments and approvals stay with the right week. See [planning](/features/planning).",
    },
    {
      q: "Can people outside marketing submit requests?",
      a: "Yes. A request form works for anyone with the link, no account needed. Workspace members can also email tasks straight to the board's address.",
    },
    {
      q: "Is Taskeni free for a small marketing team?",
      a: "Yes. The Free plan covers up to 10 members with every view, recurring tasks, reminders, and request forms. Share links and reports are on Pro and Business, and Pro comes with a 14-day free trial. See [pricing](/pricing).",
    },
    {
      q: "We're on Trello today. Can we move?",
      a: "Yes. Import a Trello board's JSON export, one board at a time, from Settings → Data & Trash or the Boards page, with its lists, cards, checklists, labels, and due dates. Other tools can come over through CSV import. See [Taskeni vs Trello](/compare/trello).",
    },
  ],
};

export default page;
