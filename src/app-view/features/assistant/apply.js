/*
 * Applies the changes someone accepted in Keni AI through the app's normal write path, in
 * three steps:
 *
 *   1. Everything Undo can take back (tasks, lists, boards, labels, schedules, comments) is
 *      edited in the local store exactly as the app's own screens edit it, then saved with ONE
 *      touch(): one batch to the server (where every permission is checked again) and ONE Undo
 *      entry (⌘Z, the toast's Undo, or the panel's Undo reverts all of it).
 *   2. Invitations, role changes, and settings go in a second save. Undo doesn't cover them
 *      (an invitation email has already gone out), and the review list says so before Apply.
 *   3. Board rules and share links call their own server functions, after step 1 has saved,
 *      so a rule can use a list created in the same batch.
 *
 * Each change was resolved by the server (convex/lib/assistant.ts) to ids. Things created in
 * the batch carry temporary ids ("new:t1"), mapped here to the real ids as they are created.
 * Anything that no longer fits (a task deleted meanwhile, a list moved away) or needs a change
 * that wasn't applied is skipped, with a reason.
 */
import { api } from '../../../../convex/_generated/api';
import { mapLabelsByName } from '@/shared/brief';
import { labelNameProblem, nextLabelTone } from '@/shared/core';

const SETTINGS = new Set(['invite', 'set_role', 'workspace_settings', 'notification_setting']);
const SERVER = new Set(['automation', 'share_link']);
export const coversUndo = (c) => c.undoable !== false && !SETTINGS.has(c.type) && !SERVER.has(c.type);

const listCount = (S, listId) => Object.values(S.tasks).filter((x) => x.listId === listId && !x.archived).length;
const follow = (t, userId) => { if (userId && !(t.followers || []).includes(userId)) t.followers = (t.followers || []).concat([userId]); };
const fmtMins = (m) => { m = Math.round(m || 0); const h = Math.floor(m / 60), r = m % 60; return (h ? h + 'h' : '') + (h && r ? ' ' : '') + (r ? r + 'm' : '') || '0m'; };

