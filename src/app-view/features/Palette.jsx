/*
 * Search and commands (⌘K, and the top bar's search field): actions, boards, people, tasks, and a
 * last "Ask Keni AI about …" row in one list. Before typing: recent searches and recently opened
 * items. Typing filters actions (title anywhere, hidden keywords from the start of a word) and
 * results together; server full-text search adds tasks matched by description or comment.
 * Arrow keys move, Enter runs the highlighted (top) row, Esc closes.
 */
import { useEffect, useId, useMemo, useRef, useState } from 'react';
import { useQuery } from 'convex/react';
import { api } from '../../../convex/_generated/api';
import { DS } from '@/ds';
import { keyLabel } from './keys';
import { useSmartSearch } from './smartSearch';
import { keyOrParent } from './subtasks';
import { RECENT_MAX, atWordStart, pushRecent } from './searchMatch';

function useDebounced(value, ms) {
  const [v, setV] = useState(value);
  useEffect(() => { const t = setTimeout(() => setV(value), ms); return () => clearTimeout(t); }, [value, ms]);
  return v;
}

const norm = (s) => String(s || '').toLowerCase();

// The last few things searched for, in this browser.
const RECENT_KEY = 'tk.recentSearches';
function loadRecent() {
  try { const v = JSON.parse(localStorage.getItem(RECENT_KEY) || '[]'); return Array.isArray(v) ? v.filter((x) => typeof x === 'string').slice(0, RECENT_MAX) : []; } catch { return []; }
}
function saveRecent(list) {
  try { if (list.length) localStorage.setItem(RECENT_KEY, JSON.stringify(list)); else localStorage.removeItem(RECENT_KEY); } catch { /* no storage */ }
}

