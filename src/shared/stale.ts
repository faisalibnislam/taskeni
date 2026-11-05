/*
 * Stale-work signals: how long a task has sat in its column, and whether it has gone untouched.
 * Pure functions shared by the service layer (convex/lib/service.ts, which owns `listEnteredAt`
 * and `listTime`), the hourly idle-in-column automation sweep, Reports, and the board's cards.
 *
 *  - listEnteredAt: when the task entered its current list (set on create and on every move).
 *    Tasks written before it existed fall back to updatedAt, then createdAt.
 *  - listTime: total milliseconds spent in each list the task has left, keyed by list id. The
 *    current stay isn't in it until the task moves on.
 *  - A list's staleDays ("Flag tasks idle for more than N days") turns on the signals for that
 *    column: a "9d in Review" chip once a task has sat there longer than N days, and gently
 *    reduced contrast for cards nobody has touched (updatedAt) for max(N, 7) days. Never on
 *    done tasks.
 */

export const DAY = 86400e3;
/** Cards start to fade after at least this many untouched days, whatever the list's threshold. */
export const FADE_MIN_DAYS = 7;
/** listTime keeps at most this many lists (a task rarely visits more). */
const MAX_LISTS = 100;
export const MAX_STALE_DAYS = 365;

export type StaleTask = {
  listId?: string | null;
  listEnteredAt?: number | null;
  listTime?: Record<string, number> | null;
  updatedAt?: number | null;
  createdAt?: number | null;
  done?: boolean;
};

/** When the task entered its current list, best known. */
export function enteredListAt(t: StaleTask): number {
  return t.listEnteredAt || t.updatedAt || t.createdAt || 0;
}

/** Whole days the task has been in its current list. */
export function daysInList(t: StaleTask, now: number): number {
  const at = enteredListAt(t);
  return at ? Math.max(0, Math.floor((now - at) / DAY)) : 0;
}

/**
 * The server-owned fields for a task leaving its list at `now`: the stay just ended is added to
 * listTime (only when its start is known, so legacy rows don't record a guess), and the new stay
 * starts now.
 */
export function leaveList(t: StaleTask, now: number): { listEnteredAt: number; listTime: Record<string, number> } {
  const listTime: Record<string, number> = { ...(t.listTime ?? {}) };
  const from = t.listId;
  if (from && t.listEnteredAt && now > t.listEnteredAt && (from in listTime || Object.keys(listTime).length < MAX_LISTS)) {
    listTime[from] = (listTime[from] ?? 0) + (now - t.listEnteredAt);
  }
  return { listEnteredAt: now, listTime };
}

/** A list's threshold, cleaned: whole days 1–365, or null for off. */
export function cleanStaleDays(x: unknown): number | null {
  if (x === null || x === undefined || x === "") return null;
  const n = Math.round(Number(x));
  if (!Number.isFinite(n) || n < 1) return null;
  return Math.min(MAX_STALE_DAYS, n);
}

/** True when the task has sat in a list with a threshold for longer than it. */
export function isIdle(t: StaleTask, staleDays: number | null | undefined, now: number): boolean {
  if (!staleDays || t.done) return false;
  return now - enteredListAt(t) > staleDays * DAY;
}

/** True when the card should fade: nobody has touched it for max(staleDays, 7) days. */
export function isUntouched(t: StaleTask, staleDays: number | null | undefined, now: number): boolean {
  if (!staleDays || t.done) return false;
  const last = t.updatedAt || t.createdAt || 0;
  return !!last && now - last > Math.max(staleDays, FADE_MIN_DAYS) * DAY;
}

/** The card chip ("9d in Review"), or null when the task isn't over its list's threshold. */
export function staleChip(t: StaleTask, list: { name: string; staleDays?: number | null } | null | undefined, now: number): string | null {
  if (!list || !isIdle(t, list.staleDays, now)) return null;
  return daysInList(t, now) + "d in " + list.name;
}
