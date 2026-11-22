import React from 'react';
import { Icon } from '../icon/Icon.jsx';

function slots(stepMinutes) {
  const out = [];
  for (let m = 0; m < 24 * 60; m += stepMinutes) {
    const h = Math.floor(m / 60);
    const mm = m % 60;
    const ampm = h < 12 ? 'AM' : 'PM';
    const h12 = h % 12 === 0 ? 12 : h % 12;
    out.push(h12 + ':' + String(mm).padStart(2, '0') + ' ' + ampm);
  }
  return out;
}

/** Scrolling time list. Pairs with DatePicker inside a Popover. 12-hour, US English. */
export function TimePicker({ value, step = 30, from = '8:00 AM', to = '8:00 PM', onSelect, style = {} }) {
  const all = slots(step);
  const start = Math.max(0, all.indexOf(from));
  const end = to ? all.indexOf(to) + 1 : all.length;
  const list = all.slice(start, end > start ? end : all.length);
  const ref = React.useRef(null);

  return (
    <div style={{
      width: 148, background: 'var(--surface-default)', border: '1px solid var(--border-subtle)',
      borderRadius: 'var(--radius-3xl)', boxShadow: 'var(--shadow-popover)', overflow: 'hidden', ...style,
    }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 8, padding: '8px 12px', borderBottom: '1px solid var(--border-subtle)' }}>
        <Icon name="clock" size={14} color="var(--text-tertiary)" />
        <span style={{ font: 'var(--type-label)', color: 'var(--text-secondary)' }}>{value || 'Select time'}</span>
      </div>
      <div ref={ref} style={{ maxHeight: 208, overflowY: 'auto', padding: 4 }}>
        {list.map((t) => {
          const on = t === value;
          return (
            <button
              key={t}
              type="button"
              onClick={() => onSelect && onSelect(t)}
              style={{
                display: 'block', width: '100%', padding: '8px 8px', border: 'none', textAlign: 'left',
                borderRadius: 'var(--radius-md)', cursor: 'pointer',
                background: on ? 'var(--surface-accent-subtle)' : 'transparent',
                color: on ? 'var(--text-accent)' : 'var(--text-primary)',
                font: (on ? 'var(--weight-medium)' : 'var(--weight-regular)') + ' var(--text-sm)/1.5 var(--font-core)',
                transition: 'var(--transition-control)',
              }}
              onMouseEnter={(e) => { if (!on) e.currentTarget.style.background = 'var(--surface-hover)'; }}
              onMouseLeave={(e) => { if (!on) e.currentTarget.style.background = 'transparent'; }}
            >{t}</button>
          );
        })}
      </div>
    </div>
  );
}
