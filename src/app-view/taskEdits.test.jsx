import { afterEach, describe, expect, test, vi } from 'vitest';
// What moving, finishing and rescheduling a task does to the store, and what Undo puts back.
vi.mock('@/ds', () => ({ DS: {} }));
vi.mock('./generated/View', () => ({ default: () => null }));
vi.mock('./features', () => ({ GlobalLayer: () => null }));
vi.mock('./features/inbox/InboxPage', () => ({ myNotifications: () => [] }));
import TaskeniApp from './controller';
import * as Store from './store';
import { clone } from './sync';
import { offline } from './offline';
import * as ops from './features/ops';

afterEach(async () => { await offline.clearUser('u1'); });

const task = (id, over) => ({
  id, key: id.toUpperCase(), title: id, boardId: 'b1', listId: 'todo', order: 0, assigneeIds: ['u1'], followers: [], labelIds: [], activity: [], comments: [],
  checklists: [], attachments: [], priority: 'none', startDate: null, dueDate: null, dueTime: null, done: false, completedAt: null, archived: false, ...over,
});

function appWith(tasks) {
  const app = new TaskeniApp({ data: { wsId: 'ws' }, api: { apply: async () => ({}) } });
  app.setState = (patch) => { Object.assign(app.state, typeof patch === 'function' ? patch(app.state) : patch); };
  app.T = Store;
  const toasts = [];
  app.pushToast = (t) => { toasts.push(t); };
  app.ingest = vi.fn();
  app.S = {
    session: { userId: 'u1' }, currentWorkspaceId: 'ws', demoDate: '2026-12-24', prefs: {}, users: { u1: { id: 'u1', name: 'Dana' } }, workspaces: { ws: { id: 'ws', taskSeq: 1, memberIds: ['u1'], roles: { u1: 'owner' } } },
    boards: { b1: { id: 'b1', wsId: 'ws', name: 'Board', listOrder: ['todo', 'done'], completionListId: 'done', labels: [], memberIds: [] } },
    lists: { todo: { id: 'todo', boardId: 'b1', name: 'To do' }, done: { id: 'done', boardId: 'b1', name: 'Done' } },
    tasks: Object.fromEntries(tasks.map((t) => [t.id, t])), series: {}, placements: {}, notifications: [],
  };
  app._shadow = clone(app.S);
  app._pendingOps = [];
  const undo = () => toasts.findLast((t) => t.undo).undoAction();
  const order = (listId) => app.columnCards(listId).map((t) => t.id);
  return { app, toasts, undo, order, t: (id) => app.S.tasks[id] };
}

describe('rescheduling', () => {
  test('a new due date leaves the start date alone', () => {
    const { app, t } = appWith([task('a', { startDate: '2026-12-18', dueDate: '2026-12-23' })]);
    app.rescheduleTask(t('a'), '2026-12-30');
    expect(t('a')).toMatchObject({ startDate: '2026-12-18', dueDate: '2026-12-30' });
  });

  test('a due date before the start moves the start too, so the task keeps its length', () => {
    const { app, t } = appWith([task('a', { startDate: '2026-12-18', dueDate: '2026-12-23' })]);
    app.rescheduleTask(t('a'), '2026-12-10');
    expect(t('a')).toMatchObject({ startDate: '2026-12-05', dueDate: '2026-12-10' });
  });

  test('dragging in the calendar moves the whole task by the days it was dragged, from any day of it', () => {
    const { app, t, undo } = appWith([task('a', { startDate: '2026-12-21', dueDate: '2026-12-27' })]);
    app.rescheduleTask(t('a'), '2026-12-25', '2026-12-23');
    expect(t('a')).toMatchObject({ startDate: '2026-12-23', dueDate: '2026-12-29' });
    undo();
    expect(t('a')).toMatchObject({ startDate: '2026-12-21', dueDate: '2026-12-27' });
  });

  test('dropping it back where it was changes nothing', () => {
    const { app, t, toasts } = appWith([task('a', { dueDate: '2026-12-23' })]);
    app.rescheduleTask(t('a'), '2026-12-23');
    expect(toasts).toEqual([]);
    expect(t('a').activity).toEqual([]);
  });

  test('everything overdue at once, undone in one step', () => {
    const { app, t, undo } = appWith([task('a', { dueDate: '2026-12-20' }), task('b', { dueDate: '2026-12-22' })]);
    app.overdueMenu([t('a'), t('b')]).find((x) => x.label === 'Tomorrow').onSelect();
    expect([t('a').dueDate, t('b').dueDate]).toEqual(['2026-12-25', '2026-12-25']);
    undo();
    expect([t('a').dueDate, t('b').dueDate]).toEqual(['2026-12-20', '2026-12-22']);
  });
});

