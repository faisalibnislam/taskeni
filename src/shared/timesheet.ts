/*
 * Timesheets (Reports, Pro and Business): hours logged per person per day for one week, Monday to
 * Sunday in the workspace's time zone, from tasks.timeLogs. Pure functions shared by the server
 * query (convex/reports.ts timesheet), the CSV download, the weekly owner digest, and tests.
 *
 * A time log entry is { id, userId, minutes, at, billable? }: `at` is when it was logged (the timer
 * stops, or "Log time"), so the whole entry counts on that day. `billable` is optional; entries
 * from before it existed are not billable.
 */
import { addDays, fromISO, todayInZone } from "./core";

export type TimeLog = { id?: string; userId?: string; minutes?: number; at?: number; billable?: boolean; [k: string]: unknown };
export type SheetTask = { id: string; key: string; title: string; boardId: string; estimate?: number | null; timeLogs?: unknown };
export type SheetEntry = { id: string; taskId: string; userId: string; day: string; minutes: number; billable: boolean; at: number };
export type SheetPerson = { userId: string; minutes: number[]; total: number; billable: number };
export type SheetTaskRow = { id: string; key: string; title: string; boardId: string; estimate: number | null; logged: number; week: number; billable: number };
export type Timesheet = {
  start: string;
  days: string[];
  people: SheetPerson[];
  dayTotals: number[];
  total: number;
  billable: number;
  entries: SheetEntry[];
  tasks: SheetTaskRow[];
};

const MAX_LOGS = 2000;
const MAX_MINUTES = 100000;

/**
 * The write path's light cleaner (lib/service.ts): a bounded array of objects whose fields are
 * kept as they are, with `minutes` a whole non-negative number and `billable` kept only when true.
 */
export function cleanTimeLogs(x: unknown): TimeLog[] {
  if (!Array.isArray(x)) return [];
  const out: TimeLog[] = [];
  for (const l of x.slice(0, MAX_LOGS)) {
    if (!l || typeof l !== "object" || Array.isArray(l)) continue;
    const e: TimeLog = { ...(l as TimeLog) };
    const m = Number(e.minutes);
    e.minutes = Number.isFinite(m) ? Math.min(MAX_MINUTES, Math.max(0, Math.round(m))) : 0;
    if (e.billable === true) e.billable = true;
    else delete e.billable;
    out.push(e);
  }
  return out;
}

export const logsOf = (x: unknown): TimeLog[] => (Array.isArray(x) ? (x as TimeLog[]).filter((l) => l && typeof l === "object") : []);

/** The Monday on or before a YYYY-MM-DD date. */
export function weekStart(iso: string): string {
  const dow = fromISO(iso).getDay(); // 0 = Sunday
  return addDays(iso, -((dow + 6) % 7));
}

export const weekDays = (start: string) => Array.from({ length: 7 }, (_, i) => addDays(start, i));

/** People × days for the week starting `start` (a Monday), with per-task estimate against actual. */
export function computeTimesheet(tasks: SheetTask[], opts: { start: string; tz?: string; people?: string[] }): Timesheet {
  const days = weekDays(opts.start);
  const index = new Map(days.map((d, i) => [d, i]));
  const people = new Map<string, SheetPerson>();
  const person = (id: string) => {
    let p = people.get(id);
    if (!p) people.set(id, (p = { userId: id, minutes: [0, 0, 0, 0, 0, 0, 0], total: 0, billable: 0 }));
    return p;
  };
  for (const id of opts.people ?? []) person(id);
  const dayTotals = [0, 0, 0, 0, 0, 0, 0];
  const entries: SheetEntry[] = [];
  const rows: SheetTaskRow[] = [];
  let total = 0;
  let billable = 0;
  for (const t of tasks) {
    const logs = logsOf(t.timeLogs);
    let logged = 0;
    let week = 0;
    let bill = 0;
    for (const [n, l] of logs.entries()) {
      const minutes = typeof l.minutes === "number" && Number.isFinite(l.minutes) ? Math.max(0, l.minutes) : 0;
      logged += minutes;
      if (!minutes || typeof l.at !== "number" || typeof l.userId !== "string") continue;
      const day = todayInZone(opts.tz, l.at);
      const i = index.get(day);
      if (i === undefined) continue;
      const b = l.billable === true;
      const p = person(l.userId);
      p.minutes[i] += minutes;
      p.total += minutes;
      dayTotals[i] += minutes;
      total += minutes;
      week += minutes;
      if (b) { p.billable += minutes; billable += minutes; bill += minutes; }
      entries.push({ id: typeof l.id === "string" ? l.id : `${t.id}:${n}`, taskId: t.id, userId: l.userId, day, minutes, billable: b, at: l.at });
    }
    if (week) rows.push({ id: t.id, key: t.key, title: t.title, boardId: t.boardId, estimate: t.estimate ?? null, logged, week, billable: bill });
  }
  rows.sort((a, b) => b.week - a.week || a.key.localeCompare(b.key));
  entries.sort((a, b) => a.at - b.at);
  const list = [...people.values()].sort((a, b) => b.total - a.total || a.userId.localeCompare(b.userId));
  return { start: opts.start, days, people: list, dayTotals, total, billable, entries, tasks: rows };
}

/** Minutes logged (and billable) between two instants, for the weekly owner digest. */
export function loggedBetween(tasks: { timeLogs?: unknown }[], from: number, to: number) {
  let total = 0;
  let billable = 0;
  for (const t of tasks) {
    for (const l of logsOf(t.timeLogs)) {
      if (typeof l.at !== "number" || l.at < from || l.at >= to) continue;
      const m = typeof l.minutes === "number" && Number.isFinite(l.minutes) ? Math.max(0, l.minutes) : 0;
      total += m;
      if (l.billable === true) billable += m;
    }
  }
  return { total, billable };
}

/** Hours with at most one decimal: 90 → 1.5. */
export const hours = (minutes: number) => Math.round((minutes / 60) * 10) / 10;

/** The grid as CSV rows: one per person, hours per day, total and billable, then a totals row. */
export function timesheetCsvRows(s: Timesheet, nameOf: (userId: string) => string): (string | number)[][] {
  const head = ["Person", ...s.days, "Total hours", "Billable hours"];
  const rows = s.people.filter((p) => p.total).map((p) => [nameOf(p.userId), ...p.minutes.map(hours), hours(p.total), hours(p.billable)]);
  return [head, ...rows, ["Total", ...s.dayTotals.map(hours), hours(s.total), hours(s.billable)]];
}

/** Every entry behind the grid, for a detailed CSV. */
export function timesheetEntryCsvRows(s: Timesheet, nameOf: (userId: string) => string, taskOf: (taskId: string) => { key: string; title: string } | undefined): (string | number)[][] {
  return [
    ["Date", "Person", "Task", "Title", "Hours", "Billable"],
    ...s.entries.map((e) => {
      const t = taskOf(e.taskId);
      return [e.day, nameOf(e.userId), t?.key ?? "", t?.title ?? "", hours(e.minutes), e.billable ? "Yes" : "No"];
    }),
  ];
}
