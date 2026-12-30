/*
 * Task operations shared by keyboard shortcuts, the command palette, and bulk actions.
 * They edit the local store and call `app.touch()` once, so every action — however many tasks it
 * touches — goes to the server as one batch and can be undone in one step (⌘Z / toast Undo).
 */
import { mapLabelsByName, taskBrief } from '@/shared/brief';

export const tasksOf = (app, ids) => ids.map((id) => app.S.tasks[id]).filter(Boolean);

/** Task ids visible in the current view, in screen order (cards, list rows, table rows). */
export function idsInView(app) {
  if (typeof document === 'undefined') return [];
  const out = [];
  const seen = new Set();
  document.querySelectorAll('[data-task-id], tr[data-row-id]').forEach((el) => {
    const id = el.getAttribute('data-task-id') || el.getAttribute('data-row-id');
    if (id && app.S.tasks[id] && !seen.has(id) && el.offsetParent !== null) { seen.add(id); out.push(id); }
  });
  return out;
}

export function openTaskId(app) {
  const r = app.state.route || {};
  return (r.name === 'board' && r.taskId) || (app.state.ui && app.state.ui.openTaskId) || null;
}

function finish(app, label) {
  app.markUndo(label);
  app.touch();
  app.pushToast({
    tone: 'success', title: label,
    actionLabel: 'Undo', onAction: () => app.undoLast(),
  });
}

function stamp(app, t, text) {
  t.updatedAt = Date.now();
  if (text) app.logAct(t, text);
}

export function assignToMe(app, ids) {
  const me = app.S.session.userId;
  const ts = tasksOf(app, ids);
  if (!ts.length) return;
  const allMine = ts.every((t) => (t.assigneeIds || []).includes(me));
  for (const t of ts) {
    if (allMine) t.assigneeIds = (t.assigneeIds || []).filter((x) => x !== me);
    else if (!(t.assigneeIds || []).includes(me)) {
      t.assigneeIds = (t.assigneeIds || []).concat([me]);
      if (!(t.followers || []).includes(me)) t.followers = (t.followers || []).concat([me]);
    }
    stamp(app, t, allMine ? 'unassigned themselves' : 'assigned this to themselves');
  }
  finish(app, allMine ? 'Unassigned you' : 'Assigned to you');
}

export function setAssignees(app, ids, userIds, mode = 'set') {
  const ts = tasksOf(app, ids);
  for (const t of ts) {
    const cur = t.assigneeIds || [];
    const next = mode === 'add' ? Array.from(new Set(cur.concat(userIds))) : mode === 'remove' ? cur.filter((x) => !userIds.includes(x)) : userIds.slice();
    const added = next.filter((x) => !cur.includes(x));
    t.assigneeIds = next;
    t.followers = Array.from(new Set((t.followers || []).concat(added)));
    for (const uid of added) if (uid !== app.S.session.userId) app.notify(uid, 'assigned', t, 'assigned you to');
    stamp(app, t, 'changed the assignees');
  }
  finish(app, 'Assignees updated');
}

export function setDue(app, ids, iso) {
  const ts = tasksOf(app, ids);
  for (const t of ts) {
    t.dueDate = iso || null;
    if (!iso) t.dueTime = null;
    stamp(app, t, iso ? 'set the due date to ' + app.T.fmtLong(iso) : 'removed the due date');
  }
  finish(app, iso ? 'Due ' + app.T.fmtShort(iso) : 'Due date removed');
}

/** Snoozes tasks until a date (YYYY-MM-DD), or wakes them with null (src/shared/snooze). */
export function setSnooze(app, ids, iso) {
  const ts = tasksOf(app, ids);
  if (!ts.length) return;
  for (const t of ts) {
    t.snoozedUntil = iso || null;
    t.snoozedBy = iso ? app.S.session.userId : null; // provisional; the server sets it
    stamp(app, t, iso ? 'snoozed this until ' + app.T.fmtLong(iso) : 'unsnoozed this');
  }
  const what = ts.length > 1 ? ts.length + ' tasks' : 'Task';
  finish(app, iso ? what + ' snoozed until ' + app.T.fmtShort(iso) : what + ' unsnoozed');
}

/* Client approval (src/shared/approval). The server sets the request's id and times; these are provisional. */
export function canAskClient(app, t) {
  const ws = app.S.workspaces[app.S.currentWorkspaceId];
  const role = ws && ws.roles ? ws.roles[app.S.session.userId] : null;
  return !!t && !t.homeHidden && !!role && role !== 'guest';
}
export function askClient(app, id, message) {
  const [t] = tasksOf(app, [id]);
  if (!canAskClient(app, t)) return;
  t.clientApproval = { id: app.T.uid('ap'), state: 'waiting', message: message.trim(), requestedBy: app.S.session.userId, requestedAt: Date.now() };
  stamp(app, t, 'asked for client approval');
  finish(app, 'Waiting for client approval');
}
export function answerApproval(app, id, state) {
  const [t] = tasksOf(app, [id]);
  if (!canAskClient(app, t) || !t.clientApproval || t.clientApproval.state !== 'waiting') return;
  t.clientApproval = { ...t.clientApproval, state, answeredAt: Date.now() };
  stamp(app, t, state === 'approved' ? 'recorded the client’s approval' : 'recorded that the client wants changes');
  finish(app, state === 'approved' ? 'Client approval recorded' : 'Client changes recorded');
}
export function clearApproval(app, id) {
  const [t] = tasksOf(app, [id]);
  if (!canAskClient(app, t) || !t.clientApproval) return;
  const waiting = t.clientApproval.state === 'waiting';
  t.clientApproval = null;
  stamp(app, t, waiting ? 'withdrew the client approval request' : 'cleared the client’s answer');
  finish(app, waiting ? 'Request withdrawn' : 'Client’s answer cleared');
}

