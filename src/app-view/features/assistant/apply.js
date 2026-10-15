/*
 * Applies the changes someone accepted in Ask Taskeni to the local store, then calls `touch()`
 * once: the whole batch goes to the server together (where every permission is checked again)
 * and is one Undo entry (⌘Z or the toast's Undo reverts all of it).
 *
 * Each change was resolved by the server (convex/lib/assistant.ts) to ids; anything that no
 * longer fits the store (a task deleted meanwhile, a list moved away) is skipped.
 */

const listCount = (S, listId) => Object.values(S.tasks).filter((x) => x.listId === listId && !x.archived).length;

function follow(t, userId) {
  if (userId && !(t.followers || []).includes(userId)) t.followers = (t.followers || []).concat([userId]);
}

/** Applies one change to the store. Returns false when it no longer fits. */
function applyOne(app, c) {
  const S = app.S;
  const me = S.session.userId;
  if (c.type === 'create') {
    const board = S.boards[c.boardId];
    const list = S.lists[c.listId];
    if (!board || !list || list.boardId !== board.id || !c.title) return false;
    const assignees = c.userId ? [c.userId] : [];
    const id = app.addTask(board.id, list.id, c.title, true, {
      dueDate: c.date || null, assigneeIds: assignees, followers: Array.from(new Set([me].concat(assignees))),
    });
    const t = S.tasks[id];
    if (board.completionListId === list.id) { t.done = true; t.completedAt = Date.now(); }
    app.logAct(t, 'created this with Ask Taskeni');
    if (c.userId && c.userId !== me) app.notify(c.userId, 'assigned', t, 'assigned you to');
    return true;
  }
  const t = S.tasks[c.taskId];
  if (!t) return false;
  const board = S.boards[t.boardId];
  switch (c.type) {
    case 'move': {
      const to = S.lists[c.listId];
      if (!to || to.boardId !== t.boardId || t.listId === to.id) return false;
      const from = t.listId;
      t.order = listCount(S, to.id);
      t.listId = to.id;
      if (board && board.completionListId === to.id && !t.done) { t.done = true; t.completedAt = Date.now(); }
      else if (board && board.completionListId === from && t.done) { t.done = false; t.completedAt = null; }
      app.logAct(t, 'moved this to ' + to.name);
      return true;
    }
    case 'due':
      t.dueDate = c.date || null;
      if (!c.date) t.dueTime = null;
      app.logAct(t, c.date ? 'set the due date to ' + app.T.fmtLong(c.date) : 'removed the due date');
      return true;
    case 'assign':
      if ((t.assigneeIds || []).includes(c.userId)) return false;
      t.assigneeIds = (t.assigneeIds || []).concat([c.userId]);
      follow(t, c.userId);
      if (c.userId !== me) app.notify(c.userId, 'assigned', t, 'assigned you to');
      app.logAct(t, 'changed the assignees');
      return true;
    case 'unassign':
      if (!(t.assigneeIds || []).includes(c.userId)) return false;
      t.assigneeIds = t.assigneeIds.filter((x) => x !== c.userId);
      app.logAct(t, 'changed the assignees');
      return true;
    case 'label':
    case 'unlabel': {
      const label = board && (board.labels || []).find((l) => l.id === c.labelId);
      if (!label) return false;
      const cur = t.labelIds || [];
      t.labelIds = c.type === 'label' ? Array.from(new Set(cur.concat([label.id]))) : cur.filter((x) => x !== label.id);
      app.logAct(t, (c.type === 'label' ? 'added the label ' : 'removed the label ') + label.name);
      return true;
    }
    case 'priority':
      t.priority = c.priority;
      app.logAct(t, 'set priority to ' + c.priority);
      return true;
    case 'complete':
    case 'reopen': {
      const target = c.type === 'complete';
      if (!!t.done === target) return false;
      t.done = target;
      t.completedAt = target ? Date.now() : null;
      if (target && board && board.completionListId && S.lists[board.completionListId] && t.listId !== board.completionListId) {
        t.order = listCount(S, board.completionListId);
        t.listId = board.completionListId;
      }
      app.logAct(t, target ? 'marked this complete' : 'reopened this task');
      return true;
    }
    case 'comment': {
      if (!c.body) return false;
      t.comments = (t.comments || []).concat([{ id: app.T.uid('c'), authorId: me, body: c.body, createdAt: Date.now(), editedAt: null }]);
      follow(t, me);
      for (const id of t.followers || []) if (id !== me) app.notify(id, 'comment', t, 'commented on');
      t.updatedAt = Date.now();
      return true;
    }
    default:
      return false;
  }
}

/** Applies accepted changes as one batch. Returns how many applied and the lines that were skipped. */
export function applyChanges(app, changes) {
  let applied = 0;
  const skipped = [];
  for (const c of changes) {
    if (applyOne(app, c)) applied += 1;
    else skipped.push(c.line);
  }
  if (applied) {
    app.markUndo(applied === 1 ? 'Ask Taskeni change' : applied + ' Ask Taskeni changes');
    app.touch();
    app.pushToast({
      tone: 'success', title: applied === 1 ? '1 change applied' : applied + ' changes applied',
      description: skipped.length ? skipped.length + ' no longer fit and were skipped.' : 'One Undo reverts the whole batch.',
      actionLabel: 'Undo', onAction: () => app.undoLast(),
    });
  }
  return { applied, skipped };
}
