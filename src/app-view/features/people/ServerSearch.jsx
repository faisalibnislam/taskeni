/* Search screen: matches in task descriptions and comments, from the server's full-text index,
   with the matching snippet. (Titles and keys are already listed above from the open workspace.) */
import { useEffect, useState } from 'react';
import { useQuery } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { DS } from '@/ds';

export function ServerSearch({ v }) {
  const app = v && v.ctrl;
  const q = ((v && v.searchQ) || '').trim();
  const [dq, setDq] = useState(q);
  useEffect(() => { const t = setTimeout(() => setDq(q), 250); return () => clearTimeout(t); }, [q]);
  const wsId = app && app.S.currentWorkspaceId;
  const hits = useQuery(api.platform.search, app && wsId && dq.length >= 2 ? { wsId, q: dq } : 'skip');
  if (!app || dq.length < 2) return null;
  const lc = dq.toLowerCase();
  const shownAbove = (t) => [t.title, t.description, t.key].some((x) => String(x || '').toLowerCase().includes(lc));
  const deep = (hits || []).filter((h) => app.S.tasks[h.id] && (h.match === 'comment' || !shownAbove(app.S.tasks[h.id])));
  if (hits === undefined) return <div style={{ marginTop: 22, display: 'flex', alignItems: 'center', gap: 8, font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}><DS.Spinner size={14} /> Searching descriptions and comments…</div>;
  if (!deep.length) return null;
  return (
    <section style={{ marginTop: 22 }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 10, marginBottom: 10 }}>
        <h2 style={{ font: 'var(--type-label)', color: 'var(--text-secondary)', margin: 0 }}>In descriptions and comments</h2>
        <span style={{ font: 'var(--type-label-sm)', color: 'var(--text-tertiary)' }}>{deep.length}</span>
      </div>
      <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
        {deep.map((h) => (
          <button key={h.id + (h.commentId || '')} type="button" onClick={() => app.openTask(app.S.tasks[h.id])} style={{ display: 'flex', alignItems: 'flex-start', gap: 12, padding: '13px 14px', borderRadius: 'var(--radius-2xl)', background: 'var(--surface-default)', border: '1px solid var(--border-subtle)', textAlign: 'left', cursor: 'pointer' }}>
            <DS.Icon name={h.match === 'comment' ? 'message-square' : 'file-text'} size={16} color="var(--text-tertiary)" />
            <span style={{ flex: 1, minWidth: 0 }}>
              <span style={{ display: 'block', font: 'var(--weight-medium) var(--text-sm)/1.35 var(--font-core)', color: 'var(--text-primary)' }}>{h.title}</span>
              <span style={{ display: 'block', font: 'var(--type-meta)', color: 'var(--text-tertiary)', marginTop: 3 }}>{h.key} · {h.board} · {h.match === 'comment' ? 'comment' : 'description'}</span>
              <span style={{ display: 'block', font: 'var(--type-body-sm)', color: 'var(--text-secondary)', marginTop: 6 }}>{h.snippet}</span>
            </span>
          </button>
        ))}
      </div>
    </section>
  );
}