/** Store edits for one change. Returns true when applied, or a reason it was skipped. */
function applyStore(app, c, R, bind) {
  const S = app.S;
  const T = app.T;
  const me = S.session.userId;
  const now = Date.now();
  const gone = 'It no longer exists.';

  /* ───────── boards, lists, labels ───────── */
  if (c.type === 'create_board') {
    const tpl = (T.BOARD_TEMPLATES || []).find((x) => x.id === c.template) || { lists: ['To do', 'In progress', 'Done'], labels: [], tasks: [] };
    // The colour is picked automatically (no repeats in the workspace until all are used).
    const id = app.buildBoard(c.name, tpl, c.description || '', { icon: c.icon || tpl.icon });
    const b = S.boards[id];
    b.visibility = c.visibility === 'private' ? 'private' : 'workspace';
    bind(c.newId, id);
    (c.listIds || []).forEach((tmp, i) => bind(tmp, b.listOrder[i]));
    (c.labelIds || []).forEach((tmp, i) => bind(tmp, b.labels[i] && b.labels[i].id));
    return true;
  }
  if (c.type === 'create' || !c.taskId) {
    if (c.type === 'create') return createTask(app, c, R, bind);
    const b = S.boards[R(c.boardId)];
    if (!b || b.archived) return 'That board no longer exists.';
    return applyBoard(app, b, c, R, bind);
  }

  /* ───────── one task ───────── */
  const t = S.tasks[R(c.taskId)];
  if (!t || t.archived) return 'That task no longer exists.';
  const board = S.boards[t.boardId];
  switch (c.type) {
    case 'move': {
      const toBoard = S.boards[R(c.boardId) || t.boardId];
      const to = S.lists[R(c.listId)];
      if (!toBoard || !to || to.boardId !== toBoard.id || to.archived) return gone;
      if (toBoard.id !== t.boardId) {
        const from = board;
        t.labelIds = mapLabelsByName(from, toBoard, t.labelIds || []).ids;
        t.boardId = toBoard.id;
        t.listId = to.id;
        t.order = listCount(S, to.id);
        t.parentId = null; // subtasks stay with their parent's board
        if (toBoard.visibility === 'private') t.assigneeIds = (t.assigneeIds || []).filter((u) => toBoard.memberIds.includes(u));
        app.logAct(t, 'moved this from ' + (from ? from.name : 'another board') + ' to ' + toBoard.name);
        return true;
      }
      if (t.listId === to.id) return 'It’s already there.';
      const fromList = t.listId;
      t.order = listCount(S, to.id);
      t.listId = to.id;
      if (board && board.completionListId === to.id && !t.done) { t.done = true; t.completedAt = now; }
      else if (board && board.completionListId === fromList && t.done) { t.done = false; t.completedAt = null; }
      app.logAct(t, 'moved this to ' + to.name);
      return true;
    }
    case 'rename':
      t.title = c.title;
      app.logAct(t, 'renamed this to “' + c.title + '”');
      return true;
    case 'describe': {
      const cur = (t.description || '').replace(/\s+$/, '');
      t.description = c.mode === 'append' ? (cur ? cur + '\n\n' + c.description : c.description) : c.description || '';
      app.logAct(t, c.mode === 'append' ? 'added to the description' : 'edited the description');
      return true;
    }
    case 'due':
      t.dueDate = c.date || null;
      t.dueTime = c.date ? c.time || null : null;
      app.logAct(t, c.date ? 'set the due date to ' + T.fmtLong(c.date) : 'removed the due date');
      return true;
    case 'start':
      t.startDate = c.date || null;
      app.logAct(t, c.date ? 'set the start date to ' + T.fmtLong(c.date) : 'removed the start date');
      return true;
    case 'reminder':
      if (c.reminder !== 'none' && !t.dueDate) return 'It needs a due date first.';
      t.reminder = c.reminder;
      t.remindedFor = null;
      app.logAct(t, c.reminder === 'none' ? 'removed the reminder' : 'set a reminder');
      return true;
    case 'snooze':
      t.snoozedUntil = c.date || null;
      app.logAct(t, c.date ? 'snoozed this until ' + T.fmtLong(c.date) : 'unsnoozed this');
      return true;
    case 'repeat': {
      const series = t.seriesId ? S.series[t.seriesId] : null;
      if (c.stop) {
        if (!series) return 'It doesn’t repeat.';
        series.ended = true;
        app.logAct(t, 'ended the recurring schedule');
        return true;
      }
      if (series) {
        series.rule = c.rule;
        series.ended = false;
        app.logAct(t, 'changed the recurring schedule for this and future occurrences');
        return true;
      }
      // What the schedule editor does (controller.saveSeries): a series with this task as its template.
      const id = T.uid('s');
      S.series[id] = {
        id, boardId: t.boardId, listId: t.listId, rule: c.rule,
        template: {
          title: t.title, description: t.description, assigneeIds: (t.assigneeIds || []).slice(),
          labelIds: (t.labelIds || []).slice(), priority: t.priority,
          checklists: (t.checklists || []).map((cl) => ({ title: cl.title, items: cl.items.map((i) => ({ text: i.text })) })),
        },
        paused: false, ended: false, skipped: [], generated: {}, createdAt: now, createdBy: me,
      };
      t.seriesId = id;
      t.occurrenceDate = t.dueDate || c.rule.startDate;
      if (!t.dueDate) t.dueDate = c.rule.startDate;
      S.series[id].generated[t.occurrenceDate] = t.id;
      app.logAct(t, 'made this task recurring');
      return true;
    }
    case 'assign':
      if ((t.assigneeIds || []).includes(c.userId)) return 'They’re already on it.';
      t.assigneeIds = (t.assigneeIds || []).concat([c.userId]);
      follow(t, c.userId);
      if (c.userId !== me) app.notify(c.userId, 'assigned', t, 'assigned you to');
      app.logAct(t, 'changed the assignees');
      return true;
    case 'unassign':
      if (!(t.assigneeIds || []).includes(c.userId)) return 'They aren’t on it any more.';
      t.assigneeIds = t.assigneeIds.filter((x) => x !== c.userId);
      app.logAct(t, 'changed the assignees');
      return true;
    case 'follow':
      follow(t, c.userId);
      t.updatedAt = now;
      return true;
    case 'unfollow':
      t.followers = (t.followers || []).filter((x) => x !== c.userId);
      t.updatedAt = now;
      return true;
    case 'label':
    case 'unlabel': {
      const label = board && (board.labels || []).find((l) => l.id === R(c.labelId));
      if (!label) return 'That label no longer exists.';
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
      if (!!t.done === target) return target ? 'It’s already done.' : 'It’s already open.';
      t.done = target;
      t.completedAt = target ? now : null;
      if (target && board && board.completionListId && S.lists[board.completionListId] && t.listId !== board.completionListId) {
        t.order = listCount(S, board.completionListId);
        t.listId = board.completionListId;
      }
      app.logAct(t, target ? 'marked this complete' : 'reopened this task');
      return true;
    }
    case 'comment':
      if (!c.body) return false;
      t.comments = (t.comments || []).concat([{ id: T.uid('c'), authorId: me, body: c.body, createdAt: now, editedAt: null }]);
      follow(t, me);
      for (const id of t.followers || []) if (id !== me) app.notify(id, 'comment', t, 'commented on');
      t.updatedAt = now;
      return true;
    case 'checklist': {
      const items = (c.items || []).map((text, i) => {
        const id = T.uid('ci');
        bind((c.itemIds || [])[i], id);
        return { id, text, done: false };
      });
      if (c.newChecklist) {
        const id = T.uid('cl');
        bind(c.checklistId, id);
        t.checklists = (t.checklists || []).concat([{ id, title: c.checklistTitle || 'Checklist ' + ((t.checklists || []).length + 1), items }]);
        app.logAct(t, 'added a checklist');
      } else {
        const cl = (t.checklists || []).find((x) => x.id === R(c.checklistId));
        if (!cl) return 'That checklist no longer exists.';
        t.checklists = t.checklists.map((x) => (x === cl ? { ...x, items: x.items.concat(items) } : x));
        app.logAct(t, 'added ' + items.length + (items.length === 1 ? ' checklist item' : ' checklist items'));
      }
      return true;
    }
    case 'check':
    case 'uncheck': {
      const cl = (t.checklists || []).find((x) => x.id === R(c.checklistId));
      const item = cl && cl.items.find((i) => i.id === R(c.itemId));
      if (!item) return 'That checklist item no longer exists.';
      t.checklists = t.checklists.map((x) => (x === cl ? { ...x, items: x.items.map((i) => (i === item ? { ...i, done: !!c.done } : i)) } : x));
      app.logAct(t, (c.done ? 'checked ' : 'unchecked ') + '“' + item.text + '”');
      return true;
    }
    case 'block':
    case 'unblock': {
      const other = S.tasks[R(c.blockerId)];
      if (!other) return 'The other task no longer exists.';
      t.blockedBy = c.type === 'block' ? Array.from(new Set((t.blockedBy || []).concat([other.id]))) : (t.blockedBy || []).filter((id) => id !== other.id);
      app.logAct(t, c.type === 'block' ? 'marked this blocked by ' + (other.key || other.title) : 'removed blocker ' + (other.key || other.title));
      return true;
    }
    case 'estimate':
      t.estimate = c.minutes || null;
      app.logAct(t, c.minutes ? 'estimated ' + fmtMins(c.minutes) : 'cleared the estimate');
      return true;
    case 'log_time':
      t.timeLogs = (t.timeLogs || []).concat([{ id: T.uid('tl'), userId: me, minutes: c.minutes, at: now }]);
      app.logAct(t, 'logged ' + fmtMins(c.minutes));
      return true;
    case 'field': {
      const fd = ((board && board.fields) || []).find((f) => f.id === c.fieldId);
      if (!fd) return 'That field no longer exists.';
      if (fd.type === 'formula') return fd.name + ' is a formula: it works itself out from other fields.';
      t.custom = Object.assign({}, t.custom || {}, { [fd.id]: c.value });
      app.logAct(t, 'set ' + fd.name + (c.value === '' || c.value == null ? ' to empty' : ''));
      return true;
    }
    case 'archive_task':
      t.archived = true;
      app.logAct(t, 'archived this task');
      return true;
    default:
      return false;
  }
}

