/*
 * Overlays and keyboard layer above every screen:
 *   - shortcuts (keys.js), with a "?" sheet;
 *   - the ⌘K command palette;
 *   - keyboard focus and multi-select on cards, list rows, and table rows (J/K, X, ⇧/⌘-click);
 *   - the bulk action bar and the small pickers (due date, labels, move, people, priority);
 *   - quick add.
 * The controller opens overlays through `app._fx.open(kind, opts)`.
 */
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { DS } from '@/ds';
import './features.css';
import { SHORTCUTS, createMatcher, isTypingTarget, keyLabel } from './keys';
import * as ops from './ops';
import { Palette } from './Palette';
import { Picker } from './Pickers';
import { QuickAdd } from './QuickAdd';
import { AppEffects } from './AppEffects';
import { NativeBridge } from './NativeBridge';
import { FileDrop } from './FileDrop';
import { lazyScreen } from './lazyScreen';
import { FormDialog, InboxDialog } from './board/FormAndInbox';
import { ShareDialog } from './board/ShareDialog';
import { PrintBoard } from './board/PrintBoard';
import { keniDock } from './assistant/dock';
import { AppContextMenus } from './ContextMenus';

const AutomationsDialog = lazyScreen(() => import('./board/Automations'), 'AutomationsDialog');

function ShortcutSheet({ onClose }) {
  const groups = [];
  for (const s of SHORTCUTS) {
    let g = groups.find((x) => x.title === s.group);
    if (!g) groups.push((g = { title: s.group, items: [] }));
    g.items.push(s);
  }
  return (
    <DS.Dialog open title="Keyboard shortcuts" description="Not active while you type." width={720} onClose={onClose}>
      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(260px, 1fr))', gap: '20px 28px' }}>
        {groups.map((g) => (
          <div key={g.title}>
            <div style={{ font: 'var(--type-eyebrow)', letterSpacing: 'var(--tracking-caps)', textTransform: 'uppercase', color: 'var(--text-tertiary)', marginBottom: 8 }}>{g.title}</div>
            {g.items.map((s) => (
              <div key={s.id} style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '8px 0', borderTop: '1px solid var(--border-subtle)' }}>
                <span style={{ flex: 1, font: 'var(--type-body-sm)', color: 'var(--text-primary)' }}>{s.label}</span>
                <span style={{ display: 'inline-flex', gap: 4, flexWrap: 'wrap', justifyContent: 'flex-end' }}>
                  {s.keys.map((k) => <span key={k} className="tk-kbd">{keyLabel(k)}</span>)}
                </span>
              </div>
            ))}
          </div>
        ))}
      </div>
      <p style={{ margin: '20px 0 0', font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>Tip: hold ⇧ or {keyLabel('mod')} and click cards or rows to select several, then use the bar at the bottom.</p>
    </DS.Dialog>
  );
}

function BulkBar({ app, ids, onPick, onClear }) {
  const n = ids.length;
  const btn = (label, icon, onClick, tone) => (
    <button type="button" onClick={onClick} style={{ display: 'inline-flex', alignItems: 'center', gap: 8, height: 32, padding: '0 12px', border: 'none', borderRadius: 'var(--radius-xl)', background: 'transparent', color: tone === 'danger' ? 'var(--text-inverse-danger, var(--text-inverse))' : 'var(--text-inverse)', font: 'var(--type-label)', cursor: 'pointer' }} className="tk-bulk-btn">
      <DS.Icon name={icon} size={15} />{label}
    </button>
  );
  return (
    <div className="tk-bulkbar tk-anim-pop" role="toolbar" aria-label={n + ' tasks selected'}>
      <span aria-live="polite" style={{ padding: '0 8px 0 4px', font: 'var(--weight-medium) var(--text-sm)/1 var(--font-core)', whiteSpace: 'nowrap' }}>{n} selected</span>
      {btn('Move', 'arrow-right', () => onPick('move'))}
      {app.canPlace() ? btn('Also show on…', 'copy-plus', () => onPick('place')) : null}
      {btn('Assign', 'users', () => onPick('assign'))}
      {btn('Labels', 'tag', () => onPick('labels'))}
      {btn('Priority', 'flag', () => onPick('priority'))}
      {btn('Due', 'calendar', () => onPick('due'))}
      {btn('Done', 'circle-check', () => ops.setDone(app, ids))}
      {btn('Archive', 'folder', () => { ops.archive(app, ids); onClear(); })}
      {btn('Delete', 'trash', () => { ops.trash(app, ids); onClear(); }, 'danger')}
      <span aria-hidden="true" style={{ width: 1, height: 20, background: 'currentColor', opacity: 0.25, margin: '0 4px' }} />
      {btn('Clear', 'x', onClear)}
    </div>
  );
}

