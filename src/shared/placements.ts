/*
 * One task on several boards ("Also show on…", Pro).
 *
 * A task keeps its home board and column (tasks.boardId / listId). A placement shows the SAME task
 * (one title, one set of comments, one done state) in a column of another board in the workspace.
 * Placements are their own rows: { id, taskId, boardId, listId, order }. Moving the card on that
 * board moves the placement, never the task's home column.
 *
 * Rules (checked here, used by the server's write path and by the app before it offers a board):
 *  - never on the task's home board, at most one per board, at most MAX_PLACEMENTS per task;
 *  - same workspace, a board and column that aren't archived, and not for subtasks (they live in
 *    their parent).
 *
 * Shared by convex/lib/service.ts and the app (src/app-view).
 */

export const MAX_PLACEMENTS = 10;

/** Name shown for the home board to someone who can see a placed task but not its home board. */
export const PRIVATE_HOME = "From a private board";

export type PlacementRow = { id?: string; taskId: string; boardId: string; listId: string; order?: number };
type TaskLike = { id?: string; cid?: string; boardId: string; wsId?: string; parentId?: string | null; deletedAt?: number | null };
type BoardLike = { id?: string; cid?: string; wsId: string; archived?: boolean; listOrder?: string[] };
type ListLike = { id?: string; cid?: string; boardId: string; archived?: boolean };

const idOf = (x: { id?: string; cid?: string }) => x.cid ?? x.id ?? "";

/**
 * Why this task can't be placed on that board's column, or null when it can. `existing` is every
 * placement the task has now (any board).
 */
export function placementProblem(task: TaskLike | null | undefined, board: BoardLike | null | undefined, list: ListLike | null | undefined, existing: PlacementRow[]): string | null {
  if (!task || task.deletedAt) return "That task no longer exists.";
  if (!board) return "That board no longer exists.";
  if (task.wsId && task.wsId !== board.wsId) return "A task can only show on boards in its own workspace.";
  if (task.parentId) return "Subtasks show inside their parent task, so they can't go on another board.";
  const boardId = idOf(board);
  if (task.boardId === boardId) return "This is the task's home board already.";
  if (board.archived) return "That board is archived.";
  if (!list || list.boardId !== boardId) return "Pick a column on that board.";
  if (list.archived) return "That column is archived.";
  const taskId = idOf(task);
  const mine = existing.filter((p) => p.taskId === taskId);
  if (mine.some((p) => p.boardId === boardId)) return "The task already shows on that board.";
  if (mine.length >= MAX_PLACEMENTS) return `A task can show on up to ${MAX_PLACEMENTS} other boards.`;
  return null;
}

/** The placements of one task, in a stable order (oldest first when createdAt is known). */
export function placementsOfTask<P extends PlacementRow & { createdAt?: number }>(rows: Iterable<P>, taskId: string): P[] {
  const out: P[] = [];
  for (const p of rows) if (p && p.taskId === taskId) out.push(p);
  return out.sort((a, b) => (a.createdAt ?? 0) - (b.createdAt ?? 0));
}

/** The placement of a task on one board, if any. */
export function placementOn<P extends PlacementRow>(rows: Iterable<P>, taskId: string, boardId: string): P | null {
  for (const p of rows) if (p && p.taskId === taskId && p.boardId === boardId) return p;
  return null;
}

/**
 * The chip a card shows on a board that isn't the task's home: the home board's name, or a
 * neutral line when the viewer can't see the home board (its name is never sent to them).
 */
export function homeChip(homeName: string | null | undefined): { icon: string; text: string; title: string } {
  if (!homeName) return { icon: "lock", text: PRIVATE_HOME, title: "This task lives on a board you can't see. Its title, details, comments and done state are shared with this board." };
  return { icon: "columns-3", text: homeName, title: "This task lives on " + homeName + " and also shows here. It's the same task, so changes show on both boards." };
}
