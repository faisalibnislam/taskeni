/*
 * Friday review and workload: pure bucketing over the store, so every number can link to the
 * exact tasks behind it.
 */
import { addDays, fromISO } from "./core";

type Task = {
  id: string; key: string; title: string; boardId: string; listId: string; assigneeIds?: string[];
  dueDate?: string | null; done?: boolean; completedAt?: number | null; archived?: boolean; createdAt?: number;
  estimate?: number | null; activity?: { userId: string; text: string; at: number }[];
};

/** Monday of the ISO week containing `iso`. */
export function weekStart(iso: string): string {
  const d = fromISO(iso);
  const dow = d.getDay(); // 0 Sun .. 6 Sat
  return addDays(iso, dow === 0 ? -6 : 1 - dow);
}

const at = (iso: string) => fromISO(iso).getTime();

export type WeeklyReview = {
  from: string; to: string; nextTo: string;
  done: Task[]; slipped: Task[]; started: Task[]; created: Task[]; next: Task[];
  byBoard: { boardId: string; done: Task[]; slipped: Task[]; next: Task[] }[];
  byPerson: { userId: string; done: Task[]; slipped: Task[]; next: Task[] }[];
};

/**
 * This week (Monday → today): completed, slipped (due this week, still open, date passed),
 * started (moved out of the first list this week), created; and next week's due work.
 */
export function weeklyReview(tasks: Task[], opts: { today: string; firstListIds?: Set<string> }): WeeklyReview {
  const from = weekStart(opts.today);
  const to = opts.today;
  const nextFrom = addDays(from, 7);
  const nextTo = addDays(from, 13);
  const startMs = at(from);
  const live = tasks.filter((t) => !t.archived);
  const done = live.filter((t) => t.done && (t.completedAt ?? 0) >= startMs);
  const slipped = live.filter((t) => !t.done && t.dueDate && t.dueDate >= from && t.dueDate < to);
  const started = live.filter((t) => (t.activity ?? []).some((a) => a.at >= startMs && /^moved this (from|to)/.test(a.text)) && !(opts.firstListIds?.has(t.listId)));
  const created = live.filter((t) => (t.createdAt ?? 0) >= startMs);
  const next = live.filter((t) => !t.done && t.dueDate && t.dueDate >= nextFrom && t.dueDate <= nextTo);
  const group = <K extends "boardId" | "userId">(key: K) => {
    const out = new Map<string, { done: Task[]; slipped: Task[]; next: Task[] }>();
    const add = (k: string, bucket: "done" | "slipped" | "next", t: Task) => {
      if (!out.has(k)) out.set(k, { done: [], slipped: [], next: [] });
      out.get(k)![bucket].push(t);
    };
    for (const [bucket, list] of [["done", done], ["slipped", slipped], ["next", next]] as const) {
      for (const t of list) {
        if (key === "boardId") add(t.boardId, bucket, t);
        else for (const u of t.assigneeIds?.length ? t.assigneeIds : ["unassigned"]) add(u, bucket, t);
      }
    }
    return [...out.entries()].map(([k, v]) => ({ [key]: k, ...v })) as never;
  };
  return { from, to, nextTo, done, slipped, started, created, next, byBoard: group("boardId"), byPerson: group("userId") };
}

export type WorkloadCell = { tasks: Task[]; minutes: number };
export type WorkloadRow = { userId: string; overdue: WorkloadCell; weeks: WorkloadCell[]; later: WorkloadCell; noDate: WorkloadCell; open: number };

/** Open tasks per person per week (from this week), plus overdue, later, and no due date. */
export function workload(tasks: Task[], userIds: string[], opts: { today: string; weeks?: number }): { weeks: string[]; rows: WorkloadRow[] } {
  const n = opts.weeks ?? 6;
  const first = weekStart(opts.today);
  const weeks = Array.from({ length: n }, (_, i) => addDays(first, i * 7));
  const end = addDays(first, n * 7);
  const cell = (): WorkloadCell => ({ tasks: [], minutes: 0 });
  const rows = userIds.map((userId) => ({ userId, overdue: cell(), weeks: weeks.map(cell), later: cell(), noDate: cell(), open: 0 }));
  const byUser = new Map(rows.map((r) => [r.userId, r]));
  for (const t of tasks) {
    if (t.done || t.archived) continue;
    for (const u of t.assigneeIds ?? []) {
      const r = byUser.get(u);
      if (!r) continue;
      r.open += 1;
      let c: WorkloadCell;
      if (!t.dueDate) c = r.noDate;
      else if (t.dueDate < opts.today) c = r.overdue;
      else if (t.dueDate >= end) c = r.later;
      else c = r.weeks[Math.floor((at(t.dueDate) - at(first)) / (7 * 86400e3) + 1e-6)] ?? r.later;
      c.tasks.push(t);
      c.minutes += typeof t.estimate === "number" ? t.estimate : 0;
    }
  }
  return { weeks, rows };
}
