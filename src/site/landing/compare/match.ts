/*
 * Pairs each "Choose Taskeni when" line of a comparison with the part of the app that shows it
 * (one of the coded screens in ../home/AppScreens.jsx) and with the matching row of that page's own
 * feature table. Runs on the server; the switcher only receives the result. Nothing here adds a
 * claim: the text and the row both come from src/site/content/compare/<slug>.ts.
 */
import type { Compare, CompareCell } from "@/site/content/types";

export type ShotId = "board" | "list" | "table" | "calendar" | "timeline" | "home" | "task" | "keni";

/** What each screen shows, for its caption and its accessible label. */
export const SHOT_CAPTION: Record<ShotId, string> = {
  board: "A board in Taskeni, with cards moving between lists",
  list: "List view of a board",
  table: "Table view, with an estimate on every task and the total at the bottom",
  calendar: "Calendar view of a board",
  timeline: "Timeline view of a launch board",
  home: "Home: what's overdue, due soon, and waiting on you",
  task: "A task with its assignees, labels, repeat setting, and checklist",
  keni: "Keni AI answering a question from a board",
};

type Topic = { re: RegExp; row?: RegExp; shots: ShotId[] };

// Checked in order; a line can match several.
const TOPICS: Topic[] = [
  { re: /keni|\bai\b/i, row: /\bai\b/i, shots: ["keni"] },
  { re: /timeline/i, row: /timeline/i, shots: ["timeline"] },
  { re: /calendar|ical/i, row: /calendar/i, shots: ["calendar"] },
  { re: /track(s|ing)? (hours|time)|time tracking|hours|estimates|timer/i, row: /time tracking/i, shots: ["table"] },
  { re: /custom field/i, row: /custom field/i, shots: ["table", "task"] },
  { re: /depend|blocked-by|subtask/i, row: /depend|subtask/i, shots: ["task", "timeline"] },
  { re: /recurring/i, row: /recurring/i, shots: ["task"] },
  { re: /automation|report|share link/i, row: /automation|report/i, shots: ["home"] },
  { re: /workload|my tasks|reminder|weekly review/i, row: /workload|report/i, shots: ["home"] },
  { re: /guest/i, row: /guest/i, shots: ["board"] },
  { re: /private board/i, row: /private/i, shots: ["board"] },
  { re: /forms?\b|intake|through email/i, row: /intake/i, shots: ["board", "list"] },
  { re: /bring .*board|import/i, row: /^boards$/i, shots: ["board"] },
  { re: /designers|marketers|familiar|fewer settings|suite|day one/i, row: /built for|^views$/i, shots: ["board", "list"] },
  { re: /\bviews?\b|table/i, row: /view/i, shots: ["table", "calendar"] },
  { re: /free|seat|more than (one|two)|project/i, row: /free plan|how you pay/i, shots: [] },
  { re: /mcp|api|webhook/i, row: /mcp/i, shots: [] },
  { re: /server|hosting/i, row: /hosting/i, shots: [] },
];

// For lines that name nothing on screen, the screens not used yet, in this order.
const FALLBACK: ShotId[] = ["board", "home", "list", "table", "task", "calendar", "timeline"];

export type DiffRow = { feature: string; taskeni: CompareCell; them: CompareCell };
export type Diff = { text: string; shot: ShotId; caption: string; row: DiffRow | null };

export function diffsFor(c: Compare): Diff[] {
  const matched = c.chooseTaskeni.map((text) => TOPICS.filter((t) => t.re.test(text)));
  const used = new Set<ShotId>();
  const shots: (ShotId | null)[] = matched.map((topics) => {
    const prefs = topics.flatMap((t) => t.shots);
    if (!prefs.length) return null;
    const pick = prefs.find((s) => !used.has(s)) ?? prefs[0];
    used.add(pick);
    return pick;
  });
  const finalShots = shots.map((s) => {
    if (s) return s;
    const pick = FALLBACK.find((f) => !used.has(f)) ?? "board";
    used.add(pick);
    return pick;
  });
  return c.chooseTaskeni.map((text, i) => {
    let row: DiffRow | null = null;
    for (const t of matched[i]) {
      const re = t.row;
      const r = re ? c.rows.find((x) => re.test(x.feature)) : undefined;
      if (r) { row = { feature: r.feature, taskeni: r.taskeni, them: r.them }; break; }
    }
    return { text, shot: finalShots[i], caption: SHOT_CAPTION[finalShots[i]], row };
  });
}

/** Two table cells say the same thing (used by the "Only differences" filter). */
export function sameCell(a: CompareCell, b: CompareCell) {
  if (typeof a === "boolean" || typeof b === "boolean") return a === b;
  return a.trim().toLowerCase() === b.trim().toLowerCase();
}

/* The index picker's quick look: three topics, each read from that tool's own dated table. */
export const QUICK: { id: string; label: string; match: RegExp }[] = [
  { id: "free", label: "Free plan", match: /free plan/i },
  { id: "time", label: "Time tracking", match: /time tracking/i },
  { id: "ai", label: "Built-in AI", match: /\bai\b/i },
];

export function quickFor(c: Compare) {
  const out: Record<string, { taskeni: CompareCell; them: CompareCell } | null> = {};
  for (const q of QUICK) {
    const r = c.rows.find((x) => q.match.test(x.feature));
    out[q.id] = r ? { taskeni: r.taskeni, them: r.them } : null;
  }
  return out;
}
