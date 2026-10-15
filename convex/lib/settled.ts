/*
 * Hot and cold tasks, as an index key. A task's `settledAt` is when it stopped being live work:
 * the completion time for done tasks, the last update for archived ones, and OPEN otherwise.
 * "Cold before cutoff" (see convex/app.ts) is then `settledAt < cutoff`, so the always-on
 * workspace subscription reads only the hot range of the `by_ws_and_settledAt` index instead of
 * every task the workspace ever had. Every write that changes done, completedAt, archived, or
 * updatedAt must store the new value.
 */
export const OPEN = Number.MAX_SAFE_INTEGER;

export function settledAtOf(t: { done?: boolean; completedAt?: number | null; archived?: boolean; updatedAt: number }) {
  let s = OPEN;
  if (t.done) s = Math.min(s, t.completedAt ?? t.updatedAt);
  if (t.archived) s = Math.min(s, t.updatedAt);
  return s;
}
