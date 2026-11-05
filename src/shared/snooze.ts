/*
 * Snooze a task: it leaves the board, list, table, calendar, timeline and My tasks views until a
 * date, then comes back with an Inbox note. `snoozedUntil` is a YYYY-MM-DD date written by the
 * app; the service layer validates it, records who snoozed it (`snoozedBy`), and schedules the
 * wake-up (convex/jobs.ts wakeSnoozed), which clears it. A task is hidden while snoozedUntil is
 * after today.
 */
import { addDays, addMonthsClamped, fromISO } from "./core";
import { parseQuickAdd } from "./quickAdd";

/** How far ahead a snooze can go. */
export const MAX_SNOOZE_DAYS = 2 * 366;

export function isISODate(x: unknown): x is string {
  if (typeof x !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(x)) return false;
  const d = new Date(x + "T00:00:00Z");
  return !Number.isNaN(d.getTime()) && d.toISOString().slice(0, 10) === x;
}

/** True while the task should stay out of the views. */
export function isSnoozed(t: { snoozedUntil?: string | null }, today: string): boolean {
  return !!t.snoozedUntil && t.snoozedUntil > today;
}

/** The next Monday after today (a week out when today is Monday). */
export function nextMonday(today: string): string {
  const dow = fromISO(today).getDay();
  return addDays(today, ((8 - dow) % 7) || 7);
}

/** The quick picks: Tomorrow, Next Monday, Next month (same day, clipped to the month's end). */
export function snoozePicks(today: string): { label: string; date: string }[] {
  return [
    { label: "Tomorrow", date: addDays(today, 1) },
    { label: "Next Monday", date: nextMonday(today) },
    { label: "Next month", date: addMonthsClamped(today, 1) },
  ];
}

/**
 * A typed date ("friday", "in 2 weeks", "Dec 3", "2026-12-03"), read the way quick add reads
 * due dates. Null when it isn't a date after today.
 */
export function parseSnoozeDate(text: string, today: string): string | null {
  const s = text.trim();
  if (!s) return null;
  if (isISODate(s)) return s > today ? s : null;
  const r = parseQuickAdd(s, { today, members: [], labels: [] });
  return r.dueDate && r.dueDate > today ? r.dueDate : null;
}

/**
 * The service layer's check on a client-written value: null clears it; otherwise a real date
 * no more than two years out. A date in the past is allowed (the wake-up then runs at once).
 */
export function snoozeProblem(x: unknown, today: string): string | null {
  if (x === null || x === undefined || x === "") return null;
  if (!isISODate(x)) return "Pick a date to snooze until.";
  if (x > addDays(today, MAX_SNOOZE_DAYS)) return "Snooze up to two years ahead.";
  return null;
}
