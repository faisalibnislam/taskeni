import { describe, expect, test, vi } from 'vitest';
import * as Store from '../../store';
import { applyOps, clone, diffState } from '../../sync';
import { applyChanges } from './apply';

/* A stand-in for the controller with the same store shape and the methods apply.js uses. Its
   touch() records one save; undoLast() replays the inverse the way the controller's flush/undo do. */
function fakeApp() {
  const S = {
    session: { userId: 'u_me' }, currentWorkspaceId: 'ws', workspaces: {}, users: {}, prefs: {}, notifications: [], invitations: [], series: {},
    boards: { b: { id: 'b', wsId: 'ws', name: 'Sprint', labels: [{ id: 'lb', name: 'Launch', tone: 'blue' }], listOrder: ['l_todo', 'l_done'], completionListId: 'l_done', memberIds: [], visibility: 'workspace' } },
    lists: { l_todo: { id: 'l_todo', boardId: 'b', name: 'To do' }, l_done: { id: 'l_done', boardId: 'b', name: 'Done' } },
    tasks: {
      t1: { id: 't1', key: 'TSK-1', boardId: 'b', listId: 'l_todo', order: 0, title: 'Write brief', assigneeIds: [], labelIds: [], followers: [], dueDate: null, done: false, completedAt: null, priority: 'none', comments: [], activity: [] },
    },
  };
  const app = {
    S, T: Store, saves: [], undo: [],
    shadow: clone(S),
    logAct(t, text) { t.activity = (t.activity || []).concat([{ id: Store.uid('a'), userId: 'u_me', text, at: 1 }]); },
    notify: vi.fn(),
    addTask(boardId, listId, title, quiet, extra) {
      const id = Store.uid('t');
      S.tasks[id] = { id, key: '', boardId, listId, order: 0, title, assigneeIds: [], labelIds: [], followers: ['u_me'], dueDate: null, done: false, completedAt: null, priority: 'none', comments: [], activity: [], ...extra };
      return id;
    },
    markUndo(label) { app.label = label; },
    touch() {
      // What flush() does: one batch of ops, and its inverse kept as one Undo entry.
      app.saves.push(diffState(app.shadow, S));
      app.undo.push({ label: app.label, inverse: diffState(S, app.shadow).filter((o) => ['tasks', 'lists', 'boards', 'series', 'comments'].includes(o.c)) });
      app.shadow = clone(S);
    },
    undoLast() { applyOps(S, app.undo.pop().inverse); app.shadow = clone(S); },
    pushToast: vi.fn(),
  };
  return app;
}

describe('Ask Taskeni: applying accepted changes', () => {
  const changes = [
    { type: 'move', taskId: 't1', listId: 'l_done', line: 'Move TSK-1 to Done' },
    { type: 'assign', taskId: 't1', userId: 'u_priya', line: 'Assign Priya' },
    { type: 'label', taskId: 't1', labelId: 'lb', line: 'Label' },
    { type: 'due', taskId: 't1', date: '2026-10-20', line: 'Due' },
    { type: 'comment', taskId: 't1', body: 'Shipped', line: 'Comment' },
    { type: 'create', boardId: 'b', listId: 'l_todo', title: 'Follow-up', date: null, userId: null, line: 'Create' },
    { type: 'move', taskId: 't_gone', listId: 'l_done', line: 'Move a task that was deleted' },
  ];

  test('one save, one Undo entry; Undo reverts the whole batch', () => {
    const app = fakeApp();
    const r = applyChanges(app, changes);
    expect(r).toEqual({ applied: 6, skipped: ['Move a task that was deleted'] });
    expect(app.saves).toHaveLength(1);
    expect(app.undo).toHaveLength(1);
    const t = app.S.tasks.t1;
    expect(t).toMatchObject({ listId: 'l_done', done: true, assigneeIds: ['u_priya'], labelIds: ['lb'], dueDate: '2026-10-20' });
    expect(t.comments.map((c) => c.body)).toEqual(['Shipped']);
    expect(Object.values(app.S.tasks).map((x) => x.title).sort()).toEqual(['Follow-up', 'Write brief']);
    // Everything went to the server in that one batch.
    expect(app.saves[0].filter((o) => o.c === 'tasks')).toHaveLength(2);
    expect(app.saves[0].filter((o) => o.c === 'comments')).toHaveLength(1);

    app.undoLast();
    expect(app.S.tasks.t1).toMatchObject({ listId: 'l_todo', done: false, assigneeIds: [], labelIds: [], dueDate: null, comments: [] });
    expect(Object.values(app.S.tasks).map((x) => x.title)).toEqual(['Write brief']);
  });

  test('nothing applies → nothing is saved', () => {
    const app = fakeApp();
    expect(applyChanges(app, [changes[6]]).applied).toBe(0);
    expect(app.saves).toHaveLength(0);
  });
});
