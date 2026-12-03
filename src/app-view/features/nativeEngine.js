/*
 * The engine for the iPhone and iPad app's native screens (docs/IOS_HYBRID_PLAN.md).
 *
 * In the app, one web view runs this web app and the native screens (Home, My tasks, Inbox, Boards,
 * Search, Keni AI) draw from it, so there is one data layer: Convex live queries, the offline store
 * and outbox all stay here. Native asks over `window.__taskeniEngine.handle(msg)` and hears back on
 * `webkit.messageHandlers.taskeniEngine`:
 *
 *   native → engine   { type: 'watch', name, args }     live list; an 'update' now and on every change
 *                     { type: 'unwatch', name }
 *                     { type: 'command', id, name, args }  'go', 'openTask', 'toggleDone', 'markRead',
 *                                                          'archive', 'star', 'quickAdd', 'addTask', 'signOut',
 *                                                          'keni.ask', 'keni.apply', 'keni.discard', 'undo'
 *   engine → native   { type: 'ready', me, workspace }
 *                     { type: 'update', name, data }      only when the data changed
 *                     { type: 'reply', id, ok, error, result }
 *                     { type: 'page', path, title, route } the page the web view shows
 *                     { type: 'navigate', path }           a link to a screen that's native in the app
 *
 * Lists are worked out with the same helpers the web's own screens use (Home, My tasks, Inbox), so
 * the two never disagree. Contract fixtures: src/app-view/features/nativeEngine.test.js and
 * apple/TaskeniKit/Tests (the same JSON).
 */
import { api } from '../../../convex/_generated/api';
import { BOARD_COLORS, boardColorOf } from '@/shared/boardColors';
import { applyChanges } from './assistant/apply';
import { isSnoozed } from '@/shared/snooze';
import { dueInfo } from './home/HomeExtras';
import { myNotifications } from './inbox/InboxPage';
import { sidebarModel } from './sidebar';
import { isSubtask, keyOrParent } from './subtasks';

export const ENGINE_VERSION = 1;
/** Routes the app shows as native screens; a link to one inside a web page goes to native instead. */
export const NATIVE_ROUTES = ['home', 'my', 'inbox', 'boards', 'search'];
const DAY = 86400e3;
const VERB = { comment: 'commented', mention: 'mentioned you', assigned: 'assigned you', nudge: 'nudged you', deadline: 'due date', reminder: 'reminder', snooze: 'back from snooze', team: 'team alert', system: 'notice', automation: 'automation', form: 'form' };

/** True inside the app's native frame (the native bootstrap script sets it before the page runs). */
export function inNativeFrame() {
  return typeof window !== 'undefined' && !!(window.TaskeniNative && window.TaskeniNative.frame);
}

function post(msg) {
  try {
    const h = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.taskeniEngine;
    if (h) h.postMessage(JSON.stringify(msg));
  } catch { /* the app went away */ }
}

/** A link in a web page to a screen that's native in the app (see TaskeniApp.go). */
export function postEngineNavigate(path) { post({ type: 'navigate', path }); }

const initials = (name) => (name || '?').trim().split(/\s+/).slice(0, 2).map((w) => w[0] || '').join('').toUpperCase() || '?';

function person(S, id) {
  const u = S.users[id];
  return u ? { id, name: u.name || u.email || 'Someone', initials: initials(u.name || u.email), avatar: u.avatar || null } : { id, name: 'Someone', initials: '?', avatar: null };
}

function boardOf(S, id) {
  const b = S.boards[id];
  return b ? { id: b.id, name: b.name || 'Board', color: boardColorOf(b).hex, icon: b.icon || 'columns-3' } : { id, name: 'Board', color: BOARD_COLORS[0].hex, icon: 'columns-3' };
}

/** One task as a native row shows it. */
export function taskRow(app, t) {
  const S = app.S, T = app.T, today = S.demoDate;
  const due = dueInfo(T, today, t);
  const b = boardOf(S, t.boardId);
  const list = S.lists[t.listId];
  return {
    id: t.id, key: keyOrParent(S, t) || null, title: t.title || 'Untitled task',
    boardId: b.id, boardName: b.name, boardColor: b.color,
    listName: list ? list.name : null,
    due: t.dueDate || null, dueLabel: due ? due.label : null, dueStatus: due ? due.status : null,
    done: !!t.done, priority: t.priority && t.priority !== 'none' ? t.priority : null,
    assignees: (t.assigneeIds || []).slice(0, 3).map((id) => person(S, id)),
    path: '/b/' + t.boardId + '/t/' + t.id,
  };
}