function createTask(app, c, R, bind) {
  const S = app.S;
  const me = S.session.userId;
  const board = S.boards[R(c.boardId)];
  const list = S.lists[R(c.listId)];
  if (!board || !list || list.boardId !== board.id || list.archived || !c.title) return 'Its board or list no longer exists.';
  const parentId = c.parentId ? R(c.parentId) : null;
  if (c.parentId && !S.tasks[parentId]) return 'The parent task no longer exists.';
  const labelIds = (c.labelIds || []).map(R);
  if (labelIds.some((x) => !x || !(board.labels || []).some((l) => l.id === x))) return 'One of its labels no longer exists.';
  const assignees = Array.from(new Set(c.userIds || (c.userId ? [c.userId] : [])));
  const id = app.addTask(board.id, list.id, c.title, true, {
    dueDate: c.date || null, dueTime: c.date ? c.time || null : null, startDate: c.startDate || null,
    assigneeIds: assignees, labelIds, priority: c.priority || 'none', description: c.description || '',
    parentId, followers: Array.from(new Set([me].concat(assignees))),
  });
  const t = S.tasks[id];
  if (board.completionListId === list.id) { t.done = true; t.completedAt = Date.now(); }
  app.logAct(t, 'created this with Keni AI');
  if (parentId) app.logAct(S.tasks[parentId], 'added subtask "' + c.title + '"');
  for (const u of assignees) if (u !== me) app.notify(u, 'assigned', t, 'assigned you to');
  bind(c.newId, id);
  return true;
}