describe('finishing a task', () => {
  test('moves it to the completion list; Undo puts it back where it was', () => {
    const { app, t, undo, order, toasts } = appWith([task('a', { order: 0 }), task('b', { order: 1 }), task('c', { order: 2 })]);
    app.toggleDone('b');
    expect(t('b')).toMatchObject({ done: true, listId: 'done' });
    expect(toasts.at(-1)).toMatchObject({ title: 'Completed and moved to Done', undo: true, actionLabel: 'Change list' });
    undo();
    expect(t('b')).toMatchObject({ done: false, completedAt: null, listId: 'todo' });
    expect(order('todo')).toEqual(['a', 'b', 'c']);
  });

  test('each message undoes its own change, whatever came after it', () => {
    const { app, t, toasts } = appWith([task('a'), task('b', { order: 1 })]);
    app.toggleDone('a');
    app.toggleDone('b');
    toasts[0].undoAction();
    expect([t('a').done, t('b').done]).toEqual([false, true]);
    toasts[0].undoAction();
    expect(toasts.at(-1).title).toBe('That’s already undone');
    expect([t('a').done, t('b').done]).toEqual([false, true]);
  });
});

describe('where a task lands', () => {
  test('a new task goes last, also when the list has gaps in its order', () => {
    const { app, order } = appWith([task('a', { order: 0 }), task('b', { order: 7 })]);
    const id = app.addTask('b1', 'todo', 'New', true);
    expect(order('todo')).toEqual(['a', 'b', id]);
  });

  test('a drop between two cards goes there while a filter hides the ones around them', () => {
    const { app, order } = appWith(['a', 'b', 'c', 'd', 'e'].map((id, i) => task(id, { order: i })));
    // On screen: b, d and the dragged e. Dropped above d.
    app.moveTask('e', 'todo', app.dropIndex({ id: 'e', listId: 'todo', index: 1, beforeId: 'd', afterId: 'b' }));
    expect(order('todo')).toEqual(['a', 'b', 'c', 'e', 'd']);
    // Dropped below the last visible card, d.
    app.moveTask('a', 'todo', app.dropIndex({ id: 'a', listId: 'todo', index: 2, beforeId: null, afterId: 'b' }));
    expect(order('todo')).toEqual(['b', 'a', 'c', 'e', 'd']);
  });
});

test('following and unfollowing a task', () => {
  const { app, t } = appWith([task('a', { followers: ['u2'] })]);
  app.toggleFollow(t('a'));
  expect(t('a').followers).toEqual(['u2', 'u1']);
  app.toggleFollow(t('a'));
  expect(t('a').followers).toEqual(['u2']);
});

describe('client approval', () => {
  test('ask, record the answer, undo; a copy starts without it and guests are left out', () => {
    const { app, t } = appWith([task('a')]);
    ops.askClient(app, 'a', ' Have a look ');
    expect(t('a').clientApproval).toMatchObject({ state: 'waiting', message: 'Have a look', requestedBy: 'u1' });
    expect(app.cardVM(t('a')).chips[0]).toMatchObject({ text: 'Waiting for client' });
    expect(app.taskMenu(t('a')).map((x) => x.label)).toContain('Withdraw client approval');
    ops.answerApproval(app, 'a', 'approved');
    expect(t('a').clientApproval.state).toBe('approved');
    app.duplicateTask('a');
    expect(Object.values(app.S.tasks).find((x) => x.id !== 'a').clientApproval).toBeNull();
    ops.clearApproval(app, 'a');
    expect(t('a').clientApproval).toBeNull();
    app.S.workspaces.ws.roles.u1 = 'guest';
    ops.askClient(app, 'a', '');
    expect(t('a').clientApproval).toBeNull();
    expect(app.taskMenu(t('a')).map((x) => x.label)).not.toContain('Ask for client approval…');
  });
});

describe('copies', () => {
  const timed = { timeLogs: [{ id: 'tl1', userId: 'u1', minutes: 90, at: 1, billable: true }], timer: { userId: 'u1', startedAt: 1 }, estimate: 60 };
  const others = (app) => Object.values(app.S.tasks).filter((x) => x.id !== 'a');

  test('a duplicated task starts with no time; the original keeps its hours and timer', () => {
    const { app, t } = appWith([task('a', timed)]);
    app.duplicateTask('a');
    expect(others(app)).toHaveLength(1);
    expect(others(app)[0]).toMatchObject({ title: 'a (copy)', timeLogs: [], timer: null, estimate: 60 });
    expect(t('a')).toMatchObject(timed);
  });

  test('so do the tasks of a duplicated board', () => {
    const { app, t } = appWith([task('a', { ...timed, clientApproval: { id: 'ap', state: 'approved' } })]);
    app.go = () => {};
    app.duplicateBoard('b1', true);
    expect(others(app)).toHaveLength(1);
    expect(others(app)[0]).toMatchObject({ timeLogs: [], timer: null, clientApproval: null, estimate: 60 });
    expect(t('a')).toMatchObject(timed);
  });
});
