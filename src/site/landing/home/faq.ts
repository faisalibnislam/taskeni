import { availability, listNames, type AppEntry } from "@/site/apps";

/*
 * The home page's common questions, shared by taskeni.app/ and landing variant B (/home-b).
 */

/** Placeholder in FAQ for the apps answer, which depends on which apps are out (see appsFaq). */
const APPS_FAQ = ["", ""];

/** "Is there an app for …?", answered from the apps that are out today. */
function appsFaq(apps: AppEntry[]): [string, string] {
  const { live, soon } = availability(apps);
  return ["Is there a Taskeni app for my computer and phone?",
    `Yes for ${listNames(live)}, synced with the web. ` +
    (soon.length ? `${listNames(soon)} ${soon.length === 1 ? "is" : "are"} coming soon. ` : "") +
    "Taskeni also runs in any browser at app.taskeni.app."];
}

const FAQ = [
  ["Is Taskeni a good Trello alternative?", "Yes. It has the same boards, lists and cards, plus Table, Calendar and Timeline views, subtasks and time tracking on the free plan."],
  ["How do I move from Trello to Taskeni?", "Export the board from Trello as JSON and choose Import from Trello in Taskeni. Lists, cards, checklists, labels, dates and assignees come across. Other tools import from CSV."],
  ["Does Taskeni have time tracking?", "Yes, on every plan, with no add-on. Start a timer from any task or log time by hand (45m, 1h 30m), set an estimate, and see how much of it you've used."],
  ["Can I see my tasks on a timeline or calendar?", "Yes. Every board opens as a Board, List, Table, Calendar or Timeline, on every plan including Free. Switch views and the tasks stay the same."],
  ["Can I share a board with a client?", "Yes. A read-only share link shows one board's lists and tasks and expires after 7, 30 or 90 days (Pro and Business). Or invite clients as guests to only the boards you pick: 3 per board on Free, unlimited on Pro and Business."],
  ["Does Taskeni work with ChatGPT and Claude?", "Yes. Taskeni runs a remote MCP server, so Claude, ChatGPT, Cursor and Claude Code can read your boards and update tasks as you, once you approve the connection. None of its tools can delete anything."],
  APPS_FAQ,
  ["How much does Taskeni cost?", "Free for up to 10 members, with every view. Pro and Business are billed per member, guests are free, and Pro has a 14-day trial."],
  ["Is Keni AI on by default?", "No. An owner or admin turns it on, and no workspace data reaches the model before then. Changes wait until you click Apply."],
];

/** The questions with the apps answer filled in from the apps that are out today. */
export function homeFaq(apps: AppEntry[]): [string, string][] {
  return FAQ.map((f) => (f === APPS_FAQ ? appsFaq(apps) : f)) as [string, string][];
}
