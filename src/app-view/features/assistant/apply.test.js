import { describe, expect, test, vi } from 'vitest';
import * as Store from '../../store';
import { applyOps, clone, diffState } from '../../sync';
import { applyChanges } from './apply';

/* A stand-in for the controller with the same store shape and the methods apply.js uses. Its
   touch() records one save (and, like flush(), keeps the inverse as one Undo entry when it
   covers tasks, lists, boards, schedules, or comments); undoLast() replays it. */
function fakeApp({ reject = null } = {}) {
  const S = {
    session: { userId: 'u_me' }, currentWorkspaceId: 'ws', users: { u_me: { id: 'u_me', name: 'Dana Reyes' }, u_priya: { id: 'u_priya', name: 'Priya Shah' } }, prefs: { notify: {} }, notifications: [], invitations: [], series: {},
    workspaces: { ws: { id: 'ws', name: 'Team', timezone: 'UTC', defaultVisibility: 'workspace', memberIds: ['u_me', 'u_priya'], roles: { u_me: 'owner', u_priya: 'member' } } },
    boards: { b: { id: 'b', wsId: 'ws', name: 'Sprint', labels: [{ id: 'lb', name: 'Launch', tone: 'blue' }], listOrder: ['l_todo', 'l_done'], completionListId: 'l_done', memberIds: [], visibility: 'workspace', fields: [{ id: 'cf', name: 'Points', type: 'number', options: [] }] } },
    lists: { l_todo: { id: 'l_todo', boardId: 'b', name: 'To do' }, l_done: { id: 'l_done', boardId: 'b', name: 'Done' } },
    tasks: {
      t1: { id: 't1', key: 'TSK-1', boardId: 'b', listId: 'l_todo', order: 0, title: 'Write brief', description: 'Old text', assigneeIds: [], labelIds: [], followers: [], dueDate: null, done: false, completedAt: null, priority: 'none', comments: [], activity: [], checklists: [{ id: 'cl1', title: 'Steps', items: [{ id: 'ci1', text: 'Outline', done: false }] }] },
      t2: { id: 't2', key: 'TSK-2', boardId: 'b', listId: 'l_todo', order: 1, title: 'Review', assigneeIds: [], labelIds: [], followers: [], dueDate: null, done: false, completedAt: null, priority: 'none', comments: [], activity: [], checklists: [] },
    },
  };
  const calls = [];
  const app = {
    S, T: Store, saves: [], undo: [], calls,
    shadow: clone(S),
    props: { api: { convex: { mutation: vi.fn(async (ref, args) => { calls.push(args); return args.expiresInDays !== undefined ? { id: 'sl', token: 'abc123' } : { id: 'au_1' }; }) } } },
    logAct(t, text) { t.activity = (t.activity || []).concat([{ id: Store.uid('a'), userId: 'u_me', text, at: 1 }]); },
    notify: vi.fn(),
    addTask(boardId, listId, title, quiet, extra) {
      const id = Store.uid('t');
      S.tasks[id] = { id, key: '', boardId, listId, order: 0, title, assigneeIds: [], labelIds: [], followers: ['u_me'], dueDate: null, done: false, completedAt: null, priority: 'none', comments: [], activity: [], checklists: [], ...extra };
      return id;
    },
    buildBoard(name, tpl, description, look) {
      const id = Store.uid('b');
      const listIds = tpl.lists.map((n, i) => { const lid = Store.uid('l'); S.lists[lid] = { id: lid, boardId: id, name: n, order: i, archived: false }; return lid; });
      S.boards[id] = { id, wsId: 'ws', name, description, visibility: 'workspace', memberIds: ['u_me'], labels: (tpl.labels || []).map((l) => ({ id: Store.uid('lb'), name: l[0], tone: l[1] })), listOrder: listIds, completionListId: listIds[listIds.length - 1], archived: false, icon: (look && look.icon) || 'columns-3', color: (look && look.color) || 'sky' };
      (tpl.tasks || []).forEach(([li, title]) => app.addTask(id, listIds[li], title, true));
      return id;
    },
    addInvite(o) { S.invitations.push({ id: Store.uid('inv'), status: 'pending', ...o }); },
    markUndo(label, hook) { app.label = label; app.hook = hook || null; },
    touch() {
      // What flush() does: one batch of ops, and its inverse kept as one Undo entry.
      const ops = diffState(app.shadow, S);
      const inverse = diffState(S, app.shadow).filter((o) => ['tasks', 'lists', 'boards', 'series', 'comments'].includes(o.c));
      const hook = app.hook; app.hook = null;
      if (reject && ops.some(reject)) { applyOps(S, inverse); app.saves.push([]); if (hook && hook.onRejected) hook.onRejected('Only the workspace owner or an admin can manage invitations.'); return; }
      app.saves.push(ops);
      if (inverse.length) app.undo.push({ label: app.label, inverse, hook });
      app.shadow = clone(S);
    },
    isLatestUndo(id) { const top = app.undo[app.undo.length - 1]; return !!(top && top.hook && top.hook.id === id); },
    undoLast() { const e = app.undo.pop(); applyOps(S, e.inverse); app.shadow = clone(S); if (e.hook && e.hook.onUndo) e.hook.onUndo(); },
    pushToast: vi.fn(),
  };
  return app;
}

