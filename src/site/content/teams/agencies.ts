import type { FeaturePage } from "../types";

const page: FeaturePage = {
  slug: "agencies",
  kind: "team",
  nav: "Agencies",
  icon: "briefcase",
  title: "Task management for agencies and studios | Taskeni",
  metaDescription:
    "One board per client, requests through a form, time tracked against estimates, and read-only share links so clients see progress without a login.",
  eyebrow: "Agencies and studios",
  h1: "Client work without the status emails",
  intro:
    "Give every client their own board, take requests through a form, track time against your quote and send clients a read-only link for updates.",
  mock: "board",
  highlights: [
    { title: "A board per client", body: "Private boards keep internal notes and pricing out of view." },
    { title: "Guests and share links", body: "Clients comment as guests or view a link (Pro)." },
    { title: "Time against estimates", body: "Timers, manual logs and a CSV export for invoicing." },
    { title: "Request forms", body: "Clients send a brief and a date without an account." },
  ],
  sections: [
    {
      title: "A board for every client",
      body:
        "Create a board for each client or project. Custom fields hold what you quote and report on, such as budget, retainer month or deliverable type, and Table view shows them across tasks. Internal planning goes on private boards only your team can open.",
      mock: "table",
    },
    {
      title: "Requests and share links",
      body:
        "Each board can have a public request form. Clients describe the work, attach a file and pick a date, then get a receipt and a note when it's done. On Pro and Business, a read-only share link shows titles, due dates, labels and checklist progress. Links expire after 7, 30 or 90 days, count their views and can be revoked. Comments, files and time logs stay hidden.",
    },
    {
      title: "Know where the hours went",
      body:
        "Add an estimate to each task and track time with the timer or by typing 1h 30m. **Export CSV** gives estimated and tracked hours per task for invoicing or a retainer report.",
    },
    {
      title: "Freelancers as guests",
      body:
        "Freelancers and client contacts join as guests and see only the boards you add them to. On Free, each board can have 3 guests. Pro and Business have no limit.",
    },
    {
      title: "See who's stretched across clients",
      body:
        "[Team monitoring](/features/team-monitoring) shows each person's open and overdue work across every client board, with hours against estimates. An alert arrives when someone is overloaded or a client board falls behind.",
    },
  ],
  related: ["client-sharing", "time-tracking", "integrations", "reports"],
  faq: [
    {
      q: "Can clients see each other's work?",
      a: "No. Guests only see the boards they're added to, and a share link shows one board. Make internal boards private so only the people on them can open them.",
    },
    {
      q: "Do clients need a Taskeni account?",
      a: "Not to view a share link or submit a request form. To comment or work on tasks, invite them as guests. They create a free account when they accept.",
    },
    {
      q: "Can I bill from Taskeni?",
      a: "Taskeni doesn't create invoices. **Export CSV** includes estimated and tracked time for every task, ready for your invoicing tool or a spreadsheet.",
    },
    {
      q: "Can I white-label the share page?",
      a: "Not at the moment. Share links show your board under Taskeni's address.",
    },
    {
      q: "What does it cost for an agency?",
      a: "Free covers up to 10 members, with 3 guests per board. Pro removes those limits and adds share links, automations and reports for $6 per member a month billed yearly ($7.50 monthly). Guests are free, and Pro starts with a 14-day free trial. See [pricing](/pricing).",
    },
  ],
};

export default page;
