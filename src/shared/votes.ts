/*
 * Votes on tasks (boards with Votes on). Pure helpers shared by the read side (convex/app.ts), the
 * public request page (convex/forms.ts), Keni AI's context and the app.
 *
 * In the app a board's votes are one entry per task: `{ ids, pub }`, the people in the workspace who
 * voted (user ids) and how many visitors voted on the request page. Visitors are never named.
 */

export type VoteRow = { taskId: string; voterKind: "member" | "public"; voterId: string };
export type TaskVotes = { id: string; ids: string[]; pub: number };

/** Groups vote rows into one entry per task. */
export function votesByTask(rows: VoteRow[]): Record<string, TaskVotes> {
  const out: Record<string, TaskVotes> = {};
  for (const r of rows) {
    const e = out[r.taskId] ?? (out[r.taskId] = { id: r.taskId, ids: [], pub: 0 });
    if (r.voterKind === "public") e.pub++;
    else if (!e.ids.includes(r.voterId)) e.ids.push(r.voterId);
  }
  return out;
}

/** Everyone's votes on a task: people plus visitors. */
export const voteCount = (e: Pick<TaskVotes, "ids" | "pub"> | null | undefined) => (e ? (e.ids ? e.ids.length : 0) + (e.pub || 0) : 0);

/** Sorts most votes first; ties keep their order (Array.sort is stable). */
export function sortByVotes<T extends { id: string }>(arr: T[], votes: Record<string, TaskVotes | undefined>): T[] {
  return arr.slice().sort((a, b) => voteCount(votes[b.id]) - voteCount(votes[a.id]));
}

/** Who voted, for the task panel: "Ana, Ben and 2 visitors". */
export function voterLine(names: string[], pub: number): string {
  const parts = names.slice();
  if (pub) parts.push(pub === 1 ? "1 visitor" : `${pub} visitors`);
  if (!parts.length) return "No votes yet";
  if (parts.length === 1) return parts[0];
  return parts.slice(0, -1).join(", ") + " and " + parts[parts.length - 1];
}

/** A visitor's email, as it's compared and hashed. */
export const voteEmail = (s: string) => s.trim().toLowerCase();
export const isVoteEmail = (s: string) => s.length <= 320 && /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(s);
