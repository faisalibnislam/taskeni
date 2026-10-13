import React from 'react';
import { Icon } from '../icon/Icon.jsx';
import { IconButton } from '../buttons/IconButton.jsx';
import { Button } from '../buttons/Button.jsx';

const WEEK = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
const MONTHS = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

function gridFor(year, month) {
  const first = new Date(year, month, 1);
  const startCol = (first.getDay() + 6) % 7;
  const days = new Date(year, month + 1, 0).getDate();
  const prev = new Date(year, month, 0).getDate();
  const cells = [];
  for (let i = startCol - 1; i >= 0; i--) cells.push({ d: prev - i, outside: true });
  for (let d = 1; d <= days; d++) cells.push({ d, outside: false });
  while (cells.length % 7) cells.push({ d: cells.length - days - startCol + 1, outside: true });
  return cells;
}

/** Month calendar panel for picking a due date. Shortcut row on top, clear action at the bottom. */
export function DatePicker({ year = 2026, month = 8, selected, today, shortcuts = true, onSelect, onClear, style = {} }) {
  const [view, setView] = React.useState({ y: year, m: month });
  const [pick, setPick] = React.useState(selected);
  const cells = gridFor(view.y, view.m);
  const step = (n) => setView((v) => {
    const d = new Date(v.y, v.m + n, 1);
    return { y: d.getFullYear(), m: d.getMonth() };
  });

  return (
    <div style={{
      width: 268, padding: 12, background: 'var(--surface-default)',
      border: '1px solid var(--border-subtle)', borderRadius: 'var(--radius-xl)',
      boxShadow: 'var(--shadow-popover)', ...style,
    }}>
      {shortcuts ? (
        <div style={{ display: 'flex', gap: 5, marginBottom: 10 }}>
          {['Today', 'Tomorrow', 'Next week'].map((s) => (
            <button key={s} type="button" onClick={() => onSelect && onSelect(s)} style={{
              flex: 1, height: 26, border: '1px solid var(--border-subtle)', borderRadius: 'var(--radius-md)',
              background: 'var(--surface-subtle)', color: 'var(--text-secondary)',
              font: 'var(--type-label-sm)', cursor: 'pointer', whiteSpace: 'nowrap',
              transition: 'var(--transition-control)',
            }}>{s}</button>
          ))}
        </div>
      ) : null}
      <div style={{ display: 'flex', alignItems: 'center', gap: 4, marginBottom: 8 }}>
        <IconButton icon="chevron-left" label="Previous month" size="sm" onClick={() => step(-1)} />
        <span style={{ flex: 1, textAlign: 'center', font: 'var(--weight-medium) var(--text-sm)/1 var(--font-core)' }}>
          {MONTHS[view.m]} {view.y}
        </span>
        <IconButton icon="chevron-right" label="Next month" size="sm" onClick={() => step(1)} />
      </div>
      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(7,1fr)', gap: 2 }}>
        {WEEK.map((w, i) => (
          <span key={i} style={{ textAlign: 'center', padding: '2px 0 4px', font: 'var(--type-label-sm)', color: 'var(--text-tertiary)' }}>{w}</span>
        ))}
        {cells.map((c, i) => {
          const isPick = !c.outside && pick === c.d;
          const isToday = !c.outside && today === c.d;
          return (
            <button
              key={i}
              type="button"
              disabled={c.outside}
              onClick={() => { setPick(c.d); if (onSelect) onSelect(c.d); }}
              style={{
                height: 30, border: 'none', borderRadius: 'var(--radius-md)', cursor: c.outside ? 'default' : 'pointer',
                background: isPick ? 'var(--surface-accent)' : 'transparent',
                color: isPick ? 'var(--text-inverse)' : c.outside ? 'var(--text-disabled)' : 'var(--text-primary)',
                font: (isToday && !isPick ? 'var(--weight-semibold)' : 'var(--weight-regular)') + ' var(--text-sm)/1 var(--font-core)',
                boxShadow: isToday && !isPick ? 'inset 0 0 0 1px var(--border-strong)' : 'none',
                transition: 'var(--transition-control)',
              }}
              onMouseEnter={(e) => { if (!c.outside && !isPick) e.currentTarget.style.background = 'var(--surface-hover)'; }}
              onMouseLeave={(e) => { if (!isPick) e.currentTarget.style.background = 'transparent'; }}
            >{c.d}</button>
          );
        })}
      </div>
      <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginTop: 10, paddingTop: 10, borderTop: '1px solid var(--border-subtle)' }}>
        <Icon name="clock" size={14} color="var(--text-tertiary)" />
        <span style={{ flex: 1, font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>No time set</span>
        <Button variant="subtle" size="sm" onClick={onClear}>Clear</Button>
      </div>
    </div>
  );
}
