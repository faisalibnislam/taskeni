/*
 * Reports math (Pro and Business): cycle time, throughput, and the overdue trend, per week.
 * Pure functions, shared by the server query (convex/reports.ts), the CSV download, and tests.
 *
 * Weeks are 7-day buckets that end today in the workspace's time zone; the last bucket is the
 * current week. Dates compare as YYYY-MM-DD strings in that zone.
 *
 *  - Cycle time: days from when work started to completedAt, for tasks completed in the week.
 *    Start = startedAt (the task left its board's first list), else its start date, else
 *    createdAt. Median and 85th percentile (linear interpolation between closest ranks).
 *  - Throughput: tasks completed in the week.
 *  - Overdue trend: open tasks that were overdue at the end of the week's last day D: created on
 *    or before D, due before D, not completed (or archived) by D, and not deleted.
 *  - Time in each column: for tasks completed in the period, the average days spent in each list
 *    before completion (listTime, plus the stay in the list they were completed in). Lists are
 *    grouped by name, so "Review" on two boards is one row; rows follow board order.
 */
import { addDays, todayInZone } from "./core";

export const REPORT_WEEKS = [4, 12, 26] as const;
const DAY = 86400e3;

export type ReportTask = {
  createdAt: number;
  startedAt?: number | null;
  startDate?: string | null;
  dueDate?: string | null;
  done: boolean;
  completedAt?: number | null;
  archived?: boolean;
  archivedAt?: number | null; // when it left open work by archiving (settledAt for archived tasks)
  deletedAt?: number | null;
  // Time in each column (server-owned, src/shared/stale.ts).
  listId?: string | null;
  listEnteredAt?: number | null;
  listTime?: Record<string, number> | null;
};

export type ReportWeek = { start: string; end: string };
export type ReportResult = {
  weeks: ReportWeek[];
  cycle: { median: number | null; p85: number | null; count: number }[];
  throughput: number[];
  overdue: number[];
};

/** The p-quantile (0..1) of a list of numbers, interpolating between the two closest ranks. */
export function quantile(xs: number[], p: number): number | null {
  if (!xs.length) return null;
  const s = [...xs].sort((a, b) => a - b);
  const idx = (s.length - 1) * p;
  const lo = Math.floor(idx);
  const hi = Math.ceil(idx);
  return s[lo] + (s[hi] - s[lo]) * (idx - lo);
}

const round1 = (n: number | null) => (n === null ? null : Math.round(n * 10) / 10);

/** Epoch ms for midnight at the start of a YYYY-MM-DD date in a time zone. */
function midnight(iso: string, tz: string | undefined) {
  const guess = Date.UTC(Number(iso.slice(0, 4)), Number(iso.slice(5, 7)) - 1, Number(iso.slice(8, 10)));
  // The zone's offset at that instant (wall clock there minus UTC), applied once.
  try {
    const parts = new Intl.DateTimeFormat("en-US", {
      timeZone: tz || "UTC", hourCycle: "h23", year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit",
    }).formatToParts(new Date(guess));
    const g = (k: string) => Number(parts.find((p) => p.type === k)?.value);
    const wall = Date.UTC(g("year"), g("month") - 1, g("day"), g("hour"), g("minute"));
    return guess - (wall - guess);
  } catch {
    return guess;
  }
}

export function reportWeeks(now: number, tz: string | undefined, weeks: number): ReportWeek[] {
  const today = todayInZone(tz, now);
  const out: ReportWeek[] = [];
  for (let i = weeks - 1; i >= 0; i--) {
    const end = addDays(today, -7 * i);
    out.push({ start: addDays(end, -6), end });
  }
  return out;
}

/** When a task's work started, in epoch ms. */
export function startOf(t: ReportTask, tz: string | undefined) {
  if (t.startedAt) return t.startedAt;
  if (t.startDate && /^\d{4}-\d{2}-\d{2}$/.test(t.startDate)) return midnight(t.startDate, tz);
  return t.createdAt;
}

