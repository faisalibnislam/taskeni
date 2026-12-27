/*
 * Right-click menus for the app. The design system's ContextMenuHost replaces the browser menu
 * everywhere and handles text fields, selected text, links, images and empty space; this file
 * gives it the app's own objects. Tasks are found by data-task-id (cards) and data-row-id (table
 * rows); everything else says what it is with data-ctx="kind:id". A right-click on a task that is
 * part of the current selection acts on the whole selection.
 */
import { DS } from '@/ds';
import * as ops from './ops';
import { isSubtask } from './subtasks';
import { MENUS } from './contextMenuKinds';
import { isSnoozed, snoozePicks } from '@/shared/snooze';

const mod = () => (typeof navigator !== 'undefined' && /Mac|iPhone|iPad/.test(navigator.platform) ? '⌘' : 'Ctrl+');
const PRIORITIES = [['urgent', 'Urgent'], ['high', 'High'], ['medium', 'Medium'], ['low', 'Low'], ['none', 'No priority']];

function nextMonday(T) {
  const d = new Date(T.todayISO() + 'T12:00:00');
  const add = ((8 - d.getDay()) % 7) || 7;
  return T.addDays(T.todayISO(), add);
}

function taskMenu(app, id, ctx) {
  const S = app.S, T = app.T;
  const t = S.tasks[id];
  if (!t) return null;
  const ids = ctx.selected.includes(id) && ctx.selected.length > 1 ? ctx.selected.filter((x) => S.tasks[x]) : [id];
  const many = ids.length > 1;
  const tasks = ops.tasksOf(app, ids);
  const allDone = tasks.every((x) => x.done);
  const n = many ? ' ' + ids.length + ' tasks' : '';
  // On a board the task is placed on (src/shared/placements), "Move to" means that board's columns.
  const route = app.state.route || {};
  const placed = route.name === 'board' && route.boardId !== t.boardId ? app.placementOf(t.id, route.boardId) : null;
  const here = placed ? placed.boardId : t.boardId;
  const b = S.boards[here];
  const sameBoard = tasks.every((x) => x.boardId === here || !!app.placementOf(x.id, here));
  const lists = sameBoard && b && !b.stub ? b.listOrder.map((l) => S.lists[l]).filter((l) => l && !l.archived) : [];
  const curList = placed ? placed.listId : t.listId;
  const today = T.todayISO();
  const url = location.origin + '/b/' + (placed ? here : app.linkBoardOf(t)) + '/t/' + t.id;
  return [
    many ? { section: ids.length + ' selected tasks' } : null,
    !many ? { label: 'Open task', icon: 'maximize-2', shortcut: '↵', onSelect: () => app.openTask(t) } : null,
    !many ? { label: 'Open in new tab', icon: 'arrow-up-right', onSelect: () => window.open(url, '_blank', 'noopener') } : null,
    !many ? { separator: true } : null,
    { label: allDone ? 'Reopen' + n : 'Mark done' + n, icon: 'circle-check', shortcut: mod() + '↵', onSelect: () => ops.setDone(app, ids, !allDone) },
    { label: 'Assign to me', icon: 'user', shortcut: 'A', onSelect: () => ops.assignToMe(app, ids) },
    { label: 'Assign…', icon: 'users', onSelect: () => ctx.open({ kind: 'assign', ids }) },
    {
      label: 'Due date', icon: 'calendar', submenu: [
        { label: 'Today', icon: 'calendar', onSelect: () => ops.setDue(app, ids, today) },
        { label: 'Tomorrow', icon: 'calendar', onSelect: () => ops.setDue(app, ids, T.addDays(today, 1)) },
        { label: 'Next week', icon: 'calendar-days', onSelect: () => ops.setDue(app, ids, nextMonday(T)) }, // next Monday
        { separator: true },
        { label: 'Pick a date…', icon: 'calendar-days', shortcut: 'D', onSelect: () => ctx.open({ kind: 'due', ids }) },
        { label: 'Remove due date', icon: 'x', disabled: tasks.every((x) => !x.dueDate), onSelect: () => ops.setDue(app, ids, null) },
      ],
    },
    {
      label: 'Priority', icon: 'flag', submenu: PRIORITIES.map(([p, label]) => ({
        label, icon: !many && (t.priority || 'none') === p ? 'check' : 'flag', onSelect: () => ops.setPriority(app, ids, p),
      })),
    },
    {
      label: 'Snooze', icon: 'moon', submenu: snoozePicks(today).map((p) => ({ label: p.label, icon: 'moon', onSelect: () => ops.setSnooze(app, ids, p.date) }))
        .concat([{ label: 'Pick a date…', icon: 'calendar-days', onSelect: () => ctx.open({ kind: 'snooze', ids }) }])
        .concat(tasks.some((x) => isSnoozed(x, today)) ? [{ separator: true }, { label: 'Unsnooze', icon: 'x', onSelect: () => ops.setSnooze(app, ids, null) }] : []),
    },
    ...(!many && ops.canAskClient(app, t) ? [t.clientApproval && t.clientApproval.state === 'waiting'
      ? { label: 'Withdraw client approval', icon: 'x', onSelect: () => ops.clearApproval(app, t.id) }
      : { label: 'Ask for client approval…', icon: 'circle-check', onSelect: () => ctx.open({ kind: 'approval', ids }) }] : []),
    { label: 'Labels…', icon: 'tag', shortcut: 'L', onSelect: () => ctx.open({ kind: 'labels', ids }) },
    {
      label: 'Move to', icon: 'arrow-right', submenu: lists.map((l) => ({
        label: l.name, icon: !many && l.id === curList ? 'check' : 'arrow-right', disabled: !many && l.id === curList, onSelect: () => ops.moveToList(app, ids, l.id),
      })).concat([lists.length ? { separator: true } : null, tasks.some((x) => x.homeHidden) ? null : { label: 'Another board…', icon: 'columns-3', shortcut: 'M', onSelect: () => ctx.open({ kind: 'move', ids }) }].filter(Boolean)),
    },
    app.canPlace() ? { label: 'Also show on…', icon: 'copy-plus', onSelect: () => ctx.open({ kind: 'place', ids }) } : null,
    !many && placed && app.T.roleOf(S, S.session.userId) !== 'guest' ? { label: 'Remove from ' + b.name, icon: 'x', onSelect: () => app.unplaceTask(placed.id) } : null,
    { separator: true },
    !many ? { label: 'Duplicate', icon: 'copy', onSelect: () => app.duplicateTask(t.id) } : null,
    !many ? { label: 'Save as template', icon: 'layout-grid', onSelect: () => app.saveTemplate(t) } : null,
    !many ? { label: 'Copy link', icon: 'link', onSelect: () => app.copyLink(t) } : null,
    // A subtask's key stays internal (features/subtasks).
    !many && !isSubtask(app.S, t) ? { label: 'Copy ' + t.key, icon: 'copy', onSelect: async () => { if (await DS.writeClipboard(t.key)) app.pushToast({ title: t.key + ' copied' }); } } : null,
    !many ? { label: 'Copy as brief', icon: 'copy', onSelect: () => ops.copyForAI(app, t.id) } : null,
    !many
      ? { label: ctx.selected.includes(id) ? 'Remove from selection' : 'Add to selection', icon: 'check', shortcut: '⇧click', onSelect: () => ctx.toggleSelect(id) }
      : { label: 'Clear selection', icon: 'x', shortcut: 'Esc', onSelect: () => ctx.clearSelection() },
    // Archive and Trash belong to a task's home board (not offered when it's private to me).
    tasks.some((x) => x.homeHidden) ? null : { separator: true },
    tasks.some((x) => x.homeHidden) ? null : { label: 'Archive' + n, icon: 'folder', onSelect: () => ops.archive(app, ids) },
    tasks.some((x) => x.homeHidden) ? null : many
      ? { label: 'Move' + n + ' to Trash', icon: 'trash', tone: 'danger', onSelect: () => app.openDialog({ kind: 'confirm', tone: 'danger', title: 'Move ' + ids.length + ' tasks to Trash?', description: 'You can restore them for 30 days.', confirmLabel: 'Move to Trash', onConfirm: () => { app.closeDialog(); ops.trash(app, ids); ctx.clearSelection(); } }) }
      : { label: 'Delete', icon: 'trash', tone: 'danger', onSelect: () => app.confirmDeleteTask(t) },
  ].filter(Boolean);
}

