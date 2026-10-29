/*
 * The Team page's track record for each person, shared by the page (convex/team.ts → ranking), the
 * weekly owner digest and the alerts. Judged on rates of the person's own work, never totals:
 *
 *   - Due in the period: tasks assigned to them with a due date from `from` up to yesterday. Tasks
 *     with no due date don't count for deadlines.
 *   - On time: finished on or before the due date (in the workspace's time zone). Finished late
 *     counts against the on-time rate but isn't a missed deadline.
 *   - Overdue now: still open past the due date, whenever it was due. That is a missed deadline.
 *
 * Bands, checked in this order:
 *   - Not enough to judge: fewer than MIN_DUE tasks due in the period.
 *   - Needs support: under 60% on time, or 3 or more overdue now.
 *   - Doing great: 90% or more on time and nothing overdue now.
 *   - On track: everyone else.
 */
import { addDays, todayInZone } from "./core";

export const MIN_DUE = 5;
export const PERIODS = [
  { days: 30, label: "30 days" },
  { days: 90, label: "90 days" },
  { days: 182, label: "6 months" },
  { days: 365, label: "1 year" },
] as const;
export type PeriodDays = (typeof PERIODS)[number]["days"];

export type Band = "great" | "track" | "support" | "new";
export const BANDS: Record<Band, { label: string; rule: string }> = {
  great: { label: "Doing great", rule: "90% or more on time, and nothing overdue now" },
  track: { label: "On track", rule: "Between the other two" },
  support: { label: "Needs support", rule: "Under 60% on time, or 3 or more overdue now" },
  new: { label: "Not enough to judge", rule: `Fewer than ${MIN_DUE} tasks due in this period` },
};

export type TeamTask = {
  assigneeIds: string[];
  dueDate?: string | null;
  done: boolean;
  completedAt?: number | null;
  archived?: boolean;
  deletedAt?: number | null;
  parentId?: string | null;
  estimate?: number | null;
  timeLogs?: { userId: string; minutes: number; at: number }[];
};

export type PersonRecord = {
  userId: string;
  due: number; // due in the period
  onTime: number;
  late: number; // finished after the due date
  missed: number; // due in the period and still open
  overdueNow: number; // open past due, any time
  open: number;
  done: number; // finished in the period
  estimated: number; // minutes estimated on tasks they finished in the period that had time logged
  logged: number; // minutes they logged on those tasks
  rate: number | null; // on-time share of `due`, 0..1
  band: Band;
};

export function bandOf(due: number, rate: number | null, overdueNow: number): Band {
  if (due < MIN_DUE || rate === null) return "new";
  if (rate < 0.6 || overdueNow >= 3) return "support";
  if (rate >= 0.9 && overdueNow === 0) return "great";
  return "track";
}

/** Why someone is in their band, in a few words, for the line under their name. */
export function bandReason(r: Pick<PersonRecord, "band" | "due" | "onTime" | "overdueNow">): string {
  if (r.band === "new") return r.due ? `Only ${r.due} due so far` : "Nothing due yet";
  const pct = Math.round((r.onTime / r.due) * 100) + "% on time";
  const od = r.overdueNow ? `${r.overdueNow} overdue now` : "nothing overdue";
  return `${pct} · ${od}`;
}

/** Person records for everyone in `people`, over the last `days` days up to yesterday. */
export function rankPeople(tasks: TeamTask[], people: string[], o: { now: number; tz?: string; days: number }): PersonRecord[] {
  const today = todayInZone(o.tz, o.now);
  const from = addDays(today, -o.days);
  const fromMs = o.now - o.days * 86400e3;
  const day = (ms: number) => todayInZone(o.tz, ms);
  const rec = new Map<string, PersonRecord>();
  for (const id of people) {
    rec.set(id, { userId: id, due: 0, onTime: 0, late: 0, missed: 0, overdueNow: 0, open: 0, done: 0, estimated: 0, logged: 0, rate: null, band: "new" });
  }
  for (const t of tasks) {
    if (t.archived || t.deletedAt) continue;
    for (const id of t.assigneeIds) {
      const r = rec.get(id);
      if (!r) continue;
      const due = t.dueDate || null;
      if (!t.done) {
        r.open++;
        if (due && due < today) r.overdueNow++;
      } else if (t.completedAt && t.completedAt >= fromMs) {
        r.done++;
        const mine = (t.timeLogs || []).filter((l) => l.userId === id).reduce((a, l) => a + l.minutes, 0);
        if (t.estimate && mine) { r.estimated += t.estimate; r.logged += mine; }
      }
      if (!due || due < from || due >= today) continue;
      r.due++;
      if (!t.done) r.missed++;
      else if (t.completedAt && day(t.completedAt) <= due) r.onTime++;
      else r.late++;
    }
  }
  return [...rec.values()].map((r) => {
    const rate = r.due ? r.onTime / r.due : null;
    return { ...r, rate, band: bandOf(r.due, rate, r.overdueNow) };
  });
}

const ORDER: Record<Band, number> = { support: 0, track: 1, great: 2, new: 3 };
/** Most urgent first: needs support, then on track, doing great, and too new to judge. */
export function byUrgency(a: PersonRecord, b: PersonRecord) {
  return ORDER[a.band] - ORDER[b.band] || b.overdueNow - a.overdueNow || (a.rate ?? 1) - (b.rate ?? 1);
}

/* Board health and load, the same rules Home and the Team page show, so the alerts agree with them. */
export type BoardStatus = "risk" | "attention" | "good";
/** A board's health from its open work and what was finished in the last 14 days. */
export function boardStatus(o: { open: number; overdue: number; doneRecent: number; unassigned: number }): BoardStatus {
  const share = o.open ? o.overdue / o.open : 0;
  if ((o.overdue >= 2 && share >= 0.4) || (o.overdue >= 3 && !o.doneRecent)) return "risk";
  if (o.overdue || (o.open && !o.doneRecent) || (o.open >= 3 && o.unassigned / o.open > 0.5)) return "attention";
  return "good";
}
/** "High load" at 1.5x the team's average open tasks (and 3 more), "Has room" at half or less. */
export function loadOf(open: number, teamAvg: number): "high" | "room" | null {
  if (open >= teamAvg * 1.5 && open - teamAvg >= 3) return "high";
  if (open <= teamAvg * 0.5 && teamAvg - open >= 2) return "room";
  return null;
}
