import { afterEach, describe, expect, it, vi } from 'vitest';
import * as Store from '../store';
import { attachEngine, boardsData, homeData, inboxData, myTasksData, NATIVE_ROUTES, searchData, taskRow } from './nativeEngine';

vi.mock('server-only', () => ({}));

const today = Store.todayISO();
const day = (n) => Store.addDays(today, n);

/** A small workspace, shaped like the controller's store (S) for the helpers the engine reuses. */
function fakeApp() {
  const S = {
    session: { userId: 'u_me' },
    currentWorkspaceId: 'ws_1',
    demoDate: today,
    prefs: { notify: {} },
    stars: { b_2: { order: 0 } },
    categories: {},
    workspaces: { ws_1: { id: 'ws_1', name: 'Airly', memberIds: ['u_me', 'u_pri'], roles: { u_me: 'member', u_pri: 'member' } } },
    users: { u_me: { id: 'u_me', name: 'Dana Fisk' }, u_pri: { id: 'u_pri', name: 'Priya Nair', avatar: 'https://example.com/p.png' } },
    boards: {
      b_1: { id: 'b_1', wsId: 'ws_1', name: 'Launch', color: 'mint', icon: 'rocket', memberIds: ['u_me'], listOrder: ['l_1', 'l_2'] },
      b_2: { id: 'b_2', wsId: 'ws_1', name: 'Design', memberIds: ['u_me'], listOrder: ['l_3'] },
      b_x: { id: 'b_x', wsId: 'ws_1', name: 'Secret', private: true, memberIds: ['u_pri'], listOrder: ['l_x'] },
    },
    lists: {
      l_1: { id: 'l_1', boardId: 'b_1', name: 'To do' }, l_2: { id: 'l_2', boardId: 'b_1', name: 'Done' },
      l_3: { id: 'l_3', boardId: 'b_2', name: 'Ideas' }, l_x: { id: 'l_x', boardId: 'b_x', name: 'Hidden' },
    },
    tasks: {
      t_late: { id: 't_late', key: 'TSK-1', boardId: 'b_1', listId: 'l_1', title: 'Fix the redirect', assigneeIds: ['u_me'], dueDate: day(-2), done: false },
      t_today: { id: 't_today', key: 'TSK-2', boardId: 'b_1', listId: 'l_1', title: 'Ship it', assigneeIds: ['u_me', 'u_pri'], dueDate: today, done: false, priority: 'high' },
      t_week: { id: 't_week', key: 'TSK-3', boardId: 'b_2', listId: 'l_3', title: 'Sketch the icon', assigneeIds: ['u_me'], dueDate: day(3), done: false },
      t_none: { id: 't_none', key: 'TSK-4', boardId: 'b_2', listId: 'l_3', title: 'Someday', assigneeIds: ['u_me'], done: false },
      t_theirs: { id: 't_theirs', key: 'TSK-5', boardId: 'b_1', listId: 'l_1', title: 'Not mine', assigneeIds: ['u_pri'], dueDate: today, done: false },
      t_secret: { id: 't_secret', key: 'TSK-6', boardId: 'b_x', listId: 'l_x', title: 'Hidden launch', assigneeIds: ['u_me'], dueDate: today, done: false },
    },
    notifications: [
      { id: 'n_1', userId: 'u_me', kind: 'mention', actorId: 'u_pri', taskId: 't_today', at: Date.now() - 60e3, read: false },
      { id: 'n_2', userId: 'u_me', kind: 'comment', actorId: 'u_pri', taskId: 't_today', at: Date.now() - 120e3, read: true },
      { id: 'n_3', userId: 'u_me', kind: 'assigned', actorId: 'u_pri', taskId: 't_week', at: Date.now() - 3600e3, read: true, archived: true },
      { id: 'n_4', userId: 'u_me', kind: 'mention', actorId: 'u_pri', taskId: 't_secret', at: Date.now(), read: false },
      { id: 'n_5', userId: 'u_pri', kind: 'assigned', actorId: 'u_me', taskId: 't_theirs', at: Date.now(), read: false },
    ],
  };
  const app = {
    S, T: Store, state: { ready: true, rev: 1, route: { name: 'home' } },
    inboxUnread() { return 1; },
    pageTitle: () => 'Home · Taskeni',
    go: vi.fn(), toggleDone: vi.fn(), touch: vi.fn(), toggleStar: vi.fn(), signOut: vi.fn(), undoLast: vi.fn(),
    addTask: vi.fn(() => 't_new'),
    props: {},
  };
  return app;
}