function applyBoard(app, b, c, R, bind) {
  const S = app.S;
  const T = app.T;
  const list = c.listId ? S.lists[R(c.listId)] : null;
  if (c.listId && (!list || list.boardId !== b.id || list.archived)) return 'That list no longer exists.';
  switch (c.type) {
    case 'rename_board': b.name = c.name; return true;
    case 'describe_board': b.description = c.description || ''; return true;
    case 'board_icon': b.icon = c.icon; return true;
    case 'board_visibility':
      b.visibility = c.visibility === 'private' ? 'private' : 'workspace';
      if (c.addMe && !(b.memberIds || []).includes(S.session.userId)) b.memberIds = (b.memberIds || []).concat([S.session.userId]);
      return true;
    case 'archive_board': b.archived = true; return true;
    case 'create_list': {
      const id = T.uid('l');
      S.lists[id] = { id, boardId: b.id, name: c.name, order: b.listOrder.length, archived: false };
      const order = b.listOrder.slice();
      order.splice(c.position ? Math.max(0, Math.min(order.length, c.position - 1)) : order.length, 0, id);
      b.listOrder = order;
      bind(c.newId, id);
      return true;
    }
    case 'rename_list': list.name = c.name; return true;
    case 'reorder_list': {
      const order = b.listOrder.filter((x) => x !== list.id);
      order.splice(Math.max(0, Math.min(order.length, c.position - 1)), 0, list.id);
      b.listOrder = order;
      return true;
    }
    case 'wip_limit': list.wipLimit = c.limit > 0 ? c.limit : null; return true;
    case 'archive_list': {
      // What the list menu's Archive does: the list and its tasks, restorable together.
      if (b.listOrder.length <= 1) return 'A board needs at least one list.';
      list.archived = true;
      b.listOrder = b.listOrder.filter((x) => x !== list.id);
      Object.values(S.tasks).filter((t) => t.listId === list.id && !t.archived).forEach((t) => { t.archived = true; t.archivedWithList = list.id; });
      return true;
    }
    case 'create_label': {
      const bad = labelNameProblem(c.name, b.labels || []);
      if (bad) return bad + '.';
      const id = T.uid('lb');
      b.labels = (b.labels || []).concat([{ id, name: c.name, tone: c.tone || nextLabelTone(b.labels || []) }]);
      bind(c.newId, id);
      return true;
    }
    case 'rename_label': {
      const l = (b.labels || []).find((x) => x.id === R(c.labelId));
      if (!l) return 'That label no longer exists.';
      const bad = labelNameProblem(c.name, b.labels, l.id);
      if (bad) return bad + '.';
      b.labels = b.labels.map((x) => (x === l ? { ...x, name: c.name } : x));
      return true;
    }
    default:
      return false;
  }
}

