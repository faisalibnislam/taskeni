import type { FeaturePage } from "../types";

const page: FeaturePage = {
  slug: "automations",
  kind: "feature",
  nav: "Automations",
  icon: "zap",
  title: "Board automations: simple rules for routine moves | Taskeni",
  metaDescription:
    "When a task moves, gets a label, or passes its due date, Taskeni can assign, label, reschedule, comment, or notify. Simple board rules on Pro and Business.",
  eyebrow: "Automations",
  h1: "Let the board handle the routine moves",
  intro:
    "Automations are simple rules for one board: when something happens to a task, do up to three things. They cover the steps your team repeats a dozen times a week, and every run is written in the task's activity.",
  mock: "board",
  plan: "Included on Pro and Business. Paid plans are coming soon; until then, email support@taskeni.app if your team needs automations.",
  highlights: [
    { title: "One trigger, up to three actions", body: "Easy to read, easy to check, easy to turn off." },
    { title: "Six triggers, ten actions", body: "Moves, labels, completions, checklists, and due dates." },
    { title: "Logged on the task", body: "Every run shows in activity, and failures show on the rule." },
    { title: "No loops", body: "A rule's changes never trigger another rule." },
  ],
  sections: [
    {
      title: "How a rule reads",
      body:
        "Each rule is one sentence: **when a task moves to In review, assign Jonas and set the due date two days out.** Pick the trigger, add up to three actions, name it, and save. Rules run on the server right after the change, so they work the same whether the change came from the app, the REST API, an AI assistant, or a request form.",
      bullets: [
        "**Triggers:** a task moves to a list, a task is created in a list, a label is added, a task is completed, its checklist is finished, or the due date passes.",
        "**Actions:** assign, unassign, add a label, remove a label, set priority, set the due date a number of days out, move to a list, mark done, post a comment, or notify assignees, followers, the creator, or a named person.",
      ],
    },
    {
      title: "Start from a recipe",
      body:
        "The Automations dialog suggests rules that fit the board's own lists and labels. Use one as it is or edit it first.",
      bullets: [
        "**Review handoff:** when a task moves to Review, assign me and set it due in two days.",
        "**Escalate overdue work:** when the due date passes, set priority to Urgent and notify the assignees.",
        "**Checklist done → review:** when a checklist is finished, move the task to Review.",
        "**Bugs are high priority:** when the Bug label is added, set priority to High.",
        "**Tell the requester it's done:** when a task is completed, notify the person who created it.",
      ],
    },
    {
      title: "Safe by design",
      body:
        "Rules are kept simple on purpose. A rule's own changes don't trigger other rules (or itself), so a board can't end up in a loop. If a rule fails, the change that triggered it still saves, the rule's writes are rolled back, and the error shows on the rule. Each rule shows how many times it has run and when it last ran.",
    },
    {
      title: "Who can set them up",
      body:
        "Anyone who can edit a board can create and change its rules. Guests can't. Rules belong to one board, so a design board and a sprint board can follow different habits.",
    },
  ],
  related: ["tasks", "integrations", "reports", "development"],
  faq: [
    {
      q: "Which plans include automations?",
      a: "Pro and Business. Paid plans aren't on sale yet; if your team needs automations before then, email [support@taskeni.app](mailto:support@taskeni.app). See [pricing](/pricing).",
    },
    {
      q: "How quickly does a due-date rule run?",
      a: "Rules triggered by a change run immediately. The “due date passes” trigger is checked every hour, so it runs within an hour of the task becoming overdue.",
    },
    {
      q: "Can one rule trigger another?",
      a: "No. Changes made by a rule never trigger other rules. This keeps boards predictable and prevents loops.",
    },
    {
      q: "Do automations work with tasks created from forms or email?",
      a: "Yes. A task created by a [request form](/features/integrations), email-to-task, the REST API, or an AI assistant triggers “created in a list” rules just like one made in the app.",
    },
    {
      q: "How do I see what a rule did?",
      a: "Each run is written in the task's activity under the rule's name. The rule itself shows its run count, its last run, and the last error if one failed.",
    },
  ],
};

export default page;