describe('native engine lists', () => {
  it('shows a task as a row with its board, key and due label', () => {
    const app = fakeApp();
    const row = taskRow(app, app.S.tasks.t_late);
    expect(row).toMatchObject({ id: 't_late', key: 'TSK-1', title: 'Fix the redirect', boardId: 'b_1', boardName: 'Launch', boardColor: '#A8EABD', listName: 'To do', dueStatus: 'overdue', dueLabel: '2 days late', done: false, path: '/b/b_1/t/t_late' });
    expect(row.assignees).toEqual([{ id: 'u_me', name: 'Dana Fisk', initials: 'DF', avatar: null }]);
    expect(taskRow(app, app.S.tasks.t_today).priority).toBe('high');
  });

  it("builds Home from my open work, never from a board I can't see", () => {
    const home = homeData(fakeApp());
    expect(home.greeting).toMatch(/, Dana$/);
    expect(home.counts).toEqual({ open: 4, overdue: 1, today: 1, unread: 1 });
    expect(home.overdue.map((r) => r.id)).toEqual(['t_late']);
    expect(home.dueToday.map((r) => r.id)).toEqual(['t_today']);
    expect(home.upcoming.map((r) => r.id)).toEqual(['t_week']);
    expect(home.boards.map((b) => b.id)).toEqual(['b_2', 'b_1']); // starred first
  });

  it('sections My tasks by when they are due', () => {
    const my = myTasksData(fakeApp());
    expect(my.count).toBe(4);
    expect(my.sections.map((s) => [s.id, s.rows.map((r) => r.id)])).toEqual([
      ['overdue', ['t_late']], ['today', ['t_today']], ['week', ['t_week']], ['none', ['t_none']],
    ]);
  });

  it('groups the Inbox by task, newest first, with tabs', () => {
    const app = fakeApp();
    const activity = inboxData(app);
    expect(activity.cards.map((c) => [c.key, c.count, c.unread, c.verb])).toEqual([['t_today', 2, true, 'mentioned you']]);
    expect(activity.cards[0]).toMatchObject({ path: '/b/b_1/t/t_today', ids: ['n_1', 'n_2'], actor: { name: 'Priya Nair', avatar: 'https://example.com/p.png' } });
    expect(inboxData(app, { tab: 'archive' }).cards.map((c) => c.key)).toEqual(['t_week']);
    expect(inboxData(app, { tab: 'nonsense' }).tab).toBe('activity');
  });

  it('lists boards in the sidebar order (by name when unplaced) without private boards I am not on', () => {
    const boards = boardsData(fakeApp());
    expect(boards.workspace).toBe('Airly');
    expect(boards.sections.map((s) => [s.id, s.boards.map((b) => b.id)])).toEqual([['starred', ['b_2']], ['boards', ['b_2', 'b_1']]]);
    expect(boards.sections[0].boards[0].starred).toBe(true);
  });

  it('searches tasks and boards by the words typed', () => {
    const app = fakeApp();
    expect(searchData(app, { q: '' })).toEqual({ q: '', boards: [], tasks: [] });
    const r = searchData(app, { q: 'launch' });
    expect(r.boards.map((b) => b.id)).toEqual(['b_1']);
    expect(r.tasks.map((t) => t.id)).not.toContain('t_secret');
    expect(searchData(app, { q: 'TSK-3' }).tasks.map((t) => t.id)).toEqual(['t_week']);
  });

  it('names the routes the app shows natively', () => {
    expect(NATIVE_ROUTES).toEqual(['home', 'my', 'inbox', 'boards', 'search']);
  });
});

