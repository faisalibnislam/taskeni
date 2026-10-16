import type { FeaturePage } from "../types";

const page: FeaturePage = {
  slug: "client-sharing",
  kind: "feature",
  nav: "Client sharing",
  icon: "link",
  title: "Share boards with clients: read-only links and guests | Taskeni",
  metaDescription:
    "Send clients a read-only link to a board, no sign-in needed, or invite them as guests to one board. Private boards, comments, and files stay private.",
  eyebrow: "Client sharing",
  h1: "Show clients the work without opening the whole workspace",
  intro:
    "Two ways to bring people outside the team in. A share link gives anyone a read-only view of one board. A guest invite lets a client or freelancer work on the boards you choose, and nothing else.",
  mock: "board",
  plan: "Guests are on every plan (3 per board on Free, unlimited on Pro and Business). Share links are included on Pro and Business. Pro comes with a 14-day free trial.",
  highlights: [
    { title: "Read-only links", body: "Anyone with the link sees a board's lists and tasks. No sign-in needed." },
    { title: "Expiry and revoke", body: "Links last 7, 30, or 90 days, or until you revoke them." },
    { title: "Guests on one board", body: "Invite clients and freelancers to the boards you pick." },
    { title: "Private stays private", body: "Comments, files, time logs, and private boards are never shown on a link." },
  ],
  sections: [
    {
      title: "Share links: a status page without the status meeting",
      body:
        "Anyone who can edit a board can create a read-only link (`app.taskeni.app/s/…`). Visitors see the board's lists and tasks as a board or a list: titles, due dates, labels, checklist progress, and, if you choose, assignee names. They don't need an account or a password.",
      bullets: [
        "Never shown: comments, files, time logs, or private boards.",
        "Set the link to expire after 7, 30, or 90 days, or never.",
        "Revoke a link at any time and it stops working right away.",
        "Each link shows a view count, so you know whether the client looked.",
        "Shared pages are hidden from search engines.",
      ],
      mock: "board",
    },
    {
      title: "Guests: clients and freelancers on the boards they need",
      body:
        "Invite someone as a guest and they join only the boards you add them to. Guests can't see other boards, can't create boards, and can't change who can see a board. Use guests when the client needs to comment, upload files, or tick off their own tasks; use a share link when they only need to look.",
    },
    {
      title: "Take requests from clients without giving them a login",
      body:
        "Each board can have a public [request form](/features/integrations). Clients describe what they need, attach a file, and get an email receipt and another when the work is done. Each request lands on the board as a task with the requester's email attached.",
    },
    {
      title: "Private boards for internal work",
      body:
        "Make a board private and only the people added to it can open its tasks. Internal estimates, pricing discussions, and staffing plans stay off client links and out of guests' view.",
    },
  ],
  related: ["agencies", "integrations", "notifications", "reports"],
  faq: [
    {
      q: "Does a client need an account to view a share link?",
      a: "No. Anyone with the link can open it in a browser without signing in. To let a client comment or edit, invite them as a guest instead.",
    },
    {
      q: "What can a visitor see on a share link?",
      a: "The board's lists and tasks as a board or a list, with titles, due dates, labels, checklist progress, and (if you turn it on) assignee names. Comments, files, time logs, and private boards are never shown.",
    },
    {
      q: "Can I turn a share link off?",
      a: "Yes. Revoke it at any time and the link stops working. You can also set it to expire after 7, 30, or 90 days.",
    },
    {
      q: "Do guests count toward my member limit?",
      a: "No. On Free, a workspace has up to 10 members and each board can have up to 3 guests; guests don't count as members. Pro and Business have no limit on members or guests. See [pricing](/pricing).",
    },
    {
      q: "Will search engines index shared boards?",
      a: "No. Shared pages tell search engines not to index them.",
    },
  ],
};

export default page;
