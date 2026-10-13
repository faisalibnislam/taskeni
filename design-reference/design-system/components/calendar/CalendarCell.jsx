import React from 'react';

/** A colored task pill inside a calendar cell. */
export function TaskEvent({ title, tone = 'melon', time, done = false, onClick, style = {} }) {
  const tones = {
    melon: ['var(--melon-50)', 'var(--melon-700)', 'var(--melon-500)'],
    leaf: ['var(--leaf-50)', 'var(--leaf-700)', 'var(--leaf-500)'],
    blue: ['var(--blue-50)', 'var(--blue-700)', 'var(--blue-500)'],
    gray: ['var(--sage-150)', 'var(--text-secondary)', 'var(--sage-500)'],
  };
  const [bg, fg, dot] = tones[tone] || tones.gray;
  return (
    <button type="button" onClick={onClick} style={{
      display: 'flex', alignItems: 'center', gap: 5, width: '100%', padding: '3px 6px',
      border: 'none', borderRadius: 'var(--radius-sm)', background: bg, color: fg,
      font: 'var(--weight-medium) var(--text-2xs)/1.3 var(--font-core)', textAlign: 'left',
      cursor: 'pointer', overflow: 'hidden', opacity: done ? 0.55 : 1, ...style,
    }}>
      <span style={{ width: 5, height: 5, flex: '0 0 auto', borderRadius: '50%', background: dot }} />
      {time ? <span style={{ flex: '0 0 auto', opacity: 0.75 }}>{time}</span> : null}
      <span style={{ flex: 1, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', textDecoration: done ? 'line-through' : 'none' }}>{title}</span>
    </button>
  );
}

/** "+3 more" row shown when a day overflows. */
export function OverflowIndicator({ count, onClick, style = {} }) {
  return (
    <button type="button" onClick={onClick} style={{
      display: 'block', width: '100%', padding: '2px 6px', border: 'none', background: 'transparent',
      borderRadius: 'var(--radius-sm)', textAlign: 'left', cursor: 'pointer',
      font: 'var(--weight-medium) var(--text-2xs)/1.3 var(--font-core)', color: 'var(--text-tertiary)', ...style,
    }}>+{count} more</button>
  );
}

/** One month-grid day cell. */
export function CalendarCell({ day, weekday, today = false, outside = false, selected = false, events = [], overflow = 0, onSelect, onAdd, style = {} }) {
  const [hover, setHover] = React.useState(false);
  return (
    <div
      onClick={onSelect}
      onMouseEnter={() => setHover(true)}
      onMouseLeave={() => setHover(false)}
      style={{
        display: 'flex', flexDirection: 'column', gap: 3, minHeight: 104, padding: 7,
        background: selected ? 'var(--surface-accent-subtle)' : outside ? 'var(--surface-subtle)' : 'var(--surface-default)',
        border: '1px solid ' + (selected ? 'var(--border-accent)' : 'var(--border-subtle)'),
        borderRadius: 'var(--radius-lg)', cursor: 'pointer',
        transition: 'var(--transition-control)', ...style,
      }}
    >
      <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
        {weekday ? <span style={{ font: 'var(--type-label-sm)', color: 'var(--text-tertiary)' }}>{weekday}</span> : null}
        <span style={{
          display: 'inline-flex', alignItems: 'center', justifyContent: 'center',
          minWidth: 20, height: 20, padding: '0 5px', borderRadius: 'var(--radius-pill)',
          background: today ? 'var(--surface-inverse)' : 'transparent',
          color: today ? 'var(--text-inverse)' : outside ? 'var(--text-disabled)' : 'var(--text-secondary)',
          font: 'var(--weight-medium) var(--text-xs)/1 var(--font-core)',
        }}>{day}</span>
        <span style={{ flex: 1 }} />
        <span
          role="button"
          aria-label="Add task"
          onClick={(e) => { e.stopPropagation(); if (onAdd) onAdd(); }}
          style={{ font: 'var(--text-sm)', lineHeight: 1, color: 'var(--text-tertiary)', opacity: hover ? 1 : 0, transition: 'opacity var(--duration-fast) var(--ease-standard)' }}
        >+</span>
      </div>
      {events.map((e, i) => <TaskEvent key={i} {...e} />)}
      {overflow > 0 ? <OverflowIndicator count={overflow} /> : null}
    </div>
  );
}
