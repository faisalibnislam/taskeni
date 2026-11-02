/*
 * Subtasks, the Asana way. A subtask is a task whose `parentId` is another task's id; it lives
 * inside that task: it never shows as its own card or row on a board (board, list, table,
 * calendar, timeline) or in their counts, and where a top-level task shows its key (TSK-12) a
 * subtask shows its parent instead ("in Launch plan"). It's still a full task with its own page,
 * assignees, due date and comments, and it still has a key for links, search and the APIs.
 *
 * A subtask whose parent is gone (deleted for good, or not synced) counts as a top-level task
 * again, so it can't go missing.
 */

/** The task's parent, or null for a top-level task. */
export function parentOf(S, t) {
  return (t && t.parentId && S.tasks[t.parentId]) || null;
}

export const isSubtask = (S, t) => !!parentOf(S, t);

/** "in Launch plan" for a subtask, '' for a top-level task. */
export function parentLabel(S, t) {
  const p = parentOf(S, t);
  return p ? 'in ' + (p.title || 'Untitled task') : '';
}

/** What a meta line shows to name the task: its key, or its parent for a subtask. */
export function keyOrParent(S, t) {
  return isSubtask(S, t) ? parentLabel(S, t) : (t && t.key) || '';
}

/** Done share of a task's subtasks: { done, total, label: '3 of 6 done' } (label '' when none). */
export function subProgress(subs) {
  const total = subs.length;
  const done = subs.filter((x) => x.done).length;
  return { done, total, label: total ? done + ' of ' + total + ' done' : '' };
}