/** Invitations, roles, and settings: store edits Undo doesn't cover. */
function applySettings(app, c, R) {
  const S = app.S;
  const ws = S.workspaces[S.currentWorkspaceId];
  if (!ws) return 'The workspace isn’t loaded.';
  switch (c.type) {
    case 'invite': {
      const boardId = c.boardId ? R(c.boardId) : null;
      if (c.boardId && !S.boards[boardId]) return 'That board no longer exists.';
      if ((S.invitations || []).some((i) => i.email === c.email && i.status === 'pending' && (i.boardId || null) === boardId)) return 'They’re already invited.';
      app.addInvite({ wsId: ws.id, email: c.email, role: c.role, boardId });
      return true;
    }
    case 'set_role':
      if (!ws.roles || !(ws.memberIds || []).includes(c.userId)) return 'They’re no longer in the workspace.';
      if (ws.roles[c.userId] === 'owner') return 'The owner’s role can’t change.';
      ws.roles[c.userId] = c.role;
      return true;
    case 'workspace_settings':
      for (const k of ['name', 'timezone', 'defaultVisibility']) if (c.settings && c.settings[k]) ws[k] = c.settings[k];
      return true;
    case 'notification_setting':
      S.prefs.notify = Object.assign({}, S.prefs.notify || {}, { [c.setting]: !!c.on });
      return true;
    default:
      return false;
  }
}

/** Board rules and share links: their own server functions. Returns true, a reason, or { url }. */
async function applyServer(app, c, R) {
  const convex = app.props && app.props.api && app.props.api.convex;
  if (!convex) return { failed: 'Not available here.' };
  const boardId = R(c.boardId);
  if (!boardId || !app.S.boards[boardId]) return 'That board no longer exists.';
  try {
    if (c.type === 'share_link') {
      const res = await convex.mutation(api.share.create, { boardId, expiresInDays: c.expiresInDays == null ? null : c.expiresInDays, showPeople: !!c.showPeople });
      const url = (typeof location !== 'undefined' ? location.origin : '') + '/s/' + res.token;
      return { url };
    }
    if (c.toggleOnly) {
      await convex.mutation(api.automations.setEnabled, { id: c.ruleId, enabled: !!c.enabled });
      return true;
    }
    const ids = (o) => {
      const out = { ...o };
      for (const k of ['listId', 'labelId']) if (out[k]) { out[k] = R(out[k]); if (!out[k]) throw new Error('missing'); }
      return out;
    };
    let trigger;
    let actions;
    try { trigger = ids(c.trigger || {}); actions = (c.actions || []).map(ids); } catch { return 'A list or label it uses wasn’t applied.'; }
    await convex.mutation(api.automations.save, { ...(c.ruleId ? { id: c.ruleId } : {}), boardId, name: c.name, enabled: c.enabled !== false, trigger, actions });
    return true;
  } catch (err) {
    const msg = err && (typeof err.data === 'string' ? err.data : err.data && err.data.message);
    return { failed: msg || 'The server didn’t accept this change.' };
  }
}

/**
 * Applies the chosen changes of one Keni AI answer.
 *   changes: every change in the answer (deps refer to their indexes);
 *   opts.selected: the indexes the person ticked (default: all);
 *   opts.onUndone(indexes): called when the batch's Undo runs (⌘Z, toast, or panel).
 * Returns { applied, skipped (lines), results (per change: { state, note }), undoId, links }.
 */