export function setPriority(app, ids, priority) {
  for (const t of tasksOf(app, ids)) { t.priority = priority; stamp(app, t, 'set priority to ' + priority); }
  finish(app, 'Priority set to ' + (priority === 'none' ? 'none' : priority));
}

export function toggleLabel(app, ids, labelId, on) {
  for (const t of tasksOf(app, ids)) {
    const cur = t.labelIds || [];
    t.labelIds = on ? Array.from(new Set(cur.concat([labelId]))) : cur.filter((x) => x !== labelId);
    stamp(app, t, null);
  }
  finish(app, on ? 'Label added' : 'Label removed');
}

export function moveToList(app, ids, listId) {
  const to = app.S.lists[listId];
  if (!to) return;
  const board = app.S.boards[to.boardId];
  let order = app.columnCards ? app.columnCards(listId).length : Object.values(app.S.tasks).filter((x) => x.listId === listId && !x.archived).length;
  for (const raw of tasksOf(app, ids)) {
    // On a board a task is placed on, its card there moves (src/shared/placements); its home stays.
    const p = raw.boardId !== to.boardId && app.placementOf ? app.placementOf(raw.id, to.boardId) : null;
    const t = p ? app.placedView(raw, p) : raw;
    if ((raw.boardId !== to.boardId && !p) || t.listId === listId) continue;
    if (p) {
      const from = app.S.lists[p.listId];
      p.listId = listId; p.order = order++; p.listEnteredAt = Date.now();
      if (board.completionListId === listId && !raw.done) { raw.done = true; raw.completedAt = Date.now(); stamp(app, raw, 'completed this task on another board'); }
      else if (from && board.completionListId === from.id && raw.done) { raw.done = false; raw.completedAt = null; stamp(app, raw, 'reopened this task on another board'); }
      continue;
    }
    const from = app.S.lists[t.listId];
    t.listId = listId;
    t.order = order++;
    if (board.completionListId === listId && !t.done) { t.done = true; t.completedAt = Date.now(); }
    else if (from && board.completionListId === from.id && t.done) { t.done = false; t.completedAt = null; }
    stamp(app, t, 'moved this to ' + to.name);
  }
  finish(app, 'Moved to ' + to.name);
}

export function setDone(app, ids, done) {
  const ts = tasksOf(app, ids);
  const target = done === undefined ? !ts.every((t) => t.done) : done;
  for (const t of ts) {
    if (!!t.done === target) continue;
    const board = app.S.boards[t.boardId];
    t.done = target;
    t.completedAt = target ? Date.now() : null;
    if (target && app.settlePlacements) app.settlePlacements(t);
    if (target && board && board.completionListId && app.S.lists[board.completionListId] && t.listId !== board.completionListId) {
      t.listId = board.completionListId;
      t.order = app.endOf(board.completionListId);
    }
    stamp(app, t, target ? 'marked this complete' : 'reopened this task');
  }
  finish(app, target ? (ts.length > 1 ? 'Marked done' : 'Task completed') : 'Reopened');
}

export function archive(app, ids) {
  for (const t of tasksOf(app, ids)) { t.archived = true; stamp(app, t, 'archived this task'); }
  finish(app, ids.length > 1 ? 'Archived' : 'Task archived');
}

/** Deleting moves tasks to Trash (30 days); Undo puts them straight back. */
export function trash(app, ids) {
  const ts = tasksOf(app, ids);
  for (const t of ts) {
    if (t.seriesId && app.S.series[t.seriesId] && t.occurrenceDate) {
      const s = app.S.series[t.seriesId];
      delete s.generated[t.occurrenceDate];
      s.skipped = (s.skipped || []).concat([t.occurrenceDate]);
    }
    delete app.S.tasks[t.id];
  }
  const open = openTaskId(app);
  if (open && ids.includes(open)) { const b = ts[0] && ts[0].boardId; if (b) app.go('/b/' + b); else app.setUI({ openTaskId: null }); }
  finish(app, ts.length > 1 ? ts.length + ' tasks moved to Trash' : 'Moved to Trash');
}

