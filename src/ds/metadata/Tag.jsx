import React from 'react';
import { Icon } from '../icon/Icon.jsx';
import { tint } from '../tints.js';


/** Label / tag chip for projects, epics, and task categories. */
export function Tag({ children, tone = 'gray', size = 'md', dot = false, icon, onRemove, style = {} }) {
  const [bg, fg, dotColor] = tint(tone);
  const dims = size === 'sm'
    ? { h: 18, pad: '0 6px', font: 'var(--weight-medium) var(--text-2xs)/1 var(--font-core)', radius: 'var(--radius-sm)' }
    : { h: 22, pad: '0 8px', font: 'var(--weight-medium) var(--text-xs)/1 var(--font-core)', radius: 'var(--radius-md)' };
  return (
    <span style={{
      display: 'inline-flex', alignItems: 'center', gap: 4, height: dims.h, padding: dims.pad,
      borderRadius: dims.radius, background: bg, color: fg, font: dims.font, whiteSpace: 'nowrap', ...style,
    }}>
      {dot ? <span style={{ width: 6, height: 6, borderRadius: '50%', background: dotColor }} /> : null}
      {icon ? <Icon name={icon} size={12} /> : null}
      {children}
      {onRemove ? (
        <button type="button" aria-label={typeof children === 'string' ? 'Remove ' + children : 'Remove'} onClick={onRemove} style={{ display: 'flex', padding: 0, border: 'none', borderRadius: 2, background: 'none', color: 'inherit', cursor: 'pointer', opacity: 0.7 }}>
          <Icon name="x" size={11} />
        </button>
      ) : null}
    </span>
  );
}
