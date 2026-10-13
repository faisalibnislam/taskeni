import React from 'react';
import { Icon } from '../icon/Icon.jsx';

const tagTones = {
  gray: ['var(--sage-150)', 'var(--text-secondary)', 'var(--sage-500)'],
  melon: ['var(--melon-50)', 'var(--melon-700)', 'var(--melon-500)'],
  leaf: ['var(--leaf-50)', 'var(--leaf-700)', 'var(--leaf-500)'],
  blue: ['var(--blue-50)', 'var(--blue-700)', 'var(--blue-500)'],
  amber: ['var(--amber-50)', 'var(--amber-600)', 'var(--amber-500)'],
  danger: ['var(--red-50)', 'var(--text-danger)', 'var(--red-500)'],
};

/** Label / tag chip for projects, epics, and task categories. */
export function Tag({ children, tone = 'gray', size = 'md', dot = false, icon, onRemove, style = {} }) {
  const [bg, fg, dotColor] = tagTones[tone] || tagTones.gray;
  const dims = size === 'sm'
    ? { h: 18, pad: '0 6px', font: 'var(--weight-medium) var(--text-2xs)/1 var(--font-core)', radius: 'var(--radius-sm)' }
    : { h: 22, pad: '0 8px', font: 'var(--weight-medium) var(--text-xs)/1 var(--font-core)', radius: 'var(--radius-md)' };
  return (
    <span style={{
      display: 'inline-flex', alignItems: 'center', gap: 5, height: dims.h, padding: dims.pad,
      borderRadius: dims.radius, background: bg, color: fg, font: dims.font, whiteSpace: 'nowrap', ...style,
    }}>
      {dot ? <span style={{ width: 6, height: 6, borderRadius: '50%', background: dotColor }} /> : null}
      {icon ? <Icon name={icon} size={12} /> : null}
      {children}
      {onRemove ? (
        <span role="button" aria-label="Remove label" onClick={onRemove} style={{ display: 'flex', cursor: 'pointer', opacity: 0.7 }}>
          <Icon name="x" size={11} />
        </span>
      ) : null}
    </span>
  );
}