function myOpenTasks(app) {
  const S = app.S, T = app.T, me = S.session.userId, today = S.demoDate;
  return T.visibleTasks(S, me).filter((t) => !t.archived && !t.done && (t.assigneeIds || []).includes(me) && !isSnoozed(t, today) && S.boards[t.boardId] && !S.boards[t.boardId].archived);
}

const byDue = (a, b) => (a.dueDate || '9999').localeCompare(b.dueDate || '9999') || (a.order || 0) - (b.order || 0);

/** Home: a greeting, the numbers, what's overdue and due today, the week ahead, and my boards. */
export function homeData(app) {
  const S = app.S, T = app.T, me = S.session.userId, today = S.demoDate;
  const open = myOpenTasks(app).sort(byDue);
  const overdue = open.filter((t) => t.dueDate && t.dueDate < today);
  const dueToday = open.filter((t) => t.dueDate === today);
  const weekEnd = T.addDays(today, 7);
  const upcoming = open.filter((t) => t.dueDate && t.dueDate > today && t.dueDate <= weekEnd);
  const meU = S.users[me] || {};
  const hour = new Date().getHours();
  const side = sidebarModel(S, me);
  const counts = new Map();
  for (const t of Object.values(S.tasks)) if (!t.archived && !t.done && !isSubtask(S, t)) counts.set(t.boardId, (counts.get(t.boardId) || 0) + 1);
  const boards = [...new Map([...side.starred, ...side.boards].map((b) => [b.id, b])).values()].slice(0, 6)
    .map((b) => ({ ...boardOf(S, b.id), open: counts.get(b.id) || 0 }));
  return {
    greeting: (hour < 12 ? 'Good morning' : hour < 18 ? 'Good afternoon' : 'Good evening') + (meU.name ? ', ' + meU.name.split(/\s+/)[0] : ''),
    date: today,
    counts: { open: open.length, overdue: overdue.length, today: dueToday.length, unread: app.inboxUnread() },
    overdue: overdue.slice(0, 20).map((t) => taskRow(app, t)),
    dueToday: dueToday.slice(0, 20).map((t) => taskRow(app, t)),
    upcoming: upcoming.slice(0, 20).map((t) => taskRow(app, t)),
    boards,
  };
}

/** My tasks: open work assigned to me in sections by when it's due. */
export function myTasksData(app) {
  const S = app.S, T = app.T, today = S.demoDate;
  const open = myOpenTasks(app).sort(byDue);
  const weekEnd = T.addDays(today, 7);
  const sections = [
    { id: 'overdue', title: 'Overdue', rows: open.filter((t) => t.dueDate && t.dueDate < today) },
    { id: 'today', title: 'Today', rows: open.filter((t) => t.dueDate === today) },
    { id: 'week', title: 'Next 7 days', rows: open.filter((t) => t.dueDate && t.dueDate > today && t.dueDate <= weekEnd) },
    { id: 'later', title: 'Later', rows: open.filter((t) => t.dueDate && t.dueDate > weekEnd) },
    { id: 'none', title: 'No due date', rows: open.filter((t) => !t.dueDate) },
  ];
  const since = Date.now() - 7 * DAY;
  const me = S.session.userId;
  const done = T.visibleTasks(S, me).filter((t) => t.done && !t.archived && (t.assigneeIds || []).includes(me) && (t.completedAt || 0) >= since)
    .sort((a, b) => (b.completedAt || 0) - (a.completedAt || 0)).slice(0, 30);
  sections.push({ id: 'done', title: 'Done in the last 7 days', rows: done });
  return { count: open.length, sections: sections.filter((s) => s.rows.length).map((s) => ({ id: s.id, title: s.title, rows: s.rows.map((t) => taskRow(app, t)) })) };
}

const INBOX_TABS = {
  activity: (n) => !n.archived,
  mentions: (n) => !n.archived && n.kind === 'mention',
  assigned: (n) => !n.archived && n.kind === 'assigned',
  archive: (n) => !!n.archived,
};