describe('native engine bridge', () => {
  const posted = [];
  const setup = () => {
    posted.length = 0;
    globalThis.window = globalThis.window || globalThis;
    window.webkit = { messageHandlers: { taskeniEngine: { postMessage: (s) => posted.push(JSON.parse(s)) } } };
    globalThis.requestAnimationFrame = (f) => { f(); return 1; };
    globalThis.cancelAnimationFrame = () => {};
    globalThis.location = { pathname: '/home', search: '' };
    const app = fakeApp();
    const engine = attachEngine(app);
    return { app, engine };
  };
  afterEach(() => { delete window.webkit; delete window.__taskeniEngine; });

  it('says ready, sends watched lists once per change, and the page', () => {
    const { engine } = setup();
    engine.changed();
    expect(posted[0]).toMatchObject({ type: 'ready', onboarding: false, me: { id: 'u_me', name: 'Dana Fisk' }, workspace: { id: 'ws_1', name: 'Airly' } });
    expect(posted.find((m) => m.type === 'page')).toMatchObject({ path: '/home', title: 'Home', route: 'home' });
    posted.length = 0;
    window.__taskeniEngine.handle({ type: 'watch', name: 'my' });
    expect(posted).toHaveLength(1);
    expect(posted[0]).toMatchObject({ type: 'update', name: 'my', data: { count: 4 } });
    // Nothing changed: no second update.
    engine.changed();
    expect(posted.filter((m) => m.type === 'update')).toHaveLength(1);
  });

  it('runs commands through the controller and replies', async () => {
    const { app } = setup();
    window.__taskeniEngine.handle({ type: 'command', id: 7, name: 'toggleDone', args: { taskId: 't_late' } });
    await Promise.resolve(); await Promise.resolve();
    expect(app.toggleDone).toHaveBeenCalledWith('t_late');
    expect(posted.find((m) => m.type === 'reply')).toEqual({ type: 'reply', id: 7, ok: true, result: null });

    window.__taskeniEngine.handle({ type: 'command', id: 8, name: 'markRead', args: { ids: ['n_1'], read: true } });
    await Promise.resolve(); await Promise.resolve();
    expect(app.S.notifications[0].read).toBe(true);
    expect(app.touch).toHaveBeenCalled();

    window.__taskeniEngine.handle({ type: 'command', id: 9, name: 'addTask', args: { boardId: 'b_1', title: ' New ', dueDate: today, mine: true } });
    await Promise.resolve(); await Promise.resolve();
    expect(app.addTask).toHaveBeenCalledWith('b_1', 'l_1', 'New', true, { dueDate: today, assigneeIds: ['u_me'] });
    expect(posted.find((m) => m.id === 9)).toMatchObject({ ok: true, result: { taskId: 't_new', path: '/b/b_1/t/t_new' } });

    window.__taskeniEngine.handle({ type: 'command', id: 10, name: 'addTask', args: { boardId: 'b_x', title: 'x' } });
    window.__taskeniEngine.handle({ type: 'command', id: 11, name: 'nope' });
    await Promise.resolve(); await Promise.resolve();
    expect(posted.find((m) => m.id === 10)).toMatchObject({ ok: false, error: 'Choose a board first.' });
    expect(posted.find((m) => m.id === 11)).toMatchObject({ ok: false, error: 'Unknown command nope' });
  });

  it('goes to a path with native routes allowed (the app asked for it)', async () => {
    const { app } = setup();
    let flag;
    app.go = vi.fn(() => { flag = app._nativeGo; });
    window.__taskeniEngine.handle({ type: 'command', id: 1, name: 'go', args: { path: '/home' } });
    await Promise.resolve();
    expect(app.go).toHaveBeenCalledWith('/home');
    expect(flag).toBe(true);
    expect(app._nativeGo).toBe(false);
  });
});
