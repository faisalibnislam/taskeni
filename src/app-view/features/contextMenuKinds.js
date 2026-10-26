/*
 * Right-click menus by kind, for elements marked data-ctx="kind:id" (tasks are in ContextMenus.jsx).
 * Most reuse the items the screen already shows in its "…" menu, which the controller registers
 * under the same key while it builds the view (app.reg / app.ctxItems); the rest are built here.
 */

const copy = (app, text, title) => {
  if (navigator.clipboard) navigator.clipboard.writeText(text).catch(() => {});
  app.pushToast({ title });
};

const NAV = {
  home: ['Home', '/home'], my: ['My tasks', '/my'], inbox: ['Notifications', '/inbox'], activity: ['Team activity', '/activity'],
  reports: ['Reports', '/reports'], boards: ['All boards', '/boards'], members: ['Members', '/members'],
};

function viewAs(app, b) {
  return {
    label: 'View as', icon: 'layout-grid', submenu: [['board', 'Board', 'columns-3'], ['list', 'List', 'list'], ['table', 'Table', 'table-2'], ['calendar', 'Calendar', 'calendar'], ['timeline', 'Timeline', 'calendar-days']]
      .map(([v, label, icon]) => ({ label, icon, onSelect: () => app.go('/b/' + b.id + (v === 'board' ? '' : '?view=' + v)) })),
  };
}