/** The menu for empty space: get around, create, search. */
function pageMenu(app, ctx) {
  const route = app.state.route || {};
  const b = route.name === 'board' ? app.S.boards[route.boardId] : null;
  const k = mod();
  return [
    { label: 'Add a task', icon: 'plus', shortcut: 'Q', onSelect: () => app.openQuickAdd(b ? { boardId: b.id } : {}) },
    { label: 'Search', icon: 'search', shortcut: k + 'K', onSelect: () => ctx.open({ kind: 'palette' }) },
    { label: 'Keni AI', icon: 'keni-ai', shortcut: k + 'J', onSelect: () => ctx.open({ kind: 'assistant' }) },
    b ? {
      label: 'View as', icon: 'layout-grid', submenu: ['board', 'list', 'table', 'calendar', 'timeline'].map((v) => ({
        label: v[0].toUpperCase() + v.slice(1), icon: v === 'board' ? 'columns-3' : v === 'list' ? 'list' : v === 'table' ? 'table-2' : 'calendar', onSelect: () => app.go('/b/' + b.id + (v === 'board' ? '' : '?view=' + v)),
      })),
    } : null,
    {
      label: 'Go to', icon: 'arrow-right', submenu: [
        { label: 'Home', icon: 'house', shortcut: 'G H', onSelect: () => app.go('/home') },
        { label: 'My tasks', icon: 'circle-check', shortcut: 'G M', onSelect: () => app.go('/my') },
        { label: 'Notifications', icon: 'bell', shortcut: 'G I', onSelect: () => app.go('/inbox') },
        { label: 'All boards', icon: 'columns-3', shortcut: 'G B', onSelect: () => app.go('/boards') },
        { label: 'Reports', icon: 'chart-column', onSelect: () => app.go('/reports') },
        { label: 'Settings', icon: 'settings', shortcut: 'G S', onSelect: () => app.go('/settings') },
      ],
    },
    { label: 'Keyboard shortcuts', icon: 'info', shortcut: '?', onSelect: () => ctx.open({ kind: 'help' }) },
    app._undo && app._undo.length ? { label: 'Undo the last change', icon: 'arrow-left', shortcut: k + 'Z', onSelect: () => app.undoLast() } : null,
  ].filter(Boolean);
}