export async function applyChanges(app, changes, opts = {}) {
  const selected = opts.selected ? new Set(opts.selected) : new Set(changes.map((_, i) => i));
  const results = changes.map((_, i) => (selected.has(i) ? null : { state: 'dismissed', note: null }));
  const map = new Map();
  const bind = (tmp, real) => { if (tmp && real) map.set(tmp, real); };
  const R = (x) => (typeof x === 'string' && x.startsWith('new:') ? map.get(x) : x);
  const links = [];
  const blocked = (c) => {
    const missing = (c.deps || []).find((d) => !results[d] || results[d].state !== 'applied');
    return missing === undefined ? null : 'Needs “' + ((changes[missing] && changes[missing].line) || 'an earlier change') + '”, which wasn’t applied.';
  };
  const run = (i, fn) => {
    const why = blocked(changes[i]);
    if (why) { results[i] = { state: 'skipped', note: why }; return; }
    let r;
    try { r = fn(changes[i]); } catch { r = false; }
    results[i] = r === true ? { state: 'applied', note: null } : { state: 'skipped', note: typeof r === 'string' ? r : 'It no longer fits.' };
  };
  const order = changes.map((_, i) => i).filter((i) => selected.has(i));

  // 1. The undoable batch: one save, one Undo.
  const stepA = order.filter((i) => coversUndo(changes[i]));
  stepA.forEach((i) => run(i, (c) => applyStore(app, c, R, bind)));
  const doneA = stepA.filter((i) => results[i].state === 'applied');
  let undoId = null;
  if (doneA.length) {
    let rejected = null;
    undoId = 'keni:' + Date.now().toString(36) + Math.random().toString(36).slice(2, 6);
    app.markUndo(doneA.length === 1 ? 'Keni AI change' : doneA.length + ' Keni AI changes', {
      id: undoId,
      onUndo: () => { if (opts.onUndone) opts.onUndone(doneA); },
      onRejected: (msg) => { rejected = msg; },
    });
    app.touch();
    if (app.flush) await app.flush();
    if (rejected) {
      doneA.forEach((i) => { results[i] = { state: 'failed', note: rejected }; });
      undoId = null;
    }
  }

  // 2. Invitations, roles, settings: saved, but not part of the Undo.
  const stepB = order.filter((i) => SETTINGS.has(changes[i].type));
  stepB.forEach((i) => run(i, (c) => applySettings(app, c, R)));
  const doneB = stepB.filter((i) => results[i].state === 'applied');
  if (doneB.length) {
    let rejected = null;
    app.markUndo(null, { onRejected: (msg) => { rejected = msg; } });
    app.touch();
    if (app.flush) await app.flush();
    if (rejected) doneB.forEach((i) => { results[i] = { state: 'failed', note: rejected }; });
  }

  // 3. Rules and share links, once the batch above is on the server.
  for (const i of order.filter((x) => SERVER.has(changes[x].type))) {
    const why = blocked(changes[i]);
    if (why) { results[i] = { state: 'skipped', note: why }; continue; }
    const r = await applyServer(app, changes[i], R);
    if (r === true) results[i] = { state: 'applied', note: null };
    else if (r && r.url) { results[i] = { state: 'applied', note: 'Link created. Copy it now: it’s shown only once.' }; links.push({ index: i, url: r.url }); }
    else if (r && r.failed) results[i] = { state: 'failed', note: r.failed };
    else results[i] = { state: 'skipped', note: typeof r === 'string' ? r : 'It no longer fits.' };
  }

  const applied = results.filter((r) => r && r.state === 'applied').length;
  const skipped = changes.filter((_, i) => results[i] && (results[i].state === 'skipped' || results[i].state === 'failed')).map((c) => c.line);
  if (applied) {
    const extra = applied - (undoId ? doneA.length : 0);
    app.pushToast({
      tone: 'success', title: applied === 1 ? '1 change applied' : applied + ' changes applied',
      description: [
        skipped.length ? skipped.length + ' couldn’t be applied.' : '',
        undoId ? (extra ? 'Undo reverts the ' + doneA.length + ' that it covers.' : 'One Undo reverts the whole batch.') : 'Undo doesn’t cover these.',
      ].filter(Boolean).join(' '),
      ...(undoId ? { actionLabel: 'Undo', onAction: () => { if (!app.isLatestUndo || app.isLatestUndo(undoId)) app.undoLast(); } } : {}),
    });
  }
  return { applied, skipped, results, undoId, links };
}
