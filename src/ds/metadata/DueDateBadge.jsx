import React from 'react';
import { Icon } from '../icon/Icon.jsx';

/** Due-date chip. `status` drives color: overdue (danger), today (accent), soon (amber), later/done (neutral). */
export function DueDateBadge({ date = '', status = 'later', size = 'md', icon = 'calendar', style = {} }) {
  const tones = {
    overdue: ['var(--red-50)', 'var(--text-danger)'],
    today: ['var(--melon-50)', 'var(--melon-700)'],
    soon: ['var(--amber-50)', 'var(--amber-600)'],
    later: ['transparent', 'var(--text-tertiary)'],
    done: ['var(--leaf-50)', 'var(--leaf-700)'],
  };
  const [bg, fg] = tones[status] || tones.later;
  return (
    <span style={{
      display: 'inline-flex', alignItems: 'center', gap: 5,
      height: size === 'sm' ? 18 : 22, padding: bg === 'transparent' ? 0 : '0 7px',
      borderRadius: 'var(--radius-md)', background: bg, color: fg,
      font: 'var(--weight-medium) ' + (size === 'sm' ? 'var(--text-2xs)' : 'var(--text-xs)') + '/1 var(--font-core)',
      whiteSpace: 'nowrap', ...style,
    }}>
      <Icon name={status === 'done' ? 'circle-check' : icon} size={size === 'sm' ? 12 : 13} />
      {date}
    </span>
  );
}