export function GlobalLayer({ app }) {
  const [overlay, setOverlayRaw] = useState(null); // { kind, ids?, opts? }
  // Keni AI isn't an overlay: it docks beside the page (assistant/dock.js, generated/ShowApp.jsx).
  const setOverlay = useCallback((o) => { if (o && o.kind === 'assistant') keniDock.show(o.q || ''); else setOverlayRaw(o); }, []);
  const [selected, setSelected] = useState([]);
  const [focusId, setFocusId] = useState(null);
  const anchor = useRef(null);
  const matcher = useMemo(() => createMatcher(), []);
  const S = app.S;
  const route = app.state.route || {};
  const scope = route.name + ':' + (route.boardId || '');

  // A new board or screen starts with a clean selection (switching views on one board keeps it).
  const [lastScope, setLastScope] = useState(scope);
  if (scope !== lastScope) { setLastScope(scope); setSelected([]); setFocusId(null); }

  const live = selected.filter((id) => S.tasks[id]);
  const close = useCallback(() => setOverlay(null), [setOverlay]);

  const targets = useCallback(() => {
    if (live.length) return live;
    const open = ops.openTaskId(app);
    if (open) return [open];
    return focusId && S.tasks[focusId] ? [focusId] : [];
  }, [live, app, focusId, S]);

  const moveFocus = useCallback((dir) => {
    const order = ops.idsInView(app);
    if (!order.length) return;
    let i = order.indexOf(focusId);
    if (dir === 'next') i = i < 0 ? 0 : Math.min(order.length - 1, i + 1);
    else if (dir === 'prev') i = i < 0 ? 0 : Math.max(0, i - 1);
    else {
      // Left/right: jump to the nearest card in the neighbouring board column.
      const cur = focusId && document.querySelector(`[data-task-id="${focusId}"]`);
      const col = cur && cur.closest('[data-drop-list]');
      if (!col) return;
      const cols = Array.from(document.querySelectorAll('[data-drop-list]'));
      const ci = cols.indexOf(col) + (dir === 'right' ? 1 : -1);
      const target = cols[ci] && cols[ci].querySelector('[data-task-id]');
      if (target) i = order.indexOf(target.getAttribute('data-task-id'));
    }
    if (i >= 0) setFocusId(order[i]);
  }, [app, focusId]);

  const toggleSelect = useCallback((id, range) => {
    setSelected((cur) => {
      if (range && anchor.current) {
        const order = ops.idsInView(app);
        const a = order.indexOf(anchor.current);
        const b = order.indexOf(id);
        if (a >= 0 && b >= 0) {
          const span = order.slice(Math.min(a, b), Math.max(a, b) + 1);
          return Array.from(new Set(cur.concat(span)));
        }
      }
      anchor.current = id;
      return cur.includes(id) ? cur.filter((x) => x !== id) : cur.concat([id]);
    });
  }, [app]);

  const run = useCallback((id) => {
    const T = targets();
    const r = app.state.route || {};
    switch (id) {
      case 'palette': setOverlay({ kind: 'palette' }); return true;
      case 'assistant': keniDock.toggle(); return true;
      case 'search': app.go('/search'); setTimeout(() => document.querySelector('main input[type="search"], main input')?.focus(), 50); return true;
      case 'help': setOverlay({ kind: 'help' }); return true;
      case 'undo': app.undoLast(); return true;
      case 'quickAdd': app.openQuickAdd(); return true;
      case 'goHome': app.go('/home'); return true;
      case 'goMy': app.go('/my'); return true;
      case 'goBoards': app.go('/boards'); return true;
      case 'goInbox': app.go('/inbox'); return true;
      case 'goSettings': app.go('/settings'); return true;
      case 'next': case 'prev': case 'left': case 'right': moveFocus(id); return true;
      case 'open': if (focusId && S.tasks[focusId]) { app.openTask(S.tasks[focusId]); return true; } return false;
      case 'newTask': {
        if (r.name !== 'board') { app.openQuickAdd(); return true; }
        const t = focusId && S.tasks[focusId];
        const b = S.boards[r.boardId];
        const listId = (t && t.boardId === r.boardId && t.listId) || (b && b.listOrder[0]);
        if (!listId) return false;
        if ((r.view || 'board') === 'board') app.setUI({ composerList: listId, composerText: '' });
        else app.openQuickAdd({ boardId: r.boardId, listId });
        return true;
      }
      case 'edit': {
        const tid = T[0];
        if (!tid) return false;
        const t = S.tasks[tid];
        if (ops.openTaskId(app) !== tid) app.openTask(t);
        setTimeout(() => app.setUI({ editingTitle: true, titleDraft: t.title }), 30);
        return true;
      }
      case 'assignMe': if (!T.length) return false; ops.assignToMe(app, T); return true;
      case 'due': if (!T.length) return false; setOverlay({ kind: 'due', ids: T }); return true;
      case 'labels': if (!T.length) return false; setOverlay({ kind: 'labels', ids: T }); return true;
      case 'move': if (!T.length) return false; setOverlay({ kind: 'move', ids: T }); return true;
      case 'done': if (!T.length) return false; ops.setDone(app, T); return true;
      case 'select': if (!focusId) return false; toggleSelect(focusId, false); return true;
      case 'selectRange': if (!focusId) return false; toggleSelect(focusId, true); return true;
      case 'selectAll': { const all = ops.idsInView(app); if (!all.length) return false; setSelected(all); return true; }
      default: return false;
    }
  }, [app, targets, moveFocus, focusId, S, toggleSelect, setOverlay]);

  // Keyboard: shortcuts never fire while typing or while a dialog of the design is open.
  useEffect(() => {
    const onKey = (e) => {
      if (e.defaultPrevented || e.isComposing) return;
      // Keys inside an open menu (right-click or …) belong to the menu.
      if (e.target && e.target.closest && e.target.closest('[role="menu"]')) return;
      if (e.key === 'Escape') {
        // A portalled picker owns the first Escape, before its parent dialog.
        if (document.querySelector('[data-tk-floating]')) return;
        // Escape inside the Keni AI panel closes the panel (it handles that itself).
        if (!overlay && e.target && e.target.closest && e.target.closest('[data-keni-panel]')) return;
        if (overlay) { e.preventDefault(); e.stopImmediatePropagation(); setOverlay(null); return; }
        if (selected.length && !isTypingTarget(e.target)) { e.preventDefault(); e.stopImmediatePropagation(); setSelected([]); return; }
        return; // the controller handles the rest of the Escape layers
      }
      if (overlay) return;
      // Enter and the arrows belong to the control the keyboard is on (a button, a tab, a dropdown);
      // they act on the focused task everywhere else.
      if ((e.key === 'Enter' || e.key.startsWith('Arrow')) && !e.metaKey && !e.ctrlKey && e.target && e.target.matches && e.target.matches(':is(button, a, input, [role="button"], [role="tab"], [role="combobox"], [role="option"], [role="gridcell"], [role="article"], article):focus-visible')) return;
      const typing = isTypingTarget(e.target);
      const id = matcher.feed(e);
      if (!id || id === 'pending') return;
      if (typing && id !== 'palette' && id !== 'assistant') return;
      // Inside the Keni AI panel only ⌘J and ⌘K act; its own keys (the resize handle's arrows) stay its own.
      if (e.target && e.target.closest && e.target.closest('.tk-keni-dock') && id !== 'palette' && id !== 'assistant') return;
      if (app.state.dialog && id !== 'palette' && id !== 'assistant') return;
      if (id === 'undo' && typing) return;
      if (run(id)) { e.preventDefault(); e.stopImmediatePropagation(); }
    };
    window.addEventListener('keydown', onKey, true);
    return () => window.removeEventListener('keydown', onKey, true);
  }, [overlay, selected, matcher, run, app, setOverlay]);

  // ⇧-click / ⌘-click on a card or row selects instead of opening it.
  useEffect(() => {
    const onClick = (e) => {
      if (!(e.shiftKey || e.metaKey || e.ctrlKey) || e.button !== 0) return;
      const el = e.target.closest && e.target.closest('[data-task-id], tr[data-row-id]');
      if (!el) return;
      const id = el.getAttribute('data-task-id') || el.getAttribute('data-row-id');
      if (!id || !app.S.tasks[id]) return;
      if (e.target.closest('button[aria-haspopup], [role="menu"]')) return;
      e.preventDefault();
      e.stopPropagation();
      toggleSelect(id, e.shiftKey);
      setFocusId(id);
    };
    document.addEventListener('click', onClick, true);
    return () => document.removeEventListener('click', onClick, true);
  }, [app, toggleSelect]);

  // Paint focus and selection on the rendered cards/rows after every render.
  useEffect(() => {
    document.querySelectorAll('[data-task-id], tr[data-row-id]').forEach((el) => {
      const id = el.getAttribute('data-task-id') || el.getAttribute('data-row-id');
      const sel = live.includes(id);
      const foc = id === focusId;
      if ((el.getAttribute('data-tk-selected') === 'true') !== sel) el.setAttribute('data-tk-selected', sel ? 'true' : 'false');
      if ((el.getAttribute('data-tk-focus') === 'true') !== foc) {
        el.setAttribute('data-tk-focus', foc ? 'true' : 'false');
        if (foc) {
          el.scrollIntoView({ block: 'nearest', inline: 'nearest' });
          const t = app.S.tasks[id];
          const live2 = document.getElementById('tk-focus-live');
          if (live2 && t) live2.textContent = t.key + ' ' + t.title + (sel ? ', selected' : '');
        }
      }
    });
  });

  // Let the controller open overlays (Add a task button, task menus).
  useEffect(() => {
    app.registerFx({
      open: (kind, opts) => setOverlay({ kind, ...(opts || {}) }),
      selected: () => live,
      clearSelection: () => setSelected([]),
    });
    return () => app.registerFx(null);
  });

  const paletteActions = useMemo(() => {
    const open = ops.openTaskId(app);
    const t = open && S.tasks[open];
    const T = live.length ? live : t ? [t.id] : focusId && S.tasks[focusId] ? [focusId] : [];
    const list = [
      { id: 'a:new', label: 'Create task…', icon: 'plus', keys: ['q'], run: () => app.openQuickAdd() },
      { id: 'a:my', label: 'Open My tasks', icon: 'circle-check', keys: ['g m'], run: () => app.go('/my') },
      { id: 'a:home', label: 'Go to Home', icon: 'house', keys: ['g h'], run: () => app.go('/home') },
      { id: 'a:inbox', label: 'Open notifications', icon: 'bell', keys: ['g i'], run: () => app.go('/inbox') },
      { id: 'a:boards', label: 'Go to board…', icon: 'columns-3', keywords: 'boards', keys: ['g b'], run: () => app.go('/boards') },
      { id: 'a:settings', label: 'Open settings', icon: 'settings', keys: ['g s'], run: () => app.go('/settings') },
      { id: 'a:ask', label: 'Keni AI', icon: 'keni-ai', keywords: 'keni ai assistant ask', keys: ['mod+j'], run: () => setOverlay({ kind: 'assistant' }) },
      { id: 'a:reports', label: 'Open Reports', icon: 'chart-column', keywords: 'cycle time throughput overdue', run: () => app.go('/reports') },
      { id: 'a:help', label: 'Keyboard shortcuts', icon: 'keyboard', keys: ['?'], run: () => setOverlay({ kind: 'help' }) },
    ];
    if (T.length) {
      const what = T.length > 1 ? ' (' + T.length + ' tasks)' : t ? ' — ' + t.title : '';
      list.unshift(
        { id: 'a:done', label: 'Mark done / reopen' + what, icon: 'circle-check', keys: ['mod+enter'], run: () => ops.setDone(app, T) },
        { id: 'a:me', label: 'Assign to me' + what, icon: 'user', keys: ['a'], run: () => ops.assignToMe(app, T) },
        { id: 'a:due', label: 'Set due date' + what, icon: 'calendar', keys: ['d'], run: () => setOverlay({ kind: 'due', ids: T }) },
        { id: 'a:move', label: 'Move or copy to…' + what, icon: 'arrow-right', keys: ['m'], run: () => setOverlay({ kind: 'move', ids: T }) },
        ...(app.canPlace() ? [{ id: 'a:place', label: 'Also show on another board…' + what, icon: 'copy-plus', keywords: 'place mirror link board', run: () => setOverlay({ kind: 'place', ids: T }) }] : []),
        { id: 'a:labels', label: 'Labels' + what, icon: 'tag', keys: ['l'], run: () => setOverlay({ kind: 'labels', ids: T }) },
        { id: 'a:prio', label: 'Set priority' + what, icon: 'flag', run: () => setOverlay({ kind: 'priority', ids: T }) },
      );
      if (T.length === 1) list.splice(6, 0, { id: 'a:ai', label: 'Copy as brief' + what, icon: 'copy', run: () => ops.copyForAI(app, T[0]) }, { id: 'a:link', label: 'Copy link' + what, icon: 'link', run: () => app.copyLink(S.tasks[T[0]]) });
    }
    const ws = Object.values(S.workspaces).filter((w) => !w.invitedOnly && w.id !== S.currentWorkspaceId);
    for (const w of ws) list.push({ id: 'a:ws:' + w.id, label: 'Switch to ' + w.name, icon: 'arrow-right', keywords: 'workspace switch', run: () => app.switchWorkspace(w.id) });
    if (app.state.route && app.state.route.name === 'board') {
      const b = S.boards[app.state.route.boardId];
      if (b) for (const v of ['board', 'list', 'table', 'calendar', 'timeline']) list.push({ id: 'a:view:' + v, label: 'View as ' + v[0].toUpperCase() + v.slice(1), icon: 'layout-grid', keywords: 'view', run: () => app.go('/b/' + b.id + (v === 'board' ? '' : '?view=' + v)) });
    }
    list.push({ id: 'a:undo', label: 'Undo the last change', icon: 'arrow-left', keys: ['mod+z'], disabled: !(app._undo && app._undo.length), run: () => app.undoLast() });
    return list;
  }, [app, S, live, focusId, setOverlay]);

  return (
    <>
      <div id="tk-focus-live" className="tk-sr-only" aria-live="polite" />
      <AppEffects app={app} />
      <AppContextMenus app={app} open={(o) => setOverlay(o)} selected={live} toggleSelect={(id) => toggleSelect(id, false)} clearSelection={() => setSelected([])} />
      {/* The demo's sample workspace never links the app or feeds its widgets. */}
      {app.props.demo ? null : <NativeBridge app={app} />}
      <FileDrop app={app} />
      {live.length ? <BulkBar app={app} ids={live} onPick={(kind) => setOverlay({ kind, ids: live })} onClear={() => setSelected([])} /> : null}
      {overlay && overlay.kind === 'palette' ? <Palette app={app} actions={paletteActions} onClose={close} onAsk={(text) => setOverlay({ kind: 'assistant', q: text })} initialQuery={overlay.q || ''} /> : null}
      {overlay && overlay.kind === 'help' ? <ShortcutSheet onClose={close} /> : null}
      {overlay && ['due', 'labels', 'move', 'assign', 'priority', 'snooze', 'place'].includes(overlay.kind) ? <Picker app={app} kind={overlay.kind} ids={overlay.ids || []} onClose={close} /> : null}
      {overlay && overlay.kind === 'quickadd' ? <QuickAdd app={app} opts={overlay} onClose={close} /> : null}
      {overlay && overlay.kind === 'automations' ? <AutomationsDialog app={app} boardId={overlay.boardId} onClose={close} /> : null}
      {overlay && overlay.kind === 'form' ? <FormDialog app={app} boardId={overlay.boardId} onClose={close} /> : null}
      {overlay && overlay.kind === 'inbox' ? <InboxDialog app={app} boardId={overlay.boardId} onClose={close} /> : null}
      {overlay && overlay.kind === 'share' ? <ShareDialog app={app} boardId={overlay.boardId} onClose={close} /> : null}
      {overlay && overlay.kind === 'print' ? <PrintBoard app={app} boardId={overlay.boardId} mode={overlay.mode} onDone={close} /> : null}
    </>
  );
}
