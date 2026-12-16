import type { FeaturePage } from "../types";

const page: FeaturePage = {
  slug: "design",
  kind: "team",
  nav: "Design teams",
  icon: "layout-grid",
  title: "Task management for design teams | Taskeni",
  metaDescription:
    "Run design reviews on one board: attach the file, pin feedback to the exact spot, collect approvals and share progress with clients. Free for up to 10 people.",
  eyebrow: "Design teams",
  h1: "Run design reviews from start to approval",
  intro:
    "One board per project, with feedback pinned to the image it's about and a clear approved list. Clients see only the work meant for them.",
  mock: "board",
  highlights: [
    { title: "Feedback pins", body: "Click a spot on an image and comment there." },
    { title: "An approved list", body: "Work closes when it reaches the completion list." },
    { title: "Guests on one board", body: "Clients and freelancers see only their project." },
    { title: "Share links", body: "A read-only view of progress, with no sign-in (Pro)." },
  ],
  sections: [
    {
      title: "Feedback on the file itself",
      body:
        "Attach a design to the task, or paste a screenshot, and open the preview. Click **Add pin**, click the spot and write the comment. Each pin is numbered on the image and posted in the task's thread. Resolve pins as you fix them, and they stay hidden until you ask to see them.",
      mock: "task",
    },
    {
      title: "A review flow the board keeps",
      body:
        "Start from the **Design workflow** template (Ideas, In design, Review, Shipped) or make your own lists. Set the last one as the completion list, and a task that lands there is done.",
      bullets: [
        "@mention reviewers. The picker only offers people who can see the board.",
        "With Keni AI on, Catch me up summarizes a long thread and links each point to its comment.",
      ],
    },
    {
      title: "Clients on their own board",
      body:
        "Invite clients as guests on their project's board to comment and approve. When they only need to look, send a read-only share link (Pro and Business). It shows lists, tasks, due dates and checklist progress. Comments and files stay hidden.",
    },
    {
      title: "Requests and workload",
      body:
        "Product and marketing ask for design work through the board's request form, with a brief and a deadline. Members → Workload shows who has what due each week, so you can rebalance early.",
    },
    {
      title: "Spot overload before reviews pile up",
      body:
        "[Team monitoring](/features/team-monitoring) alerts you when someone carries 1.5× the team's average load. It also shows what's blocked or waiting for review, and each designer's hours against estimates.",
    },
  ],
  related: ["client-sharing", "tasks", "views", "agencies"],
  faq: [
    {
      q: "Can clients leave feedback without seeing other projects?",
      a: "Yes. Invite them as guests to one board. Guests see only the boards they're added to. On Free, each board can have up to 3 guests. Pro and Business have no limit.",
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
      q: "Is it free for design teams?",
      a: "The Free plan covers up to 10 members, unlimited boards and tasks, every view, guests and feedback pins. See [pricing](/pricing).",
    },
  ],
};

export default page;
