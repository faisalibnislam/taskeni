/*
 * Taskeni app controller.
 *
 * Ported from the design prototype (design-reference/Taskeni Main App.dc.html) by
 * scripts/port-controller.py: the prototype's state machine and view models are kept as they
 * were, and everything that touched persistence now goes through Convex:
 *   - `this.S` is the local store built from Convex queries (see ./sync.js);
 *   - `touch()` diffs the store and sends the changes to `sync.apply`;
 *   - accounts, two-step verification, invitations, and uploads call their own Convex functions.
 * `renderVals()` builds the view model the generated views in ./generated render.
 */
import React from 'react';
import { DS } from '@/ds';
import { myNotifications } from './features/inbox/InboxPage';
import * as Store from './store';
// The Team overview's tabs (/team/today …); anything else after /team/ is a person's 1:1 page.
const TEAM_TABS = ['people', 'today', 'boards', 'insights'];
// Lists that keep working beside an open task: it docks to the right instead of covering them.
const DOCK_ROUTES = ['inbox', 'my', 'activity'];
import { buildState, changedDocs, diffChanged, refreshShadow, applyOps, reconcile, clone } from './sync';
import { createSaveQueue } from './saveQueue';
import { offline } from './offline';
import { COMPACT_MAX, EXPANDED_MIN, foldFrom, currentSegments, sizeClass } from '@/shared/layout';
import View from './generated/View';
import { GlobalLayer } from './features';
import * as FX from './features/ops';
import { sidebarModel, categoriesOf, placeAt } from './features/sidebar';
import { isSubtask, parentLabel, subProgress } from './features/subtasks';
import { isTrelloExport, mapTrelloExport } from './importers/trello';
import { isTaskeniFile } from './importers/taskeni';
import * as DT from './features/dataTransfer';
import { tasksToCsv, csvToTaskDrafts } from '@/shared/csv';
import { timeZoneOptions, guessTimeZone } from '@/shared/timezones';
import { daysInList, isUntouched, staleChip } from '@/shared/stale';
import { isSnoozed } from '@/shared/snooze';
import { APPROVAL_ICONS, APPROVAL_LABELS } from '@/shared/approval';
import { aggregate, fmtMinutes, fmtNumber, fmtSource, numberSources, rollup } from '@/shared/numbers';
import { computeFormulas, formulaProblem } from '@/shared/formula';
import { planOf } from '@/shared/plans';
import { sortByVotes, voteCount, voterLine } from '@/shared/votes';
import { cleanLaneBy, groupByLane, LANE_NONE, laneChange, laneChoices, laneKeyOf, lanesFor } from '@/shared/lanes';
import { homeChip, placementOn, placementsOfTask, PRIVATE_HOME } from '@/shared/placements';
import { attachEngine, inNativeFrame, NATIVE_ROUTES, postEngineNavigate } from './features/nativeEngine';

/** The message a Convex function threw with `ConvexError("…")`, or a generic fallback. */
function errorText(err) {
  if (err && typeof err.data === 'string') return err.data;
  if (err && err.data && typeof err.data.message === 'string') return err.data.message;
  return 'Something went wrong. Check your connection and try again.';
}

/** The locked Pastel palette for chart and card colors. Neutrals that land on page surfaces
    (text, tab fills) are theme tokens so they flip in dark mode; the pastel fills stay literal
    because they read as light chips in both themes, with ink drawn on them. Places that need a
    real hex (the QR code) keep their literals; scripts/port-controller.py skips them.
    Light values mirror src/styles/skin.css. */
const PALETTE = {
  ink: 'var(--text-primary)', inkSoft: 'var(--text-secondary)', white: 'var(--surface-default)', muted: '#E3E7E4', stone: '#98A19B',
  yellow: '#E6CFA6', blue: '#A9D0D4', green: '#B4D18E', coral: '#E8A38B', lavender: '#C9C3E3',
  coralInk: '#C68577', greenInk: '#92A96B', blueInk: '#7AB5BA', yellowInk: '#7A6400',
};

/** The value of a switch change: DS.Switch passes its change event, other callers a boolean. */
const checkedOf = (x) => (x && x.target ? !!x.target.checked : !!x);

export default class TaskeniApp extends React.Component {
  state = {
    ready: false, fatal: null, rev: 0,
    w: typeof window !== 'undefined' ? window.innerWidth : 1440,
    route: { name: 'home' },
    ui: { wsTz: 'America/Los_Angeles', boardName: '', tplId: 'sprint', boardsQ: '', boardsFilter: 'active', boardQ: '', composerText: '', listNameDraft: '', newListName: '', boardNameDraft: '', boardDescDraft: '' },
    toasts: [], dialog: null, drag: null, overList: null, overCard: null, searchQ: '', searchOpen: false,
  };

  /* ───────── lifecycle ───────── */
  componentDidMount() {
    this._disposed = false;
    this.T = Store;
    this._pendingOps = [];
    this._uploads = {};
    this._pop = () => this.setState((s) => ({
      route: this.parseHash(),
      dialog: null,
      searchOpen: false,
      ui: Object.assign({}, s.ui, { openTaskId: null, taskFocus: null, previewTask: null, previewId: null, previewText: null, recOpen: false, editingTitle: false, taskTab: 'overview', editingComment: null, editingItem: null, editingCl: null, calExpanded: null, dueY: null, dueM: null, stY: null, stM: null }),
    }));
    this._resize = () => this.measure();
    // A native shell reports its hinge ({ type: 'fold', segments: [{ x, y, width, height }, …] } or
    // segments: null) where the web view has no Viewport Segments API.
    this._fold = (e) => {
      const d = (e && e.detail) || {};
      if (d.type !== 'fold') return;
      window.__tkSegments = Array.isArray(d.segments) && d.segments.length > 1 ? d.segments : null;
      d.handled = true;
      this.measure();
    };
    this._key = (e) => this.hotkeys(e);
    this._onMove = (e) => this.dragMove(e);
    this._onUp = () => this.pointerUp();
    this._onCancel = () => this.cancelPress();
    this._onFrame = () => this.dragFrame();
    window.addEventListener('popstate', this._pop);
    window.addEventListener('resize', this._resize);
    window.addEventListener('taskeni-native', this._fold);
    window.addEventListener('keydown', this._key);
    // Keep "today" honest across midnight, and tick running timers.
    this._minute = setInterval(() => {
      if (!this.S) return;
      const today = this.T.todayISO();
      if (this.S.demoDate !== today) { this.S.demoDate = today; this.forceUpdate(); return; }
      if (Object.values(this.S.tasks).some((x) => x.timer)) this.forceUpdate();
    }, 30000);
    this.measure();
    this.restoreOutbox(this.props.data && this.props.data.boot && this.props.data.boot.userId);
    this.ingest();
    // The iPhone/iPad app's native screens read their lists from here (features/nativeEngine.js).
    if (inNativeFrame()) { this._engine = attachEngine(this); this._engine.changed(); }
  }
  /* Edits saved on this device but never confirmed by the server (an earlier visit went offline or
     closed mid-save) go first, ahead of anything made now (src/app-view/offline.js). */
  restoreOutbox(owner) {
    this._enqueueSave ||= createSaveQueue();
    return this._enqueueSave(() => (owner ? offline.batches(owner) : Promise.resolve([])).then((saved) => {
      // Not this visit's own edits, which may already be stored by the time this reads.
      const mine = this._madeHere || new Set();
      const batches = saved.filter((b) => !mine.has(b.id)).map((b) => ({ id: b.id, ops: b.ops, key: b.key }));
      if (this._disposed || !batches.length) return undefined;
      this._pendingOps.unshift(...batches);
      this.setState({ saving: this._pendingOps.length });
      offline.setPending(this._pendingOps.length);
      if (this.S) this.ingest(); // show them on top of the data already drawn
      return this.sendBatches(batches, null);
    }));
  }
  componentWillUnmount() {
    this._disposed = true;
    if (this._engine) this._engine.detach();
    window.removeEventListener('popstate', this._pop);
    window.removeEventListener('resize', this._resize);
    window.removeEventListener('taskeni-native', this._fold);
    window.removeEventListener('keydown', this._key);
    clearInterval(this._minute);
    clearTimeout(this._flushT);
  }
  /**
   * The layout width and the fold. Folded open side by side (iPhone Duo, book foldables), the app
   * lays itself out in the left segment and opens tasks in the right one, so nothing sits on the
   * hinge; <html data-fold="h"> and --tk-seg-* place the fixed layers (src/styles/responsive.css).
   */
  measure() {
    const fold = foldFrom(currentSegments());
    const root = document.documentElement;
    if (fold) {
      root.dataset.fold = 'h';
      root.style.setProperty('--tk-seg-l-w', fold.left.width + 'px');
      root.style.setProperty('--tk-seg-r-x', fold.right.x + 'px');
      root.style.setProperty('--tk-seg-r-w', fold.right.width + 'px');
    } else if (root.dataset.fold) {
      delete root.dataset.fold;
      for (const k of ['--tk-seg-l-w', '--tk-seg-r-x', '--tk-seg-r-w']) root.style.removeProperty(k);
    }
    const w = fold ? fold.left.width : window.innerWidth;
    // CSS can't see the segment width, so the size class goes on <html> as well (data-size).
    root.dataset.size = sizeClass(w);
    if (w !== this.state.w || !!fold !== !!this.state.fold) this.setState({ w, fold: !!fold });
  }
  /* First snapshot from Convex: build the store and open the app where the person left off. */
  boot() {
    const s = this.S;
    const memberOf = Object.values(s.workspaces).filter((w) => !w.invitedOnly && w.memberIds.indexOf(s.session.userId) >= 0);
    // Still on step 1 but already in a workspace: they joined by invitation, so there's nothing to set up.
    if (s.session.onboarding && (s.session.onboarding.step || 1) === 1 && memberOf.length) {
      delete s.session.onboarding;
      if (!s.currentWorkspaceId) s.currentWorkspaceId = memberOf[0].id;
      this.touch();
    }
    if (s.session.onboarding) {
      const u = s.users[s.session.userId] || {};
      this.setUI({ obName: u.name || '', obTitle: u.title || '', obWs: (u.name || 'My').split(' ')[0] + "'s team", obInvites: '', obTpl: 'blank', obBoard: 'My first board', obBoardEdited: false, obError: '' });
    }
    // Someone with no current workspace (they left it, or it was deleted) lands in their first one.
    if (!s.session.onboarding && (!s.currentWorkspaceId || !s.workspaces[s.currentWorkspaceId] || s.workspaces[s.currentWorkspaceId].invitedOnly)) {
      if (memberOf.length) { s.currentWorkspaceId = memberOf[0].id; this.touch(); }
    }
    const path = location.pathname.replace(/^\/+/, '');
    if (!path && s.prefs && s.prefs.startPage && s.prefs.startPage !== 'home') history.replaceState(null, '', '/' + s.prefs.startPage);
    // A shared comment link (/b/…/t/…#c-<id>): remember the comment before routing drops the hash.
    if (/^#c-/.test(location.hash)) this.setUI({ taskFocus: location.hash.slice(1) });
    this.setState({ ready: true, rev: 1, route: this.parseHash() });
  }
  /* Escape backs out one layer at a time: drag → search results → dialog → file preview → open task.
     Everything else (⌘K, J/K, X, …) lives in features/GlobalLayer. */
  hotkeys(e) {
    if (e.defaultPrevented || e.key !== 'Escape') return;
    if (e.target && e.target.closest && e.target.closest('[role="menu"]')) return; // the open menu closes itself
    const ui = this.state.ui || {};
    const r = this.state.route || {};
    if (this._press) { this.cancelPress(); return; }
    if (this.state.searchOpen) { this.setState({ searchOpen: false }); return; }
    if (this.state.dialog) { this.closeDialog(); return; }
    if (ui.previewId) { this.setUI({ previewTask: null, previewId: null, previewText: null }); return; }
    // Leave an in-progress inline edit (title, comment) to the field's own Escape handling.
    const t = e.target;
    if (t && (t.tagName === 'INPUT' || t.tagName === 'TEXTAREA' || t.isContentEditable)) return;
    if (r.name === 'board' && r.taskId) { this.go('/b/' + r.boardId + (r.view && r.view !== 'board' ? '?view=' + r.view : '')); return; }
    if (ui.openTaskId) this.setUI({ openTaskId: null });
  }

  /* ───────── routing ───────── */
  /* Routes are real paths: /home, /boards, /b/:boardId/t/:taskId?view=list, /settings/:tab, … */
  parseHash() {
    const path = (location.pathname || '').replace(/^\/+/, '');
    const q = new URLSearchParams(location.search || '');
    const p = path.split('/').filter(Boolean);
    if (!p.length) return { name: 'home' };
    if (p[0] === 'b') return { name: 'board', boardId: p[1], taskId: p[2] === 't' ? p[3] : null, view: q.get('view') || 'board' };
    if (p[0] === 'settings') return { name: 'settings', tab: p[1] || null };
    if (p[0] === 'team') return TEAM_TABS.includes(p[1]) ? { name: 'team', personId: null, tab: p[1] } : { name: 'team', personId: p[1] || null };
    return ['home', 'boards', 'my', 'inbox', 'search', 'members', 'activity', 'reports'].indexOf(p[0]) >= 0 ? { name: p[0] } : { name: 'home' };
  }
  go(h) {
    const target = h.startsWith('/') ? h : '/' + h;
    // In the app, Home, My tasks, Inbox, Boards and Search are native screens: a link to one from a
    // web page goes to the app (the app's own 'go' command sets _nativeGo to come here).
    if (this._engine && !this._nativeGo && NATIVE_ROUTES.includes(target.split(/[/?#]/)[1] || 'home')) {
      postEngineNavigate(target);
      return;
    }
    if (location.pathname + location.search !== target) history.pushState(null, '', target);
    this._pop();
  }

  /* ───────── plumbing ───────── */
  /* Diff the store against what was last synced and send the changes. Coalesced per tick. */
  save() {
    clearTimeout(this._flushT);
    this._flushT = setTimeout(() => this.flush(), 0);
  }
  touch() { this.setState((s) => ({ rev: s.rev + 1 })); this.save(); }
  /* Task and done counts per board (every board, unscoped), rebuilt once per data change. */
  boardCounts() {
    if (this._boardCounts && this._boardCounts.rev === this.state.rev) return this._boardCounts.map;
    const map = new Map();
    for (const t of Object.values(this.S.tasks)) {
      if (t.archived || isSubtask(this.S, t)) continue;
      const c = map.get(t.boardId) || { n: 0, d: 0 };
      c.n++; if (t.done) c.d++;
      map.set(t.boardId, c);
    }
    // A task placed on another board counts there too (src/shared/placements).
    for (const p of this.livePlacements(() => true)) {
      const t = this.S.tasks[p.taskId];
      if (t.archived || isSubtask(this.S, t)) continue;
      const c = map.get(p.boardId) || { n: 0, d: 0 };
      c.n++; if (t.done) c.d++;
      map.set(p.boardId, c);
    }
    this._boardCounts = { rev: this.state.rev, map };
    return map;
  }
  /* Lookups for Home's team analytics, built once per data change (rev), viewer, workspace and
     board scope instead of rescanning every task for every board and person on each render. At
     1,000 people and 8,000 tasks this is the difference between seconds and milliseconds. */
  homeIdx() {
    const S = this.S; const T = this.T; const me = this.me;
    const scope = (this.state.ui.homeScope || []).filter((id) => S.boards[id]);
    const key = this.state.rev + '|' + (me && me.id) + '|' + S.currentWorkspaceId + '|' + scope.join(',') + '|' + S.demoDate;
    if (this._homeIdx && this._homeIdx.key === key) return this._homeIdx;
    const only = scope.length ? new Set(scope) : null;
    const boards = T.visibleBoards(S, me.id).filter((b) => !b.archived && (!only || only.has(b.id)));
    const boardIds = new Set(boards.map((b) => b.id));
    const all = [];
    const byBoard = new Map();
    const byPerson = new Map();
    for (const t of Object.values(S.tasks)) {
      if (t.archived || !boardIds.has(t.boardId)) continue;
      all.push(t);
      let list = byBoard.get(t.boardId);
      if (!list) byBoard.set(t.boardId, (list = []));
      list.push(t);
      for (const id of t.assigneeIds || []) {
        let mine = byPerson.get(id);
        if (!mine) byPerson.set(id, (mine = []));
        mine.push(t);
      }
    }
    const acts = [];
    for (const t of all) {
      for (const a of t.activity || []) acts.push({ a, t });
      for (const c of t.comments || []) acts.push({ a: { id: c.id, userId: c.authorId, text: 'commented on', at: c.createdAt }, t });
    }
    acts.sort((x, y) => y.a.at - x.a.at);
    this._homeIdx = { key, rev: this.state.rev, scope, boards, all, byBoard, byPerson, acts };
    return this._homeIdx;
  }
  setUI(patch) { this.setState((s) => ({ ui: Object.assign({}, s.ui, patch) })); }
  pushToast(t) {
    const id = this.T.uid('to');
    this.setState((s) => ({ toasts: s.toasts.concat([Object.assign({ id, tone: 'default' }, t)]) }));
    setTimeout(() => this.dismissToast(id), (t.undo || t.actionLabel) ? 9000 : 5000);
    return id;
  }
  dismissToast(id) { this.setState((s) => ({ toasts: s.toasts.filter((t) => t.id !== id) })); }
  /* A dialog is an object, or a function that builds one. Builders run at render time, so a
     field's onChange can save its value with setUI and the dialog shows it on the same render. */
  openDialog(d) { this.setState({ dialog: d }); }
  dialogNow() { const d = this.state.dialog; return typeof d === 'function' ? d() : d; }
  closeDialog() { this.setState({ dialog: null }); }
  get me() { return this.S && this.S.session.userId ? this.S.users[this.S.session.userId] : null; }
  nowMs() { return Date.now(); }
  member(id) { const u = this.S.users[id]; return u ? { id: u.id, name: u.name, color: u.color, role: u.title, src: u.avatar || null } : null; }

  /* A new board's colour and icon: random, avoiding the ones the workspace's other boards show
     until every one is used (src/shared/boardColors.ts). The server does the same for any board
     that reaches it without them. */
  autoBoardLook(wsId) {
    const others = Object.values(this.S.boards).filter((b) => b.wsId === (wsId || this.S.currentWorkspaceId));
    return this.T.autoBoardLook(others);
  }
  /** What a board tile needs ({ id, icon, color }), for DS.BoardIcon and the pickers. */
  boardLook(b) { return b ? { id: b.id, icon: b.icon || 'columns-3', color: b.color } : null; }
  buildBoard(name, tpl, description, look) {
    const T = this.T; const id = T.uid('b'); const wsId = this.S.currentWorkspaceId;
    const auto = this.autoBoardLook(wsId);
    const icon = (look && look.icon) || auto.icon;
    const color = (look && look.color) || tpl.color || auto.color;
    const listIds = tpl.lists.map((n, i) => {
      const lid = T.uid('l');
      this.S.lists[lid] = { id: lid, boardId: id, name: n, order: i, archived: false };
      return lid;
    });
    this.S.boards[id] = {
      id, wsId, name, description: description || (tpl.id === 'blank' ? '' : tpl.description) || '',
      visibility: (this.S.workspaces[wsId] || {}).defaultVisibility || 'workspace',
      creatorId: this.S.session.userId, memberIds: [this.S.session.userId],
      archived: false,
      icon, color,
      labels: (tpl.labels || []).map((l) => ({ id: T.uid('lb'), name: l[0], tone: l[1] })),
      completionListId: listIds[listIds.length - 1], listOrder: listIds, createdAt: Date.now(),
    };
    (tpl.tasks || []).forEach(([li, title]) => this.addTask(id, listIds[Math.min(li, listIds.length - 1)], title, true));
    return id;
  }

  /* ───────── tasks ───────── */
  nextKey() {
    const ws = this.S.workspaces[this.S.currentWorkspaceId];
    ws.taskSeq = (ws.taskSeq || 100) + 1;
    return 'TSK-' + ws.taskSeq;
  }
  addTask(boardId, listId, title, quiet, extra) {
    const T = this.T; const id = T.uid('t');
    const order = this.endOf(listId);
    const meId = this.S.session.userId;
    this.S.tasks[id] = Object.assign({
      id, key: this.nextKey(), boardId, listId, order, title: title,
      description: '', assigneeIds: [], priority: 'none', labelIds: [],
      startDate: null, dueDate: null, dueTime: null, done: false, completedAt: null,
      checklists: [], attachments: [], comments: [],
      activity: [{ id: T.uid('a'), userId: meId, text: 'created this task', at: Date.now() }],
      coverAttachmentId: null, seriesId: null, occurrenceDate: null, followers: [meId],
      archived: false, createdAt: Date.now(), createdBy: meId, updatedAt: Date.now(),
    }, extra || {});
    if (!quiet) { this.touch(); this.pushToast({ tone: 'success', title: 'Task added to ' + this.S.lists[listId].name }); }
    return id;
  }
  logAct(t, text) {
    t.activity = (t.activity || []).concat([{ id: this.T.uid('a'), userId: this.S.session.userId, text, at: Date.now() }]);
    t.updatedAt = Date.now();
  }
  patchTask(id, patch, actText) {
    const t = this.S.tasks[id]; if (!t) return;
    Object.assign(t, patch);
    if (actText) this.logAct(t, actText);
    t.updatedAt = Date.now();
    this.touch();
  }
  /* Moves a card to a column (and a spot in it). On a board the task is placed on (not its home),
     the placement moves and the task's home column stays (src/shared/placements). History names
     only home columns: someone on the home board may not see the other board. */
  moveTask(id, listId, index) {
    const raw = this.S.tasks[id]; if (!raw) return;
    const to = this.S.lists[listId];
    if (!to) return;
    const p = to.boardId !== raw.boardId ? this.placementOf(id, to.boardId) : null;
    if (to.boardId !== raw.boardId && !p) return;
    const t = p ? this.placedView(raw, p) : raw;
    this.wipWarn(listId, id);
    const board = this.S.boards[to.boardId];
    const from = this.S.lists[t.listId] || to;
    const siblings = this.columnCards(listId).filter((x) => x.id !== id);
    const at = index == null ? siblings.length : Math.max(0, Math.min(index, siblings.length));
    let why = null;
    const undo = this.undoable('Move ' + raw.title, () => {
    siblings.splice(at, 0, t);
    if (p && p.listId !== listId) p.listEnteredAt = Date.now();
    t.listId = listId;
    siblings.forEach((x, i) => { x.order = i; });
    if (board.completionListId === listId && !t.done) {
      t.done = true; t.completedAt = Date.now();
      this.logAct(raw, p ? 'completed this task on another board' : 'completed this task by moving it to ' + to.name);
      why = 'completed';
    } else if (board.completionListId === from.id && board.completionListId !== listId && t.done) {
      t.done = false; t.completedAt = null;
      this.logAct(raw, p ? 'reopened this task on another board' : 'reopened this task by moving it to ' + to.name);
      why = 'reopened';
    } else if (from.id !== listId && !p) {
      this.logAct(t, 'moved this from ' + from.name + ' to ' + to.name);
    }
    });
    if (why) {
      this.pushToast({
        tone: 'success',
        title: why === 'completed' ? 'Task completed' : 'Task reopened',
        description: why === 'completed'
          ? to.name + ' is this board\u2019s completion list, so moving a task in completes it.'
          : from.name + ' is this board\u2019s completion list, so moving a task out reopens it.',
        undo: true, undoAction: undo,
        actionLabel: 'Change list',
        onAction: () => this.openCompletionPicker(board),
      });
    } else if (from.id !== listId) {
      this.pushToast({ tone: 'success', title: 'Task moved to ' + to.name, undo: true, undoAction: undo });
    }
  }
  toggleDone(id) {
    const t = this.S.tasks[id]; if (!t) return;
    const board = this.S.boards[t.boardId];
    const to = !t.done && board.completionListId && t.listId !== board.completionListId ? this.S.lists[board.completionListId] : null;
    const finishing = !t.done;
    const undo = this.undoable(finishing ? 'Complete ' + t.title : 'Reopen ' + t.title, () => {
      if (!finishing) {
        t.done = false; t.completedAt = null;
        this.logAct(t, 'reopened this task');
        return;
      }
      t.done = true; t.completedAt = Date.now();
      this.logAct(t, 'marked this complete');
      this.settlePlacements(t);
      if (!to) return;
      t.listId = to.id;
      t.order = this.endOf(to.id);
      this.logAct(t, 'moved this to ' + to.name);
    });
    if (to) this.pushToast({ tone: 'success', title: 'Completed and moved to ' + to.name, undo: true, undoAction: undo, actionLabel: 'Change list', onAction: () => this.openCompletionPicker(board) });
    else this.pushToast({ tone: finishing ? 'success' : 'default', title: finishing ? 'Marked complete' : 'Task reopened', undo: true, undoAction: undo });
  }
  duplicateTask(id) {
    const T = this.T; const t = this.S.tasks[id]; if (!t) return;
    const copy = JSON.parse(JSON.stringify(t));
    copy.id = T.uid('t'); copy.key = this.nextKey();
    copy.title = t.title + ' (copy)';
    copy.comments = []; copy.activity = [{ id: T.uid('a'), userId: this.S.session.userId, text: 'duplicated this from ' + t.key, at: Date.now() }];
    copy.checklists = (t.checklists || []).map((c) => ({ id: T.uid('cl'), title: c.title, items: c.items.map((i) => ({ id: T.uid('ci'), text: i.text, done: false })) }));
    copy.attachments = (t.attachments || []).map((a) => Object.assign({}, a, { id: T.uid('f') }));
    copy.coverAttachmentId = null;
    copy.done = false; copy.completedAt = null; copy.clientApproval = null;
    // Time was spent on the original: a copy starts at zero, with no timer running.
    copy.timeLogs = []; copy.timer = null;
    copy.seriesId = null; copy.occurrenceDate = null;
    copy.order = this.endOf(t.listId);
    this.S.tasks[copy.id] = copy;
    this.touch();
    this.pushToast({ tone: 'success', title: 'Task duplicated' });
  }
  toggleFollow(t) {
    const me = this.S.session.userId;
    const on = (t.followers || []).indexOf(me) >= 0;
    t.followers = on ? t.followers.filter((id) => id !== me) : (t.followers || []).concat([me]);
    this.touch();
    this.pushToast({ title: on ? 'You won’t get updates on this task' : 'You’ll get updates on this task' });
  }
  archiveTask(id) {
    const t = this.S.tasks[id]; if (!t) return;
    t.archived = true; this.logAct(t, 'archived this task'); this.touch();
    if (this.state.route.taskId === id) this.go('/b/' + t.boardId);
    this.pushToast({
      tone: 'default', title: 'Task archived', undo: true,
      undoAction: () => { t.archived = false; this.logAct(t, 'restored this task'); this.touch(); this.pushToast({ tone: 'success', title: 'Task restored' }); },
    });
  }
  /* Deleting moves a task to Trash for 30 days; Undo (or Settings → Data & Trash → Trash) brings it back. */
  deleteTask(id) {
    const t = this.S.tasks[id]; if (!t) return;
    const boardId = t.boardId;
    const occurrence = !!(t.seriesId && this.S.series[t.seriesId] && t.occurrenceDate);
    if (occurrence) {
      const s = this.S.series[t.seriesId];
      delete s.generated[t.occurrenceDate];
      s.skipped = (s.skipped || []).concat([t.occurrenceDate]);
    }
    delete this.S.tasks[id];
    this.S.notifications = this.S.notifications.filter((n) => n.taskId !== id);
    this.closeDialog();
    this._undoLabel = 'Delete task';
    this.touch();
    if (this.state.route.taskId === id) this.go('/b/' + boardId);
    this.pushToast({
      title: 'Moved to Trash',
      description: occurrence ? 'This one occurrence only; the schedule is unchanged. Restore it from Settings → Data & Trash for 30 days.' : 'You can restore it from Settings → Data & Trash for 30 days.',
      actionLabel: 'Undo', onAction: () => this.undoLast(),
    });
  }
  /* Right-click menus: view models register their items under a key ("list:<id>") that the
     element carries as data-ctx; features/ContextMenus.jsx looks them up. Rebuilt every render. */
  reg(key, items) { if (!this._ctx) this._ctx = new Map(); this._ctx.set(key, items); return items; }
  ctxKey(key, items) { this.reg(key, items); return key; }
  ctxItems(key) { return this._ctx ? this._ctx.get(key) : null; }
  /** The menu for a board wherever it appears: sidebar, All boards, Home, search. Right-click
      menus pass `submenu` (Move to category ▸) and, in the sidebar, the row's `section`
      (Move up / Move down there). Dropdowns get "Move to category…" (a dialog) instead. */
  boardItemMenu(b, opts = {}) {
    const url = location.origin + '/b/' + b.id;
    return [
      { label: 'Open board', icon: 'arrow-right', onSelect: () => this.go('/b/' + b.id) },
      { label: 'Open in new tab', icon: 'arrow-up-right', onSelect: () => window.open(url, '_blank', 'noopener') },
      { label: 'Copy link', icon: 'link', onSelect: () => { if (navigator.clipboard) navigator.clipboard.writeText(url).catch(() => { }); this.pushToast({ title: 'Link copied' }); } },
      { label: 'Add a task', icon: 'plus', disabled: b.archived, onSelect: () => this.openQuickAdd({ boardId: b.id }) },
      { separator: true },
    ].concat(this.boardSidebarItems(b, opts), [
      { separator: true },
      { label: 'Rename', icon: 'pencil', onSelect: () => this.openRenameBoard(b) },
      { label: 'Icon and colour', icon: b.icon || 'columns-3', onSelect: () => this.openBoardIcon(b) },
      { label: 'Board members', icon: 'users', onSelect: () => this.openBoardMembers(b) },
      { label: 'Duplicate', icon: 'copy', onSelect: () => this.openDuplicateBoard(b) },
      { separator: true },
      b.archived
        ? { label: 'Restore board', icon: 'arrow-up-right', onSelect: () => { b.archived = false; this.touch(); this.pushToast({ tone: 'success', title: 'Board restored' }); } }
        : { label: 'Archive board', icon: 'folder', tone: 'danger', onSelect: () => this.openDialog({ kind: 'confirm', tone: 'danger', title: 'Archive this board?', description: b.name + ' leaves the boards list. You can restore it from All boards → Archived.', confirmLabel: 'Archive board', onConfirm: () => { this.archiveBoard(b.id); this.closeDialog(); } }) },
    ]);
  }

  /* ───────── sidebar: my starred boards, the workspace's categories ───────── */
  /* Stars are mine (S.stars, synced as "stars"); categories and the board order inside them and
     in Boards are shared (S.categories, boards.categoryId / sidebarOrder). Guests can star but
     can't organise. Orders are numbers with gaps (features/sidebar placeAt). */
  isStarred(b) { return !!(b && this.S.stars && this.S.stars[b.id]); }

  /* ───────── votes (boards with Votes on) ───────── */
  /* S.votes: { [taskId]: { ids: people who voted, pub: visitors on the request page } }. Only my
     own vote is mine to change; it syncs as "votes" (one row per voter per task). */
  votesOn(t) { const b = t && this.S.boards[t.boardId]; return !!(b && b.votes); }
  voteVM(t) {
    const e = (this.S.votes || {})[t.id] || null;
    const me = this.S.session.userId;
    const mine = !!(e && (e.ids || []).indexOf(me) >= 0);
    const count = voteCount(e);
    const names = e ? (e.ids || []).map((id) => (this.S.users[id] || {}).name).filter(Boolean).map((n) => n.split(' ')[0]) : [];
    return {
      count, mine, who: voterLine(names, e ? e.pub || 0 : 0),
      label: (mine ? 'Remove your vote' : 'Vote for this') + (count ? ' (' + count + (count === 1 ? ' vote)' : ' votes)') : ''),
      onToggle: () => this.toggleVote(t),
    };
  }
  toggleVote(t) {
    const S = this.S;
    if (!this.votesOn(t)) return;
    if (!S.votes) S.votes = {};
    const me = S.session.userId;
    const e = S.votes[t.id] || (S.votes[t.id] = { id: t.id, ids: [], pub: 0 });
    e.ids = (e.ids || []).indexOf(me) >= 0 ? e.ids.filter((x) => x !== me) : (e.ids || []).concat([me]);
    this.touch();
  }
  /** Board setting: Votes on or off. */
  setBoardVotes(b, on) {
    b.votes = !!on;
    if (!on) b.publicVotes = false;
    this.touch();
    this.pushToast({ tone: 'success', title: on ? 'Votes are on' : 'Votes are off', description: on ? 'Everyone who can see this board can vote on its tasks. Sort any view by votes.' : undefined });
  }

  /** Board setting: visitors vote on the request page (Pro; the server checks the plan too). */
  setPublicVotes(boardId, on) {
    const b = this.S.boards[boardId];
    if (!b) return;
    b.publicVotes = !!on;
    this.touch();
    this.pushToast({ tone: 'success', title: on ? 'Visitors can vote on the request page' : 'Visitors can no longer vote' });
  }
  canOrganise() { return this.T.roleOf(this.S, this.S.session.userId) !== 'guest'; }
  /** Stars (or re-orders) a board in Starred, before `beforeId` (null = at the end); on=false unstars. */
  setStar(b, on, beforeId = null) {
    const S = this.S;
    if (!b) return;
    if (!S.stars) S.stars = {};
    if (!on) {
      if (!S.stars[b.id]) return;
      delete S.stars[b.id];
      this.touch();
      return;
    }
    const list = sidebarModel(S, S.session.userId).starred.filter((x) => x.id !== b.id).map((x) => ({ id: x.id, order: S.stars[x.id].order }));
    const { order, renumber } = placeAt(list, beforeId, (x) => x.order);
    renumber.forEach(([id, o]) => { S.stars[id] = { id, order: o }; });
    S.stars[b.id] = { id: b.id, order };
    this.touch();
  }
  toggleStar(b) { if (this.isStarred(b)) this.setStar(b, false); else this.setStar(b, true, null); }
  /** Puts a board in a category (null = Boards), before `beforeId` there (null = at the end). */
  placeBoard(b, categoryId, beforeId = null) {
    if (!b) return;
    if (!this.canOrganise()) { this.pushToast({ title: "Guests can't organise boards" }); return; }
    const S = this.S;
    const m = sidebarModel(S, S.session.userId);
    const into = categoryId ? ((m.categories.find((c) => c.category.id === categoryId) || { boards: [] }).boards) : m.boards;
    const list = into.filter((x) => x.id !== b.id);
    const { order, renumber } = placeAt(list, beforeId, (x) => (typeof x.sidebarOrder === 'number' ? x.sidebarOrder : null));
    renumber.forEach(([id, o]) => { if (S.boards[id]) S.boards[id].sidebarOrder = o; });
    const moved = (b.categoryId || null) !== (categoryId || null);
    b.categoryId = categoryId || null;
    b.sidebarOrder = order;
    // Moving a board into a collapsed category opens it, so the board doesn't vanish.
    if (moved && categoryId) this.setNavCollapsed('cat:' + categoryId, false, true);
    this.touch();
  }
  /** The sidebar section a board row is in: 'starred', 'boards' or 'cat:<id>', as a list of boards. */
  navSectionBoards(sectionId) {
    const m = sidebarModel(this.S, this.S.session.userId);
    if (sectionId === 'starred') return m.starred;
    if (sectionId === 'boards') return m.boards;
    const c = m.categories.find((x) => 'cat:' + x.category.id === sectionId);
    return c ? c.boards : [];
  }
  /** Keyboard alternative to dragging: one step up or down in its sidebar section. */
  moveBoardBy(b, sectionId, delta) {
    const list = this.navSectionBoards(sectionId);
    const i = list.findIndex((x) => x.id === b.id);
    const j = i + delta;
    if (i < 0 || j < 0 || j >= list.length) return;
    const rest = list.filter((x) => x.id !== b.id);
    const before = delta < 0 ? list[j].id : (rest[j] ? rest[j].id : null);
    if (sectionId === 'starred') this.setStar(b, true, before);
    else this.placeBoard(b, sectionId === 'boards' ? null : sectionId.slice(4), before);
  }
  /** A drop from the sidebar (DS.SideNav onMoveItem). Dropping on Starred stars; elsewhere it moves. */
  onNavMove({ id, to, before }) {
    const b = this.S.boards[id];
    if (!b || !to) return;
    if (to === 'starred') {
      const was = this.isStarred(b);
      this.setStar(b, true, before);
      if (!was) this.pushToast({ tone: 'success', title: 'Added to Starred' });
      return;
    }
    // From Starred into a section moves the board there too (its star stays).
    this.placeBoard(b, to === 'boards' ? null : to.slice(4), before);
  }
  navSectionName(sectionId) {
    if (sectionId === 'starred') return 'Starred';
    if (!sectionId || sectionId === 'boards') return 'Boards';
    const c = (this.S.categories || {})[sectionId.slice(4)];
    return c ? c.name : 'Boards';
  }
  /** The Move to category / Star / Move up-down items for a board's menus. */
  boardSidebarItems(b, opts = {}) {
    const out = [{ label: this.isStarred(b) ? 'Remove from Starred' : 'Add to Starred', icon: 'star', disabled: b.archived && !this.isStarred(b), onSelect: () => this.toggleStar(b) }];
    if (this.canOrganise() && !b.archived) {
      const cats = categoriesOf(this.S);
      if (opts.submenu) {
        out.push({
          label: 'Move to category', icon: 'folder', submenu: cats.map((c) => ({
            label: c.name, icon: b.categoryId === c.id ? 'check' : 'folder', disabled: b.categoryId === c.id, onSelect: () => this.moveBoardToast(b, c.id),
          })).concat([
            cats.length ? { separator: true } : null,
            { label: 'Boards (no category)', icon: !b.categoryId || !(this.S.categories || {})[b.categoryId] ? 'check' : 'columns-3', disabled: !b.categoryId || !(this.S.categories || {})[b.categoryId], onSelect: () => this.moveBoardToast(b, null) },
            { label: 'New category…', icon: 'plus', onSelect: () => this.openNewCategory(b) },
          ].filter(Boolean)),
        });
      } else {
        out.push({ label: 'Move to category…', icon: 'folder', onSelect: () => this.openMoveToCategory(b) });
      }
    }
    const sec = opts.section;
    if (sec && (sec === 'starred' || this.canOrganise())) {
      const list = this.navSectionBoards(sec);
      const i = list.findIndex((x) => x.id === b.id);
      if (i >= 0 && list.length > 1) {
        out.push({ label: 'Move up', icon: 'chevron-up', disabled: i === 0, onSelect: () => this.moveBoardBy(b, sec, -1) });
        out.push({ label: 'Move down', icon: 'chevron-down', disabled: i === list.length - 1, onSelect: () => this.moveBoardBy(b, sec, 1) });
      }
    }
    return out;
  }
  moveBoardToast(b, categoryId) {
    this.placeBoard(b, categoryId, null);
    this.pushToast({ tone: 'success', title: b.name + ' moved to ' + (categoryId ? this.navSectionName('cat:' + categoryId) : 'Boards') });
  }
  openMoveToCategory(b) {
    const cats = categoriesOf(this.S);
    const cur = b.categoryId && (this.S.categories || {})[b.categoryId] ? b.categoryId : '';
    this.setUI({ mvCat: cur });
    const build = () => ({
      kind: 'movecat', title: 'Move to category', width: 420,
      description: 'Shown in everyone’s sidebar.',
      fields: [{
        type: 'select', label: 'Category', value: this.state.ui.mvCat ?? cur,
        options: [{ value: '', label: 'Boards (no category)' }].concat(cats.map((c) => ({ value: c.id, label: c.name })), [{ value: '__new', label: 'New category…' }]),
        onChange: (v) => { if (v === '__new') { this.closeDialog(); this.openNewCategory(b); return; } this.setUI({ mvCat: v }); this.openDialog(build); },
      }],
      confirmLabel: 'Move',
      onConfirm: () => { const v = this.state.ui.mvCat || null; this.closeDialog(); if ((b.categoryId || null) !== v || (v && !(this.S.categories || {})[v])) this.moveBoardToast(b, v); },
    });
    this.openDialog(build);
  }
  /** A new category at the end of the list; with a board, that board goes straight into it. */
  createCategory(name, board) {
    const S = this.S;
    if (!S.categories) S.categories = {};
    const id = this.T.uid('cat');
    const cats = categoriesOf(S);
    const order = cats.length ? (cats[cats.length - 1].order || 0) + 1024 : 1024;
    S.categories[id] = { id, wsId: S.currentWorkspaceId, name, order, createdBy: S.session.userId, createdAt: Date.now() };
    if (board) this.placeBoard(board, id, null);
    else this.touch();
    return id;
  }
  openNewCategory(board) {
    if (!this.canOrganise()) return;
    this.setUI({ ncName: '' });
    const build = () => ({
      kind: 'newcat', title: 'New category', width: 420,
      description: board ? board.name + ' moves into it. Everyone in the workspace sees the category.' : 'Group boards in the sidebar. Everyone in the workspace sees it; drag boards in.',
      fields: [{ type: 'text', label: 'Name', placeholder: 'Marketing', value: this.state.ui.ncName || '', onChange: (e) => { this.setUI({ ncName: e.target.value }); this.openDialog(build); } }],
      confirmLabel: 'Create category',
      onConfirm: () => {
        const v = (this.state.ui.ncName || '').trim().slice(0, 100);
        if (!v) { this.pushToast({ tone: 'error', title: 'Name the category' }); return; }
        this.closeDialog();
        this.createCategory(v, board || null);
        this.pushToast({ tone: 'success', title: v + ' created' });
      },
    });
    this.openDialog(build);
  }
  openRenameCategory(c) {
    if (!this.canOrganise()) return;
    this.setUI({ rcName: c.name });
    const build = () => ({
      kind: 'rename', title: 'Rename category', width: 420,
      fields: [{ type: 'text', label: 'Name', value: this.state.ui.rcName || '', onChange: (e) => { this.setUI({ rcName: e.target.value }); this.openDialog(build); } }],
      confirmLabel: 'Save',
      onConfirm: () => { const v = (this.state.ui.rcName || '').trim().slice(0, 100); if (v && this.S.categories[c.id]) { this.S.categories[c.id].name = v; this.touch(); } this.closeDialog(); },
    });
    this.openDialog(build);
  }
  confirmDeleteCategory(c) {
    if (!this.canOrganise()) return;
    const n = Object.values(this.S.boards).filter((b) => b.categoryId === c.id && !b.archived).length;
    this.openDialog({
      kind: 'confirm', tone: 'danger', title: 'Delete ' + c.name + '?',
      description: (n ? (n === 1 ? 'Its board moves' : 'Its ' + n + ' boards move') + ' back to Boards. ' : '') + 'Nothing is deleted.',
      confirmLabel: 'Delete category',
      onConfirm: () => {
        this.closeDialog();
        delete this.S.categories[c.id];
        Object.values(this.S.boards).forEach((b) => { if (b.categoryId === c.id) b.categoryId = null; });
        this.setNavCollapsed('cat:' + c.id, false, true);
        this._undoLabel = 'Delete ' + c.name;
        this.touch();
        this.pushToast({ title: c.name + ' deleted', actionLabel: 'Undo', onAction: () => this.undoLast() });
      },
    });
  }
  /** Re-orders a category before `beforeId` (another section id: 'cat:<id>'; null = last). */
  moveCategory(cid, beforeSection) {
    if (!this.canOrganise()) return;
    const S = this.S;
    const c = (S.categories || {})[cid];
    if (!c) return;
    const list = categoriesOf(S).filter((x) => x.id !== cid);
    const before = beforeSection && beforeSection.indexOf('cat:') === 0 ? beforeSection.slice(4) : null;
    const { order, renumber } = placeAt(list, before, (x) => (typeof x.order === 'number' ? x.order : null));
    renumber.forEach(([id, o]) => { S.categories[id].order = o; });
    c.order = order;
    this.touch();
  }
  moveCategoryBy(c, delta) {
    const list = categoriesOf(this.S);
    const i = list.findIndex((x) => x.id === c.id);
    const j = i + delta;
    if (i < 0 || j < 0 || j >= list.length) return;
    const rest = list.filter((x) => x.id !== c.id);
    const before = delta < 0 ? list[j].id : (rest[j] ? rest[j].id : null);
    this.moveCategory(c.id, before ? 'cat:' + before : null);
  }
  categoryMenu(c) {
    const list = categoriesOf(this.S);
    const i = list.findIndex((x) => x.id === c.id);
    const key = 'cat:' + c.id;
    const shut = !!(this.S.prefs.navCollapsed || {})[key];
    if (!this.canOrganise()) return [{ label: shut ? 'Expand' : 'Collapse', icon: shut ? 'chevron-down' : 'chevron-up', onSelect: () => this.setNavCollapsed(key, !shut) }];
    return [
      { label: 'Rename category', icon: 'pencil', onSelect: () => this.openRenameCategory(c) },
      { label: shut ? 'Expand' : 'Collapse', icon: shut ? 'chevron-down' : 'chevron-up', onSelect: () => this.setNavCollapsed(key, !shut) },
      { label: 'Move up', icon: 'chevron-up', disabled: i <= 0, onSelect: () => this.moveCategoryBy(c, -1) },
      { label: 'Move down', icon: 'chevron-down', disabled: i < 0 || i >= list.length - 1, onSelect: () => this.moveCategoryBy(c, 1) },
      { separator: true },
      { label: 'New category', icon: 'plus', onSelect: () => this.openNewCategory() },
      { separator: true },
      { label: 'Delete category', icon: 'trash', tone: 'danger', onSelect: () => this.confirmDeleteCategory(c) },
    ];
  }
  /** Sidebar sections I've collapsed ('starred', 'boards', 'cat:<id>'), kept with my preferences. */
  setNavCollapsed(key, shut, quiet) {
    const cur = Object.assign({}, this.S.prefs.navCollapsed || {});
    if (!!cur[key] === !!shut) return;
    if (shut) cur[key] = true; else delete cur[key];
    this.S.prefs.navCollapsed = cur;
    if (!quiet) this.touch();
  }
  copyLink(t) {
    const url = location.origin + '/b/' + this.linkBoardOf(t) + '/t/' + t.id;
    if (navigator.clipboard) navigator.clipboard.writeText(url).catch(() => {});
    this.pushToast({ title: 'Link copied' });
  }
  /* ───────── one task on several boards (src/shared/placements) ───────── */
  /* A task's placements; the server only sends the ones on boards I can see. */
  placementsOf(taskId) { return placementsOfTask(Object.values(this.S.placements || {}), taskId); }
  placementOf(taskId, boardId) { return placementOn(Object.values(this.S.placements || {}), taskId, boardId); }
  /* The task as it shows on a board it's placed on: the same object, except its column, order and
     time in column, which are the placement's (and writes to them go to the placement). */
  placedView(t, p) {
    const own = { listId: 1, order: 1, listEnteredAt: 1 };
    return new Proxy(t, {
      get: (target, k) => (k === '_placement' ? p : own[k] ? p[k] : target[k]),
      set: (target, k, v) => { if (own[k]) p[k] = v; else target[k] = v; return true; },
    });
  }
  /* A task as it shows on a board: itself on its home board, its placement's view elsewhere. */
  taskOnBoard(id, boardId) {
    const t = this.S.tasks[id]; if (!t) return null;
    if (t.boardId === boardId) return t;
    const p = this.placementOf(id, boardId);
    return p ? this.placedView(t, p) : t;
  }
  /* Placements whose task is here and whose column still exists. */
  livePlacements(filter) {
    const S = this.S;
    return Object.values(S.placements || {}).filter((p) => filter(p) && S.tasks[p.taskId] && S.tasks[p.taskId].boardId !== p.boardId && S.lists[p.listId]);
  }
  /* Every task that shows on a board: its own, plus those placed on it. Each appears once. */
  boardTasks(b) {
    const S = this.S;
    const own = Object.values(S.tasks).filter((t) => t.boardId === b.id);
    return own.concat(this.livePlacements((p) => p.boardId === b.id).map((p) => this.placedView(S.tasks[p.taskId], p)));
  }
  /* The place after the last card in a column. Not the number of cards: taking one out of the middle
     leaves a gap, and counting would then put a new task above the last ones. */
  endOf(listId) { const cards = this.columnCards(listId); return cards.length ? Math.floor(cards[cards.length - 1].order) + 1 : 0; }
  /* The cards in one column, in order: the board's own tasks and tasks placed there share one order. */
  columnCards(listId) {
    const S = this.S;
    const own = Object.values(S.tasks).filter((x) => x.listId === listId && !x.archived);
    const placed = this.livePlacements((p) => p.listId === listId).filter((p) => !S.tasks[p.taskId].archived).map((p) => this.placedView(S.tasks[p.taskId], p));
    return own.concat(placed).sort((a, b) => a.order - b.order);
  }
  /* Completing a task moves its cards on other boards into those boards' completion lists too. */
  settlePlacements(t) {
    const S = this.S;
    for (const p of this.placementsOf(t.id)) {
      const b = S.boards[p.boardId];
      if (!b || !b.completionListId || !S.lists[b.completionListId] || p.listId === b.completionListId) continue;
      p.order = this.endOf(b.completionListId);
      p.listId = b.completionListId;
      p.listEnteredAt = Date.now();
    }
  }
  /* The board a link to the task opens on: its home, or (home private to me) a board it's placed on. */
  linkBoardOf(t) {
    const home = this.S.boards[t.boardId];
    if (home && !home.stub) return t.boardId;
    const p = this.placementsOf(t.id)[0];
    return p ? p.boardId : t.boardId;
  }
  /* The name of a task's home board for this viewer, or null when it's private to them. */
  homeNameOf(t) {
    const home = this.S.boards[t.boardId];
    return home && !home.stub ? home.name : null;
  }
  /* "Also show on…": puts the task in a column of another board (Pro). */
  canPlace() { return planOf((this.S.workspaces[this.S.currentWorkspaceId] || {}).plan).features.reports && this.T.roleOf(this.S, this.S.session.userId) !== 'guest'; }
  placeTask(id, boardId, listId) {
    const S = this.S; const t = S.tasks[id]; const b = S.boards[boardId]; const l = S.lists[listId];
    if (!t || !b || !l || t.boardId === boardId || this.placementOf(id, boardId)) return false;
    if (!S.placements) S.placements = {};
    const pid = this.T.uid('pl');
    S.placements[pid] = { id: pid, taskId: id, boardId, listId, order: this.endOf(listId), createdBy: S.session.userId, createdAt: Date.now(), listEnteredAt: Date.now() };
    return true;
  }
  unplaceTask(pid) {
    const p = (this.S.placements || {})[pid]; if (!p) return;
    const b = this.S.boards[p.boardId];
    delete this.S.placements[pid];
    this._undoLabel = 'Remove from ' + (b ? b.name : 'board');
    this.touch();
    const r = this.state.route;
    if (r.name === 'board' && r.boardId === p.boardId && r.taskId === p.taskId) this.go('/b/' + p.boardId);
    this.pushToast({ title: 'No longer shows on ' + (b ? b.name : 'that board'), actionLabel: 'Undo', onAction: () => this.undoLast() });
  }

  /* Opens a task. `focus` scrolls it to what you came for and flashes it (AppEffects): a comment
     ('c-<id>'), an activity entry ('a-<id>', on the Activity tab), or a field ('tf-assignees', 'tf-due'). */
  openTask(t, focus) {
    if (focus) this.setUI({ taskFocus: focus, taskTab: /^a-/.test(focus) ? 'activity' : 'overview' });
    const r = this.state.route;
    // On a board the task shows on (its home, or a placement there), it opens over that board.
    if (r.name === 'board' && (r.boardId === t.boardId || this.placementOf(t.id, r.boardId))) { this.go('/b/' + r.boardId + '/t/' + t.id); return; }
    this.setUI({ openTaskId: t.id });
  }

  /* ───────── lists ───────── */
  addList(boardId, name) {
    const T = this.T; const b = this.S.boards[boardId];
    const id = T.uid('l');
    this.S.lists[id] = { id, boardId, name: name || 'New list', order: b.listOrder.length, archived: false };
    b.listOrder = b.listOrder.concat([id]);
    this.touch();
  }
  renameList(id, name) { this.S.lists[id].name = name; this.touch(); }
  moveList(boardId, listId, delta) {
    const b = this.S.boards[boardId];
    const order = b.listOrder.slice();
    const i = order.indexOf(listId);
    const j = i + delta;
    if (i < 0 || j < 0 || j >= order.length) return;
    order.splice(j, 0, order.splice(i, 1)[0]);
    b.listOrder = order;
    this.touch();
  }
  dropListBefore(boardId, targetId, draggedId) {
    const b = this.S.boards[boardId];
    if (!b || !draggedId || draggedId === targetId) return;
    const order = b.listOrder.filter((x) => x !== draggedId);
    const at = order.indexOf(targetId);
    order.splice(at < 0 ? order.length : at, 0, draggedId);
    b.listOrder = order;
    this.touch();
    const moved = this.S.lists[draggedId];
    if (moved) this.pushToast({ tone: 'success', title: moved.name + ' moved' });
  }
  archiveList(boardId, listId) {
    const b = this.S.boards[boardId];
    const l = this.S.lists[listId];
    const tasks = Object.values(this.S.tasks).filter((t) => t.listId === listId && !t.archived);
    l.archived = true;
    b.listOrder = b.listOrder.filter((x) => x !== listId);
    tasks.forEach((t) => { t.archived = true; t.archivedWithList = listId; });
    this.touch();
    this.pushToast({
      title: 'List archived', undo: true,
      undoAction: () => {
        l.archived = false;
        b.listOrder = b.listOrder.concat([listId]);
        tasks.forEach((t) => { t.archived = false; delete t.archivedWithList; });
        this.touch();
        this.pushToast({ tone: 'success', title: 'List restored' });
      },
    });
  }

  /* ───────── boards ───────── */
  duplicateBoard(id, withTasks) {
    const T = this.T; const src = this.S.boards[id];
    const nid = T.uid('b');
    const listMap = {};
    const listIds = src.listOrder.map((lid, i) => {
      const nl = T.uid('l');
      listMap[lid] = nl;
      this.S.lists[nl] = { id: nl, boardId: nid, name: this.S.lists[lid].name, order: i, archived: false };
      return nl;
    });
    const labelMap = {};
    const labels = src.labels.map((l) => { const nl = { id: T.uid('lb'), name: l.name, tone: l.tone }; labelMap[l.id] = nl.id; return nl; });
    // The copy keeps the icon and gets a colour of its own, so the two tell apart.
    const auto = this.autoBoardLook(src.wsId);
    this.S.boards[nid] = Object.assign({}, src, {
      id: nid, name: src.name + ' (copy)', archived: false, categoryId: src.categoryId || null, sidebarOrder: null, color: auto.color, icon: src.icon || auto.icon,
      creatorId: this.S.session.userId, memberIds: src.memberIds.slice(),
      labels, listOrder: listIds, completionListId: listMap[src.completionListId] || listIds[listIds.length - 1],
      createdAt: Date.now(),
    });
    if (withTasks) {
      Object.values(this.S.tasks).filter((t) => t.boardId === id && !t.archived).forEach((t) => {
        const c = JSON.parse(JSON.stringify(t));
        c.id = T.uid('t'); c.key = this.nextKey(); c.boardId = nid; c.listId = listMap[t.listId];
        c.labelIds = (t.labelIds || []).map((x) => labelMap[x]).filter(Boolean);
        c.comments = [];
        c.activity = [{ id: T.uid('a'), userId: this.S.session.userId, text: 'copied this from ' + src.name, at: Date.now() }];
        c.checklists = (t.checklists || []).map((cc) => ({ id: T.uid('cl'), title: cc.title, items: cc.items.map((i) => ({ id: T.uid('ci'), text: i.text, done: i.done })) }));
        c.attachments = (t.attachments || []).map((a) => Object.assign({}, a, { id: T.uid('f') }));
        c.coverAttachmentId = null;
        c.seriesId = null; c.occurrenceDate = null;
        c.timeLogs = []; c.timer = null; c.clientApproval = null; // as in duplicateTask
        this.S.tasks[c.id] = c;
      });
    }
    this.closeDialog();
    this.touch();
    this.pushToast({ tone: 'success', title: 'Board duplicated' });
    this.go('/b/' + nid);
  }
  archiveBoard(id) {
    const b = this.S.boards[id];
    b.archived = true;
    this.closeDialog();
    this.touch();
    this.go('/boards');
    this.pushToast({
      title: 'Board archived', undo: true,
      undoAction: () => { b.archived = false; this.touch(); this.pushToast({ tone: 'success', title: 'Board restored' }); },
    });
  }

  /* ── profile pictures ──
     The file is read as a data URL, framed in a round stage (pan + zoom), then
     drawn through a canvas so what gets saved is the visible 192px crop. */
  avSubject() {
    const ui = this.state.ui;
    if (!ui.avUser) return null;
    return ui.avKind === 'ws' ? this.S.workspaces[ui.avUser] : this.S.users[ui.avUser];
  }
  openWsAvatarDialog(wsId) {
    const w = this.S.workspaces[wsId];
    if (!w) return;
    this.setUI({ avKind: 'ws', avUser: wsId, avSrc: w.avatar || null, avZoom: 1, avX: 0, avY: 0, avNat: null });
    this.openDialog({
      kind: 'avatar', title: 'Workspace picture',
      description: 'Shown wherever ' + w.name + ' appears.',
      width: 460,
      fields: [{ type: 'avatar' }],
      confirmLabel: 'Save picture',
      onConfirm: () => this.saveAvatar(),
    });
  }
  openAvatarDialog(userId) {
    const u = this.S.users[userId];
    if (!u) return;
    this.setUI({ avKind: 'user', avUser: userId, avSrc: u.avatar || null, avZoom: 1, avX: 0, avY: 0, avNat: null });
    this.openDialog({
      kind: 'avatar', title: u.id === this.S.session.userId ? 'Your profile picture' : 'Profile picture for ' + u.name,
      description: 'Drag to position, zoom to fit.',
      width: 460,
      fields: [{ type: 'avatar' }],
      confirmLabel: 'Save picture',
      onConfirm: () => this.saveAvatar(),
    });
  }
  onAvatarFile(file) {
    if (!file) return;
    if (!/^image\//.test(file.type)) { this.pushToast({ tone: 'error', title: "That file isn't an image", description: 'Pick a PNG, JPEG, or WebP.' }); return; }
    if (file.size > 6 * 1024 * 1024) { this.pushToast({ tone: 'error', title: 'That image is too large', description: 'Use one under 6 MB.' }); return; }
    const fr = new FileReader();
    fr.onload = () => {
      const img = new Image();
      img.onload = () => this.setUI({ avSrc: fr.result, avNat: { w: img.naturalWidth, h: img.naturalHeight }, avZoom: 1, avX: 0, avY: 0 });
      img.onerror = () => this.pushToast({ tone: 'error', title: "Couldn't read that image" });
      img.src = fr.result;
    };
    fr.onerror = () => this.pushToast({ tone: 'error', title: "Couldn't read that file" });
    fr.readAsDataURL(file);
  }
  avatarGeom() {
    const ui = this.state.ui;
    const ST = 260;
    const nat = ui.avNat || { w: 1, h: 1 };
    const base = ST / Math.min(nat.w, nat.h);
    const scale = base * (ui.avZoom || 1);
    const w = nat.w * scale; const h = nat.h * scale;
    const maxX = Math.max(0, (w - ST) / 2); const maxY = Math.max(0, (h - ST) / 2);
    const x = Math.max(-maxX, Math.min(maxX, ui.avX || 0));
    const y = Math.max(-maxY, Math.min(maxY, ui.avY || 0));
    return { ST, nat, scale, w, h, x, y };
  }
  avStart(e) {
    const g = this.avatarGeom();
    this._av = { px: e.clientX, py: e.clientY, x: g.x, y: g.y };
    const move = (ev) => {
      if (!this._av) return;
      this.setUI({ avX: this._av.x + (ev.clientX - this._av.px), avY: this._av.y + (ev.clientY - this._av.py) });
    };
    const up = () => {
      this._av = null;
      window.removeEventListener('pointermove', move);
      window.removeEventListener('pointerup', up);
    };
    window.addEventListener('pointermove', move);
    window.addEventListener('pointerup', up);
  }
  saveAvatar() {
    const ui = this.state.ui;
    const u = this.avSubject();
    if (!u) { this.closeDialog(); return; }
    if (!ui.avSrc) { this.pushToast({ tone: 'error', title: 'Pick an image first' }); return; }
    if (!ui.avNat) { u.avatar = ui.avSrc; this.closeDialog(); this.touch(); return; }
    const g = this.avatarGeom();
    const OUT = 192; const k = OUT / g.ST;
    const img = new Image();
    img.onload = () => {
      try {
        const c = document.createElement('canvas');
        c.width = OUT; c.height = OUT;
        const ctx = c.getContext('2d');
        ctx.fillStyle = '#fff';
        ctx.fillRect(0, 0, OUT, OUT);
        ctx.drawImage(img, (OUT / 2 + g.x * k) - (g.w * k) / 2, (OUT / 2 + g.y * k) - (g.h * k) / 2, g.w * k, g.h * k);
        u.avatar = c.toDataURL('image/jpeg', 0.82);
        this.closeDialog();
        this.touch();
        this.pushToast({ tone: 'success', title: 'Picture saved' });
      } catch (err) {
        this.pushToast({ tone: 'error', title: "Couldn't save that crop", description: 'Try a different image.' });
      }
    };
    img.src = ui.avSrc;
  }
  removeAvatar(userId, kind) {
    const k = kind || this.state.ui.avKind || 'user';
    const id = userId || this.state.ui.avUser;
    const u = k === 'ws' ? this.S.workspaces[id] : this.S.users[id];
    if (!u) return;
    delete u.avatar;
    this.setUI({ avSrc: null, avNat: null, avZoom: 1, avX: 0, avY: 0 });
    this.touch();
    this.pushToast({ title: 'Picture removed' });
  }

  /* ── workspaces ── */
  switchWorkspace(id) {
    if (!this.S.workspaces[id]) return;
    this.S.currentWorkspaceId = id;
    this.touch();
    if (this.props.onWorkspace) this.props.onWorkspace(id);
    this.go('/home');
    this.pushToast({ title: 'Now in ' + this.S.workspaces[id].name });
  }
  openNewWorkspace() {
    this.setUI({ nwName: '', nwTz: (this.S.workspaces[this.S.currentWorkspaceId] || {}).timezone || guessTimeZone() });
    const build = () => ({
      kind: 'newws', title: 'New workspace', width: 460,
      fields: [
        { type: 'text', label: 'Workspace name', value: this.state.ui.nwName || '', placeholder: 'Northlight Studio', onChange: (e) => { this.setUI({ nwName: e.target.value }); this.openDialog(build); } },
        { type: 'select', label: 'Time zone', value: this.state.ui.nwTz || guessTimeZone(), options: timeZoneOptions(this.state.ui.nwTz), onChange: (v) => { this.setUI({ nwTz: v }); this.openDialog(build); } },
      ],
      confirmLabel: 'Create workspace',
      onConfirm: () => this.createWorkspace(),
    });
    this.openDialog(build);
  }
  openJobTitle(userId) {
    const u = this.S.users[userId];
    if (!u) return;
    this.setUI({ jtValue: u.title || '' });
    const build = () => ({
      kind: 'jobtitle', title: u.id === this.S.session.userId ? 'Your job title' : u.name + "'s job title", width: 440,
      fields: [{ type: 'text', label: 'Job title', value: this.state.ui.jtValue || '', placeholder: 'Design lead', onChange: (e) => { this.setUI({ jtValue: e.target.value }); this.openDialog(build); } }],
      confirmLabel: 'Save title',
      onConfirm: () => {
        u.title = (this.state.ui.jtValue || '').trim();
        this.closeDialog();
        this.touch();
        this.pushToast({ tone: 'success', title: 'Job title saved' });
      },
    });
    this.openDialog(build);
  }
  createWorkspace() {
    const T = this.T; const name = (this.state.ui.nwName || '').trim();
    if (!name) { this.pushToast({ tone: 'error', title: 'Give the workspace a name' }); return; }
    const id = T.uid('ws');
    const meId = this.S.session.userId;
    this.S.workspaces[id] = {
      id, name, icon: name.slice(0, 1).toUpperCase(),
      timezone: this.state.ui.nwTz || guessTimeZone(),
      defaultVisibility: 'workspace', ownerId: meId,
      roles: { [meId]: 'owner' }, memberIds: [meId], taskSeq: 1,
    };
    this.S.currentWorkspaceId = id;
    this.closeDialog();
    this.touch();
    this.go('/boards');
    this.pushToast({ tone: 'success', title: name + ' created' });
  }
  leaveWorkspace(id) {
    const ws = this.S.workspaces[id]; const meId = this.S.session.userId;
    if (!ws || ws.ownerId === meId) return;
    this.openDialog({
      kind: 'confirm', tone: 'danger', title: 'Leave ' + ws.name + '?',
      description: 'You lose access to its boards.',
      confirmLabel: 'Leave workspace',
      onConfirm: () => {
        ws.memberIds = ws.memberIds.filter((x) => x !== meId);
        delete ws.roles[meId];
        Object.values(this.S.boards).forEach((b) => { if (b.wsId === id) b.memberIds = b.memberIds.filter((x) => x !== meId); });
        if (this.S.currentWorkspaceId === id) {
          const mine = Object.values(this.S.workspaces).filter((w) => w.memberIds.indexOf(meId) >= 0);
          this.S.currentWorkspaceId = mine.length ? mine[0].id : null;
        }
        this.closeDialog();
        this.touch();
        this.go(this.S.currentWorkspaceId ? '/home' : '/settings/my-account');
        this.pushToast({ title: 'You left ' + ws.name });
      },
    });
  }
  acceptInvitation(invId) {
    this.props.api.acceptInvitation({ invitationId: invId }).then(({ wsId }) => {
      this.S.currentWorkspaceId = wsId;
      if (this.props.onWorkspace) this.props.onWorkspace(wsId);
      this.go('/home');
      const ws = this.S.workspaces[wsId];
      this.pushToast({ tone: 'success', title: 'You joined ' + (ws ? ws.name : 'the workspace') });
    }).catch((err) => this.pushToast({ tone: 'error', title: "Couldn't join", description: errorText(err) }));
  }
  /* Settings → Data: the whole workspace as a Taskeni export (features/dataTransfer, convex/dataExport). */
  exportData() { DT.exportWorkspace(this); }

  /* ───────── drag and drop ─────────
     Pointer-driven rather than HTML5 native: native drag gives a pale ghost image,
     no live reordering, and no control over motion. Here the lifted card is a fixed
     overlay following the pointer, the gap it will land in is a real placeholder in
     the column, and the cards it displaces move with a FLIP transition. */
  reduceMotion() {
    try { return window.matchMedia('(prefers-reduced-motion: reduce)').matches; } catch (e) { return false; }
  }
  pressStart(e, kind, id, listId, fromISO) {
    if (e.pointerType === 'mouse' && e.button !== 0) return;
    if (e.target.closest && e.target.closest('button, a, input, textarea, [role="menuitem"]')
      && !e.currentTarget.contains(e.target.closest('[data-card], [data-list-handle]'))) { /* let controls win */ }
    const el = e.currentTarget;
    const r = el.getBoundingClientRect();
    // A row as wide as the page lifts as an ordinary card, held near its top left corner.
    const wide = kind === 'task' && r.width > 420;
    this._press = {
      kind, id, listId, fromISO: fromISO ? (this.dayAt(e.clientX, e.clientY) || { getAttribute: () => fromISO }).getAttribute('data-drop-date') : null, started: false, moved: 0,
      startX: e.clientX, startY: e.clientY,
      grabDX: wide ? 24 : e.clientX - r.left, grabDY: wide ? 18 : e.clientY - r.top,
      w: wide ? 296 : r.width, h: r.height, origin: { left: r.left, top: r.top },
      touch: e.pointerType !== 'mouse', at: Date.now(), maxDist: 0,
    };
    this._ptr = { x: e.clientX, y: e.clientY };
    window.addEventListener('pointermove', this._onMove, { passive: false });
    window.addEventListener('pointerup', this._onUp);
    window.addEventListener('pointercancel', this._onCancel);
    if (this._press.touch) {
      /* Touch: hold before lifting, so a flick still scrolls the board. */
      this._holdTimer = setTimeout(() => { if (this._press && !this._press.started) this.beginDrag(); }, 240);
    }
  }
  beginDrag() {
    const p = this._press; if (!p) return;
    p.started = true;
    document.body.classList.add('tk-dragging');
    this.setState({
      drag: {
        kind: p.kind, id: p.id, active: true, listId: p.listId, index: null, dateISO: null, lane: p.kind === 'task' ? this.laneOfTask(p.id) : null,
        x: this._ptr.x - p.grabDX, y: this._ptr.y - p.grabDY,
        w: p.w, h: p.h, phase: 'drag',
      },
    });
    this._raf = requestAnimationFrame(this._onFrame);
  }
  dragMove(e) {
    const p = this._press; if (!p) return;
    this._ptr = { x: e.clientX, y: e.clientY };
    this._ptrMovedAt = Date.now();
    const dist = Math.hypot(e.clientX - p.startX, e.clientY - p.startY);
    p.maxDist = Math.max(p.maxDist || 0, dist);
    if (!p.started) {
      if (p.touch) { if (dist > 10) this.cancelPress(); return; }
      if (dist < 4) return;
      this.beginDrag();
    }
    e.preventDefault();
    const d = this.state.drag; if (!d) return;
    const next = { x: e.clientX - p.grabDX, y: e.clientY - p.grabDY };
    const hit = this.hitTest(e.clientX, e.clientY, p);
    const changed = hit.listId !== d.listId || hit.index !== d.index || hit.dateISO !== d.dateISO || (hit.lane !== undefined && hit.lane !== d.lane);
    if (changed) this.snapshotCards();
    this.setState({ drag: Object.assign({}, d, next, hit) });
  }
  dayAt(x, y) { return document.elementsFromPoint(x, y).find((n) => n.hasAttribute('data-drop-date')) || null; }
  hitTest(x, y, p) {
    const el = document.elementFromPoint(x, y);
    if (!el || !el.closest) return { listId: p.kind === 'task' ? this.state.drag.listId : null, index: this.state.drag.index, dateISO: null };
    // A bar can lie over several days: the day is the cell under the pointer, not the one the bar starts in.
    const dateEl = this.dayAt(x, y) || el.closest('[data-drop-date]');
    if (dateEl && p.kind === 'task') return { listId: this.state.drag.listId, index: this.state.drag.index, dateISO: dateEl.getAttribute('data-drop-date') };
    const listEl = el.closest('[data-drop-list]');
    if (!listEl) return { listId: this.state.drag.listId, index: this.state.drag.index, dateISO: null };
    const listId = listEl.getAttribute('data-drop-list');
    if (p.kind === 'list') return { listId, index: null, dateISO: null };
    // Swimlanes: each cell is a drop target for its column and lane (features/board/Swimlanes).
    const laneAttr = listEl.getAttribute('data-drop-lane');
    const lane = laneAttr == null ? undefined : laneAttr;
    const cards = Array.prototype.slice.call(listEl.querySelectorAll('[data-card]'))
      .filter((c) => c.getAttribute('data-card') !== p.id);
    let index = cards.length;
    for (let i = 0; i < cards.length; i++) {
      const r = cards[i].getBoundingClientRect();
      if (y < r.top + r.height / 2) { index = i; break; }
    }
    const idAt = (i) => (cards[i] ? cards[i].getAttribute('data-card') : null);
    const at = { listId, index, dateISO: null, beforeId: idAt(index), afterId: idAt(index - 1) };
    return lane === undefined ? at : { ...at, lane };
  }
  /* Where a drop lands in the whole list. The cards on screen may be a filtered few, so it goes by
     the card it was dropped above (or below), not by counting the visible ones. */
  dropIndex(d) {
    const ids = this.columnCards(d.listId).map((x) => x.id).filter((id) => id !== d.id);
    if (d.beforeId && ids.includes(d.beforeId)) return ids.indexOf(d.beforeId);
    if (d.afterId && ids.includes(d.afterId)) return ids.indexOf(d.afterId) + 1;
    return d.index;
  }
  /* Edge auto-scroll: the board sideways, the page vertically. */
  dragFrame() {
    const p = this._press;
    if (!p || !p.started) return;
    if (Date.now() - (this._ptrMovedAt || 0) > 1400) { this._raf = requestAnimationFrame(this._onFrame); return; }
    const board = document.querySelector('.tkboard');
    const inner = document.querySelector('.tkscroll.tkpage');
    const page = inner && inner.scrollHeight > inner.clientHeight ? inner : document.querySelector('main > .tkscroll');
    const EDGE = 76; const RATE = 16;
    if (board) {
      const r = board.getBoundingClientRect();
      if (this._ptr.x > r.right - EDGE) board.scrollLeft += RATE;
      else if (this._ptr.x < r.left + EDGE) board.scrollLeft -= RATE;
    }
    const col = document.elementFromPoint(this._ptr.x, this._ptr.y);
    const scroller = col && col.closest ? (col.closest('[data-drop-list] .tkscroll') || col.closest('[data-lanes]')) : null;
    const vert = scroller || page;
    if (vert) {
      const r = vert.getBoundingClientRect();
      if (this._ptr.y > r.bottom - EDGE) vert.scrollTop += RATE;
      else if (this._ptr.y < r.top + EDGE) vert.scrollTop -= RATE;
    }
    this._raf = requestAnimationFrame(this._onFrame);
  }
  /* The pointer went up. A touch that lifted a card (held 240ms) but never moved and let go soon
     is a slow tap, not a drag: it opens the task like a quick tap does. Otherwise the drag ends,
     and the click that follows a real drag doesn't open anything (guardClick). */
  pointerUp() {
    const p = this._press;
    if (p && p.touch && p.started && (p.maxDist || 0) < 10 && Date.now() - (p.at || 0) < 700) {
      this.cancelPress();
      this.suppressClick();
      if (p.kind === 'task' && this.S && this.S.tasks[p.id]) this.openTask(this.S.tasks[p.id]);
      return;
    }
    const started = !!(p && p.started);
    this.dragEnd();
    if (started) this.suppressClick();
  }
  /* The click that arrives right after a pointer-up this code already handled. */
  suppressClick() {
    this._justDragged = true;
    setTimeout(() => { this._justDragged = false; }, 60);
  }
  dragEnd() {
    const p = this._press;
    this.clearPressListeners();
    if (!p) return;
    if (!p.started) { this._press = null; return; }
    const d = this.state.drag;
    this._press = null;
    if (!d) { document.body.classList.remove('tk-dragging'); return; }
    const commit = () => {
      document.body.classList.remove('tk-dragging');
      this.setState({ drag: null });
      if (d.kind === 'list') {
        if (d.listId && d.listId !== d.id) this.dropListBefore(this.state.route.boardId, d.listId, d.id);
        return;
      }
      const t = this.S.tasks[d.id];
      if (!t) return;
      if (d.dateISO) { this.rescheduleTask(t, d.dateISO, p.fromISO); return; }
      const dropList = d.listId ? this.S.lists[d.listId] : null;
      if (d.listId && d.lane != null && this.laneBy(this.S.boards[dropList ? dropList.boardId : t.boardId]) !== 'none') { this.moveTaskToLane(d.id, d.listId, d.lane, d.index); return; }
      if (d.listId) this.moveTask(d.id, d.listId, this.dropIndex(d));
    };
    /* Settle: fly the lifted card into the gap it reserved, then commit. */
    const slot = d.kind === 'task' ? document.querySelector('[data-placeholder="' + d.id + '"]') : null;
    if (this.reduceMotion() || !slot) { commit(); return; }
    const r = slot.getBoundingClientRect();
    this.setState({ drag: Object.assign({}, d, { phase: 'settle', x: r.left, y: r.top }) });
    setTimeout(commit, 190);
  }
  cancelPress() {
    this.clearPressListeners();
    if (this._press && this._press.started) document.body.classList.remove('tk-dragging');
    this._press = null;
    this.setState({ drag: null });
  }
  clearPressListeners() {
    clearTimeout(this._holdTimer);
    if (this._raf) cancelAnimationFrame(this._raf);
    this._raf = null;
    window.removeEventListener('pointermove', this._onMove);
    window.removeEventListener('pointerup', this._onUp);
    window.removeEventListener('pointercancel', this._onCancel);
  }
  /* FLIP — measure before the reorder, invert, then release. */
  snapshotCards() {
    const rects = {};
    Array.prototype.forEach.call(document.querySelectorAll('[data-card], [data-placeholder]'), (el) => {
      const id = el.getAttribute('data-card') || 'ph:' + el.getAttribute('data-placeholder');
      rects[id] = el.getBoundingClientRect();
    });
    this._rects = rects;
  }
  /* Preferences the styles and the date picker read from <html>. */
  applyPrefs() {
    if (!this.S || typeof document === 'undefined') return;
    const d = document.documentElement.dataset;
    const density = this.S.prefs.density === 'compact' ? 'compact' : 'roomy';
    const week = String(this.weekStart());
    if (d.density !== density) d.density = density;
    if (d.weekStart !== week) d.weekStart = week;
  }
  /* 1: weeks start on Monday (the default, as in timesheets and reports). 0: on Sunday. */
  weekStart() { return this.S && this.S.prefs.weekStart === 'sunday' ? 0 : 1; }
  componentDidUpdate(prevProps) {
    this.applyPrefs();
    if (this._engine) this._engine.changed();
    if (prevProps.data !== this.props.data) {
      this.ingest();
      // Live again after starting from the data saved on this device: send what waited.
      if (!this.props.data.offline && this._liveWaiters) {
        const waiters = this._liveWaiters;
        this._liveWaiters = null;
        waiters.forEach((go) => go());
      }
    }
    /* FLIP — measure before the reorder, invert, then release. */
    const prev = this._rects;
    if (!prev) return;
    this._rects = null;
    if (this.reduceMotion()) return;
    Array.prototype.forEach.call(document.querySelectorAll('[data-card], [data-placeholder]'), (el) => {
      const id = el.getAttribute('data-card') || 'ph:' + el.getAttribute('data-placeholder');
      const was = prev[id];
      if (!was) return;
      const now = el.getBoundingClientRect();
      const dx = was.left - now.left; const dy = was.top - now.top;
      if (Math.abs(dx) < 1 && Math.abs(dy) < 1) return;
      el.style.transition = 'none';
      el.style.transform = 'translate3d(' + dx + 'px,' + dy + 'px,0)';
      requestAnimationFrame(() => {
        el.style.transition = 'transform 230ms var(--ease-standard)';
        el.style.transform = 'translate3d(0,0,0)';
      });
    });
  }
  /* A drag just happened, so the click that follows it should not open the task. */
  guardClick(fn) {
    return () => {
      if (this._press && this._press.started) return;
      if (this._justDragged) return;
      fn();
    };
  }

  /* ───────── view models ───────── */
  labelsOf(t) {
    const b = this.S.boards[t.boardId]; if (!b) return [];
    return (t.labelIds || []).map((id) => b.labels.find((l) => l.id === id)).filter(Boolean).map((l) => ({ label: l.name, tone: l.tone }));
  }
  attSrc(a) { return a.url || null; }
  cardVM(t) {
    const T = this.T; const today = this.S.demoDate;
    const items = (t.checklists || []).reduce((acc, c) => acc.concat(c.items), []);
    const doneN = items.filter((i) => i.done).length;
    const series = t.seriesId ? this.S.series[t.seriesId] : null;
    const cover = t.coverAttachmentId ? (t.attachments || []).find((a) => a.id === t.coverAttachmentId) : null;
    const coverSrc = cover ? this.attSrc(cover) : null;
    const drag = this.state.drag;
    // Stale-work signals, only on lists with "Flag tasks idle for more than N days" (src/shared/stale).
    const list = this.S.lists[t.listId];
    const now = this.nowMs();
    const idle = staleChip(t, list, now);
    const chips = idle ? [{ icon: 'clock', text: idle, title: 'In ' + list.name + ' for ' + daysInList(t, now) + ' days. This list flags tasks idle for more than ' + list.staleDays + (list.staleDays === 1 ? ' day.' : ' days.') }] : [];
    if (isSnoozed(t, today)) chips.unshift({ icon: 'moon', text: 'Until ' + T.fmtShort(t.snoozedUntil), title: 'Snoozed until ' + T.fmtLong(t.snoozedUntil) + '. It comes back to the board then.' });
    if (t.clientApproval) chips.unshift({ icon: APPROVAL_ICONS[t.clientApproval.state], text: APPROVAL_LABELS[t.clientApproval.state], title: t.clientApproval.answeredBy ? 'Answered by ' + t.clientApproval.answeredBy : undefined });
    // One task on several boards: a placed card names its home board; the home card says where else it shows.
    if (t._placement) chips.push(homeChip(this.homeNameOf(t)));
    else {
      const also = this.placementsOf(t.id).map((p) => this.S.boards[p.boardId]).filter((x) => x && !x.archived);
      if (also.length) chips.push({ icon: 'columns-3', text: also.length === 1 ? 'Also on ' + also[0].name : 'Also on ' + also.length + ' boards', title: 'The same task also shows on ' + also.map((x) => x.name).join(', ') + '.' });
    }
    return {
      id: t.id, key: t.key, title: t.title, done: t.done,
      chips, faded: isUntouched(t, list && list.staleDays, now),
      vote: this.votesOn(t) ? this.voteVM(t) : null,
      parent: parentLabel(this.S, t) || null,
      labels: this.labelsOf(t),
      assignees: (t.assigneeIds || []).map((id) => this.member(id)).filter(Boolean),
      assignee: (t.assigneeIds || []).length ? this.member(t.assigneeIds[0]) : null,
      priority: t.priority === 'none' ? null : t.priority,
      due: t.dueDate ? T.dueLabel(t.dueDate, today) : null,
      dueStatus: T.dueStatus(t.dueDate, today, t.done),
      comments: (t.comments || []).length || null,
      attachments: (t.attachments || []).length || null,
      checklist: items.length ? doneN + '/' + items.length : null,
      recurrence: series ? T.shortCadence(series.rule) : null,
      cover: coverSrc ? 'url(' + coverSrc + ')' : null,
      dragging: !!(drag && drag.kind === 'task' && drag.id === t.id),
      isPlaceholder: !!(drag && drag.kind === 'task' && drag.active && drag.id === t.id),
      showCard: !(drag && drag.kind === 'task' && drag.active && drag.id === t.id),
      onOpen: this.guardClick(() => this.openTask(t)),
      onToggle: () => this.toggleDone(t.id),
      onPointerDown: (e) => this.pressStart(e, 'task', t.id, t.listId),
      menu: this.taskMenu(t),
      menuTrigger: this.el('IconButton', { icon: 'ellipsis', label: 'Task actions for ' + t.title, variant: 'subtle', size: 'sm' }),
    };
  }
  taskMenu(t) {
    // A card placed on this board moves among this board's columns; the task's home stays.
    const p = t._placement || null;
    const b = this.S.boards[p ? p.boardId : t.boardId];
    const lists = b.listOrder.map((id) => this.S.lists[id]).filter(Boolean);
    const fx = (kind) => () => { if (this._fx) this._fx.open(kind, { ids: [t.id] }); };
    return [
      { section: 'Move to' },
    ].concat(lists.map((l) => ({
      label: l.name, icon: l.id === t.listId ? 'check' : 'arrow-right', disabled: l.id === t.listId,
      onSelect: () => this.moveTask(t.id, l.id),
    }))).concat([
      ...(t.homeHidden ? [] : [{ label: 'Move or copy to another board…', icon: 'columns-3', onSelect: fx('move') }]),
      ...(this.canPlace() && !isSubtask(this.S, t) && !t.homeHidden ? [{ label: 'Also show on…', icon: 'copy-plus', onSelect: fx('place') }] : []),
      ...(p ? [{ label: 'Remove from ' + b.name, icon: 'x', onSelect: () => this.unplaceTask(p.id) }] : []),
      { separator: true },
      { label: t.done ? 'Mark incomplete' : 'Mark complete', icon: 'circle-check', onSelect: () => this.toggleDone(t.id) },
      isSnoozed(t, this.S.demoDate)
        ? { label: 'Unsnooze (until ' + this.T.fmtShort(t.snoozedUntil) + ')', icon: 'moon', onSelect: () => FX.setSnooze(this, [t.id], null) }
        : { label: 'Snooze until…', icon: 'moon', onSelect: fx('snooze') },
      ...(!FX.canAskClient(this, t) ? [] : t.clientApproval && t.clientApproval.state === 'waiting'
        ? [{ label: 'Withdraw client approval', icon: 'x', onSelect: () => FX.clearApproval(this, t.id) }]
        : [{ label: 'Ask for client approval…', icon: 'circle-check', onSelect: fx('approval') }]),
      { label: 'Duplicate', icon: 'copy', onSelect: () => this.duplicateTask(t.id) },
      { label: 'Save as template', icon: 'layout-grid', onSelect: () => this.saveTemplate(t) },
      { label: 'Copy link', icon: 'link', onSelect: () => this.copyLink(t) },
      { label: 'Copy as brief', icon: 'copy', onSelect: () => FX.copyForAI(this, t.id) },
      // Archive and Trash belong to the home board; someone who sees it only here removes it from this board instead.
      ...(t.homeHidden ? [] : [
        { separator: true },
        { label: 'Archive', icon: 'folder', onSelect: () => this.archiveTask(t.id) },
        { label: 'Delete', icon: 'trash', tone: 'danger', onSelect: () => this.confirmDeleteTask(t) },
      ]),
    ]);
  }
  confirmDeleteTask(t) {
    this.openDialog({
      kind: 'confirm', tone: 'danger', title: 'Delete this task?',
      description: 'You can restore it for 30 days.',
      confirmLabel: 'Move to Trash', onConfirm: () => this.deleteTask(t.id),
    });
  }
  el(name, props, children) {
    const NS = DS;
    const C = NS[name] || (/^[a-z]/.test(name) ? name : null);
    if (!C) return null;
    return React.createElement(C, props, children);
  }

  /* ───────── swimlanes (src/shared/lanes, features/board/Swimlanes) ───────── */
  lanePref(b) { return (b && (this.S.prefs.lanes || {})[b.id]) || {}; }
  laneBy(b) { return b ? cleanLaneBy(this.lanePref(b).by, b) : 'none'; }
  setLanePref(b, patch) {
    const all = Object.assign({}, this.S.prefs.lanes || {});
    all[b.id] = Object.assign({}, this.lanePref(b), patch);
    this.S.prefs.lanes = all;
    this.touch();
  }
  laneOfTask(id) {
    const t = this.S.tasks[id]; if (!t) return null;
    const b = this.S.boards[t.boardId]; const by = this.laneBy(b);
    return by === 'none' ? null : laneKeyOf(t, by, b);
  }
  laneControl(b) {
    const by = this.laneBy(b);
    const choices = laneChoices(b);
    const cur = choices.find((c) => c[0] === by) || choices[0];
    return {
      trigger: this.el('Button', { variant: by === 'none' ? 'secondary' : 'primary', size: 'bar', iconLeft: 'rows-3' }, by === 'none' ? 'Rows' : 'Rows: ' + cur[1]),
      menu: [{ section: 'Group rows by' }].concat(choices.map(([k, l]) => ({ label: l, icon: k === by ? 'check' : undefined, onSelect: () => this.setLanePref(b, { by: k, collapsed: [] }) }))),
    };
  }
  /* The lanes for the board view: one row per value, a cell per column. Cards come from cardVM, so
     idle chips, votes and snoozed hiding work as in columns; `shown` already has the filters applied. */
  lanesVM(b, shown, lists) {
    const S = this.S; const ui = this.state.ui; const drag = this.state.drag;
    const by = this.laneBy(b);
    if (by === 'none') return null;
    const collapsed = new Set(this.lanePref(b).collapsed || []);
    const people = Object.values(S.users).map((u) => ({ id: u.id, name: u.name }));
    const lanes = lanesFor(by, b, shown, people);
    const dragging = drag && drag.kind === 'task' && drag.active && !drag.dateISO ? drag : null;
    const byLane = groupByLane(shown, by, b);
    const sortVotes = !!b.votes && ui.boardSort === 'votes' && !dragging;
    const listIds = lists.map((l) => l.id);
    const several = by === 'assignee' ? 'A task with several assignees shows in the row of its first assignee.' : by === 'label' ? 'A task with several labels shows in the row of its first label.' : '';
    this._laneCells = {};
    const rows = lanes.map((ln) => {
      const laneTasks = byLane.get(ln.key) || [];
      const isCollapsed = collapsed.has(ln.key);
      const cells = isCollapsed ? [] : listIds.map((lid) => {
        let inCell = laneTasks.filter((t) => t.listId === lid).sort((a, c) => a.order - c.order);
        if (dragging) inCell = inCell.filter((t) => t.id !== dragging.id);
        this._laneCells[lid + '|' + ln.key] = inCell.map((t) => t.id);
        if (dragging && dragging.listId === lid && dragging.lane === ln.key) {
          const dt = this.taskOnBoard(dragging.id, b.id);
          if (dt) inCell.splice(Math.max(0, Math.min(dragging.index == null ? inCell.length : dragging.index, inCell.length)), 0, dt);
        }
        if (sortVotes) inCell = sortByVotes(inCell, S.votes || {});
        const composing = ui.composerList === lid && ui.composerLane === ln.key;
        const save = (keepOpen) => {
          const title = (this.state.ui.composerText || '').trim();
          if (!title) { if (!keepOpen) this.setUI({ composerList: null, composerLane: null }); return; }
          const id = this.addTask(b.id, lid, title, true);
          const t = S.tasks[id];
          const patch = laneChange(t, by, ln.key, b);
          if (patch) Object.assign(t, patch);
          this.touch();
          this.setUI({ composerText: '', composerList: lid, composerLane: ln.key });
        };
        return {
          id: lid, lane: ln.key, cards: inCell.map((t) => this.cardVM(t)),
          isOver: !!(dragging && dragging.listId === lid && dragging.lane === ln.key),
          composing,
          addLabel: 'Add task to ' + ((S.lists[lid] || {}).name || 'list') + ' in ' + ln.name,
          onAdd: () => this.setUI({ composerList: lid, composerLane: ln.key, composerText: '' }),
          onComposerChange: (e) => this.setUI({ composerText: e.target.value }),
          onComposerSave: () => save(false),
          onComposerCancel: () => this.setUI({ composerList: null, composerLane: null, composerText: '' }),
          onComposerKey: (e) => {
            if (e.nativeEvent && e.nativeEvent.isComposing) return;
            if (e.key === 'Enter' && !e.shiftKey) { e.preventDefault(); save(true); }
            else if (e.key === 'Escape') { e.preventDefault(); this.setUI({ composerList: null, composerLane: null, composerText: '' }); }
          },
        };
      });
      const sum = this.listTotal(b, laneTasks);
      return {
        key: ln.key, name: ln.name, tone: ln.tone || null, person: ln.userId ? this.member(ln.userId) : null, empty: ln.key === LANE_NONE,
        count: laneTasks.length, total: sum ? sum.text : '', totalTip: sum ? sum.tip : '',
        collapsed: isCollapsed, tip: several,
        onToggle: () => {
          const next = new Set(collapsed);
          if (next.has(ln.key)) next.delete(ln.key); else next.add(ln.key);
          this.setLanePref(b, { collapsed: [...next] });
        },
        cells,
      };
    });
    return { by, rows, columns: lists };
  }
  /* A card dropped in a lane cell: it takes that lane's value, then moves to the column and the
     spot among the cell's cards (a cell's index is turned into the column's order). */
  moveTaskToLane(id, listId, laneKey, cellIndex) {
    const t = this.S.tasks[id]; if (!t) return;
    // The lanes are the board being looked at, which may be one the task is only placed on.
    const l = this.S.lists[listId];
    const b = this.S.boards[l ? l.boardId : t.boardId]; const by = this.laneBy(b);
    const cell = (this._laneCells || {})[listId + '|' + laneKey] || [];
    const siblings = this.columnCards(listId).filter((x) => x.id !== id).map((x) => x.id);
    const at = cellIndex == null ? cell.length : Math.max(0, Math.min(cellIndex, cell.length));
    let index;
    if (cell[at]) index = siblings.indexOf(cell[at]);
    else if (cell.length) index = siblings.indexOf(cell[cell.length - 1]) + 1;
    else index = siblings.length;
    // Labels and fields belong to the task's home board, so a placed card keeps them when it changes lane here.
    const homeOwned = t.boardId !== b.id && (by === 'label' || String(by).indexOf('field:') === 0);
    const patch = homeOwned ? null : laneChange(t, by, laneKey, b);
    if (patch) {
      Object.assign(t, patch);
      const lane = lanesFor(by, b, [t], Object.values(this.S.users).map((u) => ({ id: u.id, name: u.name }))).find((l) => l.key === laneKey);
      this.logAct(t, 'moved this to the ' + (lane ? lane.name : 'other') + ' row');
    }
    this.moveTask(id, listId, index < 0 ? siblings.length : index);
  }

  boardVM() {
    const T = this.T; const S = this.S; const r = this.state.route; const ui = this.state.ui;
    const b = S.boards[r.boardId]; if (!b) return null;
    const f = ui.filters || {};
    const q = (ui.boardQ || '').trim().toLowerCase();
    // Subtasks live inside their parent, never as their own card or row (features/subtasks).
    // Tasks of other boards placed here count here, in the placement's column (src/shared/placements).
    const all = this.boardTasks(b).filter((t) => !t.archived && !isSubtask(S, t) && (ui.showSnoozed || !isSnoozed(t, S.demoDate)));
    const pass = (t) => {
      if (q && !(t.title.toLowerCase().indexOf(q) >= 0 || (t.description || '').toLowerCase().indexOf(q) >= 0 || t.key.toLowerCase().indexOf(q) >= 0)) return false;
      if (f.assignees && f.assignees.length && !f.assignees.some((a) => (t.assigneeIds || []).indexOf(a) >= 0)) return false;
      if (f.labels && f.labels.length && !f.labels.some((l) => (t.labelIds || []).indexOf(l) >= 0)) return false;
      if (f.priority && f.priority.length && f.priority.indexOf(t.priority) < 0) return false;
      if (f.done === 'open' && t.done) return false;
      if (f.done === 'done' && !t.done) return false;
      if (f.due === 'overdue' && !(t.dueDate && t.dueDate < S.demoDate && !t.done)) return false;
      if (f.due === 'today' && t.dueDate !== S.demoDate) return false;
      if (f.due === 'week' && !(t.dueDate && t.dueDate >= S.demoDate && t.dueDate <= T.addDays(S.demoDate, 7))) return false;
      if (f.due === 'none' && t.dueDate) return false;
      return true;
    };
    const shown = all.filter(pass);
    const activeFilters = [];
    (f.assignees || []).forEach((a) => activeFilters.push({ label: (S.users[a] || {}).name || a, onRemove: () => this.setFilter('assignees', (f.assignees || []).filter((x) => x !== a)) }));
    (f.labels || []).forEach((l) => { const lb = b.labels.find((x) => x.id === l); if (lb) activeFilters.push({ label: lb.name, onRemove: () => this.setFilter('labels', (f.labels || []).filter((x) => x !== l)) }); });
    (f.priority || []).forEach((p) => activeFilters.push({ label: 'Priority: ' + p, onRemove: () => this.setFilter('priority', (f.priority || []).filter((x) => x !== p)) }));
    if (f.due && f.due !== 'any') activeFilters.push({ label: 'Due: ' + f.due, onRemove: () => this.setFilter('due', 'any') });
    if (f.done && f.done !== 'any') activeFilters.push({ label: f.done === 'done' ? 'Completed' : 'Open', onRemove: () => this.setFilter('done', 'any') });

    const drag = this.state.drag;
    const lists = b.listOrder.map((lid) => {
      const l = S.lists[lid]; if (!l) return null;
      let inList = shown.filter((t) => t.listId === lid).sort((a, b2) => a.order - b2.order);
      /* While a card is lifted, show the order it would land in — the placeholder is
         the dragged card itself, moved to the target slot. */
      if (drag && drag.kind === 'task' && drag.active && !drag.dateISO) {
        inList = inList.filter((t) => t.id !== drag.id);
        if (drag.listId === lid) {
          const dt = this.taskOnBoard(drag.id, b.id);
          if (dt) inList.splice(Math.max(0, Math.min(drag.index == null ? inList.length : drag.index, inList.length)), 0, dt);
        }
      }
      // Sorted by votes (boards with Votes on): most votes first, list order between equals.
      if (b.votes && ui.boardSort === 'votes' && !(drag && drag.active)) inList = sortByVotes(inList, S.votes || {});
      const cards = inList.map((t) => this.cardVM(t));
      const totalIn = all.filter((t) => t.listId === lid).length;
      const sum = this.listTotal(b, shown.filter((t) => t.listId === lid));
      return {
        id: lid, name: l.name, cards,
        total: sum ? sum.text : '', totalTip: sum ? sum.tip : '',
        count: l.wipLimit ? totalIn + ' / ' + l.wipLimit : totalIn,
        countColor: l.wipLimit && totalIn > l.wipLimit ? 'var(--text-danger)' : 'var(--text-tertiary)',
        countTip: l.wipLimit ? (totalIn > l.wipLimit ? 'Over the limit of ' + l.wipLimit : 'Limit ' + l.wipLimit + ' tasks') : '',
        isCompletion: b.completionListId === lid,
        isOver: !!(drag && drag.active && !drag.dateISO && drag.listId === lid),
        isListTarget: !!(drag && drag.kind === 'list' && drag.active && drag.listId === lid && drag.id !== lid),
        editing: ui.editingList === lid,
        showName: ui.editingList !== lid,
        composing: ui.composerList === lid,
        emptyVisible: cards.length === 0 && ui.composerList !== lid,
        emptyText: totalIn === 0 ? 'No tasks yet. Drag a card here or add one.' : 'No tasks match the current filters.',
        addLabel: 'Add task to ' + l.name,
        ctx: 'list:' + lid,
        onAdd: () => this.setUI({ composerList: lid, composerText: '' }),
        onComposerChange: (e) => this.setUI({ composerText: e.target.value }),
        onComposerSave: () => {
          const title = (this.state.ui.composerText || '').trim();
          if (!title) { this.setUI({ composerList: null }); return; }
          this.addTask(b.id, lid, title);
          this.setUI({ composerText: '', composerList: lid });
        },
        onComposerCancel: () => this.setUI({ composerList: null, composerText: '' }),
        // Enter adds the task and keeps the composer open for the next; Shift+Enter is a new line, Esc cancels.
        onComposerKey: (e) => {
          if (e.nativeEvent && e.nativeEvent.isComposing) return;
          if (e.key === 'Enter' && !e.shiftKey) {
            e.preventDefault();
            const title = (this.state.ui.composerText || '').trim();
            if (!title) return;
            this.addTask(b.id, lid, title);
            this.setUI({ composerText: '', composerList: lid });
          } else if (e.key === 'Escape') { e.preventDefault(); this.setUI({ composerList: null, composerText: '' }); }
        },
        onEditName: () => this.setUI({ editingList: lid, listNameDraft: l.name }),
        onNameDraft: (e) => this.setUI({ listNameDraft: e.target.value }),
        onSaveName: () => { const v = (this.state.ui.listNameDraft || '').trim(); if (v) this.renameList(lid, v); this.setUI({ editingList: null }); },
        onCancelName: () => this.setUI({ editingList: null }),
        onHandleDown: (e) => this.pressStart(e, 'list', lid, lid),
        menuTrigger: this.el('IconButton', { icon: 'ellipsis', label: 'List options for ' + l.name, variant: 'subtle', size: 'sm' }),
        menu: this.reg('list:' + lid, [
          { label: 'Rename list', icon: 'pencil', onSelect: () => this.setUI({ editingList: lid, listNameDraft: l.name }) },
          { label: 'Add task', icon: 'plus', onSelect: () => this.setUI({ composerList: lid, composerText: '' }) },
          { label: l.wipLimit ? 'Task limit: ' + l.wipLimit : 'Set a task limit', icon: 'sliders-horizontal', onSelect: () => this.openWipLimit(l) },
          { label: l.staleDays ? 'Flag idle tasks: ' + l.staleDays + (l.staleDays === 1 ? ' day' : ' days') : 'Flag idle tasks', icon: 'clock', onSelect: () => this.openStaleDays(l) },
          { label: sum ? 'List totals: ' + sum.label : 'Show list totals', icon: 'sigma', onSelect: () => this.openListTotals(b) },
          { separator: true },
          { label: 'Move list left', icon: 'chevron-left', disabled: b.listOrder.indexOf(lid) === 0, onSelect: () => this.moveList(b.id, lid, -1) },
          { label: 'Move list right', icon: 'chevron-right', disabled: b.listOrder.indexOf(lid) === b.listOrder.length - 1, onSelect: () => this.moveList(b.id, lid, 1) },
          { separator: true },
          { label: b.completionListId === lid ? 'Completion list (current)' : 'Set as completion list', icon: 'circle-check', disabled: b.completionListId === lid, onSelect: () => { b.completionListId = lid; this.touch(); this.pushToast({ tone: 'success', title: 'Completion list set to ' + l.name }); } },
          { separator: true },
          { label: 'Archive list', icon: 'folder', tone: 'danger', disabled: b.listOrder.length <= 1, onSelect: () => this.archiveList(b.id, lid) },
        ]),
      };
    }).filter(Boolean);

    return {
      id: b.id, name: b.name,
      description: b.description || 'Add a description so people know what belongs here.',
      view: r.view, views: [
        { id: 'board', label: 'Board', icon: 'columns-3' },
        { id: 'list', label: 'List', icon: 'list' },
        { id: 'calendar', label: 'Calendar', icon: 'calendar' },
      ],
      viewBoard: ['list', 'table', 'timeline', 'calendar', 'guide'].indexOf(r.view) < 0, viewList: r.view === 'list', viewTable: r.view === 'table', viewTimeline: r.view === 'timeline', viewCalendar: r.view === 'calendar', viewGuide: r.view === 'guide',
      cal: r.view === 'calendar' ? this.calVM(shown) : null,
      // Board columns sort only by votes (when the board has them); List and Table sort by anything.
      showSort: r.view === 'list' || r.view === 'table' || (!!b.votes && ['timeline', 'calendar', 'guide'].indexOf(r.view) < 0),
      viewValue: ['list', 'table', 'timeline', 'calendar', 'guide'].indexOf(r.view) >= 0 ? r.view : 'board',
      // Guide (features/board/BoardGuide): the board's own Markdown page with its list and label legend.
      viewOptions: [{ value: 'board', label: 'Board' }, { value: 'list', label: 'List' }, { value: 'table', label: 'Table' }, { value: 'calendar', label: 'Calendar' }, { value: 'timeline', label: 'Timeline' }, { value: 'guide', label: 'Guide' }],
      table: r.view === 'table' ? this.tableVM(b, shown) : { columns: [], rows: [] },
      tl: r.view === 'timeline' ? this.timelineVM(b, shown) : { days: [], rows: [], months: [] },
      sort: this.sortControl(ui.boardSort || 'manual', ['list', 'table'].indexOf(r.view) < 0
        ? [['manual', 'List order'], ['votes', 'Most votes']]
        : [['manual', 'List order'], ['due', 'Due date'], ['priority', 'Priority'], ['title', 'Title'], ['updated', 'Recently updated']].concat(b.votes ? [['votes', 'Most votes']] : []), (k) => this.setUI({ boardSort: k })),
      lists,
      // Swimlanes (src/shared/lanes): rows across the columns, by assignee, priority, label or a dropdown field.
      lanes: ['list', 'table', 'timeline', 'calendar', 'guide'].indexOf(r.view) < 0 ? this.lanesVM(b, shown, lists) : null,
      laneControl: ['list', 'table', 'timeline', 'calendar', 'guide'].indexOf(r.view) < 0 ? this.laneControl(b) : null,
      listEmpty: shown.length === 0,
      groups: lists.map((l) => ({
        id: l.id, isOver: l.isOver, canDrag: (ui.boardSort || 'manual') === 'manual',
        title: l.name, count: l.cards.length, total: l.total, totalTip: l.totalTip,
        rows: (ui.boardSort || 'manual') === 'manual' ? l.cards : this.sortTasks(shown.filter((t) => t.listId === l.id), ui.boardSort).map((t) => this.cardVM(t)),
        empty: l.cards.length === 0, emptyText: l.emptyText.replace('Drag a card here or add one.', 'Drag a task here or add one.'), onAdd: l.onAdd,
        composing: l.composing, onComposerChange: l.onComposerChange, onComposerKey: l.onComposerKey, onComposerSave: l.onComposerSave, onComposerCancel: l.onComposerCancel,
      })),
      members: b.memberIds.map((id) => this.member(id)).filter(Boolean),
      memberOptions: (S.workspaces[b.wsId] || {}).memberIds.map((id) => this.member(id)).filter(Boolean),
      labelOptions: b.labels.map((l) => ({ value: l.id, label: l.name })),
      filterAssignees: f.assignees || [], filterLabels: f.labels || [],
      filterPriority: f.priority || [], filterDue: f.due || 'any', filterDone: f.done || 'any',
      activeFilters, hasFilters: activeFilters.length > 0,
      countLabel: shown.length === all.length ? all.length + ' tasks' : shown.length + ' of ' + all.length + ' tasks',
      editingName: ui.editingBoardName, showName: !ui.editingBoardName,
      editingDesc: ui.editingBoardDesc, showDesc: !ui.editingBoardDesc,
      icon: b.icon || 'columns-3',
      look: this.boardLook(b),
      lookName: T.boardColorOf(b).name,
      onIcon: () => this.openBoardIcon(b),
      starred: this.isStarred(b),
      starLabel: this.isStarred(b) ? 'Remove from Starred' : 'Add to Starred',
      onStar: () => this.toggleStar(b),
      onEditName: () => this.setUI({ editingBoardName: true, boardNameDraft: b.name }),
      onNameDraft: (e) => this.setUI({ boardNameDraft: e.target.value }),
      onSaveName: () => { const v = (this.state.ui.boardNameDraft || '').trim(); if (v) { b.name = v; this.touch(); } this.setUI({ editingBoardName: false }); },
      onCancelName: () => this.setUI({ editingBoardName: false }),
      onEditDesc: () => this.setUI({ editingBoardDesc: true, boardDescDraft: b.description || '' }),
      onDescDraft: (e) => this.setUI({ boardDescDraft: e.target.value }),
      onSaveDesc: () => { b.description = (this.state.ui.boardDescDraft || '').trim(); this.touch(); this.setUI({ editingBoardDesc: false }); },
      onCancelDesc: () => this.setUI({ editingBoardDesc: false }),
      onView: (v) => this.go('/b/' + b.id + '?view=' + v),
      onNewTask: () => (r.view === 'list' ? this.openQuickAdd() : this.setUI({ composerList: b.listOrder[0], composerText: '' })),
      onInvite: () => this.openBoardMembers(b),
      onQuery: (v) => this.setUI({ boardQ: v }),
      onClearQuery: () => this.setUI({ boardQ: '' }),
      onFilterAssignees: (v) => this.setFilter('assignees', v),
      onFilterLabels: (v) => this.setFilter('labels', v),
      onFilterPriority: (v) => this.setFilter('priority', v),
      onFilterDue: (v) => this.setFilter('due', v),
      onFilterDone: (v) => this.setFilter('done', v),
      onClearFilters: () => this.setUI({ filters: {} }),
      hasSaved: (b.savedFilters || []).length > 0,
      savedTrigger: this.el('Button', { variant: 'secondary', size: 'bar', iconLeft: 'star', iconRight: 'chevron-down' }, 'Saved filters'),
      savedMenu: [{ section: 'Apply' }].concat((b.savedFilters || []).map((sf) => ({ label: sf.name, icon: 'funnel', onSelect: () => this.setUI({ filters: JSON.parse(JSON.stringify(sf.filters || { })), boardQ: sf.q || '' }) }))).concat([{ separator: true }, { section: 'Remove' }]).concat((b.savedFilters || []).map((sf) => ({ label: sf.name, icon: 'trash', tone: 'danger', onSelect: () => { b.savedFilters = b.savedFilters.filter((x) => x.id !== sf.id); this.touch(); this.pushToast({ title: sf.name + ' removed' }); } }))),
      onSaveFilter: () => {
        if (!activeFilters.length && !q) { this.pushToast({ title: 'Pick at least one filter first' }); return; }
        this.setUI({ sfName: '' });
        const build = () => ({ kind: 'savefilter', title: 'Save filter', width: 400, description: 'Everyone on this board can apply it from Saved filters.', fields: [{ type: 'text', label: 'Name', placeholder: 'My open bugs', value: this.state.ui.sfName || '', onChange: (e) => { this.setUI({ sfName: e.target.value }); this.openDialog(build); } }], confirmLabel: 'Save filter', onConfirm: () => { const n = (this.state.ui.sfName || '').trim(); if (!n) { this.pushToast({ tone: 'error', title: 'Name the filter' }); return; } b.savedFilters = (b.savedFilters || []).concat([{ id: this.T.uid('sf'), name: n, filters: JSON.parse(JSON.stringify(f)), q: ui.boardQ || '', ownerId: this.S.session.userId }]); this.closeDialog(); this.touch(); this.pushToast({ tone: 'success', title: n + ' saved' }); } });
        this.openDialog(build);
      },
      filterTrigger: this.el('Button', { variant: activeFilters.length ? 'primary' : 'secondary', size: 'bar', iconLeft: 'funnel' }, activeFilters.length ? 'Filters · ' + activeFilters.length : 'Filter'),
      visTrigger: this.el('Tag', { tone: b.visibility === 'private' ? 'gray' : 'teal', size: 'sm', icon: b.visibility === 'private' ? 'lock' : 'users' }, b.visibility === 'private' ? 'Private board' : 'Workspace visible'),
      visMenu: [
        { section: 'Who can see this board' },
        { label: 'Everyone in the workspace', icon: b.visibility === 'workspace' ? 'check' : 'users', onSelect: () => { b.visibility = 'workspace'; this.touch(); this.pushToast({ tone: 'success', title: 'Board is visible to the workspace' }); } },
        { label: 'Only added members', icon: b.visibility === 'private' ? 'check' : 'lock', onSelect: () => { b.visibility = 'private'; this.touch(); this.pushToast({ tone: 'success', title: 'Board is private' }); } },
      ],
      settingsTrigger: this.el('IconButton', { icon: 'sliders-horizontal', label: 'Board settings', variant: 'secondary', size: 'bar' }),
      settingsMenu: this.reg('board-settings:' + b.id, [
        { label: this.isStarred(b) ? 'Remove from Starred' : 'Add to Starred', icon: 'star', onSelect: () => this.toggleStar(b) },
        ...(this.canOrganise() && !b.archived ? [{ label: 'Move to category…', icon: 'folder', onSelect: () => this.openMoveToCategory(b) }] : []),
        { separator: true },
        { section: 'Board' },
        { label: 'Rename board', icon: 'pencil', onSelect: () => this.setUI({ editingBoardName: true, boardNameDraft: b.name }) },
        { label: 'Edit description', icon: 'pencil', onSelect: () => this.setUI({ editingBoardDesc: true, boardDescDraft: b.description || '' }) },
        { label: 'Icon and colour', icon: b.icon || 'columns-3', onSelect: () => this.openBoardIcon(b) },
        { label: 'Board guide', icon: 'book-open', onSelect: () => this.go('/b/' + b.id + '?view=guide') },
        { label: 'Add list', icon: 'plus', onSelect: () => this.setUI({ addingList: true, newListName: '' }) },
        { label: b.completionListId && S.lists[b.completionListId] ? 'Completion list: ' + S.lists[b.completionListId].name : 'Set a completion list', icon: 'circle-check', onSelect: () => this.openCompletionPicker(b) },
        { separator: true },
        { section: 'People' },
        { label: 'Board members', icon: 'users', onSelect: () => this.openBoardMembers(b) },
        ...(T.roleOf(S, S.session.userId) !== 'guest' ? [{ label: 'Share with clients', icon: 'share-2', onSelect: () => this._fx && this._fx.open('share', { boardId: b.id }) }] : []),
        { label: 'Request form', icon: 'file-text', onSelect: () => this._fx && this._fx.open('form', { boardId: b.id }) },
        { label: 'Email to this board', icon: 'mail', onSelect: () => this._fx && this._fx.open('inbox', { boardId: b.id }) },
        { separator: true },
        { section: 'Tasks' },
        { label: 'Labels', icon: 'tag', onSelect: () => this.openLabelEditor(b) },
        { label: 'Custom fields', icon: 'sliders-horizontal', onSelect: () => this.openCustomFields(b) },
        { label: 'Task templates' + ((b.templates || []).length ? ' (' + b.templates.length + ')' : ''), icon: 'layout-grid', onSelect: () => this.openTemplates(b) },
        { label: 'Automations', icon: 'zap', onSelect: () => this._fx && this._fx.open('automations', { boardId: b.id }) },
        { label: 'List totals', icon: 'sigma', onSelect: () => this.openListTotals(b) },
        ...(this.canOrganise() ? [{ label: b.votes ? 'Turn off votes' : 'Turn on votes', icon: 'thumbs-up', onSelect: () => this.setBoardVotes(b, !b.votes) }] : []),
        { label: 'Archived items', icon: 'folder', onSelect: () => this.openArchived(b) },
        { separator: true },
        { section: 'Import and export' },
        { label: 'Import CSV', icon: 'upload', onSelect: () => this.importCsv(b.id) },
        { label: 'Export CSV', icon: 'download', onSelect: () => this.exportCsv() },
        { label: 'Export board (JSON)', icon: 'download', onSelect: () => DT.exportBoard(this, b) },
        { label: 'Print board', icon: 'printer', onSelect: () => this.printBoard(b) },
        { separator: true },
        { label: 'Duplicate board', icon: 'copy', onSelect: () => this.openDuplicateBoard(b) },
        { label: 'Archive board', icon: 'folder', tone: 'danger', onSelect: () => this.openDialog({ kind: 'confirm', tone: 'danger', title: 'Archive this board?', description: b.name + ' leaves the boards list. You can restore it from All boards → Archived.', confirmLabel: 'Archive board', onConfirm: () => this.archiveBoard(b.id) }) },
      ]),
      addingList: !!ui.addingList, notAddingList: !ui.addingList,
      onAddList: () => this.setUI({ addingList: true, newListName: '' }),
      onNewListName: (e) => this.setUI({ newListName: e.target.value }),
      onAddListSave: () => { const v = (this.state.ui.newListName || '').trim(); if (v) this.addList(b.id, v); this.setUI({ addingList: false, newListName: '' }); },
      onAddListCancel: () => this.setUI({ addingList: false, newListName: '' }),
    };
  }
  setFilter(key, value) {
    const f = Object.assign({}, this.state.ui.filters || {});
    f[key] = value;
    this.setUI({ filters: f });
  }
  openBoardMembers(b) {
    const T = this.T; const S = this.S; const ws = S.workspaces[b.wsId]; const me = this.me;
    const myRole = T.roleOf(S, me.id); const canManage = myRole === 'owner' || myRole === 'admin' || b.creatorId === me.id || b.memberIds.indexOf(me.id) >= 0;
    const isGuest = (id) => (ws.roles || {})[id] === 'guest';
    const row = (id, extra) => { const u = S.users[id]; return Object.assign({ name: u.name, src: u.avatar || null, color: u.color, meta: (u.title ? u.title + ' · ' : '') + u.email, hasBadge: false, hasAction: false, hasAction2: false, actionVariant: 'secondary' }, extra); };
    const inviteUrl = (inv) => this.inviteLink(inv);
    const sendInvite = () => {
      const email = (this.state.ui.bmEmail || '').trim().toLowerCase();
      if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) { this.pushToast({ tone: 'error', title: 'Enter a valid email address' }); return; }
      const u = Object.values(S.users).find((x) => (x.email || '').toLowerCase() === email);
      if (u && ws.memberIds.indexOf(u.id) >= 0) {
        if (b.memberIds.indexOf(u.id) < 0) b.memberIds = b.memberIds.concat([u.id]);
        this.setUI({ bmEmail: '' }); this.touch(); this.openDialog(build);
        this.pushToast({ tone: 'success', title: u.name + ' added to ' + b.name }); return;
      }
      if (S.invitations.some((i) => i.boardId === b.id && i.email === email && i.status === 'pending')) { this.pushToast({ title: email + ' is already invited' }); return; }
      this.addInvite({ wsId: ws.id, boardId: b.id, email, role: 'guest' });
      this.setUI({ bmEmail: '' }); this.touch(); this.openDialog(build);
      this.pushToast({ tone: 'success', title: 'Invitation sent to ' + email });
    };
    const build = () => {
      const on = b.memberIds.filter((id) => S.users[id]);
      const pending = S.invitations.filter((i) => i.boardId === b.id && i.status === 'pending');
      const others = ws.memberIds.filter((id) => on.indexOf(id) < 0 && S.users[id] && !isGuest(id));
      const groups = [{
        title: 'On this board', count: String(on.length), isEmpty: !on.length, empty: 'No one yet.',
        rows: on.map((id) => row(id, {
          hasBadge: isGuest(id) || id === b.creatorId, badge: isGuest(id) ? 'Guest' : 'Creator', badgeTone: isGuest(id) ? 'blue' : 'gray',
          hasAction: canManage && id !== b.creatorId, action: 'Remove', actionVariant: 'subtle',
          onAction: () => { b.memberIds = b.memberIds.filter((x) => x !== id); this.touch(); this.openDialog(build); this.pushToast({ title: S.users[id].name + ' removed from ' + b.name }); },
        })),
      }];
      if (pending.length) groups.push({
        title: 'Invited', count: String(pending.length), isEmpty: false,
        rows: pending.map((i) => ({ name: i.email, src: null, color: 'gray', meta: 'Guest · expires ' + T.fmtLong(T.toISO(new Date(i.expiresAt))), hasBadge: false, hasAction2: canManage, action2: 'Revoke', onAction2: () => { i.status = 'revoked'; this.touch(); this.openDialog(build); },
          hasAction: true, action: 'Copy link', actionVariant: 'secondary',
          onAction: () => { const done = () => this.pushToast({ tone: 'success', title: 'Invite link copied' }); if (navigator.clipboard) navigator.clipboard.writeText(inviteUrl(i)).then(done, done); else done(); } })),
      });
      if (canManage) groups.push({
        title: 'Add from workspace', count: String(others.length), isEmpty: !others.length, empty: 'Everyone in the workspace is already on this board.',
        rows: others.map((id) => row(id, { hasAction: true, action: 'Add', actionVariant: 'secondary', onAction: () => { b.memberIds = b.memberIds.concat([id]); this.touch(); this.openDialog(build); } })),
      });
      return {
        kind: 'members', title: 'Board members', width: 520,
        description: b.visibility === 'private' ? 'This board is private. Only the people on it can open its tasks.' : 'Everyone in the workspace can open this board. People on it get notified about its tasks.',
        fields: [{ type: 'people', groups, canInvite: canManage, inviteValue: this.state.ui.bmEmail || '', onInviteInput: (e) => { this.setUI({ bmEmail: e.target.value }); this.openDialog(build); }, onInvite: sendInvite }],
        confirmLabel: 'Done', onConfirm: () => this.closeDialog(),
      };
    };
    this.setUI({ bmEmail: '' });
    this.openDialog(build);
  }
  openLabelEditor(b) {
    const T = this.T;
    // Names, colours and removals are drafts until Save, so a name that can't be used (a task field,
    // or one the board already has: T.labelNameProblem) never reaches the board.
    const used = (id) => Object.values(this.S.tasks).filter((t) => t.boardId === b.id && !t.archived && (t.labelIds || []).indexOf(id) >= 0).length;
    const set = (rows) => { this.setUI({ labelRows: rows }); this.openDialog(build); };
    const edit = (id, patch) => set(this.state.ui.labelRows.map((l) => (l.id === id ? Object.assign({}, l, patch) : l)));
    const build = () => {
      const rows = this.state.ui.labelRows || [];
      const kept = rows.filter((l) => !l.gone && l.name.trim());
      const errOf = (l) => (l.gone || l.name.trim() === (l.old || '').trim() ? '' : l.name.trim() ? T.labelNameProblem(l.name, kept, l.id) : l.fresh ? '' : 'Give it a name, or remove it.');
      const bad = rows.some((l) => errOf(l));
      return {
        kind: 'labels', title: 'Board labels', width: 460,
        fields: [{
          type: 'labels', rows: rows.map((l) => Object.assign({}, l, { error: errOf(l), used: l.gone ? used(l.id) : 0 })),
          onName: (id, name) => edit(id, { name }), onTone: (id, tone) => edit(id, { tone }),
          onRemove: (id) => { const l = rows.find((x) => x.id === id); if (l.fresh) set(rows.filter((x) => x.id !== id)); else edit(id, { gone: true, name: l.old }); },
          onRestore: (id) => edit(id, { gone: false }),
          onAdd: () => set(rows.concat([{ id: T.uid('lb'), name: '', tone: T.nextLabelTone(rows.filter((x) => !x.gone)), fresh: true }])),
        }],
        confirmLabel: 'Save labels', confirmDisabled: bad,
        onConfirm: () => {
          if (bad) return;
          const undo = this.undoable('Edit labels', () => {
            const gone = rows.filter((l) => l.gone).map((l) => l.id);
            b.labels = kept.map((l) => Object.assign({}, b.labels.find((x) => x.id === l.id), { id: l.id, name: l.name.trim(), tone: l.tone }));
            if (gone.length) Object.values(this.S.tasks).forEach((t) => { if ((t.labelIds || []).some((x) => gone.indexOf(x) >= 0)) t.labelIds = t.labelIds.filter((x) => gone.indexOf(x) < 0); });
          });
          this.closeDialog();
          this.pushToast({ tone: 'success', title: 'Labels saved', undo: true, undoAction: undo });
        },
      };
    };
    this.setUI({ labelRows: b.labels.map((l) => ({ id: l.id, name: l.name, old: l.name, tone: l.tone })) });
    this.openDialog(build);
  }
  openCompletionPicker(b) {
    const build = () => ({
      kind: 'completion', title: 'Completion list', width: 460,
      description: 'Tasks moved here are marked done.',
      fields: [{
        type: 'select', label: 'Completion list', value: b.completionListId || '',
        options: b.listOrder.map((id) => ({ value: id, label: this.S.lists[id].name })),
        onChange: (v) => { b.completionListId = v; this.touch(); this.openDialog(build); },
      }],
      confirmLabel: 'Done', onConfirm: () => this.closeDialog(),
    });
    this.openDialog(build);
  }
  openDuplicateBoard(b) {
    this.openDialog({
      kind: 'duplicate', title: 'Duplicate ' + b.name, width: 480,
      description: 'Comments aren’t copied.',
      footerButtons: [
        { label: 'Cancel', variant: 'subtle', onClick: () => this.closeDialog() },
        { label: 'Structure only', variant: 'secondary', onClick: () => this.duplicateBoard(b.id, false) },
        { label: 'Include tasks', variant: 'primary', onClick: () => this.duplicateBoard(b.id, true) },
      ],
    });
  }
  /* "Add a task", Q, and N outside a board: the smart quick add dialog (features/QuickAdd). */
  openQuickAdd(opts) {
    if (this._fx) this._fx.open('quickadd', opts || {});
  }

  /* ───────── checklists ───────── */
  addChecklist(t) {
    t.checklists = (t.checklists || []).concat([{ id: this.T.uid('cl'), title: 'Checklist ' + ((t.checklists || []).length + 1), items: [] }]);
    this.logAct(t, 'added a checklist');
    this.touch();
  }
  /** On a wide screen, Inbox, My tasks and Activities open a task beside the list (TaskOpen, docked); folded open, every task opens in the right segment. */
  taskDocks() {
    return !!this.state.fold || (DOCK_ROUTES.includes(this.state.route.name) && this.state.w >= 1180);
  }
  /** Unread in the Inbox: the same rows it shows (my kinds, on tasks I can see, not archived). */
  inboxUnread() {
    return myNotifications(this).filter((n) => !n.read && !n.archived).length;
  }
  /* ───────── comments ───────── */
  /** Adds or removes my reaction (like, agree, great, seen) on a comment. */
  toggleReaction(c, key) {
    const me = this.S.session.userId;
    const r2 = Object.assign({}, c.reactions || {});
    const list = (r2[key] || []).filter((id) => id !== me);
    if (!((c.reactions || {})[key] || []).includes(me)) list.push(me);
    r2[key] = list;
    c.reactions = r2;
    this.touch();
  }
  mentionsIn(body) {
    const names = Object.values(this.S.users).map((u) => ({ u, first: u.name.split(' ')[0] }));
    return names.filter((n) => new RegExp('@' + n.first + '\\b', 'i').test(body)).map((n) => n.u);
  }
  postComment(t) {
    const body = (this.state.ui.newComment || '').trim();
    if (!body) return;
    this.addComment(t, body);
    this.setUI({ newComment: '' });
  }
  /** Posts a comment as me: follows the task, notifies the people mentioned and the followers. */
  addComment(t, body) {
    const meId = this.S.session.userId;
    t.comments = (t.comments || []).concat([{ id: this.T.uid('c'), authorId: meId, body, createdAt: Date.now(), editedAt: null }]);
    if ((t.followers || []).indexOf(meId) < 0) t.followers = (t.followers || []).concat([meId]);
    const mentioned = this.mentionsIn(body);
    mentioned.forEach((u) => { if (u.id !== meId) this.notify(u.id, 'mention', t, 'mentioned you on'); });
    (t.followers || []).forEach((id) => { if (id !== meId && !mentioned.some((m) => m.id === id)) this.notify(id, 'comment', t, 'commented on'); });
    t.updatedAt = Date.now();
    this.touch();
    this.pushToast({ tone: 'success', title: 'Comment posted' });
  }
  /* Team page: reassign a task, set its due date, or nudge whoever has it. */
  setAssignees(t, ids) {
    const added = ids.filter((id) => (t.assigneeIds || []).indexOf(id) < 0);
    t.assigneeIds = ids;
    t.followers = (t.followers || []).concat(ids).filter((v, i, a) => a.indexOf(v) === i);
    added.forEach((id) => { if (id !== this.S.session.userId) this.notify(id, 'assigned', t, 'assigned you to'); });
    this.logAct(t, 'changed the assignees');
    this.touch();
  }
  setDue(t, iso) {
    t.dueDate = iso || null;
    this.logAct(t, iso ? 'moved the due date to ' + this.T.fmtShort(iso) : 'cleared the due date');
    this.touch();
  }
  nudge(t) {
    const me = this.S.session.userId;
    const to = (t.assigneeIds || []).filter((id) => id !== me);
    if (!to.length) return;
    to.forEach((id) => this.notify(id, 'nudge', t, 'nudged you about'));
    this.touch();
    this.pushToast({ tone: 'success', title: 'Nudged ' + to.map((id) => ((this.S.users[id] || { }).name || 'Someone').split(' ')[0]).join(', ') });
  }
  notify(userId, kind, t, text) {
    this.S.notifications = [{ id: this.T.uid('n'), userId, kind, taskId: t.id, boardId: t.boardId, actorId: this.S.session.userId, text, at: Date.now(), read: false }].concat(this.S.notifications);
  }
  /* ───────── attachments ───────── */
  pickFiles() { const el = document.getElementById('tk-file-input'); if (el) el.click(); }
  uploadFiles(t, files) {
    const T = this.T;
    Array.from(files).forEach((f) => {
      const id = T.uid('f');
      const a = { id, name: f.name, mime: f.type, size: f.size, uploaderId: this.S.session.userId, uploadedAt: Date.now(), progress: 5, storage: null, error: null, url: URL.createObjectURL(f) };
      t.attachments = (t.attachments || []).concat([a]);
      this._uploads[id] = { taskId: t.id, att: a, file: f };
      this.setState((s) => ({ rev: s.rev + 1 }));
      this.readInto(t, a, f);
    });
  }
  /* Upload one file to Convex storage with progress, then attach it to the task. */
  readInto(t, a, f) {
    const MAX = 50 * 1024 * 1024;
    a.error = null; a.progress = 5;
    if (f.size > MAX) { a.progress = null; a.error = 'Files can be up to 50 MB.'; this.setState((s) => ({ rev: s.rev + 1 })); return; }
    const bump = () => this.setState((s) => ({ rev: s.rev + 1 }));
    const fail = (msg) => { a.progress = null; a.error = msg; bump(); };
    this.props.api.generateUploadUrl().then((url) => {
      const xhr = new XMLHttpRequest();
      xhr.open('POST', url);
      xhr.setRequestHeader('Content-Type', f.type || 'application/octet-stream');
      xhr.upload.onprogress = (ev) => { if (ev.lengthComputable) { a.progress = Math.max(5, Math.round((ev.loaded / ev.total) * 92)); bump(); } };
      xhr.onerror = () => fail("Couldn't upload this file. Check your connection and retry.");
      xhr.onload = () => {
        let storageId = null;
        try { storageId = JSON.parse(xhr.responseText).storageId; } catch (e) { storageId = null; }
        if (xhr.status >= 300 || !storageId) { fail("Couldn't upload this file."); return; }
        a.storageId = storageId; a.progress = 100; bump();
        setTimeout(() => {
          a.progress = null;
          delete this._uploads[a.id];
          const live = this.S.tasks[t.id] || t;
          if (!(live.attachments || []).some((x) => x.id === a.id)) live.attachments = (live.attachments || []).concat([a]);
          this.logAct(live, 'attached ' + a.name);
          this.touch();
          this.pushToast({ tone: 'success', title: 'Uploaded ' + a.name });
        }, 260);
      };
      xhr.send(f);
    }).catch((err) => fail(errorText(err)));
  }
  removeAttachment(t, a) {
    t.attachments = (t.attachments || []).filter((x) => x.id !== a.id);
    if (t.coverAttachmentId === a.id) t.coverAttachmentId = null;
    delete this._uploads[a.id];
    this.logAct(t, 'removed ' + a.name);
    this.touch();
    this.pushToast({ title: 'Attachment removed' });
  }
  openPreview(t, a) {
    this.setUI({ previewTask: t.id, previewId: a.id, zoom: 1, previewText: null });
    const kind = this.T.fileKind(a.name, a.mime);
    if (kind === 'text') {
      const src = this.attSrc(a);
      if (src && src.indexOf('data:') === 0) {
        try { this.setUI({ previewText: decodeURIComponent(escape(atob(src.split(',')[1]))) }); } catch (e) { this.setUI({ previewText: null }); }
      } else if (src) {
        fetch(src).then((r) => r.text()).then((txt) => this.setUI({ previewText: txt })).catch(() => this.setUI({ previewText: 'Could not read this file.' }));
      }
    }
  }
  stepPreview(delta) {
    const t = this.S.tasks[this.state.ui.previewTask]; if (!t) return;
    const list = t.attachments || [];
    const i = list.findIndex((a) => a.id === this.state.ui.previewId);
    const n = list[(i + delta + list.length) % list.length];
    if (n) this.openPreview(t, n);
  }
  downloadAttachment(a) {
    const src = this.attSrc(a);
    if (!src) { this.pushToast({ tone: 'error', title: "This file isn't available", description: 'The upload may not have finished.' }); return; }
    // Storage URLs are cross-origin, so fetch the bytes to keep the original file name.
    fetch(src).then((r) => r.blob()).then((blob) => {
      const url = URL.createObjectURL(blob);
      const link = document.createElement('a');
      link.href = url; link.download = a.name;
      document.body.appendChild(link); link.click(); link.remove();
      setTimeout(() => URL.revokeObjectURL(url), 2000);
    }).catch(() => window.open(src, '_blank', 'noopener'));
  }
  /* ───────── recurrence ───────── */
  openSeriesEditor(t) {
    const T = this.T;
    const s = t.seriesId ? this.S.series[t.seriesId] : null;
    const rule = s ? JSON.parse(JSON.stringify(s.rule)) : {
      freq: 'weekly', interval: 1, unit: 'week', weekdays: [T.fromISO(t.dueDate || this.S.demoDate).getDay()],
      monthDay: T.fromISO(t.dueDate || this.S.demoDate).getDate(),
      startDate: t.dueDate || this.S.demoDate, time: t.dueTime || '09:00', end: { type: 'never' },
    };
    this.setUI({ recOpen: true, recTaskId: t.id, recRule: rule });
  }
  recRule() { return this.state.ui.recRule || {}; }
  setRule(patch) { this.setUI({ recRule: Object.assign({}, this.state.ui.recRule || {}, patch) }); }
  saveSeries() {
    const T = this.T;
    const t = this.S.tasks[this.state.ui.recTaskId]; if (!t) return;
    const rule = this.state.ui.recRule;
    if (!/^\d{4}-\d{2}-\d{2}$/.test(rule.startDate || '')) { this.pushToast({ tone: 'error', title: 'Check the start date', description: 'Use the YYYY-MM-DD format.' }); return; }
    if (t.seriesId && this.S.series[t.seriesId]) {
      const s = this.S.series[t.seriesId];
      s.rule = rule; s.ended = false;
      this.logAct(t, 'changed the recurring schedule for this and future occurrences');
      this.setUI({ recOpen: false });
      this.touch();
      this.pushToast({ tone: 'success', title: 'Schedule updated' });
      return;
    }
    const id = T.uid('s');
    this.S.series[id] = {
      id, boardId: t.boardId, listId: t.listId, rule,
      template: {
        title: t.title, description: t.description, assigneeIds: (t.assigneeIds || []).slice(),
        labelIds: (t.labelIds || []).slice(), priority: t.priority,
        checklists: (t.checklists || []).map((c) => ({ title: c.title, items: c.items.map((i) => ({ text: i.text })) })),
      },
      paused: false, ended: false, skipped: [], generated: {}, createdAt: Date.now(), createdBy: this.S.session.userId,
    };
    t.seriesId = id;
    t.occurrenceDate = t.dueDate || rule.startDate;
    if (!t.dueDate) t.dueDate = rule.startDate;
    this.S.series[id].generated[t.occurrenceDate] = t.id;
    this.logAct(t, 'made this task recurring');
    this.setUI({ recOpen: false });
    this.touch();
    this.pushToast({ tone: 'success', title: 'Recurring schedule added' });
  }
  /* ───────── scoped edits on an occurrence ───────── */
  scopedEdit(t, patch, tplPatch, label) {
    if (!t.seriesId || !this.S.series[t.seriesId]) { this.patchTask(t.id, patch, label); return; }
    this.openDialog({
      kind: 'scope', title: 'Change this occurrence or the series?', width: 480,
      footerButtons: [
        { label: 'Cancel', variant: 'subtle', onClick: () => this.closeDialog() },
        { label: 'This occurrence', variant: 'secondary', onClick: () => { this.closeDialog(); this.patchTask(t.id, patch, label + ' (this occurrence)'); } },
        { label: 'This and future', variant: 'primary', onClick: () => {
          const s = this.S.series[t.seriesId];
          Object.assign(s.template, tplPatch || patch);
          this.closeDialog();
          this.patchTask(t.id, patch, label + ' (this and future occurrences)');
          this.pushToast({ tone: 'success', title: 'Series template updated' });
        } },
      ],
    });
  }
  /* `from`: the day the task was picked up on in the calendar; the whole task then moves by as many
     days as it was dragged. Without it `iso` is the new due date, and the start date stays where it
     is unless it would come after it (then the task keeps its length). */
  rescheduleTask(t, iso, from) {
    const T = this.T;
    const daysTo = (a, b) => Math.round((T.fromISO(b) - T.fromISO(a)) / 864e5);
    const apply = () => {
      const due = from && t.dueDate ? T.addDays(t.dueDate, daysTo(from, iso)) : iso;
      if (due === t.dueDate) return;
      const undo = this.undoable('Reschedule ' + t.title, () => {
        const by = t.dueDate ? daysTo(t.dueDate, due) : 0;
        if (t.startDate && (from || t.startDate > due)) t.startDate = by ? T.addDays(t.startDate, by) : due;
        t.dueDate = due;
        this.logAct(t, 'moved the due date to ' + T.fmtLong(due));
      });
      this.pushToast({ tone: 'success', title: 'Due ' + T.fmtLong(due), undo: true, undoAction: undo });
    };
    if (t.seriesId && this.S.series[t.seriesId]) {
      this.openDialog({
        kind: 'scope', title: 'Reschedule this occurrence or the series?', width: 500,
        description: 'Only this occurrence moves.',
        footerButtons: [
          { label: 'Cancel', variant: 'subtle', onClick: () => this.closeDialog() },
          { label: 'This occurrence', variant: 'secondary', onClick: () => { this.closeDialog(); apply(); } },
          { label: 'This and future', variant: 'primary', onClick: () => {
            const s = this.S.series[t.seriesId];
            s.rule = Object.assign({}, s.rule, { startDate: iso, monthDay: T.fromISO(iso).getDate(), weekdays: s.rule.weekdays && s.rule.weekdays.length ? [T.fromISO(iso).getDay()] : s.rule.weekdays });
            this.closeDialog();
            apply();
                  this.touch();
            this.pushToast({ tone: 'success', title: 'Series moved' });
          } },
        ],
      });
      return;
    }
    apply();
  }

  /* ───────── view model: task detail ───────── */
  taskVM() {
    const T = this.T; const S = this.S; const r = this.state.route; const ui = this.state.ui;
    const inPlaceId = ui.openTaskId && S.tasks[ui.openTaskId] ? ui.openTaskId : null;
    const routeId = r.name === 'board' && r.taskId ? r.taskId : null;
    const openId = routeId || inPlaceId;
    const open = !!openId;
    const t = openId ? S.tasks[openId] : null;
    const width = this.state.w < COMPACT_MAX ? '100%' : Math.min(760, this.state.w - 120);
    const base = {
      open, width, missing: open && !t, exists: !!t, key: t ? t.key : '',
      crumb: '', title: '', checklists: [], comments: [], attachments: [], activity: [],
      memberOptions: [], assigneeIds: [], assigneeKey: 'none', assigneeRows: [], labelOptions: [], labelIds: [], tabs: [],
      onClose: () => { if (routeId) this.go('/b/' + (r.boardId || '')); else this.setUI({ openTaskId: null }); },
      missingAction: this.el('Button', { variant: 'secondary', onClick: () => { if (routeId) this.go('/b/' + (r.boardId || '')); else this.setUI({ openTaskId: null }); } }, 'Back to the board'),
      headerActions: null,
    };
    if (!t) return base;
    const b = S.boards[t.boardId];
    const list = S.lists[t.listId];
    const following = (t.followers || []).indexOf(S.session.userId) >= 0;
    const ws = S.workspaces[b.wsId];
    const creator = S.users[t.createdBy] || { name: 'Someone', color: 'gray' };
    const series = t.seriesId ? S.series[t.seriesId] : null;
    const tab = ui.taskTab || 'overview';
    const dueD = t.dueDate ? T.fromISO(t.dueDate) : T.fromISO(S.demoDate);
    const startD = t.startDate ? T.fromISO(t.startDate) : T.fromISO(S.demoDate);
    const dueY = ui.dueY != null ? ui.dueY : dueD.getFullYear();
    const dueM = ui.dueM != null ? ui.dueM : dueD.getMonth();
    const stY = ui.stY != null ? ui.stY : startD.getFullYear();
    const stM = ui.stM != null ? ui.stM : startD.getMonth();
    const inMonth = (iso, y, m) => iso && T.fromISO(iso).getFullYear() === y && T.fromISO(iso).getMonth() === m;
    const todayD = T.fromISO(S.demoDate);

    // Opened on a board it's placed on, or with a home board private to me: the crumb names where I see it.
    const here = r.name === 'board' && r.boardId !== t.boardId ? this.placementOf(t.id, r.boardId) : null;
    const cb = here ? S.boards[here.boardId] : b;
    const cl = here ? S.lists[here.listId] : list;
    const where = cb && !cb.stub
      ? [this.crumbLink('b', cb.name, 'Open ' + cb.name, () => this.showOnBoard(t, null, cb.id), cb), ' · ', cl ? this.crumbLink('l', cl.name, 'Open ' + cb.name + ' at ' + cl.name, () => this.showOnBoard(t, cl.id, cb.id)) : 'No list']
      : [PRIVATE_HOME];
    return Object.assign(base, {
      crumb: this.taskCrumb(t, where.concat(isSubtask(S, t) ? [] : [' · ', this.keyCopy(t)])),
      title: t.title,
      editingTitle: !!ui.editingTitle, showTitle: !ui.editingTitle,
      onEditTitle: () => this.setUI({ editingTitle: true, titleDraft: t.title }),
      onTitleDraft: (e) => this.setUI({ titleDraft: e.target.value }),
      onSaveTitle: () => {
        const v = (this.state.ui.titleDraft || '').trim();
        this.setUI({ editingTitle: false });
        if (v && v !== t.title) this.scopedEdit(t, { title: v }, { title: v }, 'renamed this task');
      },
      onCancelTitle: () => this.setUI({ editingTitle: false }),
      creatorName: creator.name, creatorColor: creator.color, creatorSrc: creator.avatar || null,
      byline: creator.name + ' created this on ' + T.fmtLong(T.toISO(new Date(t.createdAt))) + ' · updated ' + T.relTime(t.updatedAt, this.nowMs()),
      isOccurrence: !!series,
      seriesNote: series ? (series.paused ? 'Paused series · ' : '') + T.summarizeRule(series.rule) + (t.occurrenceDate ? ' · this occurrence is ' + T.fmtLong(t.occurrenceDate) : '') + '. Completing, rescheduling, or deleting this one does not change the rest.' : '',
      onOpenSeries: () => this.openSeriesEditor(t),
      memberOptions: ws.memberIds.filter((id) => b.visibility === 'workspace' || b.stub || b.memberIds.indexOf(id) >= 0).map((id) => this.member(id)).filter(Boolean),
      assigneeIds: (t.assigneeIds || []).slice(),
      assigneeKey: t.id,
      assigneeRows: ws.memberIds
        .filter((id) => b.visibility === 'workspace' || b.memberIds.indexOf(id) >= 0)
        .map((id) => this.member(id)).filter(Boolean)
        .map((m) => {
          const on = (t.assigneeIds || []).indexOf(m.id) >= 0;
          return {
            id: m.id, name: m.name, color: m.color, src: m.src, role: m.role || ({ owner: 'Owner', admin: 'Admin', guest: 'Guest' })[(ws.roles || {})[m.id]] || 'Member', selected: on,
            bg: on ? 'var(--surface-accent-subtle)' : 'transparent',
            onToggle: () => {
              const next = on ? (t.assigneeIds || []).filter((x) => x !== m.id) : (t.assigneeIds || []).concat([m.id]);
              this.taskVM().onAssignees(next);
            },
          };
        }),
      assigneeTrigger: (t.assigneeIds || []).length
        ? this.el('AvatarGroup', { members: (t.assigneeIds || []).map((id) => this.member(id)).filter(Boolean), size: 'sm', max: 4 })
        : this.el('span', { style: { color: 'var(--text-tertiary)', font: 'var(--type-body-sm)', cursor: 'pointer' } }, 'Assign someone'),
      onAssignees: (ids) => {
        const added = ids.filter((id) => (t.assigneeIds || []).indexOf(id) < 0);
        t.assigneeIds = ids;
        t.followers = (t.followers || []).concat(ids).filter((v, i, a) => a.indexOf(v) === i);
        added.forEach((id) => { if (id !== S.session.userId) this.notify(id, 'assigned', t, 'assigned you to'); });
        this.logAct(t, 'changed the assignees');
        this.touch();
      },
      priorityTrigger: this.el('PriorityBadge', { level: t.priority || 'none', showLabel: true, size: 'md' }),
      priorityMenu: T.PRIORITIES.map((p) => ({
        label: p.label, icon: t.priority === p.value ? 'check' : 'flag',
        onSelect: () => this.scopedEdit(t, { priority: p.value }, { priority: p.value }, 'set the priority to ' + p.label),
      })),
      labelOptions: b.labels.map((l) => ({ value: l.id, label: l.name })),
      labelIds: (t.labelIds || []).slice(),
      labelTrigger: (t.labelIds || []).length
        ? this.el('span', { style: { display: 'inline-flex', gap: 4, flexWrap: 'wrap', cursor: 'pointer' } }, this.labelsOf(t).map((l, i) => this.el('Tag', { key: i, tone: l.tone, size: 'sm', dot: true }, l.label)))
        : this.el('span', { style: { color: 'var(--text-tertiary)', font: 'var(--type-body-sm)', cursor: 'pointer' } }, 'No labels'),
      onLabels: (ids) => this.scopedEdit(t, { labelIds: ids }, { labelIds: ids }, 'changed the labels'),
      // The labels as rows in the popover, ticked when on (a dropdown inside the popover closed it).
      labelRows: b.labels.map((l) => {
        const on = (t.labelIds || []).includes(l.id);
        return {
          id: l.id, name: l.name, tone: l.tone, selected: on, bg: on ? 'var(--surface-accent-subtle)' : 'transparent',
          onToggle: () => {
            const ids = on ? (t.labelIds || []).filter((x) => x !== l.id) : (t.labelIds || []).concat([l.id]);
            this.scopedEdit(t, { labelIds: ids }, { labelIds: ids }, 'changed the labels');
          },
        };
      }),
      ...this.labelCreateVM(t, b),
      startTrigger: t.startDate
        ? this.el('span', { style: { font: 'var(--type-body-sm)', cursor: 'pointer' } }, T.fmtLong(t.startDate))
        : this.el('span', { style: { color: 'var(--text-tertiary)', font: 'var(--type-body-sm)', cursor: 'pointer' } }, 'No start date'),
      startYear: stY, startMonth: stM,
      startMonthLabel: T.MON_LONG[stM] + ' ' + stY,
      startSelected: inMonth(t.startDate, stY, stM) ? T.fromISO(t.startDate).getDate() : null,
      startToday: todayD.getFullYear() === stY && todayD.getMonth() === stM ? todayD.getDate() : null,
      onStartPrev: () => { const m = stM - 1; this.setUI({ stY: m < 0 ? stY - 1 : stY, stM: (m + 12) % 12 }); },
      onStartNext: () => { const m = stM + 1; this.setUI({ stY: m > 11 ? stY + 1 : stY, stM: m % 12 }); },
      startISO: t.startDate || null, todayISO: S.demoDate,
      onStartPick: (day) => {
        const iso = typeof day === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(day) ? day : stY + '-' + String(stM + 1).padStart(2, '0') + '-' + String(day).padStart(2, '0');
        if (t.dueDate && iso > t.dueDate) { this.pushToast({ tone: 'error', title: 'Start date is after the due date', description: 'Pick a start date on or before ' + T.fmtLong(t.dueDate) + '.' }); return; }
        this.patchTask(t.id, { startDate: iso }, 'set the start date to ' + T.fmtLong(iso));
      },
      onStartClear: () => this.patchTask(t.id, { startDate: null }, 'removed the start date'),
      dueTrigger: t.dueDate
        ? this.el('span', { style: { display: 'inline-flex', alignItems: 'center', gap: 8, cursor: 'pointer' } }, [
          this.el('DueDateBadge', { key: 'd', date: T.fmtLong(t.dueDate), status: T.dueStatus(t.dueDate, S.demoDate, t.done) }),
          t.dueTime ? this.el('span', { key: 't', style: { font: 'var(--type-meta)', color: 'var(--text-tertiary)' } }, T.fmtTime(t.dueTime)) : null,
        ])
        : this.el('span', { style: { color: 'var(--text-tertiary)', font: 'var(--type-body-sm)', cursor: 'pointer' } }, 'No due date'),
      dueYear: dueY, dueMonth: dueM,
      dueMonthLabel: T.MON_LONG[dueM] + ' ' + dueY,
      dueSelected: inMonth(t.dueDate, dueY, dueM) ? T.fromISO(t.dueDate).getDate() : null,
      dueToday: todayD.getFullYear() === dueY && todayD.getMonth() === dueM ? todayD.getDate() : null,
      dueTimeLabel: t.dueTime ? T.fmtTime(t.dueTime) : '',
      dueISO: t.dueDate || null,
      onDuePrev: () => { const m = dueM - 1; this.setUI({ dueY: m < 0 ? dueY - 1 : dueY, dueM: (m + 12) % 12 }); },
      onDueNext: () => { const m = dueM + 1; this.setUI({ dueY: m > 11 ? dueY + 1 : dueY, dueM: m % 12 }); },
      onDuePick: (day) => {
        let iso;
        if (typeof day === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(day)) iso = day;
        else if (typeof day === 'string') iso = day === 'Today' ? S.demoDate : day === 'Tomorrow' ? T.addDays(S.demoDate, 1) : T.addDays(S.demoDate, 7);
        else iso = dueY + '-' + String(dueM + 1).padStart(2, '0') + '-' + String(day).padStart(2, '0');
        this.rescheduleTask(t, iso);
      },
      onDueClear: () => this.patchTask(t.id, { dueDate: null, dueTime: null }, 'removed the due date'),
      onDueTime: (label) => {
        if (!label) { if (t.dueTime) this.patchTask(t.id, { dueTime: null }, 'removed the due time'); return; }
        const m = /^(\d+):(\d+)\s*(AM|PM)$/i.exec(label);
        if (!m) return;
        let h = parseInt(m[1], 10) % 12;
        if (/pm/i.test(m[3])) h += 12;
        this.patchTask(t.id, { dueTime: String(h).padStart(2, '0') + ':' + m[2] }, 'set the due time to ' + label);
      },
      cadence: series ? T.summarizeRule(series.rule) + (series.paused ? ' (paused)' : '') : 'Does not repeat',
      cadenceTone: series ? 'accent' : 'neutral',
      listTrigger: this.el('span', { style: { font: 'var(--type-body-sm)', cursor: 'pointer', display: 'inline-flex', alignItems: 'center', gap: 8 } }, [
        list ? list.name : 'No list',
        this.el('Icon', { key: 'c', name: 'chevron-down', size: 13, color: 'var(--text-tertiary)' }),
      ]),
      listMenu: [{ section: 'Move to' }].concat(b.listOrder.map((id) => ({
        label: S.lists[id].name, icon: id === t.listId ? 'check' : 'arrow-right', disabled: id === t.listId,
        onSelect: () => this.moveTask(t.id, id),
      }))),
      createdLabel: T.fmtLong(T.toISO(new Date(t.createdAt))),
      completeVariant: t.done ? 'secondary' : 'primary',
      completeLabel: t.done ? 'Reopen task' : b.completionListId && t.listId !== b.completionListId ? 'Mark complete and move to ' + S.lists[b.completionListId].name : 'Mark complete',
      onToggleDone: () => this.toggleDone(t.id),
      onCopyLink: () => this.copyLink(t),
      savedLabel: 'Saved ' + T.relTime(t.updatedAt, this.nowMs()),
      tab, tabOverview: tab === 'overview', tabActivity: tab === 'activity', tabFiles: tab === 'files',
      tabs: [
        { value: 'overview', label: 'Overview' },
        { value: 'activity', label: 'Activity', count: (t.activity || []).length },
        { value: 'files', label: 'Files', count: (t.attachments || []).length },
      ],
      onTab: (v) => this.setUI({ taskTab: v }),
    }, this.taskExtrasVM(t, b), {
      description: t.description || '',
      onDescription: (v) => this.scopedEdit(t, { description: v }, { description: v }, 'updated the description'),
      noChecklists: !(t.checklists || []).length,
      onAddChecklist: () => this.addChecklist(t),
      checklists: (t.checklists || []).map((cl) => {
        const doneCount = cl.items.filter((i) => i.done).length;
        return {
          id: cl.id, title: cl.title, total: cl.items.length, doneCount,
          progressLabel: cl.items.length ? doneCount + ' of ' + cl.items.length + ' done' : 'No items yet',
          editingTitle: ui.editingCl === cl.id, showTitle: ui.editingCl !== cl.id,
          onEditTitle: () => this.setUI({ editingCl: cl.id, clTitleDraft: cl.title }),
          onTitleDraft: (e) => this.setUI({ clTitleDraft: e.target.value }),
          onSaveTitle: () => { const v = (this.state.ui.clTitleDraft || '').trim(); if (v) cl.title = v; this.setUI({ editingCl: null }); this.touch(); },
          onDelete: () => this.openDialog({
            kind: 'confirm', tone: 'danger', title: 'Delete this checklist?', description: cl.title + ' and its ' + cl.items.length + ' items will be removed from this task.',
            confirmLabel: 'Delete checklist',
            onConfirm: () => { t.checklists = t.checklists.filter((c) => c.id !== cl.id); this.logAct(t, 'deleted the checklist ' + cl.title); this.closeDialog(); this.touch(); },
          }),
          newItem: (ui.newItems || {})[cl.id] || '',
          onNewItem: (e) => this.setUI({ newItems: Object.assign({}, ui.newItems || {}, { [cl.id]: e.target.value }) }),
          onAddItem: () => {
            const v = ((this.state.ui.newItems || {})[cl.id] || '').trim();
            if (!v) return;
            cl.items = cl.items.concat([{ id: T.uid('ci'), text: v, done: false }]);
            this.setUI({ newItems: Object.assign({}, this.state.ui.newItems || {}, { [cl.id]: '' }) });
            this.touch();
          },
          items: cl.items.map((it, i) => ({
            id: it.id, text: it.text, done: it.done, open: !it.done,
            isFirst: i === 0, isLast: i === cl.items.length - 1,
            editing: ui.editingItem === it.id, showText: ui.editingItem !== it.id,
            onToggle: () => { it.done = !it.done; this.logAct(t, (it.done ? 'checked' : 'unchecked') + ' "' + it.text + '"'); this.touch(); },
            onEdit: () => this.setUI({ editingItem: it.id, itemDraft: it.text }),
            onDraft: (e) => this.setUI({ itemDraft: e.target.value }),
            onSave: () => { const v = (this.state.ui.itemDraft || '').trim(); if (v) it.text = v; this.setUI({ editingItem: null }); this.touch(); },
            onCancel: () => this.setUI({ editingItem: null }),
            onUp: () => { const a = cl.items.slice(); a.splice(i - 1, 0, a.splice(i, 1)[0]); cl.items = a; this.touch(); },
            onDown: () => { const a = cl.items.slice(); a.splice(i + 1, 0, a.splice(i, 1)[0]); cl.items = a; this.touch(); },
            onDelete: () => { cl.items = cl.items.filter((x) => x.id !== it.id); this.touch(); },
            ctx: this.ctxKey('checkitem:' + it.id, [
              { label: it.done ? 'Mark not done' : 'Mark done', icon: 'circle-check', onSelect: () => { it.done = !it.done; this.logAct(t, (it.done ? 'checked' : 'unchecked') + ' "' + it.text + '"'); this.touch(); } },
              { label: 'Edit', icon: 'pencil', onSelect: () => this.setUI({ editingItem: it.id, itemDraft: it.text }) },
              { label: 'Copy text', icon: 'copy', onSelect: () => { if (navigator.clipboard) navigator.clipboard.writeText(it.text).catch(() => { }); this.pushToast({ title: 'Copied' }); } },
              { separator: true },
              { label: 'Move up', icon: 'chevron-up', disabled: i === 0, onSelect: () => { const a = cl.items.slice(); a.splice(i - 1, 0, a.splice(i, 1)[0]); cl.items = a; this.touch(); } },
              { label: 'Move down', icon: 'chevron-down', disabled: i === cl.items.length - 1, onSelect: () => { const a = cl.items.slice(); a.splice(i + 1, 0, a.splice(i, 1)[0]); cl.items = a; this.touch(); } },
              { separator: true },
              { label: 'Delete item', icon: 'trash', tone: 'danger', onSelect: () => { cl.items = cl.items.filter((x) => x.id !== it.id); this.touch(); } },
            ]),
          })),
        };
      }),
      attachCount: (t.attachments || []).length ? (t.attachments || []).length + ' file' + ((t.attachments || []).length === 1 ? '' : 's') : '',
      dropHint: 'Drop files here, or choose them from your computer. Images, PDFs, video, and text files get a preview.',
      onPickFiles: () => { this._uploadTarget = t.id; this.pickFiles(); },
      onFilesPicked: (e) => {
        const target = this.S.tasks[this._uploadTarget] || t;
        if (e.target.files && e.target.files.length) this.uploadFiles(target, e.target.files);
        e.target.value = '';
      },
      onDragOverFiles: (e) => { e.preventDefault(); },
      onDropFiles: (e) => {
        e.preventDefault();
        if (e.dataTransfer && e.dataTransfer.files && e.dataTransfer.files.length) this.uploadFiles(t, e.dataTransfer.files);
      },
      noFiles: !(t.attachments || []).length,
      filesAction: this.el('Button', { variant: 'primary', iconLeft: 'upload', onClick: () => { this._uploadTarget = t.id; this.pickFiles(); } }, 'Choose files'),
      attachments: (t.attachments || []).map((a) => {
        const kind = T.fileKind(a.name, a.mime);
        const up = S.users[a.uploaderId] || { name: 'Someone' };
        return {
          id: a.id, name: a.name,
          meta: [(a.name.split('.').pop() || '').toUpperCase(), T.fmtBytes(a.size), up.name, T.fmtShort(T.toISO(new Date(a.uploadedAt)))].filter(Boolean).join(' · '),
          kind: T.TILE_KIND[kind] || 'link',
          uploading: a.progress != null ? a.progress : undefined,
          failed: !!a.error, errorText: a.error || '',
          sessionOnly: a.storage === 'session',
          noPreview: !T.previewable(kind),
          canCover: kind === 'image' && a.progress == null,
          coverLabel: t.coverAttachmentId === a.id ? 'Remove as cover' : 'Use as card cover',
          onCover: () => { t.coverAttachmentId = t.coverAttachmentId === a.id ? null : a.id; this.touch(); },
          onOpen: () => this.openPreview(t, a),
          onRemove: () => this.removeAttachment(t, a),
          ctx: this.ctxKey('attachment:' + a.id, [
            { label: 'Open preview', icon: 'maximize-2', disabled: !T.previewable(kind) || a.progress != null, onSelect: () => this.openPreview(t, a) },
            { label: 'Download', icon: 'download', disabled: a.progress != null || !!a.error, onSelect: () => this.downloadAttachment(a) },
            kind === 'image' && a.progress == null ? { label: t.coverAttachmentId === a.id ? 'Remove as cover' : 'Use as card cover', icon: 'layout-grid', onSelect: () => { t.coverAttachmentId = t.coverAttachmentId === a.id ? null : a.id; this.touch(); } } : null,
            a.error ? { label: 'Try again', icon: 'repeat', onSelect: () => { const f = (this._uploads[a.id] || {}).file; if (f) this.readInto(t, a, f); } } : null,
            { label: 'Copy file name', icon: 'copy', onSelect: () => { if (navigator.clipboard) navigator.clipboard.writeText(a.name).catch(() => { }); this.pushToast({ title: 'Copied' }); } },
            { separator: true },
            { label: 'Remove', icon: 'trash', tone: 'danger', onSelect: () => this.removeAttachment(t, a) },
          ].filter(Boolean)),
          onRetry: () => { const f = (this._uploads[a.id] || { }).file; if (f) this.readInto(t, a, f); else this.pushToast({ tone: 'error', title: 'Cannot retry', description: 'Pick the file again. The original selection is gone.' }); },
        };
      }),
      meName: this.me.name, meColor: this.me.color, meSrc: this.me.avatar || null,
      mentionHint: 'Type @ and a first name to mention a teammate.',
      onNewComment: (e) => this.setUI({ newComment: e.target.value }),
      onPostComment: () => this.postComment(t),
      comments: (t.comments || []).slice().sort((a, b2) => a.createdAt - b2.createdAt).map((c) => {
        const u = S.users[c.authorId] || { name: 'Someone', color: 'gray' };
        return {
          id: c.id, author: { name: u.name, color: u.color, src: u.avatar || null }, body: c.body,
          ctx: this.ctxKey('comment:' + c.id, [
            { label: 'Copy text', icon: 'copy', onSelect: () => { if (navigator.clipboard) navigator.clipboard.writeText(c.body).catch(() => { }); this.pushToast({ title: 'Comment copied' }); } },
            { label: 'Copy link to comment', icon: 'link', onSelect: () => { if (navigator.clipboard) navigator.clipboard.writeText(location.origin + '/b/' + t.boardId + '/t/' + t.id + '#c-' + c.id).catch(() => { }); this.pushToast({ title: 'Link copied' }); } },
            { label: 'Quote in a reply', icon: 'message-square', onSelect: () => this.setUI({ newComment: '> ' + c.body.split('\n').join('\n> ') + '\n\n' }) },
            c.authorId === S.session.userId ? { separator: true } : null,
            c.authorId === S.session.userId ? { label: 'Edit comment', icon: 'pencil', onSelect: () => this.setUI({ editingComment: c.id, commentDraft: c.body }) } : null,
            c.authorId === S.session.userId ? { label: 'Delete comment', icon: 'trash', tone: 'danger', onSelect: () => this.openDialog({ kind: 'confirm', tone: 'danger', title: 'Delete your comment?', description: 'It will be removed from this task for everyone.', confirmLabel: 'Delete comment', onConfirm: () => { t.comments = t.comments.filter((x) => x.id !== c.id); this.closeDialog(); this.touch(); } }) } : null,
          ].filter(Boolean)),
          time: T.relTime(c.createdAt, this.nowMs()), edited: !!c.editedAt,
          mentions: this.mentionsIn(c.body).map((m) => '@' + m.name.split(' ')[0]),
          mine: c.authorId === S.session.userId,
          reactions: [['like', 'thumbs-up', 'Like'], ['agree', 'check', 'Agree'], ['great', 'star', 'Great'], ['seen', 'eye', 'Seen']].map((rx) => {
            const who = ((c.reactions || {})[rx[0]] || []).filter((id) => S.users[id]);
            const on = who.indexOf(S.session.userId) >= 0;
            return {
              icon: rx[1], on, label: who.length ? rx[2] + ' ' + who.length : rx[2],
              bg: on ? 'var(--tk-hero)' : 'var(--surface-default)', border: on ? 'rgba(28,28,25,.18)' : 'var(--border-subtle)',
              tip: who.length ? who.map((id) => S.users[id].name.split(' ')[0]).join(', ') : rx[2],
              onToggle: () => { const r2 = Object.assign({}, c.reactions || {}); const list = (r2[rx[0]] || []).filter((id) => id !== S.session.userId); if (!on) list.push(S.session.userId); r2[rx[0]] = list; c.reactions = r2; this.touch(); },
            };
          }),
          editing: ui.editingComment === c.id, showBody: ui.editingComment !== c.id,
          onEdit: () => this.setUI({ editingComment: c.id, commentDraft: c.body }),
          onDraft: (e) => this.setUI({ commentDraft: e.target.value }),
          onSave: () => { const v = (this.state.ui.commentDraft || '').trim(); if (v) { c.body = v; c.editedAt = Date.now(); } this.setUI({ editingComment: null }); this.touch(); },
          onCancel: () => this.setUI({ editingComment: null }),
          onDelete: () => this.openDialog({
            kind: 'confirm', tone: 'danger', title: 'Delete your comment?', description: 'It will be removed from this task for everyone.',
            confirmLabel: 'Delete comment',
            onConfirm: () => { t.comments = t.comments.filter((x) => x.id !== c.id); this.closeDialog(); this.touch(); },
          }),
        };
      }),
      activity: (t.activity || []).slice().sort((a, b2) => b2.at - a.at).map((a) => {
        const u = S.users[a.userId] || { name: 'Someone', color: 'gray' };
        return { id: a.id, name: u.name, color: u.color, src: u.avatar || null, text: a.text, when: T.relTime(a.at, this.nowMs()) };
      }),
      headerActions: this.el('span', { style: { display: 'inline-flex', gap: 8 } }, [
        this.el('Button', { key: 'f', iconLeft: following ? 'check' : 'eye', variant: 'subtle', size: 'sm', 'aria-pressed': following, title: following ? 'You get its updates in your Inbox. Click to stop.' : 'Get its comments and changes in your Inbox', onClick: () => this.toggleFollow(t) }, following ? 'Following' : 'Follow'),
        this.el('IconButton', { key: 'l', icon: 'link', label: 'Copy link', variant: 'subtle', size: 'sm', onClick: () => this.copyLink(t) }),
        this.el('DropdownMenu', { key: 'm', align: 'right', width: 232, onSelect: (it) => { if (it.onSelect) it.onSelect(); }, items: this.taskMenu(t), trigger: this.el('IconButton', { icon: 'ellipsis', label: 'Task actions', variant: 'subtle', size: 'sm' }) }),
      ]),
    });
  }

  /* The Labels picker's footer: a New label field (Enter or Add makes it on the board in the first
     colour the board isn't using, and ticks it here), Manage labels, and a one-time tip per board. */
  labelCreateVM(t, b) {
    const T = this.T; const ui = this.state.ui;
    const can = this.canOrganise() && !b.archived;
    const name = (ui.labelNew || '').trim();
    const problem = T.labelNameProblem(name, b.labels);
    const tipKey = 'tk.labelTip.' + b.id;
    let tipSeen = true;
    try { tipSeen = !!localStorage.getItem(tipKey); } catch { /* no storage: skip the tip */ }
    const create = (e) => {
      if (e && e.preventDefault) e.preventDefault();
      if (!can || !name || problem) return;
      const id = T.uid('lb');
      b.labels = b.labels.concat([{ id, name, tone: T.nextLabelTone(b.labels) }]);
      this.setUI({ labelNew: '' });
      this.touch();
      const ids = (t.labelIds || []).concat([id]);
      this.scopedEdit(t, { labelIds: ids }, { labelIds: ids }, 'added the label ' + name);
    };
    return {
      labelCanCreate: can, labelNew: ui.labelNew || '', labelProblem: problem, labelCanAdd: !!name && !problem,
      onLabelNew: (e) => this.setUI({ labelNew: e.target.value }),
      onLabelCreate: create,
      onLabelKey: (e) => { if (e.key === 'Enter') create(e); },
      onManageLabels: () => this.openLabelEditor(b),
      labelTip: !tipSeen,
      onLabelTipClose: () => { try { localStorage.setItem(tipKey, '1'); } catch { /* no storage */ } this.forceUpdate(); },
    };
  }

  // The task's key (TSK-12), kept quiet in the header: GitHub, Keni AI and search use it. Click to copy.
  keyCopy(t) {
    return this.el('button', {
      key: 'key', type: 'button', className: 'tkho', title: 'Copy ' + t.key + ' (mention it in a pull request to link it)',
      onClick: () => { try { navigator.clipboard.writeText(t.key); } catch (e) { /* no clipboard */ } this.pushToast({ tone: 'success', title: 'Copied ' + t.key }); },
      style: { border: 0, padding: '0 3px', margin: '0 -3px', borderRadius: 'var(--radius-sm)', background: 'none', font: 'inherit', color: 'inherit', cursor: 'pointer' },
    }, t.key);
  }

  // A subtask's header leads with a chip back to its parent, so you can step up without closing.
  /** A link in the task header's breadcrumb (the board, or its list). */
  crumbLink(key, label, title, onClick, board) {
    return this.el('button', {
      key, type: 'button', title, onClick, className: 'tkcrumb',
      style: { display: 'inline-flex', alignItems: 'center', gap: 8, maxWidth: 220, padding: 0, border: 'none', background: 'none', cursor: 'pointer', color: 'inherit', font: 'inherit', verticalAlign: 'bottom' },
    }, [
      board ? this.el('BoardIcon', { key: 'i', board, size: 'xs' }) : null,
      this.el('span', { key: 't', style: { minWidth: 0, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' } }, label),
    ]);
  }
  /** Opens the task's board with the task still open over it, its card (or its list) scrolled into view and outlined. */
  showOnBoard(t, listId, boardId) {
    this.setUI({ openTaskId: null });
    this.go('/b/' + (boardId || this.linkBoardOf(t)) + '/t/' + t.id);
    setTimeout(() => {
      const card = document.querySelector('[data-task-id="' + t.id + '"]');
      const col = listId ? document.querySelector('[data-ctx="list:' + listId + '"]') : null;
      const el = card || col;
      if (!el) return;
      el.scrollIntoView({ block: 'center', inline: 'center' });
      if (card) { card.classList.add('tk-flash'); setTimeout(() => card.classList.remove('tk-flash'), 2400); }
    }, 350);
  }
  taskCrumb(t, path) {
    const parent = t.parentId && this.S.tasks[t.parentId];
    if (!parent || parent.archived) return path;
    return this.el('span', { style: { display: 'flex', alignItems: 'center', gap: 8, minWidth: 0, marginBottom: 2 } }, [
      this.el('button', {
        key: 'p', type: 'button', className: 'tkho', title: 'Back to ' + (parent.title || 'the main task'), onClick: () => this.openTask(parent),
        style: { display: 'inline-flex', alignItems: 'center', gap: 4, minWidth: 0, maxWidth: '70%', height: 24, padding: '0 8px 0 8px', margin: '0 0 0 -8px', border: '1px solid var(--border-subtle)', borderRadius: 'var(--radius-md)', background: 'var(--surface-subtle)', cursor: 'pointer', font: 'var(--type-meta)', color: 'var(--text-secondary)' },
      }, [
        this.el('Icon', { key: 'i', name: 'arrow-left', size: 13, color: 'var(--text-secondary)' }),
        this.el('span', { key: 't', style: { minWidth: 0, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', color: 'var(--text-primary)' } }, parent.title || 'Untitled task'),
      ]),
      this.el('span', { key: 's', style: { minWidth: 0, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' } }, path),
    ]);
  }

  previewVM() {
    const T = this.T; const ui = this.state.ui;
    const t = ui.previewTask ? this.S.tasks[ui.previewTask] : null;
    const a = t ? (t.attachments || []).find((x) => x.id === ui.previewId) : null;
    if (!a) return { open: false, isImage: false, isPdf: false, isVideo: false, isText: false, isOther: false, zoom: 1, name: '', meta: '', text: '', imageNode: null, pdfNode: null, videoNode: null, onClose: () => this.setUI({ previewTask: null }) };
    const kind = T.fileKind(a.name, a.mime);
    const list = t.attachments || [];
    const up = this.S.users[a.uploaderId] || { name: 'Someone' };
    return {
      open: true, name: a.name,
      meta: [(a.name.split('.').pop() || '').toUpperCase(), T.fmtBytes(a.size), 'Added by ' + up.name].filter(Boolean).join(' · '),
      index: list.findIndex((x) => x.id === a.id) + 1, total: list.length,
      src: this.attSrc(a) || '',
      imageNode: kind === 'image' ? this.el('img', { src: this.attSrc(a) || '', alt: a.name, style: { maxWidth: '100%', maxHeight: '62vh', objectFit: 'contain', borderRadius: 'var(--radius-lg)', transform: 'scale(' + (ui.zoom || 1) + ')', transition: 'var(--transition-surface)' } }) : null,
      pdfNode: kind === 'pdf' ? this.el('iframe', { src: this.attSrc(a) || '', title: a.name, style: { width: '100%', height: '62vh', border: '1px solid var(--border-subtle)', borderRadius: 'var(--radius-lg)', background: '#fff' } }) : null,
      videoNode: kind === 'video' ? this.el('video', { src: this.attSrc(a) || '', controls: true, style: { width: '100%', maxHeight: '62vh', borderRadius: 'var(--radius-lg)', background: '#000' } }) : null,
      isImage: kind === 'image', isPdf: kind === 'pdf', isVideo: kind === 'video', isText: kind === 'text',
      isOther: !T.previewable(kind),
      text: ui.previewText || 'Loading…',
      zoom: ui.zoom || 1,
      onZoomIn: () => this.setUI({ zoom: Math.min(3, (this.state.ui.zoom || 1) + 0.25) }),
      onZoomOut: () => this.setUI({ zoom: Math.max(0.25, (this.state.ui.zoom || 1) - 0.25) }),
      onFit: () => this.setUI({ zoom: 1 }),
      onDownload: () => this.downloadAttachment(a),
      onClose: () => this.setUI({ previewTask: null, previewId: null }),
      onPrev: () => this.stepPreview(-1),
      onNext: () => this.stepPreview(1),
    };
  }

  recVM() {
    const T = this.T; const ui = this.state.ui;
    const openFlag = !!ui.recOpen;
    const t = ui.recTaskId ? this.S.tasks[ui.recTaskId] : null;
    const rule = ui.recRule || { freq: 'weekly', interval: 1, unit: 'week', weekdays: [], end: { type: 'never' }, startDate: this.S.demoDate, time: '09:00' };
    const series = t && t.seriesId ? this.S.series[t.seriesId] : null;
    const dates = openFlag ? T.enumerateOccurrences(rule, { max: 60 }) : [];
    const upcoming = dates.filter((d) => d >= this.S.demoDate).slice(0, 5);
    const clamped = upcoming.filter((d) => T.isClampedDate(rule, d));
    const ws = this.S.workspaces[this.S.currentWorkspaceId] || {};
    return {
      open: openFlag,
      title: series ? 'Recurring schedule' : 'Make this task recurring',
      description: series ? 'Each occurrence is its own task with its own completion, comments, and activity.' : 'Taskeni creates a separate task for each occurrence. Comments and activity are never copied forward.',
      hasSeries: !!series,
      freq: rule.freq || 'weekly',
      freqOptions: [
        { value: 'daily', label: 'Daily' }, { value: 'weekdays', label: 'Every weekday' },
        { value: 'weekly', label: 'Weekly on selected days' }, { value: 'monthly', label: 'Monthly' },
        { value: 'custom', label: 'Custom interval' },
      ],
      onFreq: (v) => this.setRule({ freq: v }),
      showWeekdays: rule.freq === 'weekly' || (rule.freq === 'custom' && rule.unit === 'week'),
      weekdays: T.DOW.map((_, k) => (k + this.weekStart()) % 7).map((i) => ({
        label: T.DOW_LONG[i].slice(0, 3), title: T.DOW_LONG[i], on: (rule.weekdays || []).indexOf(i) >= 0,
        onToggle: () => {
          const cur = (rule.weekdays || []).slice();
          const at = cur.indexOf(i);
          if (at >= 0) cur.splice(at, 1); else cur.push(i);
          this.setRule({ weekdays: cur });
        },
      })),
      showInterval: rule.freq === 'custom',
      interval: String(rule.interval || 1),
      onInterval: (e) => this.setRule({ interval: Math.max(1, parseInt(e.target.value, 10) || 1) }),
      unit: rule.unit || 'week',
      unitOptions: [{ value: 'day', label: 'Days' }, { value: 'week', label: 'Weeks' }, { value: 'month', label: 'Months' }],
      onUnit: (v) => this.setRule({ unit: v }),
      showMonthDay: rule.freq === 'monthly' || (rule.freq === 'custom' && rule.unit === 'month'),
      monthDay: String(rule.monthDay || 1),
      monthDayHint: 'If a month is shorter than this, the occurrence lands on that month\u2019s last day.',
      onMonthDay: (e) => this.setRule({ monthDay: Math.min(31, Math.max(1, parseInt(e.target.value, 10) || 1)) }),
      startDate: rule.startDate || this.S.demoDate,
      todayISO: this.S.demoDate,
      onStartDate: (iso) => this.setRule({ startDate: iso }),
      time: rule.time || '09:00',
      onTime: (e) => this.setRule({ time: e.target.value }),
      endType: (rule.end || {}).type || 'never',
      endOptions: [{ value: 'never', label: 'Never ends' }, { value: 'on', label: 'Ends on a date' }, { value: 'after', label: 'Ends after a number of occurrences' }],
      onEndType: (v) => this.setRule({ end: Object.assign({}, rule.end || {}, { type: v, date: (rule.end || {}).date || T.addDays(this.S.demoDate, 90), count: (rule.end || {}).count || 10 }) }),
      showEndDate: ((rule.end || {}).type === 'on'),
      endDate: (rule.end || {}).date || '',
      onEndDate: (iso) => this.setRule({ end: Object.assign({}, rule.end || {}, { date: iso }) }),
      showEndCount: ((rule.end || {}).type === 'after'),
      endCount: String((rule.end || {}).count || 10),
      onEndCount: (e) => this.setRule({ end: Object.assign({}, rule.end || {}, { count: Math.max(1, parseInt(e.target.value, 10) || 1) }) }),
      summary: T.summarizeRule(rule),
      nextLabel: series && series.paused ? 'Paused. Resume to generate occurrences again.' : upcoming.length ? 'Next occurrence ' + T.fmtLong(upcoming[0]) + '. Upcoming dates:' : 'No occurrences left in this schedule.',
      preview: upcoming.map((d, i) => ({ label: T.fmtWeekdayLong(d), tone: i === 0 ? 'orange' : 'gray' })),
      clampNote: clamped.length > 0,
      clampText: clamped.length ? 'Day ' + rule.monthDay + ' does not exist in every month, so ' + clamped.map((d) => T.fmtLong(d)).join(' and ') + ' use that month\u2019s last day.' : '',
      tzNote: 'Scheduled in the workspace time zone: ' + (ws.timezone || guessTimeZone()) + '.',
      pauseIcon: series && series.paused ? 'arrow-right' : 'clock',
      pauseLabel: series && series.paused ? 'Resume series' : 'Pause series',
      onPause: () => {
        series.paused = !series.paused;
        this.touch();
        this.pushToast({ title: series.paused ? 'Series paused' : 'Series resumed' });
      },
      onSkip: () => {
        const next = T.nextOccurrence(series, this.S.demoDate);
        if (!next) { this.pushToast({ title: 'Nothing left to skip' }); return; }
        series.skipped = (series.skipped || []).concat([next]);
        if (series.generated[next] && this.S.tasks[series.generated[next]]) { delete this.S.tasks[series.generated[next]]; delete series.generated[next]; }
        this.touch();
        this.pushToast({ title: 'Skipped ' + T.fmtLong(next) });
      },
      onEnd: () => this.openDialog({
        kind: 'confirm', tone: 'danger', title: 'End this series?',
        description: 'Existing tasks stay.',
        confirmLabel: 'End series',
        onConfirm: () => { series.ended = true; this.closeDialog(); this.setUI({ recOpen: false }); this.touch(); this.pushToast({ title: 'Series ended' }); },
      }),
      onClose: () => this.setUI({ recOpen: false }),
      footer: [
        this.el('Button', { key: 'c', variant: 'subtle', onClick: () => this.setUI({ recOpen: false }) }, 'Cancel'),
        series ? this.el('Button', { key: 'r', variant: 'destructive-subtle', onClick: () => {
          if (t) { t.seriesId = null; t.occurrenceDate = null; }
          this.setUI({ recOpen: false });
          this.touch();
          this.pushToast({ title: 'This task no longer repeats' });
        } }, 'Detach this task') : null,
        this.el('Button', { key: 's', variant: 'primary', onClick: () => this.saveSeries() }, series ? 'Save schedule' : 'Add schedule'),
      ].filter(Boolean),
    };
  }

  /* ───────── calendar ───────── */
  calAnchor() { return this.state.ui.calAnchor || this.S.demoDate; }
  calMode() { return this.state.ui.calMode || (this.state.w < COMPACT_MAX ? 'agenda' : 'month'); }
  eventTone(t, projected) {
    if (projected) return 'gray';
    if (t.done) return 'gray';
    if (t.dueDate && t.dueDate < this.S.demoDate) return 'danger';
    if (t.seriesId) return 'blue';
    if (t.dueDate === this.S.demoDate) return 'amber';
    return 'lavender';
  }
  tasksOnDate(tasks, iso) {
    return tasks.filter((t) => {
      if (t.startDate && t.dueDate) return iso >= t.startDate && iso <= t.dueDate;
      return t.dueDate === iso;
    });
  }
  projectedOn(boardId, iso) {
    const T = this.T;
    if (iso <= T.addDays(this.S.demoDate, T.LOOKAHEAD_DAYS)) return [];
    const out = [];
    Object.values(this.S.series).forEach((s) => {
      if (s.boardId !== boardId || s.ended) return;
      if ((s.skipped || []).indexOf(iso) >= 0) return;
      if (s.generated[iso]) return;
      const dates = T.enumerateOccurrences(s.rule, { until: iso, max: 400 });
      if (dates.indexOf(iso) >= 0) out.push({ series: s, date: iso, paused: s.paused });
    });
    return out;
  }
  /* `shown`: the board's tasks that pass its search and filters. */
  calVM(shown) {
    const T = this.T; const S = this.S; const r = this.state.route; const ui = this.state.ui;
    const b = S.boards[r.boardId];
    const mode = this.calMode();
    const anchor = this.calAnchor();
    const aD = T.fromISO(anchor);
    const tasks = shown || (b ? this.boardTasks(b) : []).filter((t) => !t.archived && !isSubtask(S, t) && (ui.showSnoozed || !isSnoozed(t, S.demoDate)));
    const dated = tasks.filter((t) => t.dueDate);
    const unscheduled = tasks.filter((t) => !t.dueDate && !t.done);
    const ws = this.weekStart();
    const cells = mode === 'week' ? T.weekGrid(anchor, ws) : T.monthGrid(aD.getFullYear(), aD.getMonth(), ws);
    const expanded = ui.calExpanded || null;
    const limit = mode === 'week' ? 8 : 3;
    const lanes = {}; // iso → the rows of that day, top to bottom; a row can be empty
    for (let w = 0; mode !== 'agenda' && w < cells.length; w += 7) {
      const week = cells.slice(w, w + 7);
      const first = week[0]; const last = week[6];
      const startOf = (t) => (t.startDate && t.startDate <= t.dueDate ? t.startDate : t.dueDate);
      const len = (t) => Math.round((T.fromISO(t.dueDate) - T.fromISO(startOf(t))) / 864e5);
      const rows = [];
      dated.filter((t) => startOf(t) <= last && t.dueDate >= first)
        .sort((x, y) => startOf(x).localeCompare(startOf(y)) || len(y) - len(x) || (x.dueTime || '').localeCompare(y.dueTime || '') || x.title.localeCompare(y.title))
        .forEach((t) => {
          const a = Math.max(0, week.indexOf(startOf(t))); const z = t.dueDate > last ? 6 : week.indexOf(t.dueDate);
          let row = rows.findIndex((used) => used.slice(a, z + 1).every((x) => !x));
          if (row < 0) row = rows.push(new Array(7).fill(null)) - 1;
          for (let i = a; i <= z; i++) rows[row][i] = { t, days: i === a ? z - a + 1 : 0, before: startOf(t) < first, after: t.dueDate > last };
        });
      week.forEach((iso, i) => { lanes[iso] = rows.map((row) => row[i]); while (lanes[iso].length && !lanes[iso][lanes[iso].length - 1]) lanes[iso].pop(); });
    }
    const cellVM = (iso) => {
      const d = T.fromISO(iso);
      const outside = mode === 'month' && d.getMonth() !== aD.getMonth();
      const today = iso === S.demoDate;
      const selected = ui.calSelected === iso;
      const real = (lanes[iso] || []).map((x) => {
        if (!x) return { gap: true };
        if (!x.days) return { gap: true, busy: true };
        const t = x.t;
        const cv = this.cardVM(t);
        return {
          days: x.days, before: x.before, after: x.after,
          ctx: 'task:' + t.id, title: t.title, tone: this.eventTone(t, false), time: t.dueTime ? T.fmtTime(t.dueTime).replace(':00', '') : '',
          done: t.done, tooltip: t.title + (t.seriesId ? ' · recurring occurrence' : '') + (t.dueDate < S.demoDate && !t.done ? ' · overdue' : '') + ' · drag to another date to reschedule',
          onOpen: this.guardClick(() => this.openTask(t)),
          onPointerDown: (e) => { e.stopPropagation(); this.pressStart(e, 'task', t.id, t.listId, iso); },
        };
      });
      const proj = this.projectedOn(b ? b.id : null, iso).map((p) => ({
        title: p.series.template.title + ' · projected', tone: 'gray', time: '', done: false,
        tooltip: 'Projected future occurrence. It becomes a real task when the date comes within ' + T.LOOKAHEAD_DAYS + ' days.',
        onOpen: () => this.pushToast({ title: 'Created ' + T.LOOKAHEAD_DAYS + ' days before it’s due' }),
        onPointerDown: () => {},
      }));
      // Future repeats fill the day's free rows, then go below.
      const evs = real.slice();
      proj.forEach((p) => { const free = evs.findIndex((x) => x.gap && !x.busy); if (free >= 0) evs[free] = p; else evs.push(p); });
      // Opening "+2 more" opens the whole week, so a bar never runs over a day that shows less.
      const open = expanded && cells.indexOf(expanded) >= 0 && Math.floor(cells.indexOf(expanded) / 7) === Math.floor(cells.indexOf(iso) / 7);
      const show = open ? evs : evs.slice(0, limit);
      const hidden = open ? 0 : evs.slice(limit).filter((x) => !x.gap || x.busy).length;
      return {
        iso, day: d.getDate(), events: show,
        overflow: hidden, hasOverflow: hidden > 0, canCollapse: open && expanded === iso && evs.length > limit,
        bg: selected ? 'var(--surface-accent-subtle)' : outside ? 'var(--surface-subtle)' : 'var(--surface-default)',
        bd: selected ? 'var(--border-accent)' : today ? 'var(--border-accent)' : 'var(--border-subtle)',
        numBg: today ? 'var(--surface-inverse)' : 'transparent',
        numColor: today ? 'var(--text-inverse)' : outside ? 'var(--text-tertiary)' : 'var(--text-secondary)',
        addLabel: 'Add a task on ' + T.fmtLong(iso),
        onSelect: () => this.setUI({ calSelected: iso }),
        onAdd: () => this.quickTaskOn(b, iso),
        onExpand: () => this.setUI({ calExpanded: expanded === iso ? null : iso }),
        isDropTarget: !!(this.state.drag && this.state.drag.active && this.state.drag.dateISO === iso),
      };
    };
    const agendaDays = [];
    const from = mode === 'week' ? T.weekGrid(anchor, ws)[0] : S.demoDate;
    for (let i = 0; i < 21; i++) {
      const iso = T.addDays(from, i);
      const rows = this.tasksOnDate(dated, iso).map((t) => this.cardVM(t));
      if (rows.length) agendaDays.push({ iso, label: iso === S.demoDate ? 'Today · ' + T.fmtLong(iso) : T.fmtWeekdayLong(iso), count: rows.length + (rows.length === 1 ? ' task' : ' tasks'), rows });
    }
    return {
      mode, isGrid: mode !== 'agenda', isAgenda: mode === 'agenda',
      modes: [{ value: 'month', label: 'Month' }, { value: 'week', label: 'Week' }, { value: 'agenda', label: 'Agenda' }],
      onMode: (v) => this.setUI({ calMode: v }),
      label: mode === 'week' ? T.fmtShort(T.weekGrid(anchor, ws)[0]) + ' – ' + T.fmtLong(T.weekGrid(anchor, ws)[6]) : T.MON_LONG[aD.getMonth()] + ' ' + aD.getFullYear(),
      onPrev: () => this.setUI({ calAnchor: mode === 'week' ? T.addDays(anchor, -7) : T.addMonthsClamped(anchor, -1, 1) }),
      onNext: () => this.setUI({ calAnchor: mode === 'week' ? T.addDays(anchor, 7) : T.addMonthsClamped(anchor, 1, 1) }),
      onToday: () => this.setUI({ calAnchor: S.demoDate }),
      weekdayNames: T.DOW.map((_, i) => ({ label: T.DOW[(i + ws) % 7] })),
      cells: cells.map(cellVM),
      agenda: agendaDays, agendaEmpty: agendaDays.length === 0,
      unscheduled: unscheduled.map((t) => {
        const cv = this.cardVM(t);
        cv.onSchedule = () => this.quickDateFor(t);
        return cv;
      }),
      unscheduledCount: unscheduled.length ? unscheduled.length + ' task' + (unscheduled.length === 1 ? '' : 's') : '',
      noUnscheduled: unscheduled.length === 0,
      dragHint: 'Drag a card onto a date, or pick one.',
    };
  }
  quickTaskOn(b, iso) {
    if (!b) return;
    this.setUI({ qaTitle: '', qaDate: iso });
    const build = () => ({
      kind: 'calendaradd', title: 'New task on ' + this.T.fmtLong(iso), width: 460,
      fields: [
        { type: 'text', label: 'Title', value: this.state.ui.qaTitle || '', placeholder: 'What needs doing?', onChange: (e) => { this.setUI({ qaTitle: e.target.value }); this.openDialog(build); } },
        { type: 'select', label: 'List', value: this.state.ui.qaList || b.listOrder[0], options: b.listOrder.map((id) => ({ value: id, label: this.S.lists[id].name })), onChange: (v) => { this.setUI({ qaList: v }); this.openDialog(build); } },
      ],
      confirmLabel: 'Create task',
      onConfirm: () => {
        const title = (this.state.ui.qaTitle || '').trim();
        if (!title) return;
        const listId = this.state.ui.qaList || b.listOrder[0];
        this.addTask(b.id, listId, title, true, { dueDate: iso });
        this.closeDialog();
        this.touch();
        this.pushToast({ tone: 'success', title: 'Task created on ' + this.T.fmtLong(iso) });
      },
    });
    this.openDialog(build);
  }
  quickDateFor(t) {
    this.openDialog(() => ({
      kind: 'setdate', title: 'Set a due date', width: 348,
      footerButtons: [{ label: 'Cancel', variant: 'subtle', onClick: () => this.closeDialog() }],
      fields: [{ type: 'date', value: t.dueDate || null, onPick: (iso) => { this.closeDialog(); this.rescheduleTask(t, iso); } }],
    }));
  }
  /* ───────── home infographics ─────────
     Three chart forms, all drawn from current task data:
     a dotted stacked column chart, a radial gauge on the featured gradient,
     and dotted horizontal bars with an average marker. */
  chartsVM() {
    const T = this.T; const S = this.S; const ui = this.state.ui; const me = this.me;
    const boards = T.visibleBoards(S, me.id).filter((b) => !b.archived);
    const scope = ui.chartScope === 'mine' ? 'mine' : 'all';
    const scopeLabel = scope === 'mine' ? 'Assigned to you' : 'Across your boards';
    const all = T.visibleTasks(S, me.id).filter((t) => scope === 'all' || (t.assigneeIds || []).indexOf(me.id) >= 0);
    const open = all.filter((t) => !t.done);
    const doneN = all.length - open.length;

    /* ── radial gauge ── */
    const cx = 120; const cy = 116; const R = 88; const START = 200; const SWEEP = 220;
    const polar = (t, rr) => {
      const a = ((START - SWEEP * t) * Math.PI) / 180;
      const rad = rr == null ? R : rr;
      return [cx + rad * Math.cos(a), cy - rad * Math.sin(a)];
    };
    const arcPath = (t0, t1, rr) => {
      const p0 = polar(t0, rr); const p1 = polar(t1, rr);
      const large = Math.abs(SWEEP * (t1 - t0)) > 180 ? 1 : 0;
      const rad = rr == null ? R : rr;
      return 'M ' + p0[0].toFixed(1) + ' ' + p0[1].toFixed(1) + ' A ' + rad + ' ' + rad + ' 0 ' + large + ' 1 ' + p1[0].toFixed(1) + ' ' + p1[1].toFixed(1);
    };
    const mineAll = T.visibleTasks(S, me.id).filter((t) => (t.assigneeIds || []).indexOf(me.id) >= 0);
    const mineDone = mineAll.filter((t) => t.done).length;
    const pct = mineAll.length ? mineDone / mineAll.length : 0;
    const head = polar(Math.max(0.001, pct));
    const gauge = {
      viewBox: '0 0 240 164', startX: polar(0)[0].toFixed(1), startY: polar(0)[1].toFixed(1), endX: polar(1)[0].toFixed(1), endY: polar(1)[1].toFixed(1), doneOf: mineDone + ' of ' + mineAll.length + ' done', openMine: mineAll.length - mineDone,
      trackPath: arcPath(0, 1),
      innerPath: arcPath(0, 1, R - 16),
      valuePath: arcPath(0, Math.max(0.001, pct)),
      hasValue: pct > 0.004,
      headX: head[0].toFixed(1), headY: head[1].toFixed(1),
      /* SVG <text> cannot hold an interpolated span, so the tick labels are built here. */
      tickNodes: React.createElement('g', { key: 'ticks' }, [0.25, 0.5, 0.75].map((t) => {
        const p = polar(t, R + 19);
        return React.createElement('text', {
          key: t, x: p[0].toFixed(1), y: p[1].toFixed(1),
          fill: 'var(--tk-hero-soft-ink)', fontSize: 11, textAnchor: 'middle', dominantBaseline: 'middle',
        }, Math.round(t * 100) + '%');
      })),
      pctLabel: Math.round(pct * 100) + '%',
      value: mineDone, unit: mineDone === 1 ? 'task done' : 'tasks done',
      ceilingLabel: mineAll.length + ' assigned to you',
      stats: (() => {
        const mine = T.visibleTasks(S, me.id).filter((t) => (t.assigneeIds || []).indexOf(me.id) >= 0 && !t.done);
        const od = mine.filter((t) => t.dueDate && t.dueDate < S.demoDate).length;
        const soon = mine.filter((t) => t.dueDate && t.dueDate >= S.demoDate && t.dueDate <= T.addDays(S.demoDate, 7)).length;
        return [
          { dot: PALETTE.coralInk, ring: PALETTE.coral, value: od, unit: od === 1 ? 'task' : 'tasks', label: 'Overdue', onOpen: () => { this.setUI({ dueTab: 'overdue' }); } },
          { dot: PALETTE.yellowInk, ring: PALETTE.yellow, value: soon, unit: soon === 1 ? 'task' : 'tasks', label: 'Due in 7 days', onOpen: () => { this.setUI({ dueTab: 'soon' }); } },
        ];
      })(),
      onOpen: () => this.go('/my'),
    };

    /* ── dotted stacked columns ── */
    const win = ui.chartWindow || 14;
    const groupBy = ui.chartGroup || 'priority';
    const hidden = ui.chartHidden || [];
    const days = Array.from({ length: win }, (_, i) => T.addDays(S.demoDate, i));
    const allSeries = groupBy === 'priority'
      ? [
        { key: 'urgent', label: 'Urgent', color: 'var(--priority-urgent)' },
        { key: 'high', label: 'High', color: 'var(--priority-high)' },
        { key: 'medium', label: 'Medium', color: 'var(--priority-medium)' },
        { key: 'rest', label: 'Low or none', color: 'var(--priority-low)' },
      ]
      : boards.slice(0, 6).map((b, i) => ({ key: b.id, label: b.name, color: 'var(--data-' + ((i % 6) + 1) + ')' }));
    const bucket = (t) => (groupBy === 'priority'
      ? (t.priority === 'urgent' || t.priority === 'high' || t.priority === 'medium' ? t.priority : 'rest')
      : t.boardId);
    const shownSeries = allSeries.filter((s) => hidden.indexOf(s.key) < 0);
    const perDay = days.map((d) => {
      const ts = open.filter((t) => t.dueDate === d);
      const m = {};
      shownSeries.forEach((s) => { m[s.key] = 0; });
      ts.forEach((t) => { const k = bucket(t); if (m[k] != null) m[k] += 1; });
      return { d, m, total: shownSeries.reduce((a, s) => a + m[s.key], 0) };
    });
    const colMax = Math.max(1, ...perDay.map((x) => x.total));
    const SEG = 20;
    const step = Math.max(1, Math.ceil(win / 5));
    const columns = perDay.map((x, i) => {
      const dashes = [];
      shownSeries.forEach((s) => {
        const n = x.m[s.key] > 0 ? Math.max(1, Math.round((x.m[s.key] / colMax) * SEG)) : 0;
        for (let k = 0; k < n && dashes.length < SEG; k++) dashes.push({ color: s.color });
      });
      while (dashes.length < SEG) dashes.push({ color: 'var(--surface-muted)' });
      return {
        key: x.d, dashes,
        label: i % step === 0 ? T.fmtShort(x.d) : '',
        tooltip: T.fmtWeekdayLong(x.d) + ' · ' + x.total + (x.total === 1 ? ' task due' : ' tasks due'),
        isToday: x.d === S.demoDate,
        onOpen: () => this.go('/my'),
      };
    });
    const overdue = open.filter((t) => t.dueDate && t.dueDate < S.demoDate).length;
    const windowTotal = perDay.reduce((a, x) => a + x.total, 0);

    /* ── dotted horizontal bars ── */
    const DOTS = 24;
    const counts = boards.map((b) => open.filter((t) => t.boardId === b.id).length);
    const barMax = Math.max(1, ...counts);
    const avg = boards.length ? open.length / boards.length : 0;
    const bars = boards.map((b, i) => {
      const v = counts[i];
      const n = v > 0 ? Math.max(1, Math.round((v / barMax) * DOTS)) : 0;
      const color = 'var(--data-' + ((i % 6) + 1) + ')';
      return {
        id: b.id, name: b.name, value: v,
        dots: Array.from({ length: DOTS }, (_, k) => ({ color: k < n ? color : 'var(--surface-muted)' })),
        onOpen: () => this.go('/b/' + b.id),
      };
    });

    return {
      gauge,
      colTitle: 'Due in the next ' + win + ' days',
      colMetric: windowTotal, colUnit: windowTotal === 1 ? 'task due' : 'tasks due',
      scopeLabel,
      overdueNote: overdue
        ? overdue + (overdue === 1 ? ' task is overdue ' : ' tasks are overdue ') + (scope === 'mine' ? 'and assigned to you' : 'across your boards')
        : (scope === 'mine' ? 'Nothing of yours is overdue' : 'Nothing overdue on your boards'),
      hasOverdue: overdue > 0,
      legend: allSeries.map((s) => ({
        label: s.label, color: hidden.indexOf(s.key) < 0 ? s.color : 'var(--sage-300)',
        dim: hidden.indexOf(s.key) >= 0,
        onToggle: () => {
          const cur = (this.state.ui.chartHidden || []).slice();
          const at = cur.indexOf(s.key);
          if (at >= 0) cur.splice(at, 1); else cur.push(s.key);
          this.setUI({ chartHidden: cur });
        },
      })),
      columns,
      yLabels: [{ label: String(colMax) }, { label: String(Math.round(colMax / 2)) }, { label: '0' }],
      groupTrigger: this.el('IconButton', { icon: 'sliders-horizontal', label: 'Group the chart', variant: 'subtle', size: 'sm' }),
      groupMenu: [
        { section: 'Stack by' },
        { label: 'Priority', icon: groupBy === 'priority' ? 'check' : 'flag', onSelect: () => this.setUI({ chartGroup: 'priority', chartHidden: [] }) },
        { label: 'Board', icon: groupBy === 'board' ? 'check' : 'columns-3', onSelect: () => this.setUI({ chartGroup: 'board', chartHidden: [] }) },
        { separator: true },
        { section: 'Count' },
        { label: 'Across your boards', icon: scope === 'all' ? 'check' : 'users', onSelect: () => this.setUI({ chartScope: 'all' }) },
        { label: 'Assigned to you', icon: scope === 'mine' ? 'check' : 'user', onSelect: () => this.setUI({ chartScope: 'mine' }) },
      ],
      windowTrigger: this.el('IconButton', { icon: 'calendar', label: 'Change the date range', variant: 'subtle', size: 'sm' }),
      windowMenu: [
        { section: 'Range' },
        { label: 'Next 7 days', icon: win === 7 ? 'check' : 'calendar', onSelect: () => this.setUI({ chartWindow: 7 }) },
        { label: 'Next 14 days', icon: win === 14 ? 'check' : 'calendar', onSelect: () => this.setUI({ chartWindow: 14 }) },
        { label: 'Next 30 days', icon: win === 30 ? 'check' : 'calendar', onSelect: () => this.setUI({ chartWindow: 30 }) },
      ],
      onExpandColumns: () => this.go('/my'),
      barTitle: 'Open tasks by board',
      barMetric: open.length, barUnit: open.length === 1 ? 'task open' : 'tasks open',
      bars, barsEmpty: bars.length === 0,
      markerLeft: ((avg / barMax) * 100).toFixed(1) + '%',
      markerLabel: avg.toFixed(avg % 1 ? 1 : 0) + ' avg',
      scaleLabels: [{ label: '0' }, { label: String(Math.round(barMax / 2)) }, { label: String(barMax) }],
      onExpandBars: () => this.go('/boards'),
    };
  }

  /* ───────── my tasks ───────── */
  /* "Reschedule" beside Overdue: one new due date for all of them, undone in one step. */
  overdueMenu(tasks) {
    const T = this.T; const today = this.S.demoDate;
    const dow = T.fromISO(today).getDay();
    const monday = T.addDays(today, ((8 - dow) % 7) || 7);
    const all = (iso) => {
      const undo = this.undoable('Reschedule ' + tasks.length + (tasks.length === 1 ? ' task' : ' tasks'), () => tasks.forEach((t) => {
        t.dueDate = iso;
        this.logAct(t, 'moved the due date to ' + T.fmtLong(iso));
      }));
      this.pushToast({ tone: 'success', title: tasks.length + (tasks.length === 1 ? ' task' : ' tasks') + ' now due ' + (iso === today ? 'today' : T.fmtLong(iso)), undo: true, undoAction: undo });
    };
    return [
      { section: tasks.length === 1 ? 'Move it to' : 'Move all ' + tasks.length + ' to' },
      { label: 'Today', icon: 'calendar', shortcut: T.fmtShort(today), onSelect: () => all(today) },
      { label: 'Tomorrow', icon: 'calendar', shortcut: T.fmtShort(T.addDays(today, 1)), onSelect: () => all(T.addDays(today, 1)) },
      { label: 'Next Monday', icon: 'calendar', shortcut: T.fmtShort(monday), onSelect: () => all(monday) },
      { separator: true },
      { label: 'Pick a date…', icon: 'calendar-days', onSelect: () => this.openDialog(() => ({
        kind: 'setdate', title: 'New due date', width: 348,
        footerButtons: [{ label: 'Cancel', variant: 'subtle', onClick: () => this.closeDialog() }],
        fields: [{ type: 'date', value: null, onPick: (iso) => { this.closeDialog(); all(iso); } }],
      })) },
    ];
  }
  myVM() {
    const T = this.T; const S = this.S; const ui = this.state.ui; const me = this.me;
    const boards = T.visibleBoards(S, me.id).filter((b) => !b.archived);
    const bf = ui.myBoards || []; const pf = ui.myPriority || [];
    let mine = T.visibleTasks(S, me.id).filter((t) => (t.assigneeIds || []).indexOf(me.id) >= 0 && !isSnoozed(t, S.demoDate));
    if (bf.length) mine = mine.filter((t) => bf.indexOf(t.boardId) >= 0);
    if (pf.length) mine = mine.filter((t) => pf.indexOf(t.priority) >= 0);
    const open = mine.filter((t) => !t.done);
    const ms = ui.mySort || 'due';
    const srt = (arr) => this.sortTasks(arr, ms);
    const groups = [
      { title: 'Overdue', rows: srt(open.filter((t) => t.dueDate && t.dueDate < S.demoDate)) },
      { title: 'Today', rows: srt(open.filter((t) => t.dueDate === S.demoDate)) },
      { title: 'Upcoming', rows: srt(open.filter((t) => t.dueDate && t.dueDate > S.demoDate)) },
      { title: 'No due date', rows: srt(open.filter((t) => !t.dueDate)) },
      { title: 'Completed', rows: mine.filter((t) => t.done).sort((a, b) => (b.completedAt || 0) - (a.completedAt || 0)) },
    ].filter((g) => g.rows.length).map((g) => ({ title: g.title, count: g.rows.length, rows: g.rows.map((t) => this.cardVM(t)), reschedule: g.title === 'Overdue' ? this.overdueMenu(g.rows) : null }));
    const agendaDays = [];
    for (let i = -7; i < 28; i++) {
      const iso = T.addDays(S.demoDate, i);
      const rows = this.tasksOnDate(mine.filter((t) => t.dueDate), iso);
      if (rows.length) agendaDays.push({ iso, label: iso === S.demoDate ? 'Today · ' + T.fmtLong(iso) : T.fmtWeekdayLong(iso), count: rows.length + (rows.length === 1 ? ' task' : ' tasks'), rows: rows.map((t) => this.cardVM(t)) });
    }
    return {
      eyebrow: 'Across ' + boards.length + (boards.length === 1 ? ' board' : ' boards'),
      sort: this.sortControl(ms, [['due', 'Due date'], ['priority', 'Priority'], ['title', 'Title'], ['updated', 'Recently updated'], ['created', 'Newest first']], (k) => this.setUI({ mySort: k })),
      view: ui.myView || 'list', isList: (ui.myView || 'list') === 'list', isCalendar: ui.myView === 'calendar',
      views: [{ value: 'list', label: 'List' }, { value: 'calendar', label: 'Calendar' }],
      onView: (v) => this.setUI({ myView: v }),
      boardOptions: boards.map((b) => ({ value: b.id, label: b.name, board: this.boardLook(b) })),
      boardFilter: bf, priorityFilter: pf,
      onBoardFilter: (v) => this.setUI({ myBoards: v }),
      onPriorityFilter: (v) => this.setUI({ myPriority: v }),
      hasFilters: bf.length > 0 || pf.length > 0,
      onClear: () => this.setUI({ myBoards: [], myPriority: [] }),
      countLabel: open.length + ' open · ' + (mine.length - open.length) + ' completed',
      groups, empty: groups.length === 0,
      emptyTitle: (bf.length || pf.length) ? 'No tasks match those filters' : 'Nothing is assigned to you',
      emptyBody: (bf.length || pf.length) ? 'Clear a filter to widen the results.' : 'When a teammate assigns you a task it shows up here, grouped by when it is due.',
      agenda: agendaDays,
    };
  }
  /* ───────── notifications ───────── */
  sortHeads(uiKey, keys) {
    const cur = this.state.ui[uiKey] || {};
    const out = {};
    keys.forEach((k) => {
      const on = cur.key === k;
      out[k] = {
        icon: on && cur.dir === 'asc' ? 'chevron-up' : 'chevron-down', op: on ? 1 : 0.35,
        color: on ? 'var(--text-primary)' : 'var(--text-tertiary)',
        onSort: () => this.setUI({ [uiKey]: on ? (cur.dir === 'desc' ? { key: k, dir: 'asc' } : {}) : { key: k, dir: k === 'name' ? 'asc' : 'desc' } }),
      };
    });
    return out;
  }
  sortRows(uiKey, rows) {
    const s = this.state.ui[uiKey] || {}; if (!s.key) return rows;
    const f = { name: 'name', pct: 'pctN', load: 'loadN', open: 'open', done: 'done', overdue: 'overdue' }[s.key];
    const m = s.dir === 'asc' ? 1 : -1;
    return rows.slice().sort((x, y) => (typeof x[f] === 'string' ? x[f].localeCompare(y[f]) : (x[f] - y[f])) * m || x.name.localeCompare(y.name));
  }


  /* ───────── search page ───────── */
  findVM() {
    const T = this.T; const S = this.S; const me = this.me;
    const q = (this.state.searchQ || '').trim().toLowerCase();
    const ws = S.workspaces[S.currentWorkspaceId];
    if (!q) return { empty: true, groups: [], emptyTitle: 'Search your workspace', emptyBody: 'Type a board name, a task title, or a task key such as TSK-214.' };
    const has = (v) => String(v || '').toLowerCase().indexOf(q) >= 0;
    const boards = T.visibleBoards(S, me.id).filter((b) => !b.archived && (has(b.name) || has(b.description)));
    const tasks = T.visibleTasks(S, me.id).filter((t) => S.boards[t.boardId] && (has(t.title) || has(t.description) || has(t.key)));
    const groups = [];
    if (boards.length) groups.push({ title: 'Boards', count: boards.length, items: boards.map((b) => ({ id: b.id, ctx: 'board:' + b.id, icon: b.icon || 'columns-3', board: this.boardLook(b), title: b.name || 'Untitled board', context: ws.name + (b.visibility === 'private' ? ' · private board' : ''), onOpen: () => this.go('/b/' + b.id) })) });
    if (tasks.length) groups.push({ title: 'Tasks', count: tasks.length, items: tasks.map((t) => ({ id: t.id, ctx: 'task:' + t.id, icon: t.done ? 'circle-check' : 'list', title: t.title || 'Untitled task', context: [ws.name, S.boards[t.boardId].name, parentLabel(S, t) || (S.lists[t.listId] || {}).name].filter(Boolean).join(' · ') + (t.dueDate ? ' · due ' + T.fmtLong(t.dueDate) : ''), onOpen: () => this.openTask(t) })) });
    return {
      groups, empty: groups.length === 0,
      emptyTitle: 'No results for "' + this.state.searchQ + '"',
      emptyBody: 'Nothing in the boards you can access matches. Private boards you are not a member of are never searched.',
    };
  }
  /* ───────── members ───────── */
  openInvite() {
    this.setUI({ invEmails: '', invRole: 'member' });
    const build = () => ({
      kind: 'invite', title: 'Invite people', width: 480,
      description: 'Each gets an email invite.',
      fields: [
        { type: 'area', label: 'Email addresses', value: this.state.ui.invEmails || '', placeholder: 'one@company.com\ntwo@company.com', hint: 'One per line.', onChange: (e) => { this.setUI({ invEmails: e.target.value }); this.openDialog(build); } },
        { type: 'select', label: 'Role', value: this.state.ui.invRole || 'member', options: [{ value: 'member', label: 'Member' }, { value: 'admin', label: 'Admin' }], onChange: (v) => { this.setUI({ invRole: v }); this.openDialog(build); } },
      ],
      confirmLabel: 'Send invitations',
      onConfirm: () => {
        const T = this.T;
        const emails = (this.state.ui.invEmails || '').split(/[\n,;]+/).map((e) => e.trim()).filter(Boolean);
        const bad = emails.filter((e) => !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(e));
        if (!emails.length || bad.length) { this.pushToast({ tone: 'error', title: 'Check the addresses', description: bad.length ? bad.join(', ') : 'Add at least one email address.' }); return; }
        emails.forEach((email) => this.addInvite({ wsId: this.S.currentWorkspaceId, email, role: this.state.ui.invRole || 'member' }));
        this.closeDialog();
        this.touch();
        this.pushToast({ tone: 'success', title: emails.length + ' invitation' + (emails.length === 1 ? '' : 's') + ' sent' });
      },
    });
    this.openDialog(build);
  }
  teamVM() {
    const T = this.T; const S = this.S; const me = this.me;
    const ws = S.workspaces[S.currentWorkspaceId];
    const myRole = T.roleOf(S, me.id);
    const canAdmin = myRole === 'owner' || myRole === 'admin';
    const roleTone = { owner: 'orange', admin: 'blue', member: 'gray', guest: 'leaf' };
    return {
      subtitle: ws.memberIds.length + ' people · you are ' + (myRole === 'owner' ? 'the owner' : 'an ' + myRole).replace('an member', 'a member') + '. ' + (canAdmin ? 'You can change roles and invite people.' : 'Only owners and admins can change roles.'),
      onInvite: () => this.openInvite(),
      roleOptions: [{ value: 'admin', label: 'Admin' }, { value: 'member', label: 'Member' }, { value: 'guest', label: 'Guest' }],
      members: ws.memberIds.map((id) => {
        const u = S.users[id];
        const role = ws.roles[id] || 'member';
        const editable = canAdmin && role !== 'owner' && id !== me.id;
        return {
          id, ctx: 'member:' + id, name: u.name, email: u.email, color: u.color, src: u.avatar || null, title: u.title || '—',
          role, roleLabel: role.charAt(0).toUpperCase() + role.slice(1), roleTone: roleTone[role] || 'gray',
          canEditRole: editable, fixedRole: !editable,
          onRole: (v) => { ws.roles[id] = v; this.touch(); this.pushToast({ tone: 'success', title: u.name + ' is now ' + (v === 'admin' ? 'an admin' : v === 'guest' ? 'a guest' : 'a member') }); },
          menuTrigger: this.el('IconButton', { icon: 'ellipsis', label: 'Actions for ' + u.name, variant: 'subtle', size: 'sm' }),
          menu: this.reg('member:' + id, [
            { label: 'View their tasks', icon: 'circle-check', onSelect: () => { this.setState({ searchQ: u.name }); this.go('/search'); } },
            { label: 'Edit job title', icon: 'pencil', disabled: !(canAdmin || id === me.id), onSelect: () => this.openJobTitle(id) },
            { label: u.avatar ? 'Change profile picture' : 'Add a profile picture', icon: 'user', disabled: !(canAdmin || id === me.id), onSelect: () => this.openAvatarDialog(id) },
            { separator: true },
            {
              label: id === me.id ? 'Leave workspace' : 'Remove from workspace', icon: 'trash', tone: 'danger',
              disabled: role === 'owner' || (!canAdmin && id !== me.id),
              onSelect: () => this.openDialog({
                kind: 'confirm', tone: 'danger',
                title: id === me.id ? 'Leave this workspace?' : 'Remove ' + u.name + '?',
                description: 'They lose access to every board in ' + ws.name + '.',
                confirmLabel: id === me.id ? 'Leave workspace' : 'Remove member',
                onConfirm: () => {
                  ws.memberIds = ws.memberIds.filter((x) => x !== id);
                  delete ws.roles[id];
                  Object.values(S.boards).forEach((b) => { b.memberIds = b.memberIds.filter((x) => x !== id); });
                  Object.values(S.tasks).forEach((t) => { t.assigneeIds = (t.assigneeIds || []).filter((x) => x !== id); });
                  this.closeDialog();
                  this.touch();
                  if (id === me.id) { this.go('/home'); return; }
                  this.pushToast({ title: u.name + ' removed' });
                },
              }),
            },
          ]),
        };
      }),
      invites: S.invitations.filter((i) => i.wsId === ws.id).map((i) => ({
        id: i.id, ctx: 'invite:' + i.id, email: i.email, role: i.boardId ? 'Guest · ' + ((S.boards[i.boardId] || {}).name || 'a board') : i.role.charAt(0).toUpperCase() + i.role.slice(1),
        status: i.status.charAt(0).toUpperCase() + i.status.slice(1),
        tone: i.status === 'pending' ? 'amber' : i.status === 'accepted' ? 'teal' : i.status === 'expired' ? 'gray' : 'danger',
        expiry: (i.status === 'pending' ? 'Expires ' + T.fmtLong(T.toISO(new Date(i.expiresAt))) : i.status === 'expired' ? 'Expired ' + T.fmtLong(T.toISO(new Date(i.expiresAt))) : 'Sent ' + T.fmtLong(T.toISO(new Date(i.sentAt)))) + (i.status !== 'pending' ? '' : i.emailStatus === 'failed' ? ' · email not delivered' + (i.emailError ? ' (' + i.emailError + ')' : '') : i.emailStatus === 'sent' ? ' · email sent' : i.emailStatus === 'queued' ? ' · sending email…' : ''),
        canResend: canAdmin && (i.status === 'expired' || i.status === 'revoked'),
        canRevoke: canAdmin && i.status === 'pending',
        canAccept: canAdmin && i.status === 'pending',
        onResend: () => { i.status = 'pending'; i.sentAt = Date.now(); i.expiresAt = Date.now() + 7 * 86400e3; i.token = T.randomToken(); T.queueEmail(S, i.email, 'invite', 'You are invited to ' + ws.name + ' on Taskeni', this.inviteLink(i)); this.touch(); this.pushToast({ tone: 'success', title: 'Invitation resent' }); },
        onRevoke: () => { i.status = 'revoked'; this.touch(); this.pushToast({ title: 'Invitation revoked' }); },
        onAccept: () => {
          const url = this.inviteLink(i);
          const done = () => this.pushToast({ tone: 'success', title: 'Invite link copied' });
          if (navigator.clipboard) navigator.clipboard.writeText(url).then(done, done); else done();
        },
      })),
      noInvites: S.invitations.filter((i) => i.wsId === ws.id).length === 0,
    };
  }
  /* ───────── settings ───────── */
  setVM() {
    const T = this.T; const S = this.S; const ui = this.state.ui; const me = this.me; const r = this.state.route;
    const ws = S.workspaces[S.currentWorkspaceId];
    const myRole = T.roleOf(S, me.id);
    // Pages of the settings side menu; the old tab names still land on their new page. On a phone,
    // /settings on its own is the menu.
    const OLD_TABS = { account: 'profile', workspace: 'general', workspaces: 'my-account', developers: 'api' };
    const tab = r.tab ? (OLD_TABS[r.tab] || r.tab) : (this.state.w < COMPACT_MAX ? 'menu' : 'profile');
    const others = ws.memberIds.filter((id) => id !== me.id);
    const prefs = S.prefs.notify || {};
    const acctDirty = (ui.setName != null && ui.setName !== me.name)
      || (ui.setTitle != null && ui.setTitle !== (me.title || ''))
      || (ui.setEmail != null && ui.setEmail !== me.email)
      || (ui.setTz != null && ui.setTz !== (me.timezone || guessTimeZone()));
    const wsDirty = (ui.setWsName != null && ui.setWsName !== ws.name)
      || (ui.setWsTz != null && ui.setWsTz !== ws.timezone)
      || (ui.setWsVis != null && ui.setWsVis !== ws.defaultVisibility);
    const unreadN = this.inboxUnread();
    let storeKb = 0;
    try { storeKb = Math.max(1, Math.round(JSON.stringify(S).length / 1024)); } catch (e) { storeKb = 0; }
    const acctMe = (S.accounts || []).find((x) => x.userId === me.id) || {};
    const tfaOn = !!(acctMe.tfa && acctMe.tfa.enabled);
    return {
      tab,
      onTab: (v) => this.go('/settings/' + v),
      isMobile: this.state.w < COMPACT_MAX,
      myRole, canManageWs: myRole === 'owner' || myRole === 'admin', isOwner: ws.ownerId === me.id,
      planId: ws.plan || 'free', memberCount: ws.memberIds.length,
      // Settings save as you go: these write straight away and return false when the value is refused.
      saveProfile: (patch) => {
        if ('name' in patch) {
          const name = String(patch.name || '').trim();
          if (!name) { this.pushToast({ tone: 'error', title: 'Your name can’t be empty' }); return false; }
          me.name = name;
        }
        if ('title' in patch) me.title = String(patch.title || '').trim();
        if ('timezone' in patch) me.timezone = patch.timezone;
        this.touch();
        return true;
      },
      saveWs: (patch) => {
        if (myRole !== 'owner' && myRole !== 'admin') { this.pushToast({ tone: 'error', title: 'Only owners and admins can change workspace settings' }); return false; }
        if ('name' in patch) {
          const n = String(patch.name || '').trim();
          if (!n) { this.pushToast({ tone: 'error', title: 'The workspace name can’t be empty' }); return false; }
          ws.name = n;
          ws.icon = n.slice(0, 1).toUpperCase();
        }
        if ('timezone' in patch) ws.timezone = patch.timezone;
        if ('defaultVisibility' in patch) ws.defaultVisibility = patch.defaultVisibility;
        this.touch();
        return true;
      },
      roleLine: (myRole === 'owner' ? 'Owner' : myRole === 'admin' ? 'Admin' : myRole === 'guest' ? 'Guest' : 'Member') + (me.title ? ' · ' + me.title : ''),
      accountDirty: acctDirty, accountClean: !acctDirty,
      accountState: acctDirty ? 'Unsaved changes' : 'All changes saved',
      onResetAccount: () => this.setUI({ setName: null, setTitle: null, setEmail: null, setTz: null }),
      startValue: S.prefs.startPage || 'home',
      startOptions: [{ value: 'home', label: 'Home' }, { value: 'my', label: 'My tasks' }, { value: 'boards', label: 'All boards' }, { value: 'inbox', label: 'Inbox' }],
      onStart: (v) => { S.prefs.startPage = v; this.touch(); this.pushToast({ title: 'Start page set' }); },
      weekStartValue: this.weekStart() ? 'monday' : 'sunday',
      weekStartOptions: [{ value: 'monday', label: 'Monday' }, { value: 'sunday', label: 'Sunday' }],
      onWeekStart: (v) => this.setPref('weekStart', v),
      densityValue: S.prefs.density || 'roomy',
      densityOptions: [{ value: 'roomy', label: 'Roomy' }, { value: 'compact', label: 'Compact' }],
      onDensity: (v) => { S.prefs.density = v; this.touch(); },
      railValue: !!S.prefs.sidebarCollapsed,
      // DS.Switch passes its change event; a plain boolean works too.
      onRail: (v) => { S.prefs.sidebarCollapsed = checkedOf(v); S.prefs.sidebarTouched = true; this.touch(); },
      wsReadOnly: myRole === 'member',
      wsReadOnlyNote: 'Ask an owner or admin to change workspace settings. Workspace owner: ' + ((S.users[ws.ownerId] || {}).name || '—') + '.',
      wsDirty: wsDirty, wsClean: !wsDirty,
      onResetWs: () => this.setUI({ setWsName: null, setWsIcon: null, setWsTz: null, setWsVis: null }),
      wsStats: [
        { value: ws.memberIds.length, label: 'Members' },
        { value: S.invitations.filter((i) => i.wsId === ws.id && i.status === 'pending').length, label: 'Pending invitations' },
        { value: Object.values(S.boards).filter((b) => b.wsId === ws.id && !b.archived && !b.stub).length, label: 'Boards' },
        { value: Object.values(S.boards).filter((b) => b.wsId === ws.id && b.visibility === 'private' && !b.stub).length, label: 'Restricted boards' },
      ],
      onOpenMembers: () => this.go('/members'),
      noUnread: unreadN === 0,
      unreadLabel: unreadN ? unreadN + (unreadN === 1 ? ' unread notification' : ' unread notifications') : 'Nothing unread',
      onMarkAll: () => { S.notifications.filter((n) => n.userId === me.id).forEach((n) => { n.read = true; }); this.touch(); this.pushToast({ title: 'All notifications marked read' }); },
      onOpenInbox: () => this.go('/inbox'),
      dataStats: [
        { value: Object.values(S.boards).filter((b) => !b.stub).length, label: 'Boards' },
        { value: Object.values(S.tasks).length, label: 'Tasks' },
        { value: Object.values(S.tasks).reduce((n, t) => n + (t.attachments || []).length, 0), label: 'Attachments' },
        { value: Object.values(S.series).length, label: 'Recurring schedules' },
      ],
      onExport: () => this.exportData(), canExportWs: myRole === 'owner' || myRole === 'admin',
      onImport: () => this.importData(),
      onReset: () => {},
      meName: ui.setName != null ? ui.setName : me.name, meColor: me.color,
      meAvatar: me.avatar || null,
      hasAvatar: !!me.avatar,
      avatarLabel: me.avatar ? 'Change picture' : 'Upload a picture',
      onAvatar: () => this.openAvatarDialog(me.id),
      onAvatarRemove: () => this.removeAvatar(me.id),
      wsCountLabel: (() => {
        const n = Object.values(S.workspaces).filter((w) => w.memberIds.indexOf(me.id) >= 0).length;
        const owned = Object.values(S.workspaces).filter((w) => w.ownerId === me.id).length;
        return n + (n === 1 ? ' workspace' : ' workspaces') + ' · you own ' + owned;
      })(),
      onNewWs: () => this.openNewWorkspace(),
      canLeaveWs: ws.ownerId !== me.id,
      wsTile: this.wsTile(ws, 48),
      wsHasAvatar: !!ws.avatar,
      wsCanEditPic: myRole !== 'member',
      wsAvatarLabel: ws.avatar ? 'Change picture' : 'Upload a picture',
      wsPicNote: ws.avatar ? 'Shown in the sidebar and the workspace switcher.' : 'Without a picture, Taskeni shows the owner’s photo, or the first letter of the name.',
      onWsAvatar: () => this.openWsAvatarDialog(ws.id),
      onWsAvatarRemove: () => this.removeAvatar(ws.id, 'ws'),
      onLeaveWs: () => this.leaveWorkspace(ws.id),
      myWorkspaces: Object.values(S.workspaces)
        .filter((w) => w.memberIds.indexOf(me.id) >= 0)
        .map((w) => {
          const role = (w.roles || {})[me.id] || 'member';
          const bs = Object.values(S.boards).filter((b) => b.wsId === w.id && !b.archived && !b.stub).length;
          const cur = w.id === S.currentWorkspaceId;
          return {
            id: w.id, name: w.name, tile: this.wsTile(w, 32),
            meta: w.memberIds.length + (w.memberIds.length === 1 ? ' person' : ' people') + ' · ' + bs + (bs === 1 ? ' board' : ' boards') + ' · ' + (w.timezone || 'UTC').replace(/_/g, ' '),
            roleLabel: role === 'owner' ? 'Owner' : role === 'admin' ? 'Admin' : 'Member',
            roleTone: role === 'owner' ? 'orange' : role === 'admin' ? 'teal' : 'gray',
            isCurrent: cur, canOpen: !cur, canLeave: role !== 'owner',
            bg: cur ? 'var(--surface-accent-subtle)' : 'var(--surface-subtle)',
            border: cur ? 'var(--border-accent)' : 'var(--border-subtle)',
            onOpen: () => this.switchWorkspace(w.id),
            onLeave: () => this.leaveWorkspace(w.id),
          };
        }),
      myInvites: S.invitations
        .filter((i) => i.status === 'pending' && i.email.toLowerCase() === (me.email || '').toLowerCase() && S.workspaces[i.wsId] && S.workspaces[i.wsId].memberIds.indexOf(me.id) < 0)
        .map((i) => ({
          id: i.id, wsName: S.workspaces[i.wsId].name,
          meta: 'As ' + i.role + ' · invited by ' + ((S.users[S.workspaces[i.wsId].ownerId] || {}).name || 'the owner') + ' · expires ' + T.fmtLong(T.toISO(new Date(i.expiresAt))),
          onAccept: () => this.acceptInvitation(i.id),
          onDecline: () => this.declineInvitation(i),
        })),
      noMyInvites: !S.invitations.some((i) => i.status === 'pending' && i.email.toLowerCase() === (me.email || '').toLowerCase() && S.workspaces[i.wsId] && S.workspaces[i.wsId].memberIds.indexOf(me.id) < 0),
      nameValue: ui.setName != null ? ui.setName : me.name,
      titleValue: ui.setTitle != null ? ui.setTitle : (me.title || ''),
      emailValue: ui.setEmail != null ? ui.setEmail : me.email,
      tzValue: ui.setTz != null ? ui.setTz : (me.timezone || guessTimeZone()),
      onName: (e) => this.setUI({ setName: e.target.value }),
      onTitle: (e) => this.setUI({ setTitle: e.target.value }),
      onEmail: () => {},
      onTz: (v) => this.setUI({ setTz: v }),
      saveLabel: 'Save profile',
      onSaveAccount: () => {
        const name = (ui.setName != null ? ui.setName : me.name).trim();
        if (!name) { this.pushToast({ tone: 'error', title: 'Name cannot be empty' }); return; }
        me.name = name;
        me.title = ui.setTitle != null ? ui.setTitle : me.title;
        me.timezone = ui.setTz != null ? ui.setTz : me.timezone;
        this.setUI({ setName: null, setTitle: null, setEmail: null, setTz: null });
        this.touch();
        this.pushToast({ tone: 'success', title: 'Profile saved' });
      },
      onPassword: () => {
        this.setUI({ pwCur: '', pwNew: '', pwNew2: '' });
        const pf = (k, label, ph) => ({ type: 'text', inputType: 'password', autoComplete: k === 'pwCur' ? 'current-password' : 'new-password', label, placeholder: ph, value: this.state.ui[k] || '', onChange: (e) => { this.setUI({ [k]: e.target.value }); this.openDialog(build); } });
        const build = () => ({
          kind: 'password', title: 'Change password', width: 440,
          description: 'Use 8 or more characters.',
          fields: [pf('pwCur', 'Current password', 'Your current password'), pf('pwNew', 'New password', 'At least 8 characters'), pf('pwNew2', 'Confirm new password', 'Type it again')],
          confirmLabel: 'Update password',
          onConfirm: () => this.changePassword(),
        });
        this.openDialog(build);
      },
      tfaStatus: tfaOn ? 'On' : 'Off', tfaTone: tfaOn ? 'teal' : 'gray',
      tfaAction: tfaOn ? 'Turn off' : 'Set up authenticator app', tfaVariant: tfaOn ? 'secondary' : 'primary',
      tfaText: tfaOn ? 'Signing in asks for a 6-digit code from your authenticator app. ' + (acctMe.tfa.backup || []).length + ((acctMe.tfa.backup || []).length === 1 ? ' backup code left.' : ' backup codes left.') : 'Add a second step to sign in: a 6-digit code from an authenticator app such as 1Password, Google Authenticator, or Authy.',
      onTfa: () => (tfaOn ? this.openTfaDisable() : this.openTfaSetup()),
      tfaOnNow: tfaOn,
      onBackupCodes: () => this.showBackupCodes(acctMe, false),
      sessionText: 'Signed in on this device since ' + T.fmtLong(T.toISO(new Date(S.session.startedAt || Date.now()))) + '. Sessions end after 30 days. Signing out everywhere ends every session, including this one.',
      onSignOutAll: () => this.openDialog({ kind: 'confirm', title: 'Sign out everywhere?', description: 'Including this one.', confirmLabel: 'Sign out everywhere', onConfirm: () => this.signOutEverywhere() }),
      onMyData: () => this.downloadMyData(),
      onDeleteAccount: () => this.openDeleteAccount(),
      wsNameValue: ui.setWsName != null ? ui.setWsName : ws.name,
      wsIconValue: ui.setWsIcon != null ? ui.setWsIcon : (ws.icon || ws.name.slice(0, 1)),
      wsTzValue: ui.setWsTz != null ? ui.setWsTz : ws.timezone,
      wsVisValue: ui.setWsVis != null ? ui.setWsVis : ws.defaultVisibility,
      visOptions: [{ value: 'workspace', label: 'Everyone in the workspace' }, { value: 'private', label: 'Only members I add' }],
      onWsName: (e) => this.setUI({ setWsName: e.target.value }),
      onWsIcon: (e) => this.setUI({ setWsIcon: e.target.value.slice(0, 1) }),
      onWsTz: (v) => this.setUI({ setWsTz: v }),
      onWsVis: (v) => this.setUI({ setWsVis: v }),
      onSaveWs: () => {
        if (myRole === 'member') { this.pushToast({ tone: 'error', title: 'Only owners and admins can change workspace settings' }); return; }
        const n = (ui.setWsName != null ? ui.setWsName : ws.name).trim();
        if (!n) { this.pushToast({ tone: 'error', title: 'Workspace name cannot be empty' }); return; }
        ws.name = n;
        ws.icon = n.slice(0, 1).toUpperCase();
        ws.timezone = ui.setWsTz != null ? ui.setWsTz : ws.timezone;
        ws.defaultVisibility = ui.setWsVis != null ? ui.setWsVis : ws.defaultVisibility;
        this.setUI({ setWsName: null, setWsIcon: null, setWsTz: null, setWsVis: null });
        this.touch();
        this.pushToast({ tone: 'success', title: 'Workspace saved' });
      },
      ownerName: (S.users[ws.ownerId] || {}).name || '—',
      transferTo: ui.setTransfer || '',
      transferOptions: others.map((id) => ({ value: id, label: S.users[id].name })),
      transferDisabled: myRole !== 'owner' || !ui.setTransfer,
      onTransferTo: (v) => this.setUI({ setTransfer: v }),
      onTransfer: () => {
        const to = ui.setTransfer;
        if (!to) return;
        this.openDialog({
          kind: 'confirm', tone: 'danger', title: 'Transfer ownership to ' + S.users[to].name + '?',
          description: 'You stay on as an admin.',
          confirmLabel: 'Transfer ownership',
          onConfirm: () => {
            ws.roles[ws.ownerId] = 'admin';
            ws.ownerId = to;
            ws.roles[to] = 'owner';
            this.setUI({ setTransfer: '' });
            this.closeDialog();
            this.touch();
            this.pushToast({ tone: 'success', title: 'Ownership transferred to ' + S.users[to].name });
          },
        });
      },
      deleteDisabled: myRole !== 'owner' || Object.values(S.workspaces).filter((w) => !w.invitedOnly).length < 2,
      onDeleteWs: () => this.openDialog({
        kind: 'confirm', tone: 'danger', title: 'Delete ' + ws.name + '?',
        description: 'Everything in it is deleted for everyone, for good.',
        confirmLabel: 'Delete workspace',
        onConfirm: () => {
          const ids = Object.values(S.boards).filter((b) => b.wsId === ws.id).map((b) => b.id);
          ids.forEach((bid) => {
            Object.values(S.tasks).filter((t) => t.boardId === bid).forEach((t) => { delete S.tasks[t.id]; });
            Object.values(S.lists).filter((l) => l.boardId === bid).forEach((l) => { delete S.lists[l.id]; });
            Object.values(S.series).filter((s) => s.boardId === bid).forEach((s) => { delete S.series[s.id]; });
            delete S.boards[bid];
          });
          delete S.workspaces[ws.id];
          const left = Object.values(S.workspaces).filter((w) => !w.invitedOnly).map((w) => w.id);
          this.closeDialog();
          if (left.length) { S.currentWorkspaceId = left[0]; this.touch(); this.go('/home'); }
          else { return; }
          this.pushToast({ title: 'Workspace deleted' });
        },
      }),
      permNote: myRole === 'owner'
        ? 'Only you can delete this workspace.'
        : myRole === 'admin'
          ? 'Only the owner can delete the workspace.'
          : 'Owners and admins manage the workspace.',
      prefs: [
        { key: 'assigned', label: 'Assignments' },
        { key: 'mentions', label: 'Mentions' },
        { key: 'comments', label: 'Comments on tasks I follow', description: 'Tasks you comment on or are assigned.' },
        { key: 'deadlines', label: 'Deadlines' },
      ].map((p) => ({
        label: p.label, description: p.description, on: prefs[p.key] !== false,
        onChange: (v) => { S.prefs.notify = Object.assign({}, prefs, { [p.key]: checkedOf(v) }); this.touch(); },
      })),
    };
  }

  /* The lifted card: a fixed layer that follows the pointer, tilted and shadowed on
     pickup, flying into its reserved gap on release. */
  liftVM() {
    const d = this.state.drag;
    if (!d || !d.active || !this.S) return { on: false, isCard: false, isList: false, card: {}, showHint: false };
    const settling = d.phase === 'settle';
    const tilt = settling ? 'rotate(0deg) scale(1)' : 'rotate(-2deg) scale(1.03)';
    const t = d.kind === 'task' ? this.S.tasks[d.id] : null;
    const list = d.kind === 'list' ? this.S.lists[d.id] : null;
    const board = this.S.boards[this.state.route.boardId];
    let hint = '';
    if (d.kind === 'task') {
      if (d.dateISO) hint = 'Reschedule to ' + this.T.fmtWeekdayLong(d.dateISO);
      else if (d.listId && this.S.lists[d.listId]) {
        const dest = this.S.lists[d.listId];
        hint = 'Drop in ' + dest.name + (board && board.completionListId === d.listId ? ' to complete this task' : '');
      }
    } else if (d.kind === 'list' && d.listId && this.S.lists[d.listId] && d.listId !== d.id) {
      hint = 'Move before ' + this.S.lists[d.listId].name;
    }
    return {
      on: true,
      isCard: d.kind === 'task', isList: d.kind === 'list',
      w: Math.round(d.w) + 'px',
      transform: 'translate3d(' + Math.round(d.x) + 'px,' + Math.round(d.y) + 'px,0) ' + tilt,
      transition: settling ? 'transform 190ms var(--ease-standard)' : 'none',
      card: t ? this.cardVM(t) : {},
      listName: list ? list.name : '',
      listCount: list ? String(Object.values(this.S.tasks).filter((x) => x.listId === list.id && !x.archived && !isSubtask(this.S, x)).length) : '',
      showHint: !settling && !!hint,
      hint: hint + '  ·  Esc to cancel',
    };
  }

  /* Shared by the top-bar avatar and the sidebar profile row. */
  profileItems() {
    const me = this.me;
    const ws = this.S.workspaces[this.S.currentWorkspaceId] || {};
    const role = this.T.roleOf(this.S, me.id);
    return [
      { section: me.name },
      { label: 'Account settings', icon: 'user', onSelect: () => this.go('/settings/profile') },
      { label: 'Notification preferences', icon: 'bell', onSelect: () => this.go('/settings/notifications') },
      { label: 'My tasks', icon: 'circle-check', onSelect: () => this.go('/my') },
      { separator: true },
      { section: ws.name || 'Workspace' },
      { label: 'Workspace settings', icon: 'settings', disabled: role === 'member', onSelect: () => this.go('/settings/general') },
      { separator: true },
      { section: 'Appearance' },
      { theme: true },
      { separator: true },
      { label: 'Sign out', icon: 'arrow-right', tone: 'danger', onSelect: () => this.signOut() },
    ];
  }

  /* ───────── render values ───────── */
  renderVals() {
    const NS = DS;
    if (NS && NS.ICONS && !NS.ICONS.rocket) Object.assign(NS.ICONS, {
      'palette': '<path d="M12 22a1 1 0 0 1 0-20 10 9 0 0 1 10 9 5 5 0 0 1-5 5h-2.25a1.75 1.75 0 0 0-1.4 2.8l.3.4a1.75 1.75 0 0 1-1.4 2.8z"></path> <circle cx="13.5" cy="6.5" r=".5" fill="currentColor"></circle> <circle cx="17.5" cy="10.5" r=".5" fill="currentColor"></circle> <circle cx="6.5" cy="12.5" r=".5" fill="currentColor"></circle> <circle cx="8.5" cy="7.5" r=".5" fill="currentColor"></circle>',
      'calculator': '<rect width="16" height="20" x="4" y="2" rx="2"></rect> <line x1="8" x2="16" y1="6" y2="6"></line> <line x1="16" x2="16" y1="14" y2="18"></line> <path d="M16 10h.01"></path> <path d="M12 10h.01"></path> <path d="M8 10h.01"></path> <path d="M12 14h.01"></path> <path d="M8 14h.01"></path> <path d="M12 18h.01"></path> <path d="M8 18h.01"></path>',
      'megaphone': '<path d="m3 11 18-5v12L3 14v-3z"></path> <path d="M11.6 16.8a3 3 0 1 1-5.8-1.6"></path>',
      'briefcase': '<path d="M16 20V4a2 2 0 0 0-2-2h-4a2 2 0 0 0-2 2v16"></path> <rect width="20" height="14" x="2" y="6" rx="2"></rect>',
      'code': '<path d="m16 18 6-6-6-6"></path> <path d="m8 6-6 6 6 6"></path>',
      'rocket': '<path d="M4.5 16.5c-1.5 1.26-2 5-2 5s3.74-.5 5-2c.71-.84.7-2.13-.09-2.91a2.18 2.18 0 0 0-2.91-.09z"></path> <path d="m12 15-3-3a22 22 0 0 1 2-3.95A12.88 12.88 0 0 1 22 2c0 2.72-.78 7.5-6 11a22.35 22.35 0 0 1-4 2z"></path> <path d="M9 12H4s.55-3.03 2-4c1.62-1.08 5 0 5 0"></path> <path d="M12 15v5s3.03-.55 4-2c1.08-1.62 0-5 0-5"></path>',
      'shopping-cart': '<circle cx="8" cy="21" r="1"></circle> <circle cx="19" cy="21" r="1"></circle> <path d="M2.05 2.05h2l2.66 12.42a2 2 0 0 0 2 1.58h9.78a2 2 0 0 0 1.95-1.57l1.65-7.43H5.12"></path>',
      'headphones': '<path d="M3 14h3a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-7a9 9 0 0 1 18 0v7a2 2 0 0 1-2 2h-1a2 2 0 0 1-2-2v-3a2 2 0 0 1 2-2h3"></path>',
      'graduation-cap': '<path d="M21.42 10.922a1 1 0 0 0-.019-1.838L12.83 5.18a2 2 0 0 0-1.66 0L2.6 9.08a1 1 0 0 0 0 1.832l8.57 3.908a2 2 0 0 0 1.66 0z"></path> <path d="M22 10v6"></path> <path d="M6 12.5V16a6 3 0 0 0 12 0v-3.5"></path>',
      'chart-column': '<path d="M3 3v16a2 2 0 0 0 2 2h16"></path> <path d="M18 17V9"></path> <path d="M13 17V5"></path> <path d="M8 17v-3"></path>',
    });
    const T = this.T;
    const signedOutNow = !!(this.state.ready && this.S && this.S.session.signedOut);
    const onboardingNow = !!(this.state.ready && this.S && !signedOutNow && this.S.session.onboarding && this.me);
    if (!this.state.ready || !T || !this.S || signedOutNow || onboardingNow) {
      return {
        booting: !this.state.fatal && !onboardingNow, showApp: false,
        onboarding: onboardingNow,
        ob: onboardingNow ? this.onboardVM() : { fields: [], steps: [], templates: [] },
        toasts: [], dialog: { open: false },
        due: { tasks: [], empty: false, hasMore: false, count: '', subtitle: '', views: [], focus: { upNext: [] }, tickets: [], showFocus: false, showList: false },
        skeletonColumns: [1, 2, 3, 4], menuSelect: () => {},
        ov: { kpis: [], boards: [], people: [], subtitle: '', avgNote: '', loadNote: '', comp: { segments: [], boardSpark: [], mineSegments: [], riskDots: [] } },
        bb: { boards: [], legend: [], scale: [], subtitle: '', empty: false },
        lift: { on: false, isCard: false, isList: false, card: {}, showHint: false },
        task: { open: false, exists: false, missing: false, checklists: [], comments: [], attachments: [], activity: [], tabs: [] },
        preview: { open: false, isImage: false, isPdf: false, isVideo: false, isText: false, isOther: false, name: '', meta: '', text: '', zoom: 1, imageNode: null, pdfNode: null, videoNode: null },
        rec: { open: false, weekdays: [], preview: [], freqOptions: [], unitOptions: [], endOptions: [], title: '', description: '', summary: '', nextLabel: '', tzNote: '', clampText: '', monthDayHint: '', freq: 'weekly', unit: 'week', interval: '1', monthDay: '1', startDate: '', time: '', endType: 'never', endDate: '', endCount: '10', pauseLabel: '', pauseIcon: 'clock', footer: null },
      };
    }
    const S = this.S; const r = this.state.route; const ui = this.state.ui;
    const signedIn = !!S.session.userId;
    const me = this.me;
    // Size classes (src/shared/layout): compact < 600 (bottom tab bar), medium 600–1023 (sidebar starts collapsed), expanded.
    const isMobile = this.state.w < COMPACT_MAX;
    const isTablet = this.state.w >= COMPACT_MAX && this.state.w < EXPANDED_MIN;
    const showApp = signedIn;

    const rowH = (S.prefs && S.prefs.density === 'compact') ? 36 : 44;
    const vals = {
      booting: false, showApp, skeletonColumns: [1, 2, 3, 4],
      menuSelect: (it) => { if (it && it.onSelect) it.onSelect(); },
      ui, searchQ: this.state.searchQ,
      rowProps: { style: { background: 'var(--surface-default)', border: '1px solid var(--border-subtle)', borderRadius: 'var(--radius-2xl)', height: rowH, flex: '0 0 ' + rowH + 'px', padding: '0 16px' } },
      priorityOptions: T.PRIORITIES.map((p) => ({ value: p.value, label: p.label })),
      dueFilterOptions: [{ value: 'any', label: 'Any due date' }, { value: 'overdue', label: 'Overdue' }, { value: 'today', label: 'Due today' }, { value: 'week', label: 'Due in 7 days' }, { value: 'none', label: 'No due date' }],
      doneFilterOptions: [{ value: 'any', label: 'All tasks' }, { value: 'open', label: 'Open only' }, { value: 'done', label: 'Completed only' }],
      tzOptions: timeZoneOptions((S.workspaces[S.currentWorkspaceId] || {}).timezone),
      toasts: this.state.toasts.map((t) => ({
        id: t.id, tone: t.tone, title: t.title, description: t.description,
        onDismiss: () => this.dismissToast(t.id),
        // Undo first, then the message's own action; a message can have either or both.
        actionNode: (t.undo && t.undoAction) || (t.actionLabel && t.onAction) ? this.el('span', { style: { display: 'flex', gap: 4, marginLeft: -12 } }, [
          t.undo && t.undoAction ? this.el('Button', { key: 'u', variant: 'subtle', size: 'sm', onClick: () => { this.dismissToast(t.id); t.undoAction(); } }, 'Undo') : null,
          t.actionLabel && t.onAction ? this.el('Button', { key: 'a', variant: 'subtle', size: 'sm', onClick: () => { this.dismissToast(t.id); t.onAction(); } }, t.actionLabel) : null,
        ].filter(Boolean)) : null,
      })),
    };

    /* app shell */
    if (showApp) {
      const ws = S.workspaces[S.currentWorkspaceId];
      const boards = T.visibleBoards(S, me.id);
      const myTasks = T.visibleTasks(S, me.id).filter((t) => (t.assigneeIds || []).indexOf(me.id) >= 0 && !isSnoozed(t, S.demoDate));
      const unread = this.inboxUnread();
      const board = r.name === 'board' ? S.boards[r.boardId] : null;
      // A board that isn't here (deleted, or a wrong link) gets the "no longer exists" screen.
      const canSee = board ? T.canSeeBoard(S, board, me.id) : r.name !== 'board';

      const collapsed = S.prefs.sidebarTouched ? !!S.prefs.sidebarCollapsed : isTablet;
      const myRole = T.roleOf(S, me.id);
      const myRoleLabel = (myRole === 'owner' ? 'Owner' : myRole === 'admin' ? 'Admin' : myRole === 'guest' ? 'Guest' : 'Member') + (me.title ? ' · ' + me.title : '');
      /* Sidebar boards: Starred (mine), the workspace's categories, then Boards (features/sidebar). */
      const openCount = {};
      for (const t of Object.values(S.tasks)) if (!t.archived && !t.done && !isSubtask(S, t)) openCount[t.boardId] = (openCount[t.boardId] || 0) + 1;
      const side = sidebarModel(S, me.id);
      const canOrg = myRole !== 'guest';
      const navShut = S.prefs.navCollapsed || {};
      const navRow = (b) => {
        const on = this.isStarred(b);
        return {
          id: 'b:' + b.id, dragId: b.id, draggable: true, ctx: 'board:' + b.id, label: b.name, icon: b.icon || 'columns-3', board: this.boardLook(b), count: openCount[b.id] || 0,
          star: { on, label: on ? 'Remove ' + b.name + ' from Starred' : 'Add ' + b.name + ' to Starred', onToggle: () => this.toggleStar(b) },
        };
      };
      const sectionToggle = (key) => () => this.setNavCollapsed(key, !navShut[key]);
      const headBtn = (key, icon, label, onClick) => this.el('IconButton', { key, icon, label, variant: 'subtle', size: 'sm', onClick, style: { width: 24, height: 24, minWidth: 24 } });
      const newCatBtn = canOrg ? headBtn('new', 'plus', 'New category', () => this.openNewCategory()) : null;
      const boardSections = [
        {
          id: 'starred', title: 'Starred', ctx: 'navsec:starred', collapsible: true, collapsed: !!navShut.starred, onToggle: sectionToggle('starred'),
          items: side.starred.map(navRow), accepts: true, addOnly: true,
          hint: 'Star boards to keep them here', dropHint: 'Drop to star this board',
        },
      ].concat(side.categories.map(({ category: c, boards: cb }) => ({
        id: 'cat:' + c.id, title: c.name, ctx: 'navcat:' + c.id, collapsible: true, collapsed: !!navShut['cat:' + c.id], onToggle: sectionToggle('cat:' + c.id),
        items: cb.map(navRow), accepts: canOrg, sortable: canOrg,
        hint: canOrg ? 'Drag boards here' : 'No boards you can see',
        actions: canOrg ? [
          this.el('DropdownMenu', {
            key: 'm', align: 'right', width: 200, onSelect: (it) => { if (it.onSelect) it.onSelect(); },
            trigger: headBtn('t', 'ellipsis', 'Options for ' + c.name),
            items: this.categoryMenu(c),
          }),
          newCatBtn,
        ] : null,
      })), [{
        id: 'boards', title: 'Boards', ctx: 'navsec:boards', collapsible: true, collapsed: !!navShut.boards, onToggle: sectionToggle('boards'),
        items: side.boards.map(navRow).concat([{ id: 'boards', ctx: 'nav:boards', label: 'All boards', icon: 'layout-grid' }]),
        accepts: canOrg, actions: newCatBtn ? [newCatBtn] : null,
      }]);

      vals.app = {
        // In the app's native frame the app draws the navigation (sidebar, tab bar) itself.
        isMobile, showSidebar: !isMobile && !this._engine, collapsed: collapsed, fold: !!this.state.fold,
        railWidth: collapsed ? 'var(--sidebar-width-collapsed)' : 'var(--sidebar-width)',
        navProps: { style: { width: '100%', height: 'auto', flex: '1 1 auto', minHeight: 0, border: 'none', borderRight: 'none' } },
        wsInitial: (ws.name || 'T').slice(0, 1).toUpperCase(), wsName: ws.name || '',
        navActive: r.name === 'board' && board ? 'b:' + board.id : r.name,
        // The top links stay put; Starred, categories and Boards scroll; Workspace stays at the bottom.
        navSections: [
          { id: 'main', region: 'top', title: ws.name, items: [
            { id: 'home', ctx: 'nav:home', label: 'Home', icon: 'house' },
            { id: 'my', ctx: 'nav:my', label: 'My tasks', icon: 'circle-check', count: myTasks.filter((t) => !t.done).length },
            { id: 'inbox', ctx: 'nav:inbox', label: 'Inbox', icon: 'inbox', count: unread || null, alert: unread > 0 },
            { id: 'reports', ctx: 'nav:reports', label: 'Reports', icon: 'chart-column' },
            // The Team page: owners and admins keep an eye on each person and board.
            ...(myRole === 'owner' || myRole === 'admin' ? [{ id: 'team', ctx: 'nav:team', label: 'Team monitoring', icon: 'users' }] : []),
            { id: 'activity', ctx: 'nav:activity', label: 'Activities', icon: 'message-square' },
          ] },
        ].concat(boardSections, [
          { id: 'workspace', region: 'bottom', title: 'Workspace', items: [
            { id: 'members', ctx: 'nav:members', label: 'Members', icon: 'users', count: ws.memberIds.length },
          ] },
        ]),
        onNavMove: (m) => this.onNavMove(m),
        onNavMoveSection: ({ id, before }) => { if (id.indexOf('cat:') === 0) this.moveCategory(id.slice(4), before); },
        onNav: (id) => {
          if (id.indexOf('b:') === 0) this.go('/b/' + id.slice(2));
          else if (id === 'settings') this.go('/settings/profile');
          else this.go('/' + id);
        },
        // data-tk-drag: in the Mac app the brand area moves the window (features/MacShell).
        brand: collapsed ? this.el('div', { 'data-tk-drag': '', style: { display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 12 } }, [
          this.el('img', { key: 'mk', src: '/brand/taskeni-mark.svg', alt: 'Taskeni', style: { display: 'block', width: 28, height: 28, flex: '0 0 auto' } }),
          this.el('span', { key: 'i', style: { display: 'inline-flex' } }, this.wsTile(ws, 28)),
          this.el('IconButton', { key: 'x', icon: 'chevron-right', label: 'Expand sidebar', variant: 'subtle', size: 'sm', onClick: () => { S.prefs.sidebarCollapsed = false; S.prefs.sidebarTouched = true; this.touch(); } }),
        ]) : this.el('div', { 'data-tk-drag': '', style: { display: 'flex', flexDirection: 'column', gap: 12, width: '100%' } }, [
          this.el('div', { key: 'logo', style: { display: 'flex', alignItems: 'center', gap: 9, padding: '2px 0 0 7px' } }, [
            this.el('img', { key: 'mk', src: '/brand/taskeni-mark.svg', alt: '', style: { display: 'block', width: 26, height: 26, flex: '0 0 auto' } }),
            this.el('span', { key: 'wm', style: { font: "500 19px/1 'Geist', sans-serif", letterSpacing: '-.03em', color: PALETTE.ink } }, 'Taskeni'),
            this.el('span', { key: 'col', style: { marginLeft: 'auto', display: 'inline-flex', flex: '0 0 auto' } },
              this.el('IconButton', { icon: 'chevron-left', label: 'Collapse sidebar', variant: 'subtle', size: 'sm', onClick: () => { S.prefs.sidebarCollapsed = true; S.prefs.sidebarTouched = true; this.touch(); } })),
          ]),
          this.el('DropdownMenu', {
            key: 'ws', align: 'left', width: 240, style: { display: 'block', width: '100%' }, onSelect: (it) => { if (it.onSelect) it.onSelect(); },
            trigger: this.el('button', {
              type: 'button',
              style: { display: 'flex', alignItems: 'center', gap: 10, width: '100%', minWidth: 0, height: 40, padding: '0 9px 0 7px', border: '1px solid var(--border-subtle)', borderRadius: 'var(--radius-lg)', background: 'var(--surface-subtle)', cursor: 'pointer', textAlign: 'left' }, className: 'tk-ws-btn',
            }, [
              this.el('span', { key: 'i', style: { display: 'inline-flex', flex: '0 0 auto' } }, this.wsTile(ws, 24)),
              this.el('span', { key: 'n', style: { flex: 1, minWidth: 0, font: 'var(--weight-medium) 14px/24px var(--font-core)', color: 'var(--text-primary)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' } }, ws.name),
              this.el('span', { key: 'c', style: { marginLeft: 'auto', display: 'inline-flex' } }, this.el('Icon', { name: 'chevron-down', size: 14, color: 'var(--text-tertiary)' })),
            ]),
            items: [{ section: 'Switch workspace' }].concat(Object.values(S.workspaces).filter((w) => w.memberIds.indexOf(me.id) >= 0).map((w) => {
              const rl = (w.roles || {})[me.id] || 'member';
              const rlLabel = rl === 'owner' ? 'Owner' : rl === 'admin' ? 'Admin' : 'Member';
              return {
                // The workspace's own avatar, its name and my role; a tick on the right marks the current one.
                label: this.el('span', { style: { display: 'flex', alignItems: 'center', gap: 12, minWidth: 0 } }, [
                  this.el('span', { key: 't', style: { display: 'inline-flex', flex: '0 0 auto' } }, this.wsTile(w, 28)),
                  this.el('span', { key: 'x', style: { display: 'flex', flexDirection: 'column', gap: 2, minWidth: 0 } }, [
                    this.el('span', { key: 'n', style: { display: 'block', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis', font: 'var(--weight-medium) var(--text-sm)/1.3 var(--font-core)' } }, w.name),
                    this.el('span', { key: 'r', style: { display: 'block', font: 'var(--type-meta)', color: 'var(--text-tertiary)' } }, rlLabel),
                  ]),
                ]),
                shortcut: w.id === S.currentWorkspaceId ? this.el('Icon', { name: 'check', size: 15, color: 'var(--text-primary)' }) : null,
                onSelect: () => { if (w.id !== S.currentWorkspaceId) this.switchWorkspace(w.id); },
              };
            }), [
              { separator: true },
              { label: 'New workspace', icon: 'plus', onSelect: () => this.openNewWorkspace() },
              { label: 'Manage workspaces', icon: 'folder', onSelect: () => this.go('/settings/my-account') },
              { label: 'Workspace settings', icon: 'settings', onSelect: () => this.go('/settings/general') },
            ]),
          }),
        ]),
        navFooter: null,
        profileOpen: !!this.state.ui.profileOpen,
        onProfileOpen: (v) => this.setUI({ profileOpen: v }),
        profileRows: this.profileItems().map((it) => ({
          isSection: !!it.section, isSeparator: !!it.separator, isTheme: !!it.theme, isItem: !it.section && !it.separator && !it.theme,
          themeValue: S.prefs.theme || 'system',
          onTheme: (val) => this.setPref('theme', val),
          label: it.section || it.label, icon: it.icon || 'chevron-right',
          disabled: !!it.disabled,
          color: it.disabled ? 'var(--text-disabled)' : it.tone === 'danger' ? 'var(--text-danger)' : 'var(--text-primary)',
          iconColor: it.disabled ? 'var(--text-disabled)' : it.tone === 'danger' ? 'var(--text-danger)' : 'var(--text-tertiary)',
          onClick: () => { this.setUI({ profileOpen: false }); if (!it.disabled && it.onSelect) it.onSelect(); },
        })),
        // Account menu in the top bar, after notifications: the avatar in a 36px rounded square, like the bell.
        profileTrigger: this.el('button', {
          type: 'button', title: me.name + ' · ' + myRoleLabel, 'aria-label': 'Account menu for ' + me.name,
          className: 'tk-ws-btn', style: { display: 'inline-flex', alignItems: 'center', justifyContent: 'center', width: 36, height: 36, padding: 0, borderRadius: 'var(--radius-lg)', borderWidth: 1, borderStyle: 'solid', borderColor: 'var(--border-default)', background: 'var(--surface-default)', boxShadow: 'var(--shadow-xs)', cursor: 'pointer' },
        }, this.el('Avatar', { name: me.name, src: me.avatar || null, color: me.color, size: 'md', style: { borderRadius: 'var(--radius-md)' } })),
        showSearchField: !isMobile,
        // The Search page's own field; the top bar's field opens the search palette (features/Palette).
        onSearch: (e) => { const v = e && e.target ? e.target.value : String(e || ''); this.setState({ searchQ: v }); },
        onSearchClear: () => this.setState({ searchQ: '' }),
        onSearchOpen: (q) => this._fx && this._fx.open('palette', { q: typeof q === 'string' ? q : '' }),
        onSearchKey: (e) => {
          if (e.metaKey || e.ctrlKey || e.altKey || e.key === 'Tab' || e.key === 'Escape') return;
          const ch = e.key.length === 1 && e.key !== ' ' ? e.key : '';
          if (ch || e.key === 'Enter' || e.key === ' ' || e.key === 'ArrowDown') { e.preventDefault(); if (this._fx) this._fx.open('palette', { q: ch }); }
        },
        needsVerify: !!(S.accounts[0] && S.accounts[0].verified === false) && !this.state.verifySent,
        meEmail: me.email,
        onResendVerify: () => this.resendVerification(),
        unread: unread || null,
        onQuickAdd: () => this.openQuickAdd(),
        onAssistant: () => this._fx && this._fx.open('assistant'),
        avatarTrigger: this.el('button', { type: 'button', style: { border: 'none', background: 'none', padding: 0, cursor: 'pointer', borderRadius: '50%' } }, this.el('Avatar', { name: me.name, src: me.avatar || null, color: me.color, size: 'md' })),
        profileMenu: this.profileItems(),
        mobileItems: [
          { id: 'home', label: 'Home', icon: 'house' },
          { id: 'my', label: 'My tasks', icon: 'circle-check' },
          { id: 'boards', label: 'Boards', icon: 'columns-3' },
          { id: 'inbox', label: 'Inbox', icon: 'inbox', badge: unread > 0 },
          { id: 'more', label: 'More', icon: 'ellipsis' },
        ],
        mobileActive: r.name === 'board' ? 'boards' : r.name,
        onMobileNav: (id) => {
          if (id === 'more') this.openDialog({
            kind: 'more', title: 'More', width: 380,
            footerButtons: [
              { label: 'Members', variant: 'secondary', onClick: () => { this.closeDialog(); this.go('/members'); } },
              { label: 'Settings', variant: 'secondary', onClick: () => { this.closeDialog(); this.go('/settings/profile'); } },
              { label: 'Reports', variant: 'secondary', onClick: () => { this.closeDialog(); this.go('/reports'); } },
              ...(myRole === 'owner' || myRole === 'admin' ? [{ label: 'Team monitoring', variant: 'secondary', onClick: () => { this.closeDialog(); this.go('/team'); } }] : []),
              { label: 'Search', variant: 'primary', onClick: () => { this.closeDialog(); this.go('/search'); } },
            ],
          });
          else this.go('/' + id);
        },
        demoBar: false,
      };

      vals.demo = {
        dateLabel: T.fmtLong(S.demoDate),
        note: 'Occurrences are generated on open, ' + T.LOOKAHEAD_DAYS + ' days ahead. No server scheduler.',
        onDay: () => {},
        onWeek: () => {},
        onReset: () => {},
      };

      vals.scr = {
        home: r.name === 'home', boards: r.name === 'boards',
        board: r.name === 'board' && canSee, noAccess: r.name === 'board' && !canSee,
        my: r.name === 'my', inbox: r.name === 'inbox', search: r.name === 'search', activity: r.name === 'activity',
        members: r.name === 'members', settings: r.name === 'settings', reports: r.name === 'reports', team: r.name === 'team',
      };

      if (!canSee && board) {
        vals.noAccess = {
          title: "You don't have access to this board",
          body: board.name + ' is private. Only the members added to it can see its tasks, even workspace admins.',
          from: (S.users[board.creatorId] || {}).name || 'the board creator',
          action: this.el('Button', { variant: 'secondary', iconLeft: 'arrow-left', onClick: () => this.go('/boards') }, 'Back to all boards'),
        };
      } else if (!canSee) {
        vals.noAccess = { title: 'This board no longer exists', body: 'It may have been deleted. Ask a workspace admin if you think that is wrong.', from: (S.users[ws.ownerId] || {}).name, action: this.el('Button', { variant: 'secondary', onClick: () => this.go('/boards') }, 'Back to all boards') };
      } else {
        vals.noAccess = { title: '', body: '', from: '', action: null };
      }

      /* home */
      const open = T.visibleTasks(S, me.id).filter((t) => !t.done);
      // The team analytics live on the Team page; Home keeps your own work.
      const HI = r.name === 'team' ? this.homeIdx() : null;
      vals.homeKey = HI ? HI.key : ''; // the Home analytics cards redraw only when this changes
      // Home's cards about your own work redraw only when this changes.
      vals.myKey = r.name === 'home' ? [this.state.rev, me.id, S.currentWorkspaceId, S.demoDate, S.prefs.lastHomeAt || 0].join('|') : '';
      const all = HI ? HI.all : [];
      const overdue = myTasks.filter((t) => !t.done && t.dueDate && t.dueDate < S.demoDate).sort((a, b) => a.dueDate.localeCompare(b.dueDate));
      const upcoming = myTasks.filter((t) => !t.done && t.dueDate && t.dueDate >= S.demoDate && t.dueDate <= T.addDays(S.demoDate, 7)).sort((a, b) => a.dueDate.localeCompare(b.dueDate));
      const recent = boards.filter((b) => !b.archived).slice(0, 8);
      const acts = HI ? HI.acts : [];
      const boardMeta = (b) => {
        const c = this.boardCounts().get(b.id) || { n: 0, d: 0 };
        return c.n + ' tasks · ' + c.d + ' done' + (b.visibility === 'private' ? ' · private' : '');
      };
      vals.home = {
        eyebrow: T.fmtWeekdayLong(S.demoDate) + ' · ' + ws.name,
        greeting: 'Hello, ' + me.name.split(' ')[0], greetHi: 'Hello,', greetName: me.name.split(' ')[0],
        openCount: open.length, doneCount: all.length - open.length, totalCount: all.length,
        pct: (all.length ? Math.round(((all.length - open.length) / all.length) * 100) : 0) + '%',
        stats: [
          { icon: 'triangle-alert', label: 'Overdue', value: overdue.length, unit: 'tasks', hint: overdue.length ? 'Oldest: ' + T.fmtShort(overdue[0].dueDate) : 'Nothing past its date', onOpen: () => this.go('/my') },
          { icon: 'calendar', label: 'Due in 7 days', value: upcoming.length, unit: 'tasks', hint: 'Through ' + T.fmtShort(T.addDays(S.demoDate, 7)), onOpen: () => this.go('/my') },
        ],
        sections: [
          { title: 'Team activity', count: acts.length, boards: [], tasks: [], activity: acts.slice(0, 20).map(({ a, t }) => { const u = S.users[a.userId] || { name: 'Someone', color: 'gray' }; const tx = (a.text || '').toLowerCase(); const k = /complet|marked .*done|checked/.test(tx) ? ['check', PALETTE.green] : /comment|replied|mention/.test(tx) ? ['message-square', PALETTE.blue] : /moved/.test(tx) ? ['arrow-right', PALETTE.yellow] : /creat|added/.test(tx) ? ['plus', PALETTE.lavender] : /overdue|due/.test(tx) ? ['calendar', PALETTE.coral] : ['pencil', PALETTE.muted]; return { ctx: 'task:' + t.id, name: u.name, first: (u.name || '').split(' ')[0], color: u.color, src: u.avatar || null, text: a.text, target: t.title, board: ((S.boards[t.boardId] || {}).name || ''), icon: k[0], iconBg: k[1], when: T.relTime(a.at, this.nowMs()), onOpen: () => this.openTask(t) }; }), hasMore: acts.length > 0, moreLabel: 'See all', onMore: () => this.go('/activity'), empty: !acts.length, emptyIcon: 'inbox', emptyTitle: 'No activity yet', emptyBody: 'Comments, moves, and edits show up here as your team works.' },
        ],
      };

      const noDue = myTasks.filter((t) => !t.done && !t.dueDate);
      // Team overview and board rows are reused until the team data or their sort changes.
      const ovKey = HI ? HI.key + '|' + JSON.stringify([ui.ovBS || null, ui.ovPS || null]) : '';
      if (HI && this._ovCache && this._ovCache.key === ovKey) {
        vals.ov = this._ovCache.ov; vals.bb = this._ovCache.bb;
      } else {
        /* Team overview: totals, per-board progress, per-person load (Home only; scoped boards). */
        const tBoards = HI ? HI.boards : [];
        const DATA = ['var(--data-1)', 'var(--data-2)', 'var(--data-3)', 'var(--data-4)', 'var(--data-5)', 'var(--data-6)'];
        const tasksOf = (bid) => (HI ? HI.byBoard.get(bid) || [] : []);
        const allOpen = all.filter((t) => !t.done);
        const allDone = all.filter((t) => t.done);
        const allOverdue = allOpen.filter((t) => t.dueDate && t.dueDate < S.demoDate);
        const allSoon = allOpen.filter((t) => t.dueDate && t.dueDate >= S.demoDate && t.dueDate <= T.addDays(S.demoDate, 7));
        const avgOpen = tBoards.length ? allOpen.length / tBoards.length : 0;
        const people = (HI ? ws.memberIds : []).map((id) => {
          const u = S.users[id] || {};
          const mine = HI ? HI.byPerson.get(id) || [] : [];
          const mOpen = mine.filter((t) => !t.done);
          const mOver = mOpen.filter((t) => t.dueDate && t.dueDate < S.demoDate);
          return { id, name: u.name || 'Someone', role: u.title || 'Member', color: u.color || 'gray', src: u.avatar || null, open: mOpen.length, done: mine.length - mOpen.length, overdue: mOver.length };
        }).sort((a, b) => b.open - a.open);
        const peopleMax = Math.max(1, ...people.map((p) => p.open + p.done));
        const peakLoad = Math.max(1, ...people.map((p) => p.open));
        vals.ov = {
          subtitle: tBoards.length + (tBoards.length === 1 ? ' board' : ' boards') + ' · ' + ws.memberIds.length + ' people · as of ' + T.fmtLong(S.demoDate),
          onBoards: () => this.go('/boards'),
          onMembers: () => this.go('/members'),
          bh: this.sortHeads('ovBS', ['name', 'pct', 'open', 'done', 'overdue']),
          ph: this.sortHeads('ovPS', ['name', 'load', 'open', 'done', 'overdue']),
          avgNote: 'Average ' + avgOpen.toFixed(1) + ' open per board',
          loadNote: 'Who has the most overdue and open work',
          comp: (() => {
            const laterN = Math.max(0, allOpen.length - allOverdue.length - allSoon.length);
            const total = all.length || 1;
            const mk = (label, value, color, ink, numColor) => {
              const pct = (value / total) * 100;
              return {
                label, value, color, ink, numColor,
                pct: pct + '%',
                pctLabel: Math.round(pct) + '%',
                title: value + ' ' + label.toLowerCase(),
              };
            };
            const riskN = allOverdue.length + allSoon.length;
            const boardOpen = tBoards.map((bd) => ({
              id: bd.id, name: bd.name,
              open: tasksOf(bd.id).filter((t) => !t.done).length,
            }));
            const peak = Math.max(1, ...boardOpen.map((x) => x.open));
            const toTicks = (segs, N) => { const tot = segs.reduce((a, b) => a + b[0], 0); const out = []; let acc = 0; if (tot) segs.forEach(([v, c, l]) => { acc += v; const upto = Math.round((acc / tot) * N); while (out.length < upto) out.push({ color: c, title: v + ' ' + l }); }); while (out.length < N) out.push({ color: 'var(--surface-sunken)', title: '' }); return out; };
            return {
              total: all.length,
              totalUnit: 'tasks across ' + tBoards.length + (tBoards.length === 1 ? ' board' : ' boards'),
              donePct: (all.length ? Math.round((allDone.length / all.length) * 100) : 0) + '%',
              ticks: toTicks([[allDone.length, 'var(--leaf-500)', 'done'], [laterN, 'var(--state-info)', 'open'], [allSoon.length, 'var(--amber-500)', 'due soon'], [allOverdue.length, 'var(--state-danger)', 'overdue']], 200),
              mineTicks: (() => { const mo = myTasks.filter((t) => !t.done).length; return toTicks([[overdue.length, 'var(--state-danger)', 'overdue'], [upcoming.length, 'var(--amber-500)', 'due soon'], [Math.max(0, mo - overdue.length - upcoming.length), 'var(--state-info)', 'later']], 100); })(),
              segments: [
                mk('Done', allDone.length, 'var(--leaf-500)', '#fff', 'var(--text-success)'),
                mk('Open', laterN, 'var(--state-info)', '#fff', 'var(--text-info)'),
                mk('Due soon', allSoon.length, 'var(--amber-500)', '#fff', 'var(--text-warning)'),
                mk('Overdue', allOverdue.length, 'var(--state-danger)', '#fff', 'var(--text-danger)'),
              ].filter((sg) => sg.value > 0),
              avgValue: avgOpen.toFixed(1),
              avgHint: tBoards.length ? 'Busiest: ' + boardOpen.slice().sort((x, y) => y.open - x.open)[0].name : 'No boards yet',
              boardSpark: boardOpen.map((x) => ({
                title: x.name + ' · ' + x.open + ' open',
                h: Math.max(14, Math.round((x.open / peak) * 100)) + '%',
                color: x.open >= avgOpen ? 'var(--accent-primary)' : 'var(--sage-300)',
              })),
              mineValue: myTasks.filter((t) => !t.done).length,
              mineHint: overdue.length + ' overdue · ' + upcoming.length + ' due in 7 days',
              mineSegments: (() => {
                const mineOpen = myTasks.filter((t) => !t.done).length || 1;
                const rest = Math.max(0, mineOpen - overdue.length - upcoming.length);
                return [
                  { color: 'var(--state-danger)', width: (overdue.length / mineOpen) * 100 + '%', title: overdue.length + ' overdue' },
                  { color: 'var(--amber-500)', width: (upcoming.length / mineOpen) * 100 + '%', title: upcoming.length + ' due soon' },
                  { color: 'var(--state-info)', width: (rest / mineOpen) * 100 + '%', title: rest + ' later' },
                ].filter((x) => parseFloat(x.width) > 0);
              })(),
              riskValue: riskN,
              riskColor: allOverdue.length ? 'var(--text-danger)' : 'var(--text-primary)',
              riskHint: allOverdue.length ? 'Oldest overdue ' + T.fmtShort(allOverdue.map((t) => t.dueDate).sort()[0]) : 'Nothing past its date',
              riskDots: Array.from({ length: 100 }, (_, i) => {
                const filled = Math.round((riskN / Math.max(1, allOpen.length)) * 100);
                return { color: i < filled ? (i < Math.round((allOverdue.length / Math.max(1, allOpen.length)) * 100) ? 'var(--state-danger)' : 'var(--amber-500)') : 'var(--surface-sunken)' };
              }),
            };
          })(),
          kpis: [
            { value: allOpen.length, unit: 'open', label: 'Open tasks', hint: 'Across ' + tBoards.length + ' boards', color: 'var(--text-primary)' },
            { value: allDone.length, unit: 'done', label: 'Completed', hint: all.length ? Math.round((allDone.length / all.length) * 100) + '% of all tasks' : 'Nothing yet', color: 'var(--text-success)' },
            { value: allOverdue.length, unit: 'late', label: 'Overdue', hint: allOverdue.length ? 'Oldest ' + T.fmtShort(allOverdue.map((t) => t.dueDate).sort()[0]) : 'Nothing past its date', color: allOverdue.length ? 'var(--text-danger)' : 'var(--text-primary)' },
            { value: allSoon.length, unit: 'soon', label: 'Due in 7 days', hint: 'Through ' + T.fmtShort(T.addDays(S.demoDate, 7)), color: 'var(--text-primary)' },
            { value: avgOpen.toFixed(1), unit: 'avg', label: 'Open per board', hint: tBoards.length + ' active boards', color: 'var(--text-primary)' },
            { value: myTasks.filter((t) => !t.done).length, unit: 'yours', label: 'Assigned to you', hint: overdue.length + ' overdue · ' + upcoming.length + ' soon', color: 'var(--text-primary)' },
          ],
          boards: this.sortRows('ovBS', tBoards.map((b, i) => {
            const ts = tasksOf(b.id);
            const done = ts.filter((t) => t.done).length;
            const op = ts.length - done;
            const over = ts.filter((t) => !t.done && t.dueDate && t.dueDate < S.demoDate).length;
            const pct = ts.length ? Math.round((done / ts.length) * 100) : 0;
            return {
              ctx: 'board:' + b.id, name: b.name, color: DATA[i % DATA.length],
              open: op, done, overdue: over, pctN: pct,
              pct: pct + '%', pctLabel: pct + '%',
              totalLabel: ts.length + (ts.length === 1 ? ' task' : ' tasks'),
              tileFlex: Math.max(1, ts.length) + ' 1 ' + (60 + Math.max(1, ts.length) * 12) + 'px',
              tileH: ts.length >= 10 ? '132px' : '96px',
              tileBg: !ts.length ? PALETTE.muted : over / ts.length > 0.4 ? PALETTE.coral : pct >= 35 ? PALETTE.green : over ? PALETTE.yellow : PALETTE.blue,
              tileNote: over ? over + ' overdue · ' + op + ' open' : op + ' open',
              tileTitle: b.name + ' · ' + (over ? over + ' overdue · ' : '') + op + ' open',
              dots: [].concat(Array(done).fill(PALETTE.green), Array(Math.max(0, op - over)).fill(PALETTE.blue), Array(over).fill(PALETTE.coral)).map((c) => ({ c })),
              overdueColor: over ? 'var(--text-danger)' : 'var(--text-tertiary)',
              onOpen: () => this.go('/b/' + b.id),
            };
          })),
          people: this.sortRows('ovPS', people.map((p) => ({
            id: p.id, name: p.name, role: p.role, color: p.color, src: p.src, loadN: p.open + p.done,
            first: p.name.split(' ')[0], total: p.open + p.done,
            fOver: p.overdue + ' 1 0px', fOpen: Math.max(0, p.open - p.overdue) + ' 1 0px', fDone: p.done + ' 1 0px', fSpace: (peopleMax - p.open - p.done) + ' 1 0px',
            open: p.open, done: p.done, overdue: p.overdue,
            overdueColor: p.overdue ? 'var(--text-danger)' : 'var(--text-tertiary)',
            segments: (() => {
              const total = p.open + p.done;
              if (!total) return [{ color: 'var(--surface-sunken)', width: '100%', title: 'Nothing assigned' }];
              const onTrack = Math.max(0, p.open - p.overdue);
              return [
                { color: 'var(--state-danger)', width: (p.overdue / total) * 100 + '%', title: p.overdue + ' overdue' },
                { color: 'var(--state-info)', width: (onTrack / total) * 100 + '%', title: onTrack + ' open' },
                { color: 'var(--leaf-500)', width: (p.done / total) * 100 + '%', title: p.done + ' done' },
              ].filter((sg) => parseFloat(sg.width) > 0);
            })(),
            shareLabel: (p.open + p.done) ? Math.round((p.done / (p.open + p.done)) * 100) + '%' : '—',
          }))),
        };

        /* Fourteen-day history per board: done, open, and overdue each as their own
           sparkline, all drawn on one shared scale so boards compare directly. */
        const SPAN = 14;
        const days = Array.from({ length: SPAN }, (_, i) => T.addDays(S.demoDate, i - (SPAN - 1)));
        const dayEnd = days.map((d) => T.fromISO(d).getTime() + 86399999);
        const bbRows = (HI ? HI.boards : []).map((b) => {
          const ts = HI.byBoard.get(b.id) || [];
          const done = [], open = [], over = [];
          for (let i = 0; i < SPAN; i++) {
            let d = 0, o = 0, v = 0;
            for (const t of ts) {
              if ((t.createdAt || 0) > dayEnd[i]) continue;
              const closed = t.done && (t.completedAt || t.updatedAt || 0) <= dayEnd[i];
              if (closed) { d++; continue; }
              o++;
              if (t.dueDate && t.dueDate < days[i]) v++;
            }
            done.push(d); open.push(o); over.push(v);
          }
          return { b, done, open, over, total: ts.length };
        });
        const bbMax = Math.max(1, ...bbRows.flatMap((r) => r.done.concat(r.open, r.over)));
        const CW = 76, CH = 30;
        const spark = (vals2, color, numColor, label) => {
          const pts = vals2.map((v, i) => [(i / (SPAN - 1)) * CW, CH - 1 - (v / bbMax) * (CH - 5)]);
          const line = pts.map((p, i) => (i ? 'L' : 'M') + p[0].toFixed(1) + ' ' + p[1].toFixed(1)).join(' ');
          const e = pts[pts.length - 1];
          return {
            value: vals2[SPAN - 1], label, color, numColor,
            line, area: line + ' L' + CW + ' ' + (CH - 1) + ' L0 ' + (CH - 1) + ' Z',
            ex: +e[0].toFixed(1), ey: +e[1].toFixed(1),
          };
        };
        const lastOf = (k) => bbRows.reduce((n, r) => n + r[k][SPAN - 1], 0);
        vals.bb = {
          subtitle: 'Done, open, and overdue over the last ' + SPAN + ' days · as of ' + T.fmtLong(S.demoDate),
          rangeLabel: T.fmtShort(days[0]) + ' → ' + T.fmtShort(days[SPAN - 1]),
          onBoards: () => this.go('/boards'),
          empty: !bbRows.length,
          legend: [
            { label: 'Done', color: 'var(--leaf-500)', total: lastOf('done') },
            { label: 'Open', color: 'var(--state-info)', total: lastOf('open') },
            { label: 'Overdue', color: 'var(--state-danger)', total: lastOf('over') },
          ],
          boards: bbRows.map((r, i) => {
            const d = r.done[SPAN - 1];
            return {
              rowBorder: i < bbRows.length - 1 ? '1px solid var(--border-subtle)' : 'none',
              id: r.b.id, ctx: 'board:' + r.b.id, name: r.b.name, look: this.boardLook(r.b),
              total: r.total + (r.total === 1 ? ' task' : ' tasks'),
              pctLabel: (r.total ? Math.round((d / r.total) * 100) : 0) + '%',
              onOpen: () => this.go('/b/' + r.b.id),
              charts: [
                spark(r.done, 'var(--leaf-500)', 'var(--text-success)', 'done'),
                spark(r.open, 'var(--state-info)', 'var(--text-info)', 'open'),
                spark(r.over, 'var(--state-danger)', r.over[SPAN - 1] ? 'var(--text-danger)' : 'var(--text-tertiary)', 'overdue'),
              ],
            };
          }),
        };
        if (HI) this._ovCache = { key: ovKey, ov: vals.ov, bb: vals.bb };
      }

      const dueTab = ui.dueTab || 'all';
      const dueGroupDefs = [
        { key: 'overdue', label: 'Overdue', dot: 'var(--state-danger)', items: overdue },
        { key: 'soon', label: 'Due soon', dot: 'var(--amber-500)', items: upcoming },
        { key: 'none', label: 'No due date', dot: 'var(--sage-400)', items: noDue },
      ];
      const shownGroups = dueTab === 'all' ? dueGroupDefs : dueGroupDefs.filter((g) => g.key === dueTab);
      const dueList = shownGroups.reduce((acc, g) => acc.concat(g.items), []);
      vals.due = {
        groups: shownGroups.filter((g) => g.items.length).map((g) => ({
          label: g.label, dot: g.dot, count: g.items.length,
          show: dueTab === 'all',
          tasks: g.items.slice(0, 20).map((t) => this.cardVM(t)),
        })),
        tab: dueTab,
        tabs: [{ value: 'all', label: 'All' }, { value: 'overdue', label: 'Overdue' }, { value: 'soon', label: 'Due soon' }, { value: 'none', label: 'No date' }],
        onTab: (v) => this.setUI({ dueTab: v, dueIdx: 0 }),
        emptyTitle: dueTab === 'overdue' ? 'Nothing overdue' : dueTab === 'soon' ? 'Nothing due this week' : dueTab === 'none' ? 'Everything has a date' : 'Nothing assigned to you',
        emptyBody: dueTab === 'overdue'
          ? 'Every task assigned to you is still inside its due date.'
          : dueTab === 'none'
            ? 'Every open task assigned to you carries a due date.'
            : 'Tasks assigned to you show up here, overdue first.',
        count: dueList.length,
        subtitle: overdue.length
          ? overdue.length + (overdue.length === 1 ? ' overdue' : ' overdue') + ' · through ' + T.fmtShort(T.addDays(S.demoDate, 7))
          : 'Through ' + T.fmtShort(T.addDays(S.demoDate, 7)),
        tasks: dueList.slice(0, 20).map((t) => this.cardVM(t)),
        empty: !dueList.length,
        hasMore: dueList.length > 20,
        onMore: () => this.go('/my'),
      };
      {
        const view = ui.dueView || 'focus';
        const today = S.demoDate;
        const look = (t) => {
          if (!t.dueDate) return { fill: PALETTE.muted, ink: PALETTE.stone, chip: 'No due date' };
          const diff = Math.round((Date.parse(today) - Date.parse(t.dueDate)) / 864e5);
          if (diff > 0) return { fill: PALETTE.coral, ink: PALETTE.coralInk, chip: 'Overdue · ' + diff + (diff === 1 ? ' day' : ' days') };
          if (diff === 0) return { fill: PALETTE.yellow, ink: PALETTE.yellowInk, chip: 'Due today' };
          return { fill: PALETTE.blue, ink: PALETTE.blueInk, chip: 'Due in ' + (-diff) + (diff === -1 ? ' day' : ' days') };
        };
        const boardName = (t) => ((S.boards[t.boardId] || {}).name || '');
        const initials = (t) => { const u = S.users[(t.assigneeIds || [])[0]]; return u ? u.name.split(' ').map((p) => p[0]).join('').slice(0, 2).toUpperCase() : '—'; };
        const n = dueList.length;
        const idx = Math.max(0, Math.min(ui.dueIdx || 0, n - 1));
        const cur = dueList[idx];
        const setIdx = (i) => this.setUI({ dueIdx: i, dueFlip: null });
        // The deck goes round: after the last card comes the first. Next flips the front card to the
        // back of the stack, Previous brings the last one back to the front (.tk-deck-* in hover.css).
        const at = (k) => dueList[(((idx + k) % n) + n) % n];
        const flip = (dir) => {
          if (ui.dueFlip || n < 2) return;
          this.setUI({ dueFlip: dir });
          const reduce = typeof window !== 'undefined' && window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
          setTimeout(() => this.setUI({ dueIdx: ((idx + (dir === 'next' ? 1 : -1)) % n + n) % n, dueFlip: dir + '-in' }), reduce ? 120 : 380);
          setTimeout(() => this.setUI({ dueFlip: null }), reduce ? 240 : 700);
        };
        Object.assign(vals.due, {
          showFocus: view === 'focus' && n > 0, showList: view === 'list' && n > 0,
          views: [{ key: 'focus', label: 'Cards', icon: 'layout-grid' }, { key: 'list', label: 'List', icon: 'list' }].map((v) => ({
            label: v.label, icon: v.icon, on: view === v.key,
            bg: view === v.key ? PALETTE.white : 'transparent', fg: view === v.key ? PALETTE.ink : PALETTE.inkSoft,
            onClick: () => this.setUI({ dueView: v.key }),
          })),
          focus: cur ? Object.assign({
            ctx: 'task:' + cur.id, title: cur.title,
            meta: [parentLabel(S, cur) || boardName(cur), cur.dueDate ? 'due ' + T.fmtShort(cur.dueDate) : ''].filter(Boolean).join(' · '),
            pos: (idx + 1) + ' of ' + n,
            atStart: n < 2, atEnd: n < 2, prevOp: n < 2 ? 0.4 : 1, nextOp: n < 2 ? 0.4 : 1,
            onPrev: () => flip('prev'), onNext: () => flip('next'),
            anim: ui.dueFlip ? 'tk-deck-' + ui.dueFlip : undefined,
            onOpen: () => this.openTask(cur), onDone: () => this.toggleDone(cur.id),
            back1: n > 1 ? look(at(1)).fill : null,
            back2: n > 2 ? look(at(2)).fill : null,
            upNext: Array.from({ length: Math.min(2, n - 1) }, (_, k) => at(k + 1)).map((t, k) => ({ ctx: 'task:' + t.id, title: t.title, ink: look(t).ink, dueText: t.dueDate ? T.fmtShort(t.dueDate) : 'No date', onJump: () => setIdx((idx + 1 + k) % n) })),
          }, look(cur)) : { upNext: [] },
          tickets: dueList.slice(0, 20).map((t) => {
            const parts = t.dueDate ? T.fmtShort(t.dueDate).split(' ') : ['—', 'No date'];
            const lk = look(t);
            return { ctx: 'task:' + t.id, title: t.title, day: t.dueDate ? parts[1] || parts[0] : '', mon: t.dueDate ? parts[0] : 'No date', fill: lk.fill, meta: (parentLabel(S, t) || boardName(t)) + ' · ' + lk.chip, initials: initials(t), assignee: (t.assigneeIds || []).length ? this.member(t.assigneeIds[0]) : null, onOpen: () => this.openTask(t), onToggle: () => this.toggleDone(t.id) };
          }),
        });
      }

      /* boards directory (All boards page only) */
      if (r.name === 'boards') {
        const dq = (ui.boardsQ || '').trim().toLowerCase();
        const filter = ui.boardsFilter || 'active';
        let dirBoards = boards.filter((b) => (dq ? b.name.toLowerCase().indexOf(dq) >= 0 || (b.description || '').toLowerCase().indexOf(dq) >= 0 : true));
        if (filter === 'active') dirBoards = dirBoards.filter((b) => !b.archived);
        if (filter === 'archived') dirBoards = dirBoards.filter((b) => b.archived);
        vals.dir = {
          filters: [{ value: 'active', label: 'Active' }, { value: 'archived', label: 'Archived' }],
          onFilter: (v) => this.setUI({ boardsFilter: v }),
          onQuery: (v) => this.setUI({ boardsQ: v }),
          onClearQuery: () => this.setUI({ boardsQ: '' }),
          onNew: () => this.openNewBoard(),
          empty: dirBoards.length === 0,
          emptyTitle: dq ? 'No boards match "' + ui.boardsQ + '"' : filter === 'archived' ? 'No archived boards' : 'No boards yet',
          emptyBody: dq ? 'Try a shorter search, or clear it to see everything you can access.' : filter === 'archived' ? 'Archived boards keep their tasks and can be restored at any time.' : 'A board holds lists, and lists hold tasks. Create your first board.',
          emptyAction: dq ? this.el('Button', { variant: 'secondary', onClick: () => this.setUI({ boardsQ: '' }) }, 'Clear search') : filter === 'archived' ? this.el('Button', { variant: 'secondary', onClick: () => this.setUI({ boardsFilter: 'active' }) }, 'Show active boards') : this.el('Button', { variant: 'primary', iconLeft: 'plus', onClick: () => this.openNewBoard() }, 'New board'),
          boards: dirBoards.map((b) => ({
            id: b.id, ctx: 'board:' + b.id, name: b.name, description: b.description || 'No description yet.',
            icon: b.icon || 'columns-3', look: this.boardLook(b), isPrivate: b.visibility === 'private', archived: b.archived,
            meta: boardMeta(b), doneN: (this.boardCounts().get(b.id) || {}).d || 0, totalN: (this.boardCounts().get(b.id) || {}).n || 0,
            members: b.memberIds.map((id) => this.member(id)).filter(Boolean),
            onOpen: () => this.go('/b/' + b.id),
            menuTrigger: this.el('IconButton', { icon: 'ellipsis', label: 'Board actions for ' + b.name, variant: 'subtle', size: 'sm' }),
            menu: this.boardItemMenu(b),
            starred: this.isStarred(b),
            starLabel: (this.isStarred(b) ? 'Remove ' : 'Add ') + b.name + (this.isStarred(b) ? ' from Starred' : ' to Starred'),
            onStar: () => this.toggleStar(b),
            category: b.categoryId && (S.categories || {})[b.categoryId] ? S.categories[b.categoryId].name : '',
          })),
        };
      } else {
        vals.dir = { filters: [], boards: [], empty: true };
      }

      vals.board = canSee && board ? this.boardVM() : null;
      if (!vals.board) vals.board = { lists: [], groups: [], views: [], activeFilters: [], members: [], memberOptions: [], labelOptions: [], filterAssignees: [], filterLabels: [], filterPriority: [] };
      vals.cal = canSee && board ? this.calVM() : { cells: [], modes: [], weekdayNames: [], agenda: [], unscheduled: [] };
      if (!vals.ov) vals.ov = { kpis: [], boards: [], people: [], subtitle: '', avgNote: '', loadNote: '', comp: { segments: [], boardSpark: [], mineSegments: [], riskDots: [] } };
      if (!vals.bb) vals.bb = { boards: [], legend: [], scale: [], subtitle: '', empty: false };
      vals.charts = r.name === 'home' ? this.chartsVM() : { gauge: { stats: [], tickNodes: null, viewBox: '0 0 240 164', startX: '0', startY: '0', endX: '0', endY: '0', doneOf: '', openMine: 0, trackPath: '', innerPath: '', valuePath: '', headX: '0', headY: '0', pctLabel: '', value: 0, unit: '', ceilingLabel: '' }, legend: [], columns: [], yLabels: [], bars: [], scaleLabels: [], scopeLabel: '', colTitle: '', barTitle: '', overdueNote: '', colMetric: 0, colUnit: '', barMetric: 0, barUnit: '', markerLeft: '0%', markerLabel: '' };
      vals.my = r.name === 'my' ? this.myVM() : { groups: [], views: [], boardOptions: [], boardFilter: [], priorityFilter: [], agenda: [] };
      vals.find = r.name === 'search' ? this.findVM() : { groups: [], empty: true };
      vals.team = r.name === 'members' ? this.teamVM() : { members: [], invites: [], roleOptions: [], noInvites: true };
      vals.set = r.name === 'settings' ? this.setVM() : { prefs: [], visOptions: [], transferOptions: [], wsStats: [], dataStats: [], startOptions: [], densityOptions: [], myWorkspaces: [], myInvites: [], noMyInvites: true };
    }

    vals.lift = this.liftVM();
    vals.task = showApp ? this.taskVM() : { open: false, exists: false, missing: false, checklists: [], comments: [], attachments: [], activity: [], tabs: [], memberOptions: [], assigneeIds: [], labelOptions: [], labelIds: [] };
    // On the Inbox on a wide screen the task opens beside the list instead of over it.
    vals.task.docked = !!vals.task.open && this.taskDocks();
    vals.preview = showApp ? this.previewVM() : { open: false, isImage: false, isPdf: false, isVideo: false, isText: false, isOther: false, zoom: 1 };
    vals.rec = showApp ? this.recVM() : { open: false, weekdays: [], preview: [], freqOptions: [], unitOptions: [], endOptions: [], title: '', description: '', summary: '', nextLabel: '', tzNote: '', clampText: '', monthDayHint: '', freq: 'weekly', unit: 'week', interval: '1', monthDay: '1', startDate: '', time: '', endType: 'never', endDate: '', endCount: '10', pauseLabel: '', pauseIcon: 'clock', footer: null };

    /* dialog */
    const d = this.dialogNow();
    vals.dialog = {
      open: !!d, title: d ? d.title : '', description: d ? d.description : '',
      tone: d ? (d.tone || 'default') : 'default', width: d ? (d.width || 440) : 440,
      hasBody: !!(d && d.fields && d.fields.length),
      fields: d && d.fields ? d.fields.map((f) => ({
        isText: f.type === 'text', isDate: f.type === 'date', onPick: f.onPick, isLabels: f.type === 'labels', rows: f.rows || [], onName: f.onName, onTone: f.onTone, onRemove: f.onRemove, onRestore: f.onRestore, onAdd: f.onAdd, todayISO: S.demoDate, isArea: f.type === 'area', isSelect: f.type === 'select',
        isMembers: f.type === 'members', isPeople: f.type === 'people', groups: f.groups || [], canInvite: !!f.canInvite, inviteValue: f.inviteValue || '', onInviteInput: f.onInviteInput, onInvite: f.onInvite, isSwitch: f.type === 'switch', isNote: f.type === 'note',
        isAvatar: f.type === 'avatar', isQr: f.type === 'qr', src: f.src || '', isIcons: f.type === 'icons', isBoardLook: f.type === 'boardlook', look: f.look || null, isArchive: f.type === 'archive', sections: f.sections || [], inputType: f.inputType || 'text',
        label: f.label, value: f.value, placeholder: f.placeholder || '', hint: f.hint || '', error: f.error || '', autoComplete: f.autoComplete,
        options: f.options || [], members: f.members || [], onChange: f.onChange,
      })) : [],
      av: this.avatarEditorVM(),
      onClose: () => this.closeDialog(),
      footer: d ? this.dialogFooter(d) : null,
    };
    return vals;
  }
  wsTile(w, size) {
    const px = size || 32;
    const style = { display: 'inline-flex', alignItems: 'center', justifyContent: 'center', width: px, height: px, flex: '0 0 auto', borderRadius: Math.min(5, Math.round(px / 4)), overflow: 'hidden', background: 'var(--accent-primary)', color: 'var(--text-inverse)', font: 'var(--weight-medium) ' + Math.round(px / 2.1) + 'px/1 var(--font-display)' };
    const pic = this.wsPicture(w);
    if (pic) return this.el('span', { style }, this.el('img', { src: pic, alt: '', style: { width: '100%', height: '100%', objectFit: 'cover' } }));
    return this.el('span', { style }, ((w && (w.icon || w.name)) || 'T').slice(0, 1).toUpperCase());
  }
  /* A workspace's picture: its own, else its owner's profile photo (a personal workspace shows you). */
  wsPicture(w) {
    if (!w) return null;
    return w.avatar || ((this.S.users[w.ownerId] || {}).avatar) || null;
  }
  avatarEditorVM() {
    const ui = this.state.ui;
    const u = this.avSubject();
    const g = this.avatarGeom();
    return {
      hasImage: !!ui.avSrc,
      empty: !ui.avSrc,
      src: ui.avSrc || '',
      name: u ? u.name : '',
      color: u && u.color ? u.color : 'orange',
      canRemove: !!(u && u.avatar),
      zoom: String(ui.avZoom || 1),
      zoomLabel: Math.round((ui.avZoom || 1) * 100) + '%',
      stage: g.ST + 'px',
      imgNode: ui.avSrc ? React.createElement('img', {
        src: ui.avSrc, alt: '',
        style: {
          position: 'absolute', left: '50%', top: '50%',
          width: g.w.toFixed(1) + 'px', height: g.h.toFixed(1) + 'px',
          transform: 'translate(' + (g.x - g.w / 2).toFixed(1) + 'px, ' + (g.y - g.h / 2).toFixed(1) + 'px)',
          userSelect: 'none', pointerEvents: 'none',
        },
      }) : null,
      onFile: (e) => { const f = e.target.files && e.target.files[0]; this.onAvatarFile(f); e.target.value = ''; },
      onZoom: (e) => this.setUI({ avZoom: parseFloat(e.target.value) }),
      onDown: (e) => this.avStart(e),
      onRemove: () => this.removeAvatar(),
      onRecenter: () => this.setUI({ avZoom: 1, avX: 0, avY: 0 }),
    };
  }
  dialogFooter(d) {
    if (d.footerButtons) {
      return d.footerButtons.map((b, i) => this.el('Button', { key: i, variant: b.variant || 'secondary', onClick: b.onClick }, b.label));
    }
    return [
      this.el('Button', { key: 'c', variant: 'subtle', onClick: () => this.closeDialog() }, d.cancelLabel || 'Cancel'),
      this.el('Button', { key: 'o', variant: d.tone === 'danger' ? 'destructive' : 'primary', disabled: !!d.confirmDisabled, onClick: d.onConfirm || (() => this.closeDialog()) }, d.confirmLabel || 'Done'),
    ];
  }
  pwHash(p) { let h = 2166136261; const s = 'tk:' + p; for (let i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 16777619) >>> 0; } return 'f' + h.toString(16); }
  b32(bytes) { const A = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567'; let bits = 0, val = 0, out = ''; for (let i = 0; i < bytes.length; i++) { val = ((val << 8) | bytes[i]) & 0xffff; bits += 8; while (bits >= 5) { out += A[(val >>> (bits - 5)) & 31]; bits -= 5; } } if (bits > 0) out += A[(val << (5 - bits)) & 31]; return out; }
  unb32(s) { const A = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567'; let bits = 0, val = 0; const out = []; const c = String(s).replace(/[\s=-]/g, '').toUpperCase(); for (let i = 0; i < c.length; i++) { const v = A.indexOf(c[i]); if (v < 0) continue; val = ((val << 5) | v) & 0xffff; bits += 5; if (bits >= 8) { out.push((val >>> (bits - 8)) & 255); bits -= 8; } } return new Uint8Array(out); }
  async totp(secret, step) {
    const key = await crypto.subtle.importKey('raw', this.unb32(secret), { name: 'HMAC', hash: 'SHA-1' }, false, ['sign']);
    const msg = new ArrayBuffer(8); const dv = new DataView(msg);
    dv.setUint32(0, Math.floor(step / 4294967296)); dv.setUint32(4, step >>> 0);
    const h = new Uint8Array(await crypto.subtle.sign('HMAC', key, msg));
    const o = h[h.length - 1] & 15;
    const n = ((h[o] & 127) << 24) | (h[o + 1] << 16) | (h[o + 2] << 8) | h[o + 3];
    return String(n % 1000000).padStart(6, '0');
  }
  async checkTotp(secret, code) {
    const c = String(code || '').replace(/\D/g, ''); if (c.length !== 6) return false;
    const now = Math.floor(Date.now() / 30000);
    for (const d of [-1, 0, 1]) { if ((await this.totp(secret, now + d)) === c) return true; }
    return false;
  }
  /* The token is minted on the server; a brand-new invitation gets its link a moment after it's created. */
  inviteLink(i) { return i.token ? location.origin + '/invite/' + i.token : ''; }
  addInvite(o) {
    const T = this.T; const S = this.S;
    const inv = Object.assign({ id: T.uid('inv'), status: 'pending', invitedBy: S.session.userId, sentAt: Date.now(), expiresAt: Date.now() + 7 * 86400e3 }, o);
    S.invitations.push(inv);
    return inv;
  }
  /* `codes` comes straight from turning 2FA on; otherwise a fresh set is minted (old ones stop working). */
  showBackupCodes(codes, first) {
    const show = (list) => {
      const me = this.me;
      const text = 'Taskeni backup codes for ' + (me ? me.email : '') + '\n\n' + list.join('\n') + '\n\nEach code works once.';
      this.openDialog({
        kind: 'backup', title: first ? 'Two-step verification is on' : 'New backup codes', width: 460,
        description: 'Save them somewhere safe; each works once and isn’t shown again.' + (first ? '' : ' Your old codes no longer work.'),
        fields: [{ type: 'note', label: list.join('   ') }],
        confirmLabel: 'Download codes',
        onConfirm: () => { const u = URL.createObjectURL(new Blob([text], { type: 'text/plain' })); const l = document.createElement('a'); l.href = u; l.download = 'taskeni-backup-codes.txt'; l.click(); setTimeout(() => URL.revokeObjectURL(u), 1000); this.closeDialog(); },
      });
    };
    if (Array.isArray(codes)) { show(codes); return; }
    this.props.api.regenerateBackupCodes().then((r) => show(r.codes))
      .catch((err) => this.pushToast({ tone: 'error', title: "Couldn't make new codes", description: errorText(err) }));
  }
  downloadMyData() {
    const S = this.S; const me = this.me;
    const out = {
      exportedAt: new Date().toISOString(), profile: me,
      workspaces: Object.values(S.workspaces).filter((w) => w.memberIds.indexOf(me.id) >= 0).map((w) => ({ id: w.id, name: w.name, role: w.roles[me.id] })),
      assignedTasks: Object.values(S.tasks).filter((t) => (t.assigneeIds || []).indexOf(me.id) >= 0).map((t) => ({ key: t.key, title: t.title, board: (S.boards[t.boardId] || {}).name, dueDate: t.dueDate || null, done: !!t.done })),
      comments: Object.values(S.tasks).reduce((acc, t) => acc.concat((t.comments || []).filter((c) => c.authorId === me.id).map((c) => ({ task: t.key, body: c.body || c.text, at: c.at || c.createdAt }))), []),
      notifications: S.notifications.filter((n) => n.userId === me.id),
    };
    const u = URL.createObjectURL(new Blob([JSON.stringify(out, null, 2)], { type: 'application/json' }));
    const l = document.createElement('a'); l.href = u; l.download = 'taskeni-my-data.json'; l.click(); setTimeout(() => URL.revokeObjectURL(u), 1000);
    this.pushToast({ tone: 'success', title: 'Your data is downloading' });
  }
  openDeleteAccount() {
    const S = this.S; const me = this.me;
    const blocking = Object.values(S.workspaces).filter((w) => !w.invitedOnly && w.ownerId === me.id && w.memberIds.length > 1);
    if (blocking.length) {
      this.openDialog({ kind: 'confirm', title: 'Transfer ownership first', description: 'Make someone else the owner of ' + blocking.map((w) => w.name).join(', ') + ' first.', confirmLabel: 'Open workspace settings', onConfirm: () => { this.closeDialog(); this.go('/settings/general'); } });
      return;
    }
    this.setUI({ delConfirm: '' });
    const build = () => ({
      kind: 'delacct', tone: 'danger', title: 'Delete your account?', width: 460,
      description: 'Workspaces only you are in go too. Type your email to confirm.',
      fields: [{ type: 'text', label: 'Email address', placeholder: me.email, value: this.state.ui.delConfirm || '', onChange: (e) => { this.setUI({ delConfirm: e.target.value }); this.openDialog(build); } }],
      confirmLabel: 'Delete account',
      onConfirm: () => {
        if ((this.state.ui.delConfirm || '').trim().toLowerCase() !== (me.email || '').toLowerCase()) { this.pushToast({ tone: 'error', title: "That email doesn't match your account" }); return; }
        this.props.api.deleteAccount({ confirmEmail: this.state.ui.delConfirm || '' })
          .then(() => this.props.api.signOut())
          .then(() => { location.href = '/signin'; })
          .catch((err) => this.pushToast({ tone: 'error', title: "Couldn't delete your account", description: errorText(err) }));
      },
    });
    this.openDialog(build);
  }
  openTfaSetup() {
    this.setUI({ tfaCode: '' });
    this.props.api.startTotpSetup().then(({ secret, otpauthUrl }) => {
      this.setUI({ tfaSetupSecret: secret });
      let qrSrc = null;
      this.qrFor(otpauthUrl).then((qr) => { qrSrc = qr; if (qr && (this.dialogNow() || {}).kind === 'tfa-setup') this.openDialog(build); });
      const build = () => ({
        kind: 'tfa-setup', title: 'Set up two-step verification', width: 480,
        description: 'Scan with your authenticator app, or enter the setup key.',
        fields: [
          ...(qrSrc ? [{ type: 'qr', src: qrSrc, label: 'QR code for your authenticator app' }] : []),
          { type: 'text', label: 'Setup key', value: secret.match(/.{1,4}/g).join(' '), hint: 'Time-based · 6 digits · 30 seconds', onChange: () => {} },
          { type: 'text', autoComplete: 'one-time-code', label: 'Code from the app', value: this.state.ui.tfaCode || '', placeholder: '123 456', hint: 'Enter the 6-digit code.', onChange: (e) => { this.setUI({ tfaCode: e.target.value }); this.openDialog(build); } },
        ],
        confirmLabel: 'Turn on',
        onConfirm: () => {
          this.props.api.confirmTotpSetup({ code: this.state.ui.tfaCode || '' }).then(({ codes }) => {
            this._tfaBuild = null; this.setUI({ tfaSetupSecret: null, tfaCode: '' });
            this.showBackupCodes(codes, true);
          }).catch((err) => this.pushToast({ tone: 'error', title: "That code didn't work", description: errorText(err) }));
        },
        onCancel: () => { this._tfaBuild = null; this.setUI({ tfaSetupSecret: null }); this.closeDialog(); },
      });
      this._tfaBuild = build;
      this.openDialog(build);
    }).catch((err) => this.pushToast({ tone: 'error', title: "Couldn't start the setup", description: errorText(err) }));
  }
  openTfaDisable() {
    this.setUI({ tfaCode: '' });
    const build = () => ({
      kind: 'tfa-off', tone: 'danger', title: 'Turn off two-step verification?', width: 440,
      description: 'Enter a current code to confirm.',
      fields: [{ type: 'text', autoComplete: 'one-time-code', label: 'Code from the app', value: this.state.ui.tfaCode || '', placeholder: '123 456', hint: '', onChange: (e) => { this.setUI({ tfaCode: e.target.value }); this.openDialog(build); } }],
      confirmLabel: 'Turn off',
      onConfirm: () => {
        this.props.api.disableTotp({ code: this.state.ui.tfaCode || '' }).then(() => {
          this._tfaBuild = null; this.closeDialog();
          this.pushToast({ title: 'Two-step verification is off' });
        }).catch((err) => this.pushToast({ tone: 'error', title: "That code didn't work", description: errorText(err) }));
      },
    });
    this._tfaBuild = build;
    this.openDialog(build);
  }
  onboardVM() {
    const S = this.S; const ui = this.state.ui; const T = this.T;
    const ob = S.session.onboarding; const step = ob.step || 1;
    const F = (key, label, placeholder, hint, extra) => ({ key, label, type: 'text', placeholder, hint: hint || '', value: ui[key] != null ? ui[key] : '', onChange: (e) => this.setUI(Object.assign({ [key]: e.target.value, obError: '' }, extra || {})) });
    const tplId = ui.obTpl || 'blank';
    const V = {
      1: { title: 'Tell your team who you are', subtitle: 'Shown on cards, comments and mentions.', fields: [F('obName', 'Full name', 'Alex Morgan'), F('obTitle', 'Job title', 'Product designer', 'Optional.')], next: 'Continue' },
      2: { title: 'Create your workspace', subtitle: 'Where your team, boards and tasks live.', fields: [F('obWs', 'Workspace name', 'Acme design team')], next: 'Create workspace' },
      3: { title: 'Invite your team', subtitle: 'Separate addresses with commas or new lines.', fields: [], isInvite: true, canSkip: true, next: 'Send invitations' },
      4: { title: 'Start your first board', subtitle: 'Pick a starting point.', fields: [F('obBoard', 'Board name', 'Product launch', '', { obBoardEdited: true })], isBoard: true, next: 'Create board and finish' },
    }[step];
    return Object.assign({ isInvite: false, isBoard: false, canSkip: false }, V, {
      stepLabel: 'Step ' + step + ' of 4',
      steps: [1, 2, 3, 4].map((n) => ({ bg: n <= step ? 'var(--text-primary)' : 'var(--surface-active)' })),
      canBack: step === 2 || step === 4,
      error: ui.obError || '', hasError: !!ui.obError,
      invites: ui.obInvites || '', onInvites: (e) => this.setUI({ obInvites: e.target.value, obError: '' }),
      templates: T.BOARD_TEMPLATES.map((t) => ({
        id: t.id, name: t.name, description: t.description, selected: t.id === tplId,
        bg: t.id === tplId ? 'var(--surface-accent-subtle)' : 'var(--surface-default)',
        border: t.id === tplId ? 'var(--border-accent)' : 'var(--border-subtle)',
        onSelect: () => this.setUI(Object.assign({ obTpl: t.id }, ui.obBoardEdited ? {} : { obBoard: t.id === 'blank' ? 'My first board' : t.name })),
      })),
      onBack: () => { ob.step = step - 1; this.setUI({ obError: '' }); this.touch(); },
      onSkip: () => { ob.step = step + 1; this.setUI({ obError: '' }); this.touch(); },
      onNext: (e) => { if (e && e.preventDefault) e.preventDefault(); this.onboardNext(step); },
    });
  }
  onboardNext(step) {
    const S = this.S; const ui = this.state.ui; const T = this.T; const me = this.me; const ob = S.session.onboarding;
    const err = (m) => this.setUI({ obError: m });
    if (step === 1) {
      const n = (ui.obName || '').trim(); if (!n) return err('Add your name.');
      me.name = n; me.title = (ui.obTitle || '').trim(); ob.step = 2; this.setUI({ obError: '' }); return this.touch();
    }
    if (step === 2) {
      const n = (ui.obWs || '').trim(); if (!n) return err('Give the workspace a name.');
      const id = T.uid('ws');
      S.workspaces[id] = { id, name: n, icon: n.slice(0, 1).toUpperCase(), timezone: me.timezone || guessTimeZone(), defaultVisibility: 'workspace', ownerId: me.id, roles: { [me.id]: 'owner' }, memberIds: [me.id], taskSeq: 1 };
      S.currentWorkspaceId = id; ob.step = 3; this.setUI({ obError: '' }); return this.touch();
    }
    if (step === 3) {
      const emails = (ui.obInvites || '').split(/[\s,;]+/).map((x) => x.trim()).filter(Boolean);
      const bad = emails.filter((x) => !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(x));
      if (bad.length) return err('Check these addresses: ' + bad.join(', '));
      emails.forEach((email) => this.addInvite({ wsId: S.currentWorkspaceId, email, role: 'member' }));
      ob.step = 4; this.setUI({ obError: '' });
      if (emails.length) this.pushToast({ tone: 'success', title: emails.length + (emails.length === 1 ? ' invitation' : ' invitations') + ' sent' });
      return this.touch();
    }
    if (step === 4) {
      const tpl = T.BOARD_TEMPLATES.find((t) => t.id === (ui.obTpl || 'blank')) || T.BOARD_TEMPLATES[0];
      const name = (ui.obBoard || '').trim() || (tpl.id === 'blank' ? 'My first board' : tpl.name);
      const bid = this.buildBoard(name, tpl, '', { icon: tpl.icon });
      delete S.session.onboarding;
      this.touch(); this.go('/b/' + bid);
      this.pushToast({ tone: 'success', title: 'Welcome to Taskeni' });
    }
  }
  trig(label, lead) {
    return this.el('span', { style: { font: 'var(--type-body-sm)', color: 'var(--text-primary)', cursor: 'pointer', display: 'inline-flex', alignItems: 'center', gap: 8, minHeight: 26 } }, [
      lead ? this.el('Icon', { key: 'l', name: lead, size: 14, color: 'var(--text-secondary)' }) : null,
      this.el('span', { key: 't' }, String(label)),
      lead ? null : this.el('Icon', { key: 'c', name: 'chevron-down', size: 13, color: 'var(--text-tertiary)' }),
    ]);
  }
  parseDuration(s) {
    const str = String(s || '').trim().toLowerCase(); if (!str) return 0;
    if (/^\d+(\.\d+)?$/.test(str)) return Math.round(Number(str));
    let m = 0; const h = str.match(/(\d+(?:\.\d+)?)\s*h/); const mi = str.match(/(\d+)\s*m/);
    if (h) m += Math.round(Number(h[1]) * 60); if (mi) m += Number(mi[1]);
    return m;
  }
  fmtMins(m) { m = Math.round(m || 0); if (!m) return '0m'; const h = Math.floor(m / 60), r = m % 60; return (h ? h + 'h' : '') + (h && r ? ' ' : '') + (r ? r + 'm' : ''); }
  taskExtrasVM(t, b) {
    const T = this.T; const S = this.S; const ui = this.state.ui; const me = this.me;
    const subs = Object.values(S.tasks).filter((x) => x.parentId === t.id && !x.archived).sort((x, y) => x.createdAt - y.createdAt);
    const subProg = subProgress(subs);
    const parent = t.parentId && S.tasks[t.parentId];
    const blockers = (t.blockedBy || []).map((id) => S.tasks[id]).filter((x) => x && !x.archived);
    const blocking = Object.values(S.tasks).filter((x) => !x.archived && (x.blockedBy || []).indexOf(t.id) >= 0);
    const cand = Object.values(S.tasks).filter((x) => x.boardId === t.boardId && !x.archived && x.id !== t.id && (t.blockedBy || []).indexOf(x.id) < 0 && blocking.indexOf(x) < 0).sort((x, y) => (x.done - y.done) || x.title.localeCompare(y.title)).slice(0, 40);
    const logs = (t.timeLogs || []).slice().sort((x, y) => y.at - x.at);
    const tracked = logs.reduce((s2, l) => s2 + (l.minutes || 0), 0);
    const run = t.timer && t.timer.userId === me.id ? t.timer : null;
    const runMin = run ? Math.max(0, Math.round((Date.now() - run.startedAt) / 60000)) : 0;
    const remOpts = [['none', 'No reminder'], ['0', 'On the due date'], ['1', '1 day before'], ['2', '2 days before'], ['7', '1 week before']];
    const rem = t.reminder || 'none';
    const cfIcon = { text: 'pencil', number: 'sliders-horizontal', select: 'list', date: 'calendar', checkbox: 'circle-check', url: 'link', formula: 'calculator' };
    // Formula values are worked out here (src/shared/formula); subtasks add up beside the parent's own (src/shared/numbers).
    const formulas = computeFormulas(t.custom, b.fields || []);
    const roll = subs.length ? rollup(subs, b.fields || []) : null;
    const subWord = (n) => n === 1 ? '1 subtask' : n + ' subtasks';
    const timeRoll = roll && (roll.estimate || roll.logged) ? '+ ' + [roll.logged ? fmtMinutes(roll.logged) + ' tracked' : '', roll.estimate ? fmtMinutes(roll.estimate) + ' estimated' : ''].filter(Boolean).join(', ') + ' in subtasks' : '';
    const vote = b.votes ? this.voteVM(t) : null;
    return {
      // Votes (boards with Votes on): my vote button and who voted.
      hasVotes: !!vote, voteMine: !!(vote && vote.mine), voteCount: vote ? vote.count : 0, voteWho: vote ? vote.who : '',
      voteButton: vote ? (vote.mine ? 'Voted' : 'Vote') + (vote.count ? ' · ' + vote.count : '') : '', voteLabel: vote ? vote.label : '',
      onVote: () => this.toggleVote(t),
      timeRollup: timeRoll, timeRollupTip: timeRoll ? 'From ' + subWord(subs.length) + '. With them: ' + fmtMinutes(tracked + roll.logged) + ' tracked' + (t.estimate || roll.estimate ? ' of ' + fmtMinutes((t.estimate || 0) + roll.estimate) + ' estimated.' : '.') : '',
      reminderTrigger: this.trig(t.dueDate ? (remOpts.find((o) => o[0] === rem) || remOpts[0])[1] : 'Set a due date first'),
      reminderMenu: t.dueDate ? remOpts.map((o) => ({ label: o[1], icon: o[0] === rem ? 'check' : undefined, onSelect: () => { this.patchTask(t.id, { reminder: o[0], remindedFor: null }, o[0] === 'none' ? 'removed the reminder' : 'set a reminder ' + o[1].toLowerCase()); if (o[0] !== 'none' && typeof Notification !== 'undefined' && Notification.permission === 'default') Notification.requestPermission(); } })) : [{ label: 'Add a due date to set a reminder', disabled: true }],
      customFields: (b.fields || []).map((fd) => {
        const v = (t.custom || {})[fd.id];
        const set = (val) => { t.custom = Object.assign({}, t.custom || {}, { [fd.id]: val }); this.patchTask(t.id, {}, 'set ' + fd.name + (val === '' || val == null ? ' to empty' : '')); };
        const isFormula = fd.type === 'formula';
        const fv = isFormula ? formulas[fd.id] : null;
        const rolled = roll && (fd.type === 'number' || isFormula) && roll.counted[fd.id] ? roll.fields[fd.id] : null;
        return {
          isFormula, empty: isFormula && fv == null,
          formulaTip: isFormula ? 'Worked out from ' + (fd.expr || '') + '. Empty when a field it uses is empty.' : '',
          rollup: rolled != null ? '+ ' + fmtNumber(rolled) + ' in subtasks' : '',
          rollupTip: rolled != null ? 'From ' + subWord(roll.counted[fd.id]) + '.' : '',
          key: t.id + ':' + fd.id, name: fd.name, icon: cfIcon[fd.type] || 'tag',
          isSelect: fd.type === 'select', isCheck: fd.type === 'checkbox', isInput: ['text', 'number', 'date', 'url'].indexOf(fd.type) >= 0,
          inputType: fd.type === 'number' ? 'number' : fd.type === 'date' ? 'date' : fd.type === 'url' ? 'url' : 'text',
          value: v == null ? '' : String(v), placeholder: 'Empty', display: isFormula ? (fv == null ? 'Empty' : fmtNumber(fv)) : v ? 'Yes' : 'No',
          onToggle: () => set(!v),
          onCommit: (e) => { const nv = e.target.value; if (nv !== (v == null ? '' : String(v))) set(fd.type === 'number' && nv !== '' ? Number(nv) : nv); },
          onKey: (e) => { if (e.key === 'Enter') e.target.blur(); if (e.key === 'Escape') { e.target.value = v == null ? '' : String(v); e.target.blur(); } },
          trigger: this.trig(v || 'Empty'),
          menu: [{ label: 'Empty', onSelect: () => set('') }].concat((fd.options || []).map((o) => ({ label: o, icon: o === v ? 'check' : undefined, onSelect: () => set(o) }))),
        };
      }),
      subtasks: subs.map((x) => ({ ctx: 'task:' + x.id, title: x.title, done: !!x.done, deco: x.done ? 'line-through' : 'none', color: x.done ? 'var(--text-tertiary)' : 'var(--text-primary)', meta: [(x.assigneeIds || []).map((id) => ((S.users[id] || {}).name || '').split(' ')[0]).join(', '), x.dueDate ? T.fmtShort(x.dueDate) : ''].filter(Boolean).join(' · '), onToggle: () => this.toggleDone(x.id), onOpen: () => this.openTask(x) })),
      subCount: subProg.label, hasSubs: subProg.total > 0, subDone: subProg.done, subTotal: subProg.total,
      subDraft: ui.subDraft || '', hasSubDraft: !!(ui.subDraft || '').trim(),
      onSubDraft: (e) => this.setUI({ subDraft: e.target.value }),
      onAddSub: (e) => { if (e && e.preventDefault) e.preventDefault(); const title = (this.state.ui.subDraft || '').trim(); if (!title) return; this.addTask(t.boardId, t.listId, title, true, { parentId: t.id }); this.logAct(t, 'added subtask "' + title + '"'); this.setUI({ subDraft: '' }); this.touch(); },
      hasParent: !!parent, parentTitle: parent ? parent.title : '', onOpenParent: () => parent && this.openTask(parent),
      noDeps: !blockers.length && !blocking.length,
      deps: blockers.map((x) => ({ rel: 'Blocked by', x, rm: true })).concat(blocking.map((x) => ({ rel: 'Blocking', x, rm: false }))).map((d) => ({
        ctx: 'task:' + d.x.id, rel: d.rel, title: d.x.title, status: d.x.done ? 'Done' : 'Open', tone: d.x.done ? 'leaf' : d.rel === 'Blocked by' ? 'amber' : 'gray',
        canRemove: d.rm, onOpen: () => this.openTask(d.x),
        onRemove: () => this.patchTask(t.id, { blockedBy: (t.blockedBy || []).filter((id) => id !== d.x.id) }, 'removed blocker ' + (isSubtask(S, d.x) ? '"' + d.x.title + '"' : d.x.key)),
      })),
      blockerTrigger: this.trig('Add blocker', 'plus'),
      blockerMenu: cand.length ? cand.map((x) => ({ label: x.title, icon: x.done ? 'circle-check' : 'list', onSelect: () => this.patchTask(t.id, { blockedBy: (t.blockedBy || []).concat([x.id]) }, 'marked this blocked by ' + (isSubtask(S, x) ? '"' + x.title + '"' : x.key)) })) : [{ label: 'No other tasks on this board', disabled: true }],
      timeSummary: this.fmtMins(tracked) + ' tracked' + (t.estimate ? ' of ' + this.fmtMins(t.estimate) + ' estimated' : ''),
      hasEstimate: !!t.estimate, timePct: t.estimate ? Math.min(100, Math.round(tracked / t.estimate * 100)) : 0,
      estimateLabel: t.estimate ? 'Estimate ' + this.fmtMins(t.estimate) : 'Add estimate',
      timerLabel: run ? 'Stop · ' + this.fmtMins(runMin) : 'Start timer', timerVariant: run ? 'primary' : 'secondary',
      onTimer: () => {
        if (run) { const mins = Math.max(1, Math.round((Date.now() - run.startedAt) / 60000)); t.timeLogs = (t.timeLogs || []).concat([{ id: T.uid('tl'), userId: me.id, minutes: mins, at: Date.now() }]); t.timer = null; this.patchTask(t.id, {}, 'logged ' + this.fmtMins(mins)); this.pushToast({ tone: 'success', title: this.fmtMins(mins) + ' logged' }); return; }
        Object.values(S.tasks).forEach((x) => { if (x.timer && x.timer.userId === me.id && x.id !== t.id) { const mins = Math.max(1, Math.round((Date.now() - x.timer.startedAt) / 60000)); x.timeLogs = (x.timeLogs || []).concat([{ id: T.uid('tl'), userId: me.id, minutes: mins, at: Date.now() }]); x.timer = null; } });
        t.timer = { userId: me.id, startedAt: Date.now() }; this.touch();
      },
      onLogTime: () => this.openDurationDialog('Log time', 'How long did you spend? For example 45m, 1h 30m, or 2h.', '', 'Log time', (m) => { t.timeLogs = (t.timeLogs || []).concat([{ id: T.uid('tl'), userId: me.id, minutes: m, at: Date.now() }]); this.patchTask(t.id, {}, 'logged ' + this.fmtMins(m)); }),
      onEstimate: () => this.openDurationDialog('Estimate', 'How long should this take? Leave empty to clear it.', t.estimate ? this.fmtMins(t.estimate) : '', 'Save estimate', (m) => this.patchTask(t.id, { estimate: m || null }, m ? 'estimated ' + this.fmtMins(m) : 'cleared the estimate'), true),
      timeLogs: logs.slice(0, 6).map((l) => ({
        amount: this.fmtMins(l.minutes), who: ((S.users[l.userId] || {}).name || 'Someone') + ' · ' + T.relTime(l.at, Date.now()), canRemove: l.userId === me.id,
        onRemove: () => { t.timeLogs = (t.timeLogs || []).filter((x) => x.id !== l.id); this.patchTask(t.id, {}, 'removed a time entry'); },
        // Billable (Reports → Timesheet): your own entries; old entries aren't billable. Unset rather than false, as the server stores it.
        billable: l.billable === true, billLabel: l.billable === true ? 'Billable' : 'Not billable',
        billTip: l.userId === me.id ? (l.billable === true ? 'Billable. Click to mark not billable.' : 'Not billable. Click to mark billable.') : (l.billable === true ? 'Billable' : 'Not billable'),
        canBill: l.userId === me.id,
        onBillable: () => { t.timeLogs = (t.timeLogs || []).map((x) => { if (x.id !== l.id) return x; const n = Object.assign({}, x); if (x.billable === true) delete n.billable; else n.billable = true; return n; }); this.patchTask(t.id, {}, l.billable === true ? 'marked ' + this.fmtMins(l.minutes) + ' not billable' : 'marked ' + this.fmtMins(l.minutes) + ' billable'); },
      })),
    };
  }
  openDurationDialog(title, description, initial, confirmLabel, done, allowEmpty) {
    this.setUI({ durDraft: initial });
    const build = () => ({
      kind: 'duration', title, description, width: 400,
      fields: [{ type: 'text', label: 'Duration', placeholder: '1h 30m', value: this.state.ui.durDraft || '', onChange: (e) => { this.setUI({ durDraft: e.target.value }); this.openDialog(build); } }],
      confirmLabel,
      onConfirm: () => { const m = this.parseDuration(this.state.ui.durDraft); if (!m && !allowEmpty) { this.pushToast({ tone: 'error', title: 'Enter a duration such as 45m or 1h 30m' }); return; } this.closeDialog(); done(m); },
    });
    this.openDialog(build);
  }
  openCustomFields(b) {
    const T = this.T;
    this.setUI({ cfName: '', cfType: 'text', cfOpts: '', cfExpr: '' });
    // Formula fields come with Reports (Pro and Business); the server refuses new ones on other plans too.
    const canFormula = planOf((this.S.workspaces[b.wsId] || {}).plan).features.reports;
    const types = [{ value: 'text', label: 'Text' }, { value: 'number', label: 'Number' }, { value: 'select', label: 'Dropdown' }, { value: 'date', label: 'Date' }, { value: 'checkbox', label: 'Checkbox' }, { value: 'url', label: 'Link' }, { value: 'formula', label: canFormula ? 'Formula' : 'Formula (Pro)' }];
    const usedBy = (fd, fields) => fields.filter((x) => x.type === 'formula' && x.id !== fd.id && new RegExp('\\{\\s*' + fd.name.trim().replace(/[.*+?^${}()|[\]\\]/g, '\\$&') + '\\s*\\}', 'i').test(x.expr || ''));
    const build = () => {
      const ui = this.state.ui; const fields = b.fields || [];
      const nums = fields.filter((x) => x.type === 'number' || x.type === 'formula');
      return {
        kind: 'fields', title: 'Custom fields', width: 480,
        description: 'Shown on every task and as Table columns.',
        fields: [
          { type: 'people', groups: [{ title: 'Fields', count: String(fields.length), isEmpty: !fields.length, empty: 'No custom fields yet.', rows: fields.map((fd) => ({ name: fd.name, src: null, color: 'gray', meta: (types.find((x) => x.value === fd.type) || {}).label.replace(' (Pro)', '') + (fd.type === 'formula' ? ' · ' + (fd.expr || '') : '') + (fd.options && fd.options.length ? ' · ' + fd.options.join(', ') : ''), hasBadge: false, hasAction2: false, hasAction: true, action: 'Remove', actionVariant: 'subtle', onAction: () => {
            const users = usedBy(fd, fields);
            if (users.length) { this.pushToast({ tone: 'error', title: users.map((x) => x.name).join(', ') + ' uses ' + fd.name, description: 'Change or remove ' + (users.length === 1 ? 'that formula' : 'those formulas') + ' first.' }); return; }
            b.fields = fields.filter((x) => x.id !== fd.id); this.touch(); this.openDialog(build);
          } })) }] },
          { type: 'text', label: 'New field name', placeholder: ui.cfType === 'formula' ? 'Cost' : 'Story points', value: ui.cfName || '', onChange: (e) => { this.setUI({ cfName: e.target.value }); this.openDialog(build); } },
          { type: 'select', label: 'Type', value: ui.cfType || 'text', options: types, onChange: (v) => { this.setUI({ cfType: v }); this.openDialog(build); } },
        ].concat((ui.cfType === 'select') ? [{ type: 'text', label: 'Options', placeholder: 'Small, Medium, Large', hint: 'Separate options with commas.', value: ui.cfOpts || '', onChange: (e) => { this.setUI({ cfOpts: e.target.value }); this.openDialog(build); } }] : [])
          .concat(ui.cfType === 'formula' ? (canFormula ? [{ type: 'text', label: 'Formula', placeholder: nums.length >= 2 ? '{' + nums[0].name + '} * {' + nums[1].name + '}' : '{Hours} * {Rate}', hint: nums.length ? 'Use + − × ÷ and brackets with numbers and these fields: ' + nums.map((x) => '{' + x.name + '}').join(', ') + '.' : 'Add a Number field first, then use it here in braces, like {Hours} * 40.', value: ui.cfExpr || '', onChange: (e) => { this.setUI({ cfExpr: e.target.value }); this.openDialog(build); } }] : [{ type: 'note', label: 'Formula fields work out a number from other fields, such as {Hours} × {Rate}. They are part of the Pro and Business plans.' }]) : []),
        confirmLabel: 'Add field',
        onConfirm: () => {
          const name = (this.state.ui.cfName || '').trim(); if (!name) { this.pushToast({ tone: 'error', title: 'Name the field first' }); return; }
          const type = this.state.ui.cfType || 'text';
          if (fields.some((x) => x.name.trim().toLowerCase() === name.toLowerCase())) { this.pushToast({ tone: 'error', title: 'This board already has a field called ' + name }); return; }
          const options = type === 'select' ? (this.state.ui.cfOpts || '').split(',').map((x) => x.trim()).filter(Boolean) : [];
          if (type === 'select' && !options.length) { this.pushToast({ tone: 'error', title: 'Add at least one option' }); return; }
          const field = { id: T.uid('cf'), name, type, options };
          if (type === 'formula') {
            if (!canFormula) { this.pushToast({ tone: 'error', title: 'Formula fields are part of Pro', description: 'An owner or admin can upgrade in Settings → Plan & billing.' }); return; }
            field.expr = (this.state.ui.cfExpr || '').trim();
            const problem = formulaProblem(field, fields);
            if (problem) { this.pushToast({ tone: 'error', title: "That formula doesn't work yet", description: problem }); return; }
          }
          b.fields = (b.fields || []).concat([field]);
          this.setUI({ cfName: '', cfOpts: '', cfExpr: '' }); this.touch(); this.openDialog(build);
          this.pushToast({ tone: 'success', title: name + ' added' });
        },
      };
    };
    this.openDialog(build);
  }
  wipWarn(listId, taskId) {
    const l = this.S.lists[listId]; if (!l || !l.wipLimit) return;
    const t = this.S.tasks[taskId]; if (t && t.listId === listId) return;
    const n = Object.values(this.S.tasks).filter((x) => x.listId === listId && !x.archived && !x.parentId).length;
    if (n >= l.wipLimit) this.pushToast({ tone: 'error', title: l.name + ' is over its limit', description: 'It now has ' + (n + 1) + ' tasks. The limit is ' + l.wipLimit + '.' });
  }
  /* List totals (boards.listTotals, src/shared/numbers): the sum or average of one number for the tasks a list shows. */
  listTotal(b, tasks) {
    const lt = b.listTotals; if (!lt) return null;
    const src = numberSources(b.fields).find((s) => s.value === lt.source); if (!src) return null;
    const r = aggregate(tasks, lt.source, lt.op, b.fields || []);
    const what = (lt.op === 'avg' ? 'Average ' : 'Total ') + src.label.toLowerCase();
    const text = fmtSource(r.value, lt.source);
    return {
      text, label: (lt.op === 'avg' ? 'average ' : '') + src.label.toLowerCase(),
      tip: what + ': ' + text + (r.count ? ' across ' + r.count + (r.count === 1 ? ' task' : ' tasks') + ' with a value' : '. No task here has one yet') + '.',
    };
  }
  openListTotals(b) {
    const lt = b.listTotals || null;
    this.setUI({ ltSource: lt ? lt.source : 'none', ltOp: lt ? lt.op : 'sum' });
    const build = () => {
      const ui = this.state.ui;
      const sources = numberSources(b.fields);
      return {
        kind: 'listtotals', title: 'List totals', width: 420,
        description: 'Each list header adds up one number for the tasks it shows, and the Table view gets a totals row.' + (sources.length > 2 ? '' : ' Add a Number field in Custom fields to total it too.'),
        fields: [
          { type: 'select', label: 'Add up', value: ui.ltSource || 'none', options: [{ value: 'none', label: 'Nothing (no totals)' }].concat(sources.map((s) => ({ value: s.value, label: s.label }))), onChange: (v) => { this.setUI({ ltSource: v }); this.openDialog(build); } },
          { type: 'select', label: 'Show', value: ui.ltOp || 'sum', options: [{ value: 'sum', label: 'Sum' }, { value: 'avg', label: 'Average' }], onChange: (v) => { this.setUI({ ltOp: v }); this.openDialog(build); } },
        ],
        confirmLabel: 'Save',
        onConfirm: () => {
          const src = this.state.ui.ltSource || 'none';
          b.listTotals = src === 'none' ? null : { source: src, op: this.state.ui.ltOp === 'avg' ? 'avg' : 'sum' };
          this.closeDialog(); this.touch();
          const s = sources.find((x) => x.value === src);
          this.pushToast({ tone: 'success', title: s ? 'Lists now show ' + (b.listTotals.op === 'avg' ? 'the average ' : 'the total ') + s.label.toLowerCase() : 'List totals turned off' });
        },
      };
    };
    this.openDialog(build);
  }
  /* "Flag tasks idle for more than N days": cards in the list show "9d in Review" past it, and fade when untouched. */
  openStaleDays(l) {
    this.setUI({ staleDraft: l.staleDays ? String(l.staleDays) : '' });
    const build = () => ({
      kind: 'stale', title: 'Flag idle tasks in ' + l.name, width: 400,
      description: 'Tasks that sit in this list longer than this show how long they have waited, and cards nobody has touched for a while fade a little. Leave empty to turn it off.',
      fields: [{ type: 'text', inputType: 'number', label: 'Flag tasks idle for more than (days)', placeholder: '5', value: this.state.ui.staleDraft || '', onChange: (e) => { this.setUI({ staleDraft: e.target.value }); this.openDialog(build); } }],
      confirmLabel: 'Save',
      onConfirm: () => {
        const n = parseInt(this.state.ui.staleDraft, 10);
        l.staleDays = n > 0 ? Math.min(365, n) : null;
        this.closeDialog(); this.touch();
        this.pushToast({ tone: 'success', title: l.staleDays ? 'Flagging tasks idle for more than ' + l.staleDays + (l.staleDays === 1 ? ' day' : ' days') : 'Idle flag turned off' });
      },
    });
    this.openDialog(build);
  }
  openWipLimit(l) {
    this.setUI({ wipDraft: l.wipLimit ? String(l.wipLimit) : '' });
    const build = () => ({ kind: 'wip', title: 'Task limit for ' + l.name, width: 400, description: 'The count turns red when the list holds more tasks than this. Leave empty for no limit.', fields: [{ type: 'text', inputType: 'number', label: 'Maximum tasks', placeholder: '5', value: this.state.ui.wipDraft || '', onChange: (e) => { this.setUI({ wipDraft: e.target.value }); this.openDialog(build); } }], confirmLabel: 'Save limit', onConfirm: () => { const n = parseInt(this.state.ui.wipDraft, 10); l.wipLimit = n > 0 ? n : null; this.closeDialog(); this.touch(); this.pushToast({ tone: 'success', title: l.wipLimit ? 'Limit set to ' + l.wipLimit : 'Limit removed' }); } });
    this.openDialog(build);
  }
  saveTemplate(t) {
    const b = this.S.boards[t.boardId];
    const tpl = { id: this.T.uid('tt'), name: t.title, title: t.title, description: t.description || '', priority: t.priority || 'none', labelIds: (t.labelIds || []).slice(), estimate: t.estimate || null, custom: Object.assign({}, t.custom || {}), checklists: (t.checklists || []).map((c) => ({ title: c.title, items: (c.items || []).map((i) => i.text || i.title || '') })), subtasks: Object.values(this.S.tasks).filter((x) => x.parentId === t.id && !x.archived).map((x) => x.title) };
    b.templates = (b.templates || []).concat([tpl]); this.touch();
    this.pushToast({ tone: 'success', title: 'Template saved' });
  }
  useTemplate(b, tpl) {
    const T = this.T; const listId = b.listOrder[0]; if (!listId) return;
    const id = this.addTask(b.id, listId, tpl.title, true, {
      description: tpl.description, priority: tpl.priority, labelIds: tpl.labelIds.slice(), estimate: tpl.estimate, custom: Object.assign({}, tpl.custom),
      checklists: (tpl.checklists || []).map((c) => ({ id: T.uid('cl'), title: c.title, items: c.items.map((x) => ({ id: T.uid('ci'), text: x, done: false })) })),
    });
    (tpl.subtasks || []).forEach((s2) => this.addTask(b.id, listId, s2, true, { parentId: id }));
    this.closeDialog(); this.touch(); this.openTask(this.S.tasks[id]);
    this.pushToast({ tone: 'success', title: 'Task created from ' + tpl.name });
  }
  openTemplates(b) {
    const build = () => {
      const list = b.templates || [];
      return { kind: 'templates', title: 'Task templates', width: 480, description: 'Save any task as a template from its menu.',
        fields: [{ type: 'people', groups: [{ title: 'Templates', count: String(list.length), isEmpty: !list.length, empty: 'No templates yet. Open a task menu and choose Save as template.', rows: list.map((tp) => ({ name: tp.name, src: null, color: 'gray', meta: [(tp.checklists || []).length ? tp.checklists.length + ' checklists' : '', (tp.subtasks || []).length ? tp.subtasks.length + ' subtasks' : '', tp.estimate ? this.fmtMins(tp.estimate) + ' estimate' : ''].filter(Boolean).join(' · ') || 'Title and description', hasBadge: false, hasAction2: true, action2: 'Remove', onAction2: () => { b.templates = list.filter((x) => x.id !== tp.id); this.touch(); this.openDialog(build); }, hasAction: true, action: 'Use', actionVariant: 'primary', onAction: () => this.useTemplate(b, tp) })) }] }],
        confirmLabel: 'Done', onConfirm: () => this.closeDialog() };
    };
    this.openDialog(build);
  }
  tableVM(b, shown) {
    const T = this.T; const S = this.S; const ui = this.state.ui; const h = React.createElement;
    const key = ui.boardSort || 'manual';
    const rows = (key === 'manual' ? shown.slice().sort((x, y) => (b.listOrder.indexOf(x.listId) - b.listOrder.indexOf(y.listId)) || (x.order - y.order)) : this.sortTasks(shown.slice(), key));
    const pr = { urgent: 'Urgent', high: 'High', medium: 'Medium', low: 'Low', none: '—' };
    const mins = (m) => (m ? (m >= 60 ? Math.floor(m / 60) + 'h' + (m % 60 ? ' ' + (m % 60) + 'm' : '') : m + 'm') : '—');
    const fields = b.fields || [];
    const dash = () => h('span', { style: { color: 'var(--text-placeholder)' } }, '—');
    const cols = [
      // The label pads the 16px box out to a 44px target (touch) without moving it.
      { key: 'done', label: '', width: 44, render: (r) => this.el('Checkbox', { size: 'sm', checked: r.done, ariaLabel: 'Mark complete: ' + r.title, onChange: () => this.toggleDone(r.id), style: { padding: 14, margin: -14, verticalAlign: 'middle' } }) },
      { key: 'key', label: 'Key', width: 96, render: (r) => h('span', { style: { font: 'var(--type-meta)', color: 'var(--text-tertiary)', whiteSpace: 'nowrap', fontVariantNumeric: 'tabular-nums' } }, r.key) },
      { key: 'title', label: 'Title', sortable: true, render: (r) => h('span', { style: { textDecoration: r.done ? 'line-through' : 'none', color: r.done ? 'var(--text-tertiary)' : 'var(--text-primary)' } }, r.title) },
      { key: 'list', label: 'List', width: 130 },
      { key: 'assignees', label: 'Assignees', width: 170, render: (r) => (r.people.length ? h('span', { title: r.assignees, style: { display: 'flex', alignItems: 'center', gap: 8, minWidth: 0 } }, this.el('AvatarGroup', { members: r.people, size: 'xs', max: 3 }), h('span', { style: { whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' } }, r.assignees)) : dash()) },
      { key: 'priorityLabel', label: 'Priority', width: 110, sortable: true, render: (r) => (r.priority ? this.el('PriorityBadge', { level: r.priority, variant: 'dot' }) : dash()) },
      { key: 'dueLabel', label: 'Due', width: 110, sortable: true, nowrap: true, render: (r) => (r.dueLabel === '—' ? dash() : h('span', { style: { color: r.overdue ? 'var(--text-danger)' : 'inherit', fontVariantNumeric: 'tabular-nums' } }, r.dueLabel)) },
      { key: 'tracked', label: 'Tracked', width: 130, align: 'right', nowrap: true, render: (r) => (r.tracked === '—' ? dash() : h('span', { style: { fontVariantNumeric: 'tabular-nums' } }, r.tracked)) },
    ].concat(b.votes ? [{ key: 'votes', label: 'Votes', width: 84, align: 'right', sortable: true, render: (r) => h('button', { type: 'button', 'aria-pressed': r.voted, 'aria-label': r.voted ? 'Remove your vote' : 'Vote for this', title: r.voted ? 'Remove your vote' : 'Vote for this', onClick: (e) => { e.stopPropagation(); this.toggleVote(S.tasks[r.id]); }, style: { display: 'inline-flex', alignItems: 'center', gap: 4, border: 'none', background: 'none', padding: '2px 4px', borderRadius: 'var(--radius-md)', cursor: 'pointer', font: 'var(--type-label-sm)', color: r.voted ? 'var(--text-primary)' : 'var(--text-tertiary)' } }, h(DS.Icon, { name: 'thumbs-up', size: 13 }), String(r.votes)) }] : []).concat(fields.map((fd) => ({ key: 'cf_' + fd.id, label: fd.name, width: 130, align: fd.type === 'number' || fd.type === 'formula' ? 'right' : undefined })));
    return {
      columns: cols,
      sort: { key: key === 'due' ? 'dueLabel' : key === 'priority' ? 'priorityLabel' : key, dir: 'asc' },
      onSort: (k) => this.setUI({ boardSort: k === 'dueLabel' ? 'due' : k === 'priorityLabel' ? 'priority' : k }),
      onRow: (r) => this.openTask(S.tasks[r.id]),
      empty: h('div', { style: { padding: '28px 16px', textAlign: 'center', font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' } }, 'No tasks match. Clear the filters or add a task.'),
      rows: rows.map((t) => {
        const row = {
          id: t.id, key: t.key, title: t.title, done: !!t.done,
          list: (S.lists[t.listId] || {}).name || '',
          assignees: (t.assigneeIds || []).map((id) => (S.users[id] || {}).name).filter(Boolean).map((n) => n.split(' ')[0]).join(', ') || '—',
          people: (t.assigneeIds || []).map((id) => S.users[id]).filter(Boolean).map((u) => ({ id: u.id, name: u.name, src: u.avatar || null, color: u.color })),
          priority: t.priority && t.priority !== 'none' ? t.priority : null,
          priorityLabel: pr[t.priority || 'none'] || '—',
          dueLabel: t.dueDate ? T.fmtShort(t.dueDate) : '—', overdue: !!(t.dueDate && t.dueDate < S.demoDate && !t.done),
          tracked: mins((t.timeLogs || []).reduce((s2, l) => s2 + (l.minutes || 0), 0)) + (t.estimate ? ' / ' + mins(t.estimate) : ''),
        };
        if (b.votes) { const vv = this.voteVM(t); row.votes = vv.count; row.voted = vv.mine; }
        const formulas = computeFormulas(t.custom, fields);
        fields.forEach((fd) => {
          if (fd.type === 'formula') { row['cf_' + fd.id] = formulas[fd.id] == null ? '—' : fmtNumber(formulas[fd.id]); return; }
          const v = (t.custom || {})[fd.id]; row['cf_' + fd.id] = v == null || v === '' ? '—' : fd.type === 'checkbox' ? (v ? 'Yes' : 'No') : fd.type === 'number' && typeof v === 'number' ? fmtNumber(v) : String(v);
        });
        return row;
      }),
      footer: this.tableFooter(b, rows, fields),
    };
  }
  /* The Table's last row: totals of the rows shown for time and every number or formula column, as the board's list totals say (sum unless set to average). */
  tableFooter(b, rows, fields) {
    if (!rows.length) return null;
    const op = (b.listTotals && b.listTotals.op) || 'sum';
    const val = (source) => fmtSource(aggregate(rows, source, op, fields).value, source);
    const out = { title: op === 'avg' ? 'Average' : 'Total', tracked: val('logged') + (rows.some((t) => t.estimate) ? ' / ' + val('estimate') : '') };
    fields.forEach((fd) => { if (fd.type === 'number' || fd.type === 'formula') out['cf_' + fd.id] = val('field:' + fd.id); });
    return out;
  }
  timelineVM(b, shown) {
    const T = this.T; const S = this.S; const ui = this.state.ui;
    const N = 28; const start = ui.tlStart || T.addDays(S.demoDate, -7);
    const days = Array.from({ length: N }, (_, i) => T.addDays(start, i));
    const end = days[N - 1];
    const dated = shown.filter((t) => t.dueDate || t.startDate);
    const inRange = dated.filter((t) => { const s0 = t.startDate || t.dueDate; const e0 = t.dueDate || t.startDate; return e0 >= start && s0 <= end; })
      .sort((x, y) => (x.startDate || x.dueDate).localeCompare(y.startDate || y.dueDate));
    const idx = (iso) => Math.round((T.fromISO(iso) - T.fromISO(start)) / 864e5);
    const guest = T.roleOf(S, S.session.userId) === 'guest';
    const wd = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];
    return {
      range: T.fmtLong(start) + ' – ' + T.fmtLong(end),
      undated: (shown.length - dated.length) ? (shown.length - dated.length) + ' without dates not shown' : '',
      isEmpty: !inRange.length,
      onPrev: () => this.setUI({ tlStart: T.addDays(start, -14) }),
      onNext: () => this.setUI({ tlStart: T.addDays(start, 14) }),
      onToday: () => this.setUI({ tlStart: T.addDays(S.demoDate, -7) }),
      days: days.map((d) => { const dt = T.fromISO(d); const today = d === S.demoDate; const we = dt.getDay() === 0 || dt.getDay() === 6; return { wd: wd[dt.getDay()], n: String(dt.getDate()), color: today ? 'var(--text-inverse)' : 'var(--text-primary)', today, weekend: we, bg: we ? 'var(--surface-muted)' : 'transparent' }; }),
      rows: inRange.map((t) => {
        const from = idx(t.startDate || t.dueDate); const until = idx(t.dueDate || t.startDate);
        const s0 = Math.max(0, from); const e0 = Math.min(N - 1, until);
        const shifted = (a, b2) => [T.addDays(t.startDate || t.dueDate, a), T.addDays(t.dueDate || t.startDate, b2)];
        const overdue = t.dueDate && t.dueDate < S.demoDate && !t.done;
        return {
          ctx: 'task:' + t.id, title: t.title, meta: (S.lists[t.listId] || {}).name || '',
          start: from, end: until,
          onDates: guest ? null : (a, b2) => { const [sd, dd] = shifted(a, b2); this.setDates(t, sd, dd); },
          datesLabel: (a, b2) => { const [sd, dd] = shifted(a, b2); return sd === dd ? T.fmtShort(dd) : T.fmtShort(sd) + ' – ' + T.fmtShort(dd); },
          bg: t.done ? 'var(--tk-soft-green, #BEDC8C)' : overdue ? 'light-dark(' + PALETTE.coral + ', var(--red-100))' : 'light-dark(var(--tk-hero), #45504B)',
          border: t.done ? PALETTE.greenInk : overdue ? PALETTE.coralInk : 'light-dark(rgba(28,28,25,.14), rgba(238,242,239,.16))',
          barLabel: (t.assigneeIds || []).map((id) => ((S.users[id] || {}).name || '').split(' ')[0]).filter(Boolean).join(', '),
          // Under three days a name doesn't fit inside the bar: it sits beside it (before it at the right edge).
          outside: e0 - s0 < 2 ? (e0 > N - 5 ? 'before' : 'after') : null,
          tip: t.title + ' · ' + (t.startDate ? T.fmtShort(t.startDate) + ' – ' : '') + (t.dueDate ? T.fmtShort(t.dueDate) : ''),
          onOpen: () => this.openTask(t),
        };
      }),
    };
  }
  /* Both dates at once (dragging a bar in the Timeline). A one-day task keeps no start date. */
  setDates(t, start, due) {
    const T = this.T;
    const undo = this.undoable('Reschedule ' + t.title, () => {
      t.startDate = start < due || t.startDate ? start : null;
      t.dueDate = due;
      this.logAct(t, 'moved the due date to ' + T.fmtLong(due));
    });
    this.pushToast({ tone: 'success', title: (start < due ? T.fmtShort(start) + ' – ' : 'Due ') + T.fmtLong(due), undo: true, undoAction: undo });
  }
  sortTasks(arr, key) {
    const P = { urgent: 0, high: 1, medium: 2, low: 3 };
    const rank = (t) => (P[t.priority] != null ? P[t.priority] : 4);
    const byDue = (x, y) => (x.dueDate || '9999').localeCompare(y.dueDate || '9999') || (x.dueTime || '').localeCompare(y.dueTime || '');
    const fn = {
      due: byDue,
      priority: (x, y) => rank(x) - rank(y) || byDue(x, y),
      title: (x, y) => x.title.localeCompare(y.title),
      updated: (x, y) => (y.updatedAt || 0) - (x.updatedAt || 0),
      created: (x, y) => (y.createdAt || 0) - (x.createdAt || 0),
      votes: (x, y) => voteCount((this.S.votes || {})[y.id]) - voteCount((this.S.votes || {})[x.id]) || byDue(x, y),
    }[key];
    return fn ? arr.slice().sort(fn) : arr;
  }
  sortControl(current, options, onPick) {
    const cur = options.find((o) => o[0] === current) || options[0];
    return {
      trigger: this.el('Button', { variant: 'secondary', size: 'bar', iconLeft: 'arrow-down-up', 'aria-label': 'Sort: ' + cur[1] }, ['Sort', this.el('span', { key: 'v', className: 'tk-sort-value', style: { whiteSpace: 'pre' } }, ': ' + cur[1])]),
      menu: [{ section: 'Sort by' }].concat(options.map(([k, l]) => ({ label: l, icon: k === cur[0] ? 'check' : undefined, onSelect: () => onPick(k) }))),
    };
  }
  openArchived(b) {
    const S = this.S; const T = this.T;
    const build = () => {
      const lists = Object.values(S.lists).filter((l) => l.boardId === b.id && l.archived);
      const tasks = Object.values(S.tasks).filter((t) => t.boardId === b.id && t.archived && !(t.archivedWithList && S.lists[t.archivedWithList] && S.lists[t.archivedWithList].archived))
        .sort((x, y) => (y.updatedAt || 0) - (x.updatedAt || 0));
      const rowsOf = (arr, map) => arr.map((x, i) => Object.assign({ border: i ? '1px solid var(--border-subtle)' : 'none' }, map(x)));
      return {
        kind: 'archived', title: 'Archived items', width: 520,
        description: 'Restored tasks go back to their list.',
        fields: [{
          type: 'archive',
          sections: [
            { title: 'Lists', count: lists.length, empty: !lists.length, hasRows: !!lists.length, emptyText: 'No archived lists.',
              rows: rowsOf(lists, (l) => {
                const n = Object.values(S.tasks).filter((t) => t.archivedWithList === l.id && t.archived).length;
                return { title: l.name, meta: n + (n === 1 ? ' task comes back with it' : ' tasks come back with it'), onRestore: () => {
                  l.archived = false; b.listOrder = b.listOrder.concat([l.id]);
                  Object.values(S.tasks).forEach((t) => { if (t.archivedWithList === l.id) { t.archived = false; delete t.archivedWithList; } });
                  this.touch(); this.pushToast({ tone: 'success', title: l.name + ' restored' }); this.openDialog(build);
                } };
              }) },
            { title: 'Tasks', count: tasks.length, empty: !tasks.length, hasRows: !!tasks.length, emptyText: 'No archived tasks.',
              rows: rowsOf(tasks, (t) => {
                const l = S.lists[t.listId];
                const back = l && !l.archived && b.listOrder.indexOf(l.id) >= 0 ? l : S.lists[b.listOrder[0]];
                return { title: t.title, meta: 'Returns to ' + (back ? back.name : 'the first list'), onRestore: () => {
                  t.archived = false; delete t.archivedWithList; if (back) t.listId = back.id;
                  t.updatedAt = Date.now(); this.logAct(t, 'restored this task');
                  this.touch(); this.pushToast({ tone: 'success', title: 'Task restored' }); this.openDialog(build);
                } };
              }) },
          ],
        }],
        confirmLabel: 'Done', onConfirm: () => this.closeDialog(),
      };
    };
    this.openDialog(build);
  }
  signOut() {
    this.props.api.signOut().finally(() => { location.href = '/signin'; });
  }
  signIn() { this.go('/home'); }
  /* Import adds the boards in a Taskeni export as new boards (importers/taskeni, features/dataTransfer). */
  importData() { DT.importFile(this); }
  /* Settings → Data → Backups (Business): download one, or copy one board back in as a new board. */
  downloadBackup(row) { DT.downloadBackup(this, row); }
  restoreFromBackup(row) { DT.restoreFromBackup(this, row); }
  /* Board menu → Print board: the List view prints as a list, every other view as columns (features/board/PrintBoard). */
  printBoard(b) {
    const r = this.state.route || {};
    if (r.name !== 'board' || r.boardId !== b.id) { this.go('/b/' + b.id); }
    if (this._fx) this._fx.open('print', { boardId: b.id, mode: r.view === 'list' ? 'list' : 'board' });
  }
  /* The board icons, all from the design system's Lucide set (shared with Keni AI's checks). */
  boardIcons() {
    return this.T.BOARD_ICONS;
  }
  /* The colour swatches and icon grid (DS.BoardLookPicker), as a dialog field. */
  lookField(look, onColor, onIcon) {
    return { type: 'boardlook', look: { color: look.color, icon: look.icon, icons: this.boardIcons(), onColor, onIcon } };
  }
  /* Board menu → Icon and colour, and a click on the tile in the board header. Changes apply as
     they're picked; the tile in the title previews them. */
  openBoardIcon(b) {
    const build = () => ({
      kind: 'boardicon', title: 'Icon and colour', width: 480,
      fields: [this.lookField({ color: this.T.boardColorOf(b).key, icon: b.icon || 'columns-3' },
        (color) => { b.color = color; this.touch(); this.openDialog(build); },
        (name) => { b.icon = name; this.touch(); this.openDialog(build); })],
      confirmLabel: 'Done', onConfirm: () => this.closeDialog(),
    });
    this.openDialog(build);
  }
  openNewBoard() {
    // A random colour and icon, pre-selected; the person can change both before creating.
    const auto = this.autoBoardLook();
    this.setUI({ nbName: '', nbTpl: 'blank', nbIcon: auto.icon, nbColor: auto.color, nbVis: (this.S.workspaces[this.S.currentWorkspaceId] || {}).defaultVisibility || 'workspace' });
    const build = () => ({
      kind: 'newboard', title: 'New board', width: 480,
      fields: [
        { type: 'text', label: 'Board name', value: this.state.ui.nbName || '', placeholder: 'Product development', onChange: (e) => { this.setUI({ nbName: e.target.value }); this.openDialog(build); } },
        { type: 'select', label: 'Start from', value: this.state.ui.nbTpl || 'blank', options: this.T.BOARD_TEMPLATES.map((t) => ({ value: t.id, label: t.name, description: t.description })), onChange: (v) => { this.setUI({ nbTpl: v }); this.openDialog(build); } },
        { type: 'select', label: 'Visibility', value: this.state.ui.nbVis || 'workspace', options: [{ value: 'workspace', label: 'Everyone in the workspace' }, { value: 'private', label: 'Only members I add' }], onChange: (v) => { this.setUI({ nbVis: v }); this.openDialog(build); } },
        this.lookField({ color: this.state.ui.nbColor, icon: this.state.ui.nbIcon },
          (color) => { this.setUI({ nbColor: color }); this.openDialog(build); },
          (name) => { this.setUI({ nbIcon: name }); this.openDialog(build); }),
      ],
      confirmLabel: 'Create board',
      onConfirm: () => {
        const name = (this.state.ui.nbName || '').trim();
        if (!name) return;
        const tpl = this.T.BOARD_TEMPLATES.find((t) => t.id === (this.state.ui.nbTpl || 'blank'));
        const id = this.buildBoard(name, tpl, '', { icon: this.state.ui.nbIcon, color: this.state.ui.nbColor });
        this.S.boards[id].visibility = this.state.ui.nbVis || 'workspace';
        this.closeDialog();
        this.touch();
        this.go('/b/' + id);
        this.pushToast({ tone: 'success', title: 'Board created' });
      },
    });
    this.openDialog(build);
  }
  openRenameBoard(b) {
    this.setUI({ rnName: b.name });
    const build = () => ({
      kind: 'rename', title: 'Rename board', width: 440,
      fields: [{ type: 'text', label: 'Board name', value: this.state.ui.rnName || '', onChange: (e) => { this.setUI({ rnName: e.target.value }); this.openDialog(build); } }],
      confirmLabel: 'Save',
      onConfirm: () => { const v = (this.state.ui.rnName || '').trim(); if (v) { b.name = v; this.touch(); } this.closeDialog(); },
    });
    this.openDialog(build);
  }

  /* ───────── added for the Convex-backed app ───────── */
  /* A feedback pin on an image: a comment with its position on the attachment. */
  addPinComment(taskId, pin, body) {
    const t = this.S.tasks[taskId]; if (!t) return;
    const meId = this.S.session.userId;
    t.comments = (t.comments || []).concat([{ id: this.T.uid('c'), authorId: meId, body, createdAt: Date.now(), editedAt: null, reactions: {}, pin }]);
    if ((t.followers || []).indexOf(meId) < 0) t.followers = (t.followers || []).concat([meId]);
    const mentioned = this.mentionsIn(body);
    mentioned.forEach((u) => { if (u.id !== meId) this.notify(u.id, 'mention', t, 'mentioned you on'); });
    (t.followers || []).forEach((id) => { if (id !== meId && !mentioned.some((m) => m.id === id)) this.notify(id, 'comment', t, 'left feedback on'); });
    t.updatedAt = Date.now();
    this.touch();
    this.pushToast({ tone: 'success', title: 'Pin ' + pin.n + ' posted' });
  }

  changePassword() {
    const u = this.state.ui;
    if (!/^(?=.*[a-z])(?=.*\d).{8,}$/i.test(u.pwNew || '')) { this.pushToast({ tone: 'error', title: 'Use 8 or more characters, with a letter and a number' }); return; }
    if (u.pwNew !== u.pwNew2) { this.pushToast({ tone: 'error', title: "The new passwords don't match" }); return; }
    this.props.api.changePassword({ current: u.pwCur || '', next: u.pwNew }).then(() => {
      this.setUI({ pwCur: '', pwNew: '', pwNew2: '' });
      this.closeDialog();
      this.pushToast({ tone: 'success', title: 'Password updated' });
    }).catch((err) => this.pushToast({ tone: 'error', title: "Couldn't update your password", description: errorText(err) }));
  }

  declineInvitation(i) {
    this.props.api.declineInvitation({ invitationId: i.id })
      .then(() => this.pushToast({ title: 'Invitation declined' }))
      .catch((err) => this.pushToast({ tone: 'error', title: "Couldn't decline", description: errorText(err) }));
  }

  /* Table view and Settings → Data & Trash: the tasks you're looking at (or the whole workspace) as a CSV
     that opens cleanly in Excel, Numbers, and Google Sheets. */
  exportCsv(scope) {
    const S = this.S; const me = S.session.userId;
    const r = this.state.route || {};
    let tasks;
    let name;
    if (scope && scope.taskIds) { tasks = scope.taskIds.map((id) => S.tasks[id]).filter(Boolean); name = scope.name || 'tasks'; }
    else if (r.name === 'board' && S.boards[r.boardId]) { tasks = this.boardTasks(S.boards[r.boardId]).filter((t) => !t.archived); name = S.boards[r.boardId].name; }
    else if (r.name === 'my') { tasks = this.T.visibleTasks(S, me).filter((t) => (t.assigneeIds || []).indexOf(me) >= 0 && !t.archived); name = 'My tasks'; }
    else { tasks = this.T.visibleTasks(S, me).filter((t) => !t.archived); name = S.workspaces[S.currentWorkspaceId].name; }
    const csv = tasksToCsv({ tasks, boards: S.boards, lists: S.lists, users: S.users });
    const blob = new Blob([csv], { type: 'text/csv;charset=utf-8' });
    const a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = name.replace(/[\\/:*?"<>|]+/g, '-') + ' ' + S.demoDate + '.csv';
    document.body.appendChild(a); a.click(); a.remove();
    setTimeout(() => URL.revokeObjectURL(a.href), 2000);
    this.pushToast({ tone: 'success', title: 'Exported ' + tasks.length + (tasks.length === 1 ? ' task' : ' tasks') });
  }

  /* Diff the store against what was last synced and send the changes, in order, in chunks the
     server can take in one transaction. Each local batch keeps its inverse for Undo (⌘Z). */
  async flush() {
    clearTimeout(this._flushT);
    this._flushT = null;
    if (!this.S || !this._shadow) return;
    // Only the documents that changed since the last save are compared field by field (sync.js).
    const changed = changedDocs(this._shadow, this.S);
    const ops = diffChanged(this._shadow, this.S, changed);
    // Undo covers what people edit (tasks, lists, boards, schedules, comments) — not inbox reads or preferences.
    const inverse = this._undoing ? [] : diffChanged(this.S, this._shadow, changed).filter((o) => ['tasks', 'lists', 'boards', 'series', 'comments', 'categories', 'stars', 'placements'].indexOf(o.c) >= 0);
    this._undoing = false;
    const label = this._undoLabel || null;
    this._undoLabel = null;
    const hook = this._undoHook || null;
    this._undoHook = null;
    refreshShadow(this._shadow, this.S, changed);
    if (this.S.currentWorkspaceId !== this.props.data.wsId && this.props.onWorkspace) this.props.onWorkspace(this.S.currentWorkspaceId);
    if (!ops.length) return;
    if (inverse.length) {
      this._undo = (this._undo || []).concat([{ label, inverse, at: Date.now(), hook }]).slice(-30);
    }
    const CHUNK = 400;
    const chunks = [];
    for (let i = 0; i < ops.length; i += CHUNK) chunks.push(ops.slice(i, i + CHUNK));
    // Each batch has an id, so the server can skip one it already applied when it's sent again.
    const batches = chunks.map((c) => ({ id: Store.uid('sb'), ops: c }));
    // Kept on the device until the server confirms it, so an edit made offline survives a reload.
    const owner = this.S.session.userId;
    this._madeHere ||= new Set();
    for (const b of batches) {
      this._madeHere.add(b.id);
      b.persisted = offline.addBatch(owner, b).then((key) => { b.key = key; });
    }
    this._pendingOps.push(...batches);
    this.setState({ saving: this._pendingOps.length });
    offline.setPending(this._pendingOps.length);
    // Queue whole edits, not individual chunks: a later edit can depend on an object in
    // an earlier edit's final chunk (for example, a newly imported task).
    this._enqueueSave ||= createSaveQueue();
    return this._enqueueSave(() => this.sendBatches(batches, { inverse, hook }));
  }

  /** Resolves once the app runs on live data (at once unless it started from the device's copy). */
  whenLive() {
    if (!this.props.data || !this.props.data.offline) return Promise.resolve();
    return new Promise((resolve) => { (this._liveWaiters ||= []).push(resolve); });
  }

  /* Sends batches in order. `edit` ({ inverse, hook }) is the Undo entry of a fresh edit; null for
     batches restored from the device. */
  async sendBatches(batches, edit) {
    let generated = 0;
    const done = (batch) => {
      this._pendingOps = this._pendingOps.filter((b) => b !== batch);
      if (batch.key) offline.removeBatch(batch.key);
      this.setState({ saving: this._pendingOps.length });
      offline.setPending(this._pendingOps.length);
    };
    try {
      await this.whenLive();
      for (const batch of batches) {
        // Signing out unmounts this account's controller. Never send its remaining
        // edits through a client that may now be authenticated as someone else.
        if (this._disposed) return;
        if (batch.persisted) await batch.persisted;
        const res = await this.props.api.apply({ ops: batch.ops, batchId: batch.id });
        if (this._disposed) return;
        if (res && res.generated) generated += res.generated;
        done(batch);
      }
      if (generated) this.pushToast({ title: generated === 1 ? '1 recurring occurrence generated' : generated + ' recurring occurrences generated' });
      this.setState({ savedAt: Date.now() });
    } catch (err) {
      // The server said no: drop the change and show the server's state again.
      if (this._disposed) return;
      this.pushToast({ tone: 'error', title: "Couldn't save your changes", description: errorText(err) });
      for (const b of batches) if (this._pendingOps.includes(b)) done(b);
      if (edit) this._undo = (this._undo || []).filter((u) => u.inverse !== edit.inverse);
      this.setState({ saveError: Date.now() });
      this.ingest();
      if (edit && edit.hook && edit.hook.onRejected) edit.hook.onRejected(errorText(err));
    }
  }

  /* Settings → Data & Trash and the board menu: create tasks from a spreadsheet (CSV) on one board. */
  async importCsv(boardId) {
    const S = this.S;
    const boards = this.T.visibleBoards(S, S.session.userId).filter((b) => !b.archived && b.wsId === S.currentWorkspaceId);
    const board = S.boards[boardId] || S.boards[(this.state.route || {}).boardId] || boards[0];
    if (!board) { this.pushToast({ title: 'Create a board first' }); return; }
    const file = await this.pickFile('.csv,text/csv');
    if (!file) return;
    const text = await file.text();
    const lists = board.listOrder.map((id) => S.lists[id]).filter(Boolean);
    const users = Object.values(S.users);
    const { drafts, warnings } = csvToTaskDrafts(text, { board, lists, users });
    if (!drafts.length) { this.pushToast({ tone: 'error', title: 'No tasks found in ' + file.name, description: warnings[0] || 'The file needs a header row with a Title (or Name/Task) column.' }); return; }
    this.openDialog({
      kind: 'confirm', title: 'Import ' + drafts.length + (drafts.length === 1 ? ' task' : ' tasks') + ' into ' + board.name + '?',
      description: (warnings.length ? warnings.slice(0, 4).join(' ') + (warnings.length > 4 ? ' (+' + (warnings.length - 4) + ' more)' : '') : 'Columns were matched by name.'),
      confirmLabel: 'Import tasks',
      onConfirm: () => {
        drafts.forEach((d) => {
          this.addTask(board.id, d.listId || lists[0].id, d.title, true, {
            description: d.description || '', assigneeIds: d.assigneeIds || [], labelIds: d.labelIds || [], priority: d.priority || 'none',
            startDate: d.startDate || null, dueDate: d.dueDate || null, dueTime: d.dueTime || null,
          });
        });
        this.closeDialog();
        this._undoLabel = 'CSV import';
        this.touch();
        this.pushToast({ tone: 'success', title: drafts.length + ' tasks imported', actionLabel: 'Undo', onAction: () => this.undoLast() });
      },
    });
  }

  /* Settings → Data & Trash, onboarding, and Boards: import a Trello board export (JSON) as a new board. */
  async importTrello() {
    const file = await this.pickFile('.json,application/json');
    if (!file) return;
    let json;
    try { json = JSON.parse(await file.text()); } catch (e) { json = null; }
    if (json && isTaskeniFile(json) && !this.S.session.onboarding) { DT.importTaskeni(this, json, file.name); return; }
    const S = this.S; const T = this.T; const meId = S.session.userId;
    const ws = S.workspaces[S.currentWorkspaceId];
    const members = ws.memberIds.map((id) => S.users[id]).filter(Boolean).map((u) => ({ id: u.id, email: u.email, name: u.name }));
    let res;
    try {
      if (!json || !isTrelloExport(json)) throw new Error("That file isn't a Trello board export. In Trello, open the board menu → Print, export and share → Export as JSON.");
      res = mapTrelloExport(json, { wsId: ws.id, meId, uid: T.uid, members, nextKey: () => this.nextKey(), today: S.demoDate });
    } catch (err) {
      this.pushToast({ tone: 'error', title: "Couldn't import " + file.name, description: err && err.message ? err.message : String(err) });
      return;
    }
    const { board, lists, tasks, summary } = res;
    Object.assign(board, this.autoBoardLook(ws.id));
    const apply = () => {
      S.boards[board.id] = board;
      lists.forEach((l) => { S.lists[l.id] = l; });
      tasks.forEach((t) => { S.tasks[t.id] = t; });
    };
    if (S.session.onboarding) {
      // Last onboarding step: the imported board is the first board.
      apply();
      delete S.session.onboarding;
      this.touch();
      this.go('/b/' + board.id);
      this.pushToast({ tone: 'success', title: 'Welcome to Taskeni' });
      return;
    }
    this.openDialog({
      kind: 'confirm', title: 'Import “' + board.name + '” from Trello?',
      description: summary,
      confirmLabel: 'Import board',
      onConfirm: () => {
        apply();
        this.closeDialog();
        this._undoLabel = 'Import ' + board.name;
        this.touch();
        this.pushToast({ tone: 'success', title: 'Imported ' + board.name, actionLabel: 'Open board', onAction: () => this.go('/b/' + board.id) });
      },
    });
  }

  /* Merge the latest Convex snapshot into the store, replaying changes the server hasn't confirmed yet. */
  ingest() {
    const d = this.props.data;
    if (!d || !d.boot || !d.boot.signedIn || d.boot.mfaRequired) return;
    const wsId = d.wsId;
    if (wsId && (!d.core || !d.tasks || !d.threads)) return; // the workspace is still loading
    if (!d.notes) return;
    if (this.S && this._flushT) this.flush(); // never drop an edit that hasn't been diffed yet
    const fresh = buildState({ boot: d.boot, core: wsId ? d.core : null, tasks: wsId ? d.tasks : [], threads: wsId ? d.threads : null, notes: d.notes, votes: wsId ? d.votes : null, placements: wsId ? d.placements : null });
    for (const batch of this._pendingOps) applyOps(fresh, batch.ops);
    for (const up of Object.values(this._uploads)) {
      const t = fresh.tasks[up.taskId];
      if (t && !(t.attachments || []).some((a) => a.id === up.att.id)) t.attachments = (t.attachments || []).concat([up.att]);
    }
    if (!this.S) {
      this.S = fresh;
      this._shadow = clone(fresh);
      this.boot();
      return;
    }
    fresh.demoDate = this.S.demoDate;
    // A teammate changing the task I have open gets a quiet notice instead of a silent swap.
    const r = this.state.route || {};
    const openId = (r.name === 'board' && r.taskId) || (this.state.ui && this.state.ui.openTaskId) || null;
    const watch = (t) => (t ? JSON.stringify([t.title, t.description, t.dueDate, t.dueTime, t.assigneeIds, t.listId, t.done, t.priority, t.labelIds, t.checklists]) : null);
    const before = openId ? watch(this.S.tasks[openId]) : null;
    reconcile(this.S, fresh);
    if (openId && before && before !== watch(this.S.tasks[openId]) && !this._flushT) {
      const me = this.S.session.userId;
      const t = this.S.tasks[openId];
      const last = (t.activity || []).filter((a) => a.userId !== me).sort((a, b) => b.at - a.at)[0];
      const who = last && Date.now() - last.at < 120000 && this.S.users[last.userId] ? this.S.users[last.userId].name.split(' ')[0] : 'A teammate';
      this.setUI({ remoteNote: { taskId: openId, name: who, at: Date.now() } });
    }
    refreshShadow(this._shadow, this.S);
    this.setState((s) => ({ rev: s.rev + 1 }));
  }

  /* When I last looked at a task (for "Catch me up"); the newest 200 are kept with my preferences. */
  markSeen(taskId) {
    if (!this.S || !this.S.tasks[taskId]) return;
    const seen = Object.assign({}, this.S.prefs.seen || {});
    seen[taskId] = Date.now();
    const keys = Object.keys(seen).sort((a, b) => seen[b] - seen[a]).slice(0, 200);
    this.S.prefs.seen = Object.fromEntries(keys.map((k) => [k, seen[k]]));
    this.touch();
  }

  /* Names the next saved change for its Undo toast ("Undone: …"). `hook` (Keni AI) hears when
     that change is undone ({ id, onUndo }) or refused by the server ({ onRejected }). */
  markUndo(label, hook) { this._undoLabel = label; this._undoHook = hook || null; }
  /* True when the most recent Undo entry is the one marked with this hook id. */
  isLatestUndo(id) { const top = (this._undo || [])[(this._undo || []).length - 1]; return !!(top && top.hook && top.hook.id === id); }

  /* Browser tab title for the current screen, e.g. "TSK-6 · Product development · Taskeni". */
  pageTitle() {
    const S = this.S; const r = this.state.route || {};
    if (!this.state.ready || !S) return 'Taskeni';
    if (S.session.onboarding) return 'Welcome · Taskeni';
    const names = { home: 'Home', boards: 'All boards', my: 'My tasks', inbox: 'Inbox', search: 'Search', members: 'Members', activity: 'Activities', reports: 'Reports', team: 'Team monitoring', settings: 'Settings' };
    if (r.name === 'board') {
      const b = S.boards[r.boardId];
      const t = r.taskId ? S.tasks[r.taskId] : null;
      return [t ? t.title || 'Task' : null, b ? b.name : 'Board', 'Taskeni'].filter(Boolean).join(' · ');
    }
    const unread = this.inboxUnread();
    return (unread ? '(' + unread + ') ' : '') + (names[r.name] || 'Home') + ' · Taskeni';
  }

  /* Opens a file picker and resolves with the chosen File (or null). */
  pickFile(accept) {
    return new Promise((resolve) => {
      const input = document.createElement('input');
      input.type = 'file'; input.accept = accept;
      input.onchange = () => resolve((input.files && input.files[0]) || null);
      input.click();
    });
  }

  qrFor(text) {
    return import('qrcode').then((QR) => QR.toDataURL(text, { margin: 1, width: 176, color: { dark: '#1E2120', light: '#FFFFFF' } })).catch(() => null);
  }

  /* The feature layer (features/GlobalLayer) registers how to open its overlays. */
  registerFx(fx) { this._fx = fx; }

  /* Recent boards and tasks for the command palette, kept to ten in my preferences. */
  rememberRecent(kind, id) {
    const cur = this.S.prefs.recent || [];
    if (cur[0] && cur[0].kind === kind && cur[0].id === id) return;
    this.S.prefs.recent = [{ kind, id }].concat(cur.filter((x) => !(x.kind === kind && x.id === id))).slice(0, 10);
    this.touch();
  }

  render() {
    const vals = this.renderVals();
    // Feature screens (settings tabs, board calendar, task extras, overlays) read the controller directly.
    vals.ctrl = this;
    if (typeof document !== 'undefined') document.title = this.pageTitle();
    return (
      <>
        <View v={vals} />
        {vals.showApp ? <GlobalLayer app={this} rev={this.state.rev} /> : null}
      </>
    );
  }

  /* "Resend link" on the confirm-your-email banner. */
  async resendVerification() {
    try {
      const res = await this.props.api.requestVerification();
      if (res && res.already) { this.pushToast({ tone: 'success', title: 'Your email is already confirmed' }); return; }
      this.setState({ verifySent: true });
      this.pushToast({ tone: 'success', title: 'Confirmation link sent' });
    } catch (err) {
      this.pushToast({ tone: 'error', title: "Couldn't send the link", description: errorText(err) });
    }
  }

  setPinResolved(taskId, commentId, resolved) {
    const t = this.S.tasks[taskId]; if (!t) return;
    const c = (t.comments || []).find((x) => x.id === commentId);
    if (!c || !c.pin) return;
    c.pin = Object.assign({}, c.pin, { resolved: !!resolved });
    this.logAct(t, (resolved ? 'resolved' : 'reopened') + ' pin ' + c.pin.n);
    this.touch();
  }

  /* One of my preferences (synced with my account). */
  setPref(key, value) {
    if (!this.S) return;
    this.S.prefs[key] = value;
    this.touch();
  }

  signOutEverywhere() {
    this.props.api.signOutOtherSessions().catch(() => {}).finally(() => this.signOut());
  }

  /* Makes one change that its own message can undo: runs it as a step of its own and returns what
     undoes that step, even when other edits have followed. */
  undoable(label, change) {
    if (this._flushT) this.flush();
    const id = this.T.uid('un');
    this.markUndo(label, { id });
    change();
    this.touch();
    return () => {
      if (this._flushT) this.flush();
      const entry = (this._undo || []).find((u) => u.hook && u.hook.id === id);
      if (entry) this.undoEntry(entry); else this.pushToast({ title: 'That’s already undone' });
    };
  }
  /* ⌘Z and the Undo buttons: apply the inverse of the most recent local change as a new change. */
  undoLast() { this.undoEntry((this._undo || [])[(this._undo || []).length - 1]); }
  undoEntry(entry) {
    if (!entry || !this.S) { this.pushToast({ title: 'Nothing to undo' }); return; }
    this._undo = this._undo.filter((u) => u !== entry);
    applyOps(this.S, entry.inverse);
    this._undoing = true;
    this.touch();
    this.pushToast({ title: entry.label ? 'Undone: ' + entry.label : 'Undone' });
    if (entry.hook && entry.hook.onUndo) entry.hook.onUndo();
  }
}