/** Inbox: one card per task (or per notice), newest first, as the web's Inbox groups them. */
export function inboxData(app, args = {}) {
  const S = app.S;
  const tab = INBOX_TABS[args.tab] ? args.tab : 'activity';
  const groups = new Map();
  for (const n of myNotifications(app)) {
    if (!INBOX_TABS[tab](n)) continue;
    const key = n.taskId || n.id;
    (groups.get(key) || groups.set(key, []).get(key)).push(n);
  }
  const cards = [...groups.entries()].map(([key, items]) => {
    items.sort((a, b) => b.at - a.at);
    const n = items[0];
    const t = n.taskId ? S.tasks[n.taskId] : null;
    const actor = n.actorId ? person(S, n.actorId) : null;
    return {
      key, taskId: t ? t.id : null,
      title: t ? t.title || 'Untitled task' : n.text || 'Notice',
      board: t ? boardOf(S, t.boardId) : null,
      kind: n.kind, verb: VERB[n.kind] || n.kind,
      text: n.text || null, actor, at: n.at, count: items.length,
      unread: items.some((x) => !x.read), archived: !!n.archived,
      done: t ? !!t.done : false,
      path: t ? '/b/' + t.boardId + '/t/' + t.id : null,
      ids: items.map((x) => x.id),
    };
  }).sort((a, b) => b.at - a.at).slice(0, 150);
  return { tab, unread: app.inboxUnread(), cards };
}

/** Boards: starred, the workspace's categories, then the rest (the web sidebar's order). */
export function boardsData(app) {
  const S = app.S, me = S.session.userId;
  const side = sidebarModel(S, me);
  const counts = new Map();
  for (const t of Object.values(S.tasks)) if (!t.archived && !t.done && !isSubtask(S, t)) counts.set(t.boardId, (counts.get(t.boardId) || 0) + 1);
  const row = (b) => ({ ...boardOf(S, b.id), open: counts.get(b.id) || 0, starred: !!(S.stars && S.stars[b.id]), private: !!b.private });
  const sections = [{ id: 'starred', title: 'Starred', boards: side.starred.map(row) }]
    .concat(side.categories.map(({ category: c, boards }) => ({ id: 'cat:' + c.id, title: c.name, boards: boards.map(row) })))
    .concat([{ id: 'boards', title: 'Boards', boards: side.boards.map(row) }]);
  const ws = S.workspaces[S.currentWorkspaceId] || {};
  return { workspace: ws.name || '', sections: sections.filter((s) => s.boards.length) };
}

/** Search: boards and tasks whose words start with what was typed (key, title, board). */
export function searchData(app, args = {}) {
  const S = app.S, T = app.T, me = S.session.userId;
  const words = String(args.q || '').trim().toLowerCase().split(/\s+/).filter(Boolean);
  if (!words.length) return { q: '', boards: [], tasks: [] };
  const hit = (hay) => { const h = ' ' + hay.toLowerCase(); return words.every((w) => h.includes(' ' + w) || h.includes(w)); };
  const boards = T.visibleBoards(S, me).filter((b) => !b.archived && hit(b.name || '')).slice(0, 8).map((b) => boardOf(S, b.id));
  const tasks = T.visibleTasks(S, me).filter((t) => !t.archived && S.boards[t.boardId] && hit([t.title, t.key, (S.boards[t.boardId] || {}).name].filter(Boolean).join(' ')))
    .sort((a, b) => Number(a.done) - Number(b.done) || byDue(a, b)).slice(0, 60).map((t) => taskRow(app, t));
  return { q: args.q, boards, tasks };
}

/*
 * Keni AI for the native chat: the same Convex functions as the web panel (AssistantPanel.jsx),
 * watched live. One chat per workspace on this device, as the panel remembers it.
 */
const keniThreadKey = (wsId) => 'tk:keni-thread:' + wsId;
function keniWatch(app, onChange) {
  const convex = app.props && app.props.api && app.props.api.convex;
  if (!convex) return { data: () => ({ available: false }), stop() {} };
  const wsId = app.S.currentWorkspaceId;
  let threadId = null;
  try { threadId = localStorage.getItem(keniThreadKey(wsId)); } catch { /* private mode */ }
  const status = convex.watchQuery(api.ai.status, { wsId, now: Date.now() });
  let msgs = null;
  const subs = [status.onUpdate(onChange)];
  const follow = (id) => {
    if (msgs && id === threadId) return;
    threadId = id;
    try { if (id) localStorage.setItem(keniThreadKey(wsId), id); else localStorage.removeItem(keniThreadKey(wsId)); } catch { /* private mode */ }
    msgs = id ? convex.watchQuery(api.assistant.messages, { threadId: id, paginationOpts: { numItems: 40, cursor: null } }) : null;
    if (msgs) subs.push(msgs.onUpdate(onChange));
    onChange();
  };
  follow(threadId);
  const read = (q) => { try { return q ? q.localQueryResult() : undefined; } catch { return undefined; } };
  return {
    get threadId() { return threadId; },
    follow,
    message: (id) => { const page = read(msgs); return page && page.page ? page.page.find((m) => m.id === id) : null; },
    data() {
      const st = read(status);
      const page = read(msgs);
      const messages = page && page.page ? page.page.slice().reverse() : [];
      return {
        available: !!(st && st.configured),
        enabled: !!(st && st.enabled),
        exhausted: !!(st && st.exhausted),
        canManage: !!(st && st.canManage),
        threadId,
        loading: st === undefined || (!!msgs && page === undefined),
        messages: messages.map((m) => ({
          id: m.id, role: m.role, text: m.text || '', at: m.createdAt,
          changes: (m.changes || []).map((c, i) => ({ index: i, line: c.line || c.type, state: c.state, note: c.stateNote || null, warn: c.warn || null })),
        })),
      };
    },
    stop() { subs.forEach((u) => { try { u(); } catch { /* gone */ } }); },
  };
}