export function Palette({ app, actions, onClose, onAsk, initialQuery = '' }) {
  const [q, setQ] = useState(initialQuery);
  const [recentQs, setRecentQs] = useState(loadRecent);
  const [active, setActive] = useState(0);
  const listId = useId();
  const inputRef = useRef(null);
  const S = app.S;
  const me = S.session.userId;
  const wsId = S.currentWorkspaceId;
  const dq = useDebounced(q.trim(), 200);
  const server = useQuery(api.platform.search, dq.length >= 2 && wsId ? { wsId, q: dq } : 'skip');
  const smart = useSmartSearch(wsId, dq);

  useEffect(() => { inputRef.current?.focus(); }, []);

  const items = useMemo(() => {
    const text = norm(q.trim());
    const out = [];
    const match = (label) => !text || norm(label).includes(text);
    for (const a of actions) if (match(a.label) || (a.keywords && atWordStart(norm(a.keywords), text))) out.push({ group: 'Actions', ...a });
    const boards = app.T.visibleBoards(S, me).filter((b) => !b.archived);
    for (const b of boards) if (text && match(b.name)) out.push({ group: 'Boards', id: 'b:' + b.id, label: b.name, icon: b.icon || 'columns-3', board: b, hint: 'Board', run: () => app.go('/b/' + b.id) });
    // People open their person page, which only owners and admins have (features/team).
    const role = app.T.roleOf(S, me);
    if (text && (role === 'owner' || role === 'admin')) {
      const ws = S.workspaces[S.currentWorkspaceId] || { memberIds: [] };
      const people = (ws.memberIds || []).map((id) => S.users[id]).filter((u) => u && (norm(u.name).includes(text) || norm(u.email).includes(text))).slice(0, 6);
      for (const u of people) out.push({ group: 'People', id: 'p:' + u.id, label: u.name, person: u, hint: u.title || u.email || '', run: () => app.go('/team/' + u.id) });
    }
    if (text) {
      const local = app.T.visibleTasks(S, me).filter((t) => S.boards[t.boardId] && (norm(t.title).includes(text) || norm(t.key) === text)).slice(0, 8);
      const seen = new Set();
      for (const t of local) { seen.add(t.id); out.push({ group: 'Tasks', id: 't:' + t.id, label: t.title, icon: t.done ? 'circle-check' : 'circle', hint: keyOrParent(S, t) + ' · ' + S.boards[t.boardId].name, run: () => app.openTask(t) }); }
      for (const h of server || []) {
        if (seen.has(h.id) || !S.tasks[h.id]) continue;
        seen.add(h.id);
        out.push({ group: 'Tasks', id: 't:' + h.id, label: h.title, icon: 'message-square', hint: keyOrParent(S, S.tasks[h.id]) + (h.match === 'comment' ? ' · comment: ' : ' · ') + (h.snippet || h.board), run: () => app.openTask(S.tasks[h.id]) });
      }
      // Keni AI search: matches by meaning, under the keyword results (only while Keni AI is on).
      for (const h of smart.hits) {
        if (seen.has(h.id) || !S.tasks[h.id]) continue;
        seen.add(h.id);
        out.push({ group: 'Keni AI search', id: 's:' + h.id, label: h.title, icon: 'keni-ai', hint: keyOrParent(S, S.tasks[h.id]) + ' · ' + (h.commentId ? 'comment: ' + h.snippet : h.board), run: () => app.openTask(S.tasks[h.id]) });
      }
      if (onAsk) out.push({ group: 'Keni AI', id: 'ask', label: 'Ask Keni AI about “' + q.trim() + '”', icon: 'keni-ai', run: () => onAsk(q.trim()) });
    } else {
      for (const r of recentQs) out.push({ group: 'Recent searches', id: 'rq:' + r, label: r, icon: 'search', keep: true, run: () => { setQ(r); setActive(0); } });
      if (recentQs.length) out.push({ group: 'Recent searches', id: 'rq-clear', label: 'Clear', icon: 'x', keep: true, run: () => { saveRecent([]); setRecentQs([]); setActive(0); } });
      const recent = (S.prefs.recent || []).map((r) => (r.kind === 'task' ? S.tasks[r.id] && { kind: r.kind, t: S.tasks[r.id] } : S.boards[r.id] && { kind: r.kind, b: S.boards[r.id] })).filter(Boolean).slice(0, 6);
      for (const r of recent) {
        if (r.t) out.push({ group: 'Recent', id: 'rt:' + r.t.id, label: r.t.title, icon: 'clock', hint: keyOrParent(S, r.t), run: () => app.openTask(r.t) });
        else out.push({ group: 'Recent', id: 'rb:' + r.b.id, label: r.b.name, icon: 'clock', hint: 'Board', run: () => app.go('/b/' + r.b.id) });
      }
    }
    // Before typing, what you searched and opened lately comes first, then the actions.
    if (!text) { const lately = (it) => it.group === 'Recent searches' || it.group === 'Recent'; return out.filter(lately).concat(out.filter((it) => !lately(it))).slice(0, 60); }
    // The Ask row stays last, whatever the cap leaves out.
    const ask = out.length && out[out.length - 1].id === 'ask' ? out.pop() : null;
    return ask ? out.slice(0, 59).concat([ask]) : out.slice(0, 60);
  }, [q, actions, server, smart.hits, S, me, app, onAsk, recentQs]);

  const safeActive = Math.min(active, Math.max(0, items.length - 1));
  const run = (it) => {
    if (!it || it.disabled) return;
    if (it.keep) { it.run(); return; }
    const query = q.trim();
    if (query) { const next = pushRecent(recentQs, query); saveRecent(next); setRecentQs(next); }
    onClose();
    setTimeout(() => it.run(), 0);
  };

  const onKeyDown = (e) => {
    if (e.key === 'ArrowDown') { e.preventDefault(); setActive((safeActive + 1) % Math.max(1, items.length)); }
    else if (e.key === 'ArrowUp') { e.preventDefault(); setActive((safeActive - 1 + items.length) % Math.max(1, items.length)); }
    else if (e.key === 'Enter') { e.preventDefault(); run(items[safeActive]); }
    else if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); onClose(); }
  };

  useEffect(() => {
    const el = document.getElementById(listId + '-' + safeActive);
    if (el) el.scrollIntoView({ block: 'nearest' });
  }, [safeActive, listId]);

  let lastGroup = null;
  return (
    <div role="presentation" className="tk-fold-left" onMouseDown={(e) => { if (e.target === e.currentTarget) onClose(); }} style={{ position: 'fixed', inset: 0, zIndex: 90, display: 'flex', justifyContent: 'center', alignItems: 'flex-start', padding: 'min(14vh, 120px) 16px 16px', background: 'var(--surface-scrim)' }}>
      <div role="dialog" aria-modal="true" aria-label="Command palette" className="tk-anim-pop" style={{ width: '100%', maxWidth: 580, background: 'var(--surface-default)', border: '1px solid var(--border-subtle)', borderRadius: 'var(--radius-3xl)', boxShadow: 'var(--shadow-dialog)', overflow: 'hidden' }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '0 16px', height: 'var(--control-height-2xl, 52px)', borderBottom: '1px solid var(--border-subtle)' }}>
          <DS.Icon name="search" size={17} color="var(--text-tertiary)" />
          <input
            ref={inputRef}
            value={q}
            onChange={(e) => { setQ(e.target.value); setActive(0); }}
            onKeyDown={onKeyDown}
            placeholder="Search or type a command"
            aria-label="Search boards, people, tasks and commands"
            role="combobox"
            aria-expanded="true"
            aria-controls={listId}
            aria-activedescendant={items.length ? listId + '-' + safeActive : undefined}
            style={{ flex: 1, minWidth: 0, border: 'none', outline: 'none', background: 'transparent', font: 'var(--type-body)', color: 'var(--text-primary)' }}
          />
          <span className="tk-kbd">Esc</span>
        </div>
        <div id={listId} role="listbox" aria-label="Results" data-cut-lines="" style={{ maxHeight: 'min(56vh, 420px)', overflowY: 'auto', padding: 8 }}>
          {!items.length ? (
            <div style={{ padding: '28px 16px', textAlign: 'center', font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' }}>Nothing matches “{q}”.</div>
          ) : items.map((it, i) => {
            const head = it.group !== lastGroup ? it.group : null;
            lastGroup = it.group;
            return (
              <div key={it.id || it.label}>
                {head ? <div style={{ padding: '8px 8px 4px', font: 'var(--type-eyebrow)', letterSpacing: 'var(--tracking-caps)', textTransform: 'uppercase', color: 'var(--text-tertiary)' }}>{head}</div> : null}
                <div
                  id={listId + '-' + i}
                  role="option"
                  aria-selected={i === safeActive}
                  aria-disabled={it.disabled || undefined}
                  className="tk-palette-item"
                  onMouseMove={() => { if (i !== safeActive) setActive(i); }}
                  onClick={() => run(it)}
                  style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '8px 8px', borderRadius: 'var(--radius-md)', cursor: it.disabled ? 'default' : 'pointer', opacity: it.disabled ? 0.5 : 1, color: 'var(--text-primary)', font: 'var(--type-body-sm)' }}
                >
                  {it.board ? <DS.BoardIcon board={it.board} size="sm" /> : it.person ? <DS.Avatar name={it.person.name} src={it.person.avatar || null} color={it.person.color} size="xs" /> : <DS.Icon name={it.icon || 'arrow-right'} size={16} color={i === safeActive ? 'var(--accent-ink, var(--text-primary))' : 'var(--text-tertiary)'} />}
                  <span style={{ flex: 1, minWidth: 0, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{it.label}</span>
                  {it.hint ? <span style={{ flex: '0 1 auto', minWidth: 0, maxWidth: '45%', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis', font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{it.hint}</span> : null}
                  {it.keys ? <span className="tk-kbd">{keyLabel(it.keys[0])}</span> : null}
                </div>
              </div>
            );
          })}
        </div>
        <div style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '8px 16px', borderTop: '1px solid var(--border-subtle)', background: 'var(--surface-subtle)', font: 'var(--type-meta)', color: 'var(--text-tertiary)', flexWrap: 'wrap' }}>
          <span><span className="tk-kbd">↑</span> <span className="tk-kbd">↓</span> to move</span>
          <span><span className="tk-kbd">↩</span> to run</span>
          {smart.loading ? <span role="status" data-keni-think="" style={{ display: 'inline-flex', alignItems: 'center', gap: 4 }}><DS.Icon name="keni-ai" size={13} /> Keni AI is searching by meaning…</span> : null}
          <span style={{ marginLeft: 'auto' }}><span className="tk-kbd">?</span> all shortcuts</span>
        </div>
      </div>
    </div>
  );
}