/** Moves tasks to another board's list. Comments, files, history, and the task key stay. */
export function moveToBoard(app, ids, boardId, listId) {
  const to = app.S.boards[boardId];
  const list = app.S.lists[listId];
  if (!to || !list) return;
  const dropped = new Set();
  let order = Object.values(app.S.tasks).filter((x) => x.listId === listId).length;
  for (const t of tasksOf(app, ids)) {
    const from = app.S.boards[t.boardId];
    const { ids: labelIds, dropped: lost } = mapLabelsByName(from, to, t.labelIds || []);
    lost.forEach((n) => dropped.add(n));
    t.boardId = boardId;
    t.listId = listId;
    t.order = order++;
    t.labelIds = labelIds;
    // Moving home onto a board it also showed on: it shows there once, as its own (the server does the same).
    for (const p of Object.values(app.S.placements || {})) if (p.taskId === t.id && p.boardId === boardId) delete app.S.placements[p.id];
    t.parentId = null; // subtasks stay with their parent's board
    if (to.visibility === 'private') t.assigneeIds = (t.assigneeIds || []).filter((u) => to.memberIds.includes(u));
    stamp(app, t, 'moved this from ' + (from ? from.name : 'another board') + ' to ' + to.name);
  }
  finish(app, 'Moved to ' + to.name);
}

/** "Also show on…": the same tasks in a column of another board (Pro, src/shared/placements). */
export function place(app, ids, boardId, listId) {
  const b = app.S.boards[boardId]; const l = app.S.lists[listId];
  if (!b || !l) return;
  let n = 0;
  for (const t of tasksOf(app, ids)) if (app.placeTask(t.id, boardId, listId)) n += 1;
  if (!n) return;
  app.markUndo(n > 1 ? 'Show ' + n + ' tasks on ' + b.name : 'Show on ' + b.name);
  app.touch();
  app.pushToast({
    tone: 'success', title: (n > 1 ? n + ' tasks also show' : 'Also shows') + ' on ' + b.name, description: 'In ' + l.name + '. It’s the same task, so changes show on both boards.',
    actionLabel: 'Undo', onAction: () => app.undoLast(),
  });
}

/** Copies tasks to another board's list as new tasks (new keys); comments and history don't come along. */
export function copyToBoard(app, ids, boardId, listId) {
  const to = app.S.boards[boardId];
  if (!to || !app.S.lists[listId]) return [];
  const dropped = new Set();
  const made = [];
  for (const t of tasksOf(app, ids)) {
    const { ids: labelIds, dropped: lost } = mapLabelsByName(app.S.boards[t.boardId], to, t.labelIds || []);
    lost.forEach((n) => dropped.add(n));
    const nid = app.addTask(boardId, listId, t.title, true, {
      description: t.description || '', priority: t.priority || 'none', labelIds,
      assigneeIds: to.visibility === 'private' ? (t.assigneeIds || []).filter((u) => to.memberIds.includes(u)) : (t.assigneeIds || []).slice(),
      startDate: t.startDate || null, dueDate: t.dueDate || null, dueTime: t.dueTime || null,
      checklists: JSON.parse(JSON.stringify(t.checklists || [])).map((c) => ({ ...c, id: app.T.uid('cl'), items: c.items.map((i) => ({ ...i, id: app.T.uid('ci') })) })),
      attachments: (t.attachments || []).filter((a) => a.storageId).map((a) => ({ ...a })),
      estimate: t.estimate || null,
    });
    app.logAct(app.S.tasks[nid], 'copied this from ' + t.key);
    made.push(nid);
  }
  finish(app, made.length > 1 ? made.length + ' tasks copied to ' + to.name : 'Copied to ' + to.name);
  return made;
}

export function copyForAI(app, id) {
  const S = app.S;
  const store = { tasks: {}, boards: S.boards, lists: S.lists, users: S.users };
  for (const t of Object.values(S.tasks)) store.tasks[t.id] = { ...t, comments: (S.comments && S.comments[t.id]) || t.comments || [] };
  const t = S.tasks[id];
  if (!t) return;
  const md = taskBrief(store, id, { url: location.origin + '/b/' + t.boardId + '/t/' + t.id });
  const done = () => app.pushToast({ tone: 'success', title: 'Brief copied' });
  if (navigator.clipboard) navigator.clipboard.writeText(md).then(done, () => app.pushToast({ tone: 'error', title: "Couldn't copy", description: 'Your browser blocked clipboard access.' }));
}

/** Accepted Keni AI step suggestions: a "Steps" checklist, or subtasks in the same list. */
export function addSteps(app, taskId, texts, asSubtasks) {
  const t = app.S.tasks[taskId];
  if (!t || !texts.length) return;
  if (asSubtasks) {
    for (const text of texts) { const id = app.addTask(t.boardId, t.listId, text, true, { parentId: t.id }); app.logAct(app.S.tasks[id], 'created this from suggested steps'); }
  } else {
    t.checklists = (t.checklists || []).concat([{ id: app.T.uid('cl'), title: 'Steps', items: texts.map((text) => ({ id: app.T.uid('ci'), text, done: false })) }]);
    app.logAct(t, 'added ' + texts.length + ' suggested steps');
  }
  finish(app, texts.length + (asSubtasks ? ' subtasks added' : ' checklist items added'));
}