const WATCHES = { home: homeData, my: myTasksData, inbox: inboxData, boards: boardsData, search: searchData, keni: (app, args, w) => w.keni.data() };

/** Connects the engine to the controller (`app`, a TaskeniApp). Returns { changed, detach }. */
export function attachEngine(app) {
  const watches = new Map(); // name → { args, last }
  let frame = 0;
  let lastPage = '';

  const send = (name) => {
    const w = watches.get(name);
    if (!w || !app.S || !app.S.session.userId) return;
    let data;
    try { data = WATCHES[name](app, w.args, w); } catch (err) { data = { error: String(err && err.message || err) }; }
    const json = JSON.stringify(data);
    if (json === w.last) return;
    w.last = json;
    post({ type: 'update', name, data });
  };

  const pageInfo = () => {
    const r = app.state.route || {};
    const path = location.pathname + location.search;
    if (path === lastPage) return;
    lastPage = path;
    post({ type: 'page', path, title: app.pageTitle().replace(/ · Taskeni$/, ''), route: r.name || 'home' });
  };

  const commands = {
    go: ({ path }) => { app._nativeGo = true; try { app.go(String(path || '/home')); } finally { app._nativeGo = false; } },
    openTask: ({ taskId }) => { const t = app.S.tasks[taskId]; if (!t) throw new Error('That task is gone.'); app.go('/b/' + t.boardId + '/t/' + t.id); },
    toggleDone: ({ taskId }) => { if (!app.S.tasks[taskId]) throw new Error('That task is gone.'); app.toggleDone(taskId); },
    markRead: ({ ids, read }) => { const set = new Set(ids || []); for (const n of app.S.notifications) if (set.has(n.id)) n.read = read !== false; app.touch(); },
    archive: ({ ids, archived }) => { const set = new Set(ids || []); for (const n of app.S.notifications) if (set.has(n.id)) { n.archived = archived !== false; if (n.archived) n.read = true; } app.touch(); },
    star: ({ boardId }) => { const b = app.S.boards[boardId]; if (b) app.toggleStar(b); },
    quickAdd: () => { if (app.openQuickAdd) app.openQuickAdd(); },
    // The app's own New Task sheet: a title on a board's first list, optionally due and mine.
    addTask: ({ boardId, title, dueDate, mine }) => {
      const S = app.S, me = S.session.userId;
      const b = S.boards[boardId];
      if (!b || !app.T.canSeeBoard(S, b, me)) throw new Error('Choose a board first.');
      const listId = (b.listOrder || []).find((id) => S.lists[id] && !S.lists[id].archived);
      if (!listId) throw new Error(b.name + ' has no lists yet.');
      const name = String(title || '').trim();
      if (!name) throw new Error('Give the task a title.');
      const extra = {};
      if (dueDate && /^\d{4}-\d{2}-\d{2}$/.test(dueDate)) extra.dueDate = dueDate;
      if (mine) extra.assigneeIds = [me];
      const id = app.addTask(boardId, listId, name, true, extra);
      app.touch();
      return { taskId: id, path: '/b/' + boardId + '/t/' + id };
    },
    signOut: () => app.signOut(),
    undo: () => app.undoLast(),
    'keni.new': () => { const k = keniOf(); k.follow(null); },
    'keni.ask': async ({ question }) => {
      const convex = app.props.api.convex;
      const k = keniOf();
      const r = await convex.action(api.assistant.ask, { wsId: app.S.currentWorkspaceId, question: String(question || ''), threadId: k.threadId || null });
      k.follow(r.threadId);
      return { threadId: r.threadId, messageId: r.messageId, declined: !!r.declined };
    },
    'keni.apply': async ({ messageId, selected }) => {
      const k = keniOf();
      const m = k.message(messageId);
      if (!m) throw new Error('That answer is gone.');
      const proposed = m.changes.map((c, i) => (c.state === 'proposed' ? i : -1)).filter((i) => i >= 0);
      const chosen = Array.isArray(selected) ? selected.filter((i) => proposed.includes(i)) : proposed;
      if (!chosen.length) return { applied: 0, failed: 0 };
      const plain = m.changes.map(({ state, stateNote, ...c }) => (void state, void stateNote, c));
      const convex = app.props.api.convex;
      const setStates = (updates) => (updates.length ? convex.mutation(api.assistant.setChangeStates, { messageId, updates }).catch(() => {}) : Promise.resolve());
      const r = await applyChanges(app, plain, { selected: chosen, onUndone: (idx) => setStates(idx.map((index) => ({ index, state: 'undone' }))) });
      await setStates(r.results.map((x, index) => (x && proposed.includes(index) ? { index, state: x.state, ...(x.note ? { note: x.note } : {}) } : null)).filter(Boolean));
      return { applied: r.results.filter((x) => x && x.state === 'applied').length, failed: r.results.filter((x) => x && x.state === 'failed').length };
    },
    'keni.discard': async ({ messageId }) => {
      const m = keniOf().message(messageId);
      if (!m) return;
      const updates = m.changes.map((c, index) => (c.state === 'proposed' ? { index, state: 'dismissed' } : null)).filter(Boolean);
      if (updates.length) await app.props.api.convex.mutation(api.assistant.setChangeStates, { messageId, updates });
    },
  };
  // Keni AI's subscriptions exist while native watches 'keni'.
  let keni = null;
  const keniOf = () => (keni ||= keniWatch(app, () => send('keni')));

  const engine = {
    version: ENGINE_VERSION,
    handle(msg) {
      const m = typeof msg === 'string' ? JSON.parse(msg) : msg;
      if (m.type === 'hello') { ready(); for (const name of watches.keys()) { watches.get(name).last = null; send(name); } lastPage = ''; pageInfo(); return true; }
      if (m.type === 'watch' && WATCHES[m.name]) {
        const w = { args: m.args || {}, last: null };
        if (m.name === 'keni') w.keni = keniOf();
        watches.set(m.name, w);
        send(m.name);
        return true;
      }
      if (m.type === 'unwatch') {
        watches.delete(m.name);
        if (m.name === 'keni' && keni) { keni.stop(); keni = null; }
        return true;
      }
      if (m.type === 'command') {
        const fn = commands[m.name];
        try {
          if (!fn) throw new Error('Unknown command ' + m.name);
          if (!app.S || !app.S.session.userId) throw new Error('Not signed in yet.');
          Promise.resolve(fn(m.args || {})).then((result) => post({ type: 'reply', id: m.id, ok: true, result: result === undefined ? null : result }), (err) => post({ type: 'reply', id: m.id, ok: false, error: String(err && err.message || err) }));
        } catch (err) {
          post({ type: 'reply', id: m.id, ok: false, error: String(err && err.message || err) });
        }
        return true;
      }
      return false;
    },
  };

  const ready = () => {
    const S = app.S;
    if (!S || !S.session.userId) return;
    const ws = S.workspaces[S.currentWorkspaceId] || {};
    // Onboarding (a new account choosing its first board) stays on the web page until it's done.
    post({ type: 'ready', version: ENGINE_VERSION, onboarding: !!S.session.onboarding, me: person(S, S.session.userId), workspace: { id: S.currentWorkspaceId, name: ws.name || '' } });
  };

  window.__taskeniEngine = engine;
  let readyKey = '';
  return {
    /** After every controller update: one recompute per frame for the lists native is watching. */
    changed() {
      const S = app.S;
      const key = S && S.session.userId && app.state.ready ? S.session.userId + '|' + S.currentWorkspaceId + '|' + !!S.session.onboarding : '';
      if (key && key !== readyKey) {
        readyKey = key;
        // Another workspace: its own Keni AI chat.
        if (keni) { keni.stop(); keni = null; const w = watches.get('keni'); if (w) w.keni = keniOf(); }
        ready();
      }
      if (frame) return;
      frame = requestAnimationFrame(() => {
        frame = 0;
        for (const name of watches.keys()) send(name);
        pageInfo();
      });
    },
    detach() {
      if (frame) cancelAnimationFrame(frame);
      if (keni) keni.stop();
      post({ type: 'gone' });
      if (window.__taskeniEngine === engine) delete window.__taskeniEngine;
    },
  };
}
