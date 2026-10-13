import React from 'react';
import { Icon } from '../icon/Icon.jsx';

const priorityMap = {
  urgent: { label: 'Urgent', color: 'var(--priority-urgent)', tint: 'var(--red-50)' },
  high: { label: 'High', color: 'var(--priority-high)', tint: 'var(--melon-50)' },
  medium: { label: 'Medium', color: 'var(--priority-medium)', tint: 'var(--blue-50)' },
  low: { label: 'Low', color: 'var(--priority-low)', tint: 'var(--leaf-50)' },
  none: { label: 'No priority', color: 'var(--priority-none)', tint: 'var(--sage-150)' },
};

/** Priority indicator. `variant` flag = icon + text, dot = compact, solid = filled chip. */
export function PriorityBadge({ level = 'medium', variant = 'flag', showLabel = true, size = 'md', style = {} }) {
  const p = priorityMap[level] || priorityMap.none;
  const iconSize = size === 'sm' ? 12 : 13;

  if (variant === 'dot') {
    return (
      <span title={p.label} style={{ display: 'inline-flex', alignItems: 'center', gap: 6, ...style }}>
        <span style={{ width: 7, height: 7, borderRadius: '50%', background: p.color }} />
        {showLabel ? <span style={{ font: 'var(--type-label-sm)', color: 'var(--text-secondary)' }}>{p.label}</span> : null}
      </span>
    );
  }

  const solid = variant === 'solid';
  return (
    <span style={{
      display: 'inline-flex', alignItems: 'center', gap: 4,
      height: size === 'sm' ? 18 : 22, padding: showLabel ? '0 7px' : '0 4px',
      borderRadius: 'var(--radius-md)',
      background: solid ? p.color : p.tint,
      color: solid ? 'var(--text-inverse)' : p.color,
      font: 'var(--weight-medium) ' + (size === 'sm' ? 'var(--text-2xs)' : 'var(--text-xs)') + '/1 var(--font-core)',
      ...style,
    }}>
      <Icon name="flag" size={iconSize} strokeWidth={1.75} />
      {showLabel ? p.label : null}
    </span>
  );
}