function selectionMenu(app, ctx, text) {
  const short = text.length > 28 ? text.slice(0, 27).trimEnd() + '…' : text;
  return [
    { label: 'Search for “' + short + '”', icon: 'search', onSelect: () => ctx.open({ kind: 'palette', q: text.slice(0, 200) }) },
    { label: 'Create a task from this', icon: 'plus', onSelect: () => app.openQuickAdd({ text: text.slice(0, 500) }) },
    { label: 'Ask Keni AI about this', icon: 'keni-ai', onSelect: () => ctx.open({ kind: 'assistant', q: 'About this: “' + text.slice(0, 400) + '”\n\n' }) },
  ];
}

/** Finds what was right-clicked: a task card or row, or anything marked data-ctx="kind:id". */
function find(target) {
  const el = target.closest('[data-ctx], [data-task-id], tr[data-row-id]');
  if (!el) return null;
  if (el.hasAttribute('data-ctx')) {
    const raw = el.getAttribute('data-ctx') || '';
    const i = raw.indexOf(':');
    return { kind: i < 0 ? raw : raw.slice(0, i), id: i < 0 ? '' : raw.slice(i + 1), el };
  }
  return { kind: 'task', id: el.getAttribute('data-task-id') || el.getAttribute('data-row-id'), el };
}

export function AppContextMenus({ app, open, selected, toggleSelect, clearSelection }) {
  const ctx = { open, selected, toggleSelect, clearSelection };
  return (
    <DS.ContextMenuHost
      find={find}
      skip={() => !!(app.state.drag && app.state.drag.active)}
      resolve={(kind, id, el) => (kind === 'task' ? taskMenu(app, id, ctx) : MENUS[kind] ? MENUS[kind](app, id, ctx, el) : null)}
      page={() => pageMenu(app, ctx)}
      selection={(text) => selectionMenu(app, ctx, text)}
      go={(path) => app.go(path)}
      notify={(title) => app.pushToast({ title })}
    />
  );
}