export const MENUS = {
  /** A list column or a List-view group: the column's own menu. */
  list: (app, id) => {
    const l = app.S.lists[id];
    if (!l) return null;
    const own = app.ctxItems('list:' + id) || [];
    return [{ label: 'Add a task to ' + l.name, icon: 'plus', onSelect: () => app.openQuickAdd({ boardId: l.boardId, listId: l.id }) }, { separator: true }]
      .concat(own.filter((it) => !(it.label === 'Add task')));
  },

  /** Empty space on a board: create, switch view, and the board settings menu. */
  boardcanvas: (app, id) => {
    const b = app.S.boards[id];
    if (!b) return null;
    return [
      { label: 'Add a task', icon: 'plus', shortcut: 'Q', onSelect: () => app.openQuickAdd({ boardId: b.id }) },
      viewAs(app, b),
      { separator: true },
    ].concat(app.ctxItems('board-settings:' + id) || []);
  },

  /** A board anywhere it's listed: sidebar, All boards, Home, search. In the sidebar the row says
      which section it's in (Starred, a category, Boards), for Move up / Move down there. */
  board: (app, id, ctx, el) => {
    const b = app.S.boards[id];
    const section = el && el.getAttribute ? el.getAttribute('data-nav-section') : null;
    return b ? app.boardItemMenu(b, { submenu: true, section: section || null }) : null;
  },

  /** A sidebar category's header. */
  navcat: (app, id) => {
    const c = (app.S.categories || {})[id];
    return c ? app.categoryMenu(c) : null;
  },

  /** The Starred and Boards headers in the sidebar. */
  navsec: (app, id) => {
    const shut = !!(app.S.prefs.navCollapsed || {})[id];
    return [
      { label: shut ? 'Expand' : 'Collapse', icon: shut ? 'chevron-down' : 'chevron-up', onSelect: () => app.setNavCollapsed(id, !shut) },
      app.canOrganise() ? { label: 'New category', icon: 'plus', onSelect: () => app.openNewCategory() } : null,
      id === 'boards' ? { label: 'All boards', icon: 'layout-grid', onSelect: () => app.go('/boards') } : null,
    ].filter(Boolean);
  },

  /** Sidebar destinations. */
  nav: (app, id) => {
    const n = NAV[id];
    if (!n) return null;
    const url = location.origin + n[1];
    return [
      { label: 'Open ' + n[0], icon: 'arrow-right', onSelect: () => app.go(n[1]) },
      { label: 'Open in new tab', icon: 'arrow-up-right', onSelect: () => window.open(url, '_blank', 'noopener') },
      { label: 'Copy link', icon: 'link', onSelect: () => copy(app, url, 'Link copied') },
      id === 'boards' ? { separator: true } : null,
      id === 'boards' ? { label: 'New board', icon: 'plus', onSelect: () => app.openNewBoard() } : null,
      id === 'boards' && app.canOrganise() ? { label: 'New category', icon: 'folder', onSelect: () => app.openNewCategory() } : null,
      id === 'members' ? { separator: true } : null,
      id === 'members' ? { label: 'Invite people', icon: 'plus', onSelect: () => app.openInvite() } : null,
      id === 'inbox' ? { separator: true } : null,
      id === 'inbox' ? {
        label: 'Mark all as read', icon: 'check', onSelect: () => {
          const me = app.S.session.userId;
          (app.S.notifications || []).forEach((n2) => { if (n2.userId === me || !n2.userId) n2.read = true; });
          app.touch(); app.pushToast({ title: 'All notifications marked read' });
        },
      } : null,
    ].filter(Boolean);
  },

  /** A person on the Members page: their own menu, plus copy email. */
  member: (app, id) => {
    const u = app.S.users[id];
    if (!u) return null;
    const own = app.ctxItems('member:' + id) || [];
    return [{ label: 'Copy email address', icon: 'copy', onSelect: () => copy(app, u.email, 'Email address copied') }, { separator: true }].concat(own);
  },

  /** A pending or past invitation. */
  invite: (app, id) => {
    const i = (app.S.invitations || []).find((x) => x.id === id);
    if (!i) return null;
    const pending = i.status === 'pending';
    return [
      pending ? { label: 'Copy invite link', icon: 'link', onSelect: () => copy(app, app.inviteLink(i), 'Invite link copied') } : null,
      { label: 'Copy email address', icon: 'copy', onSelect: () => copy(app, i.email, 'Email address copied') },
      pending ? { separator: true } : null,
      pending ? { label: 'Revoke invitation', icon: 'x', tone: 'danger', onSelect: () => { i.status = 'revoked'; app.touch(); app.pushToast({ title: 'Invitation revoked', description: i.email + ' can no longer use that link.' }); } } : null,
    ].filter(Boolean);
  },

  /** A notification: open it, mark it read or unread, copy its task's link. */
  notification: (app, id) => {
    const n = (app.S.notifications || []).find((x) => x.id === id);
    if (!n) return null;
    const t = n.taskId ? app.S.tasks[n.taskId] : null;
    return [
      { label: t ? 'Open task' : 'Open', icon: 'arrow-right', onSelect: () => { n.read = true; app.touch(); if (t) app.openTask(t); else app.go('/members'); } },
      { label: n.read ? 'Mark as unread' : 'Mark as read', icon: n.read ? 'bell' : 'check', onSelect: () => { n.read = !n.read; app.touch(); } },
      t ? { label: 'Copy link to task', icon: 'link', onSelect: () => app.copyLink(t) } : null,
      { separator: true },
      { label: 'Mark all as read', icon: 'check', onSelect: () => { (app.S.notifications || []).forEach((x) => { if (x.userId === n.userId) x.read = true; }); app.touch(); app.pushToast({ title: 'All notifications marked read' }); } },
    ].filter(Boolean);
  },

  /** A day on the calendar: add a task due that day. */
  calday: (app, iso) => {
    const route = app.state.route || {};
    const b = app.S.boards[route.boardId];
    if (!b || !iso) return null;
    return [
      { label: 'Add a task due ' + app.T.fmtShort(iso), icon: 'plus', onSelect: () => app.quickTaskOn(b, iso) },
      { label: 'Add a task with details…', icon: 'plus', onSelect: () => app.openQuickAdd({ boardId: b.id, text: ' ' + app.T.fmtShort(iso) }) },
      { separator: true },
      viewAs(app, b),
    ];
  },

  /** A workspace in Settings → Your account → Your workspaces. */
  workspace: (app, id) => {
    const w = app.S.workspaces[id];
    if (!w) return null;
    const cur = id === app.S.currentWorkspaceId;
    return [
      cur ? { label: 'Current workspace', icon: 'check', disabled: true } : { label: 'Switch to ' + w.name, icon: 'arrow-right', onSelect: () => app.switchWorkspace(id) },
      cur ? { label: 'Workspace settings', icon: 'settings', onSelect: () => app.go('/settings/general') } : null,
      cur ? { label: 'Invite people', icon: 'plus', onSelect: () => app.openInvite() } : null,
      { label: 'Copy name', icon: 'copy', onSelect: () => copy(app, w.name, 'Copied') },
    ].filter(Boolean);
  },

  /** Registered as-is by the view (comments, attachments, checklist items). */
  comment: (app, id) => app.ctxItems('comment:' + id),
  attachment: (app, id) => app.ctxItems('attachment:' + id),
  checkitem: (app, id) => app.ctxItems('checkitem:' + id),
  /** Settings rows that register their own items (tokens, connections, webhooks, Trash). */
  row: (app, id) => app.ctxItems('row:' + id),
};