const ch = (type, extra) => ({ type, undoable: true, deps: [], newId: null, line: type, ...extra });

describe('Keni AI: applying accepted changes', () => {
  const changes = [
    { type: 'move', taskId: 't1', listId: 'l_done', line: 'Move TSK-1 to Done' },
    { type: 'assign', taskId: 't1', userId: 'u_priya', line: 'Assign Priya' },
    { type: 'label', taskId: 't1', labelId: 'lb', line: 'Label' },
    { type: 'due', taskId: 't1', date: '2026-10-20', line: 'Due' },
    { type: 'comment', taskId: 't1', body: 'Shipped', line: 'Comment' },
    { type: 'create', boardId: 'b', listId: 'l_todo', title: 'Follow-up', date: null, userId: null, line: 'Create' },
    { type: 'move', taskId: 't_gone', listId: 'l_done', line: 'Move a task that was deleted' },
  ];

  test('one save, one Undo entry; Undo reverts the whole batch', async () => {
    const app = fakeApp();
    const r = await applyChanges(app, changes);
    expect(r).toMatchObject({ applied: 6, skipped: ['Move a task that was deleted'] });
    expect(r.results[6]).toEqual({ state: 'skipped', note: 'That task no longer exists.' });
    expect(app.saves).toHaveLength(1);
    expect(app.undo).toHaveLength(1);
    const t = app.S.tasks.t1;
    expect(t).toMatchObject({ listId: 'l_done', done: true, assigneeIds: ['u_priya'], labelIds: ['lb'], dueDate: '2026-10-20' });
    expect(t.comments.map((c) => c.body)).toEqual(['Shipped']);
    expect(Object.values(app.S.tasks).map((x) => x.title).sort()).toEqual(['Follow-up', 'Review', 'Write brief']);
    // Everything went to the server in that one batch.
    expect(app.saves[0].filter((o) => o.c === 'tasks')).toHaveLength(2);
    expect(app.saves[0].filter((o) => o.c === 'comments')).toHaveLength(1);

    app.undoLast();
    expect(app.S.tasks.t1).toMatchObject({ listId: 'l_todo', done: false, assigneeIds: [], labelIds: [], dueDate: null, comments: [] });
    expect(Object.values(app.S.tasks).map((x) => x.title).sort()).toEqual(['Review', 'Write brief']);
  });

  test('nothing applies → nothing is saved', async () => {
    const app = fakeApp();
    expect((await applyChanges(app, [changes[6]])).applied).toBe(0);
    expect(app.saves).toHaveLength(0);
  });

  test('a batch builds on itself: new board → list → label → task in it → rule and share link on it', async () => {
    const app = fakeApp();
    const batch = [
      ch('create_board', { newId: 'new:b1', name: 'Launch', template: 'blank', icon: 'rocket', visibility: 'workspace', description: '', listIds: ['new:l2', 'new:l3', 'new:l4'], labelIds: ['new:lb5', 'new:lb6'] }),
      ch('create_list', { boardId: 'new:b1', newId: 'new:l7', name: 'Ideas', position: 1, deps: [0] }),
      ch('create_label', { boardId: 'new:b1', newId: 'new:lb8', name: 'Press', tone: null, deps: [0] }),
      ch('create', { newId: 'new:t9', boardId: 'new:b1', listId: 'new:l7', title: 'Draft the post', userIds: ['u_priya'], labelIds: ['new:lb8'], priority: 'high', description: 'Two paragraphs', date: '2026-10-30', time: '14:00', deps: [0, 1, 2] }),
      ch('create', { newId: 'new:t10', boardId: 'new:b1', listId: 'new:l7', title: 'Proofread', parentId: 'new:t9', deps: [0, 1, 3] }),
      ch('automation', { undoable: false, boardId: 'new:b1', name: 'Ideas → Priya', enabled: true, trigger: { type: 'moved_to_list', listId: 'new:l7' }, actions: [{ type: 'assign', userId: 'u_priya' }], deps: [0, 1] }),
      ch('share_link', { undoable: false, boardId: 'new:b1', expiresInDays: 30, showPeople: false, deps: [0] }),
    ];
    const r = await applyChanges(app, batch);
    expect(r.results.map((x) => x.state)).toEqual(['applied', 'applied', 'applied', 'applied', 'applied', 'applied', 'applied']);
    const b = Object.values(app.S.boards).find((x) => x.name === 'Launch');
    expect(b).toMatchObject({ icon: 'rocket', visibility: 'workspace' });
    expect(b.listOrder.map((id) => app.S.lists[id].name)).toEqual(['Ideas', 'To do', 'In progress', 'Done']);
    const ideas = b.listOrder[0];
    const press = b.labels.find((l) => l.name === 'Press');
    const post = Object.values(app.S.tasks).find((x) => x.title === 'Draft the post');
    expect(post).toMatchObject({ boardId: b.id, listId: ideas, assigneeIds: ['u_priya'], labelIds: [press.id], priority: 'high', description: 'Two paragraphs', dueDate: '2026-10-30', dueTime: '14:00' });
    expect(Object.values(app.S.tasks).find((x) => x.title === 'Proofread').parentId).toBe(post.id);
    // The rule and the link were made after the batch was saved, with the real ids.
    expect(app.calls[0]).toMatchObject({ boardId: b.id, trigger: { type: 'moved_to_list', listId: ideas }, actions: [{ type: 'assign', userId: 'u_priya' }] });
    expect(app.calls[1]).toMatchObject({ boardId: b.id, expiresInDays: 30, showPeople: false });
    expect(r.links).toEqual([{ index: 6, url: expect.stringMatching(/\/s\/abc123$/) }]);
    expect(app.saves).toHaveLength(1);
    expect(app.undo).toHaveLength(1);
  });

  test('a change whose prerequisite was unticked is skipped, with the reason', async () => {
    const app = fakeApp();
    const batch = [
      ch('create_list', { boardId: 'b', newId: 'new:l1', name: 'Later', position: null, line: 'Add the list ‘Later’ to Sprint' }),
      ch('create', { newId: 'new:t2', boardId: 'b', listId: 'new:l1', title: 'Someday', deps: [0] }),
      ch('priority', { taskId: 't2', priority: 'low' }),
    ];
    const r = await applyChanges(app, batch, { selected: [1, 2] });
    expect(r.results[0]).toEqual({ state: 'dismissed', note: null });
    expect(r.results[1]).toEqual({ state: 'skipped', note: 'Needs “Add the list ‘Later’ to Sprint”, which wasn’t applied.' });
    expect(r.results[2].state).toBe('applied');
    expect(Object.values(app.S.tasks).some((x) => x.title === 'Someday')).toBe(false);
  });

  test('invitations and role changes save separately and stay out of the Undo; Undo reports what it reverted', async () => {
    const app = fakeApp();
    const onUndone = vi.fn();
    const batch = [
      ch('archive_task', { taskId: 't2' }),
      ch('invite', { undoable: false, email: 'sam@example.com', role: 'member', boardId: null }),
      ch('set_role', { undoable: false, userId: 'u_priya', role: 'admin' }),
      ch('notification_setting', { undoable: false, setting: 'comments', on: false }),
      ch('workspace_settings', { undoable: false, settings: { timezone: 'Asia/Dhaka' } }),
    ];
    const r = await applyChanges(app, batch, { onUndone });
    expect(r.results.every((x) => x.state === 'applied')).toBe(true);
    expect(app.saves).toHaveLength(2);
    expect(app.saves[1].map((o) => o.c).sort()).toEqual(['invitations', 'members', 'users', 'workspaces']);
    expect(app.undo).toHaveLength(1);
    expect(app.isLatestUndo(r.undoId)).toBe(true);
    app.undoLast();
    expect(onUndone).toHaveBeenCalledWith([0]);
    expect(app.S.tasks.t2.archived).toBeFalsy();
    // Undo didn't touch the invitation, the role, or the settings.
    expect(app.S.invitations).toHaveLength(1);
    expect(app.S.workspaces.ws.roles.u_priya).toBe('admin');
    expect(app.S.prefs.notify.comments).toBe(false);
    expect(app.S.workspaces.ws.timezone).toBe('Asia/Dhaka');
  });

  test('when the server refuses a save, those changes are marked failed', async () => {
    const app = fakeApp({ reject: (o) => o.c === 'invitations' });
    const r = await applyChanges(app, [ch('priority', { taskId: 't1', priority: 'high' }), ch('invite', { undoable: false, email: 'x@example.com', role: 'member', boardId: null })]);
    expect(r.results[0].state).toBe('applied');
    expect(r.results[1]).toEqual({ state: 'failed', note: 'Only the workspace owner or an admin can manage invitations.' });
  });

  test('task details: description, checklist (and ticking a new item), blockers, time, fields, schedule, archive a list', async () => {
    const app = fakeApp();
    const batch = [
      ch('describe', { taskId: 't1', description: 'More context', mode: 'append' }),
      ch('checklist', { taskId: 't1', checklistId: 'cl1', newChecklist: false, items: ['Draft', 'Send'], itemIds: ['new:ci1', 'new:ci2'] }),
      ch('check', { taskId: 't1', checklistId: 'cl1', itemId: 'new:ci2', done: true, deps: [1] }),
      ch('check', { taskId: 't1', checklistId: 'cl1', itemId: 'ci1', done: true }),
      ch('block', { taskId: 't1', blockerId: 't2' }),
      ch('estimate', { taskId: 't1', minutes: 90 }),
      ch('log_time', { taskId: 't1', minutes: 30 }),
      ch('field', { taskId: 't1', fieldId: 'cf', value: 5 }),
      ch('repeat', { taskId: 't2', rule: { freq: 'weekly', interval: 1, unit: 'week', weekdays: [1], startDate: '2026-10-26', time: '09:00', end: { type: 'never' } } }),
      ch('start', { taskId: 't1', date: '2026-10-22' }),
      ch('rename', { taskId: 't1', title: 'Write the brief' }),
    ];
    const r = await applyChanges(app, batch);
    expect(r.results.map((x) => x.state).every((x) => x === 'applied')).toBe(true);
    const t = app.S.tasks.t1;
    expect(t.description).toBe('Old text\n\nMore context');
    expect(t.checklists[0].items.map((i) => [i.text, i.done])).toEqual([['Outline', true], ['Draft', false], ['Send', true]]);
    expect(t).toMatchObject({ blockedBy: ['t2'], estimate: 90, custom: { cf: 5 }, startDate: '2026-10-22', title: 'Write the brief' });
    expect(t.timeLogs).toEqual([expect.objectContaining({ userId: 'u_me', minutes: 30 })]);
    const s = Object.values(app.S.series)[0];
    expect(s).toMatchObject({ boardId: 'b', rule: { freq: 'weekly' }, template: { title: 'Review' } });
    expect(app.S.tasks.t2).toMatchObject({ seriesId: s.id, dueDate: '2026-10-26', occurrenceDate: '2026-10-26' });
    app.undoLast();
    expect(app.S.series).toEqual({});
    expect(app.S.tasks.t1.description).toBe('Old text');

    const app2 = fakeApp();
    await applyChanges(app2, [ch('archive_list', { boardId: 'b', listId: 'l_todo' })]);
    expect(app2.S.lists.l_todo.archived).toBe(true);
    expect(app2.S.tasks.t1).toMatchObject({ archived: true, archivedWithList: 'l_todo' });
    expect(app2.S.boards.b.listOrder).toEqual(['l_done']);
  });

  test('moving to another board maps labels by name and drops the subtask link', async () => {
    const app = fakeApp();
    app.S.boards.b2 = { id: 'b2', wsId: 'ws', name: 'Marketing', labels: [{ id: 'lb2', name: 'launch', tone: 'teal' }], listOrder: ['l_m'], completionListId: null, memberIds: [], visibility: 'workspace' };
    app.S.lists.l_m = { id: 'l_m', boardId: 'b2', name: 'Ideas' };
    app.S.tasks.t1.labelIds = ['lb'];
    app.S.tasks.t1.parentId = 't2';
    app.shadow = clone(app.S);
    await applyChanges(app, [ch('move', { taskId: 't1', boardId: 'b2', listId: 'l_m' })]);
    expect(app.S.tasks.t1).toMatchObject({ boardId: 'b2', listId: 'l_m', labelIds: ['lb2'], parentId: null });
  });
});
