import type { FeaturePage } from "../types";

const page: FeaturePage = {
  slug: "design",
  kind: "team",
  nav: "Design teams",
  icon: "layout-grid",
  title: "Task management for design teams: reviews that close | Taskeni",
  metaDescription:
    "Run design reviews on one board: attach the file, pin feedback to the exact spot, collect approvals, and share progress with clients. Free for up to 10 people.",
  eyebrow: "For design teams",
  h1: "Design reviews that close",
  intro:
    "One board per project, feedback pinned to the image it's about, and a clear line between exploring and approved. Clients see the work meant for them and nothing else.",
  mock: "board",
  highlights: [
    { title: "Feedback pins", body: "Click a spot on an image and comment right there." },
    { title: "A clear approved list", body: "A completion list closes work the moment it's approved." },
    { title: "Guests on one board", body: "Clients and freelancers see only the project they're on." },
    { title: "Share links", body: "A read-only view of progress for clients, no sign-in needed (Pro)." },
  ],
  sections: [
    {
      title: "The challenge",
      body:
        "Feedback arrived in chat, email, and comments on three different files. Nobody knew which version was approved or who still owed a review, and every round started with a search through old threads.",
    },
    {
      title: "Feedback on the file itself",
      body:
        "Attach a design to the task (drop it, or paste a screenshot) and open the preview. Click **Add pin**, click the spot, and write the comment. Each pin is numbered on the image and posted in the task's thread, so the conversation and the pixels stay together. Resolve pins as you fix them; resolved pins hide until you ask to see them.",
      mock: "task",
    },
    {
      title: "A review process the board enforces",
      body:
        "Start from the **Design workflow** template (Ideas, In design, Review, Shipped) or set up your own lists, such as Exploring, In review, Changes, and Approved. Make the last one the completion list, and a task that lands there is done.",
      bullets: [
        "@mention reviewers; the picker only offers people who can see the board.",
        "React with Agree instead of writing “+1” threads.",
        "**Catch me up** (with Keni AI on) summarizes a long review thread, with each point linked to its comment.",
      ],
    },
    {
      title: "Clients in the loop, not in the workspace",
      body:
        "Invite clients as guests on their project's board so they can comment and approve. When they only need to look, send a read-only share link (Pro and Business) that shows lists, tasks, due dates, and checklist progress, never comments or files.",
    },
    {
      title: "Requests and capacity",
      body:
        "A request form on the board lets product and marketing ask for design work with a brief and a deadline. Members → Workload shows who has what due each week, so you can rebalance before someone is buried.",
    },
    {
      title: "Spot overload before reviews pile up",
      body:
        "With [Team monitoring](/features/team-monitoring), design leads see who's carrying too much (an alert fires at 1.5× the team's average load), what's blocked or waiting for review, and each designer's hours against estimates. Reassign a task or nudge someone without opening the board.",
    },
  ],
  workflow: [
    { title: "One board per project", body: "Lists for Exploring, In review, Changes, and Approved, with Approved set as the completion list." },
    { title: "Take requests through a form", body: "Product and marketing submit briefs on the board's request form; each lands in Exploring." },
    { title: "Review on the task", body: "Designers attach the file, tag reviewers with @mentions, and collect Agree reactions instead of threads." },
    { title: "Pin feedback to the pixel", body: "Reviewers drop numbered pins on the image; designers resolve each one as they fix it." },
    { title: "Share with the client", body: "Clients join as guests on that one board and see only the work meant for them, or get a read-only link (Pro)." },
  ],
  related: ["client-sharing", "tasks", "views", "agencies"],
  faq: [
    {
      q: "Can clients leave feedback without seeing other projects?",
      a: "Yes. Invite them as guests to one board. Guests see only the boards they're added to. On Free, each board can have up to 3 guests; Pro and Business have no limit.",
    },
    {
      q: "What file types can I pin feedback on?",
      a: "Feedback pins work on image attachments. Other files attach to the task as usual.",
    },
    {
      q: "Does Taskeni connect to Figma?",
      a: "Not directly. Paste a Figma link into the task or a URL custom field, and attach exported images when you want pinned feedback.",
    },
    {
      q: "Can we see who is overloaded?",
      a: "Yes. Members → Workload shows each person's open tasks due per week, with estimated hours. Drag a task to someone else to reassign it.",
    },
    {
      q: "Is it free for a small design team?",
      a: "Yes. The Free plan covers up to 10 members, unlimited boards and tasks, every view, guests, and feedback pins. See [pricing](/pricing).",
    },
  ],
};

export default page;
