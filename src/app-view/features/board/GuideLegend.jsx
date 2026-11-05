/* The board guide's legend (src/shared/guide.ts guideLegend): lists in order with their limits, and
   labels with their colours. Rendered from the board, never stored. Used in the app and on share pages. */
import { DS } from '@/ds';

/** Columns in order with their limits, and labels with their colours (rendered, never stored). */
export function GuideLegend({ legend }) {
  if (!legend.columns.length && !legend.labels.length) return null;
  const h = { font: 'var(--type-label)', color: 'var(--text-secondary)', margin: '0 0 8px' };
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 20, paddingTop: 20, borderTop: '1px solid var(--border-subtle)' }}>
      {legend.columns.length ? (
        <section>
          <h3 style={h}>Lists, in order</h3>
          <ol style={{ margin: 0, padding: 0, listStyle: 'none', display: 'flex', flexDirection: 'column', gap: 8 }}>
            {legend.columns.map((c, i) => (
              <li key={c.id} style={{ display: 'flex', alignItems: 'baseline', gap: 8, font: 'var(--type-body-sm)', color: 'var(--text-primary)' }}>
                <span style={{ minWidth: 20, font: 'var(--type-label-sm)', color: 'var(--text-tertiary)', fontVariantNumeric: 'tabular-nums' }}>{i + 1}</span>
                <span style={{ fontWeight: 'var(--weight-medium)' }}>{c.name}</span>
                {c.notes.length ? <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{c.notes.join(' · ')}</span> : null}
              </li>
            ))}
          </ol>
        </section>
      ) : null}
      {legend.labels.length ? (
        <section>
          <h3 style={h}>Labels</h3>
          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
            {legend.labels.map((l) => <DS.Tag key={l.id} tone={l.tone} size="sm">{l.name}</DS.Tag>)}
          </div>
        </section>
      ) : null}
    </div>
  );
}
