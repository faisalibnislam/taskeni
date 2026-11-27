import type { FeaturePage } from "../types";

const page: FeaturePage = {
  slug: "automations",
  kind: "feature",
  nav: "Automations",
  icon: "zap",
  title: "Board automations: simple rules for routine moves | Taskeni",
  metaDescription:
    "When a task moves, gets a label or passes its due date, Taskeni can assign, label, reschedule, comment or notify. Simple board rules on Pro and Business.",
  eyebrow: "Automations",
  h1: "Let the board handle the routine moves",
  intro:
    "A rule watches one board. When something happens to a task, it does up to three things, and every run is written in the task's activity.",
  mock: "board",
  plan: "Included on Pro and Business. Pro has a 14-day free trial.",
  highlights: [
    { title: "One trigger, up to three actions", body: "Each rule reads as one sentence." },
    { title: "Six triggers, ten actions", body: "Moves, labels, completions, checklists and due dates." },
    { title: "Logged on the task", body: "Every run shows in activity, and failures show on the rule." },
    { title: "No loops", body: "A rule's changes never trigger another rule." },
  ],
  sections: [
    {
      title: "How a rule reads",
      body:
        "When a task moves to In review, assign Jonas and set the due date two days out. Rules run on the server right after the change, so changes from the app, the REST API, an AI assistant or a request form all trigger them.",
      bullets: [
        "A rule starts when a task moves to a list, is created in a list, gets a label, is completed, finishes its checklist or passes its due date.",
        "It can assign or unassign, add or remove a label, set priority, set the due date a number of days out, move the task, mark it done, comment, or notify assignees, followers, the creator or a named person.",
      ],
    },
    {
      title: "Start from a recipe",
      body:
        "The Automations dialog suggests rules that fit the board's own lists and labels. Use one as it is or edit it first.",
      bullets: [
        "When a task moves to Review, assign me and set it due in two days.",
        "When the due date passes, set priority to Urgent and notify the assignees.",
        "When a checklist is finished, move the task to Review.",
        "When the Bug label is added, set priority to High.",
      ],
    },
    {
      title: "Safe to leave running",
      body:
        "A rule's own changes never trigger rules, so a board can't loop. If a rule fails, the change that triggered it still saves, the rule's writes roll back and the error shows on the rule. Each rule shows its run count and last run.\n\nAnyone who can edit a board can manage its rules. Guests can't.",
    },
  ],
  related: ["tasks", "integrations", "reports", "development"],
  faq: [
    {
      q: "Which plans include automations?",
      a: "Pro and Business. Owners and admins upgrade in Settings → Plan & billing, and Pro starts with a 14-day free trial. See [pricing](/pricing).",
    },
    {
      q: "How quickly does a due-date rule run?",
      a: "Rules triggered by a change run immediately. The due date trigger is checked every hour, so it runs within an hour of the task becoming overdue.",
    },
    {
      q: "Do automations work with tasks from forms or email?",
      a: "Yes. Tasks from a [request form](/features/integrations), email-to-task, the REST API or an AI assistant trigger “created in a list” rules like any other task.",
    },
  ],
};

export default page;