export function computeReport(tasks: ReportTask[], opts: { now: number; tz?: string; weeks: number }): ReportResult {
  const { tz } = opts;
  const weeks = reportWeeks(opts.now, tz, opts.weeks);
  const day = (at: number) => todayInZone(tz, at);
  const live = tasks.filter((t) => !t.deletedAt);
  const cycles: number[][] = weeks.map(() => []);
  const throughput = weeks.map(() => 0);
  for (const t of live) {
    if (!t.done || !t.completedAt) continue;
    const d = day(t.completedAt);
    const w = weeks.findIndex((x) => d >= x.start && d <= x.end);
    if (w < 0) continue;
    throughput[w] += 1;
    cycles[w].push(Math.max(0, (t.completedAt - startOf(t, tz)) / DAY));
  }
  const overdue = weeks.map(({ end }) => {
    let n = 0;
    for (const t of live) {
      if (!t.dueDate || !(t.dueDate < end)) continue;
      if (day(t.createdAt) > end) continue;
      if (t.done && t.completedAt && day(t.completedAt) <= end) continue;
      if (t.archived && t.archivedAt && day(t.archivedAt) <= end) continue;
      if (t.done && !t.completedAt) continue; // done, but we don't know when: leave it out
      n += 1;
    }
    return n;
  });
  return {
    weeks,
    cycle: cycles.map((xs) => ({ median: round1(quantile(xs, 0.5)), p85: round1(quantile(xs, 0.85)), count: xs.length })),
    throughput,
    overdue,
  };
}

/** CSV rows for one chart (header first). */
export function reportCsvRows(r: ReportResult, chart: "cycle" | "throughput" | "overdue"): (string | number | null)[][] {
  if (chart === "cycle") return [["Week start", "Week end", "Tasks completed", "Median days", "85th percentile days"], ...r.weeks.map((w, i) => [w.start, w.end, r.cycle[i].count, r.cycle[i].median, r.cycle[i].p85])];
  if (chart === "throughput") return [["Week start", "Week end", "Tasks completed"], ...r.weeks.map((w, i) => [w.start, w.end, r.throughput[i]])];
  return [["Week start", "Week end", "Open overdue tasks at week end"], ...r.weeks.map((w, i) => [w.start, w.end, r.overdue[i]])];
}

export type ColumnTime = { name: string; avgDays: number; tasks: number };

/**
 * Average days in each list for tasks completed in the period. `lists` names the lists (id → name
 * and rank, its position on its board); lists it doesn't know are left out. Only stays that are
 * known count: listTime, plus the time from listEnteredAt to completion in the final list.
 */
export function timeInColumns(
  tasks: ReportTask[],
  lists: Map<string, { name: string; rank: number }>,
  opts: { now: number; tz?: string; weeks: number },
): ColumnTime[] {
  const weeks = reportWeeks(opts.now, opts.tz, opts.weeks);
  const first = weeks[0].start, last = weeks[weeks.length - 1].end;
  const rows = new Map<string, { name: string; rank: number; ms: number; tasks: number }>();
  for (const t of tasks) {
    if (t.deletedAt || !t.done || !t.completedAt) continue;
    const d = todayInZone(opts.tz, t.completedAt);
    if (d < first || d > last) continue;
    const spent: Record<string, number> = { ...(t.listTime ?? {}) };
    if (t.listId && t.listEnteredAt && t.completedAt > t.listEnteredAt) spent[t.listId] = (spent[t.listId] ?? 0) + (t.completedAt - t.listEnteredAt);
    // Per task, per column name: one task in two "Review" lists still counts once.
    const mine = new Map<string, { name: string; rank: number; ms: number }>();
    for (const [id, ms] of Object.entries(spent)) {
      const l = lists.get(id);
      if (!l || !(ms > 0)) continue;
      const key = l.name.trim().toLowerCase();
      const m = mine.get(key);
      if (m) { m.ms += ms; m.rank = Math.min(m.rank, l.rank); } else mine.set(key, { name: l.name.trim(), rank: l.rank, ms });
    }
    for (const [key, m] of mine) {
      const r = rows.get(key);
      if (r) { r.ms += m.ms; r.tasks += 1; r.rank = Math.min(r.rank, m.rank); } else rows.set(key, { ...m, tasks: 1 });
    }
  }
  return [...rows.values()]
    .sort((a, b) => a.rank - b.rank || a.name.localeCompare(b.name))
    .map((r) => ({ name: r.name, avgDays: Math.round((r.ms / r.tasks / DAY) * 10) / 10, tasks: r.tasks }));
}

/** CSV rows for the time-in-each-column table (header first). */
export function columnCsvRows(cols: ColumnTime[]): (string | number)[][] {
  return [["Column", "Average days", "Tasks"], ...cols.map((c) => [c.name, c.avgDays, c.tasks])];
}
