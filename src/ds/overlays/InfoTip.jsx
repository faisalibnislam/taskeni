import React from 'react';
import { Icon } from '../icon/Icon.jsx';

/** A quiet ⓘ beside a heading. Hover, focus or tap shows `content`, wrapped to a short paragraph. */
export function InfoTip({ content, label = 'More info', side = 'bottom' }) {
  const [open, setOpen] = React.useState(false);
  const pos = side === 'top'
    ? { bottom: '100%', marginBottom: 8 }
    : { top: '100%', marginTop: 8 };
  return (
    <span style={{ position: 'relative', display: 'inline-flex', verticalAlign: 'middle' }}
      onMouseEnter={() => setOpen(true)} onMouseLeave={() => setOpen(false)}>
      <button type="button" className="tk-quiet" aria-label={label} aria-expanded={open}
        onClick={(e) => { e.stopPropagation(); setOpen((o) => !o); }} onFocus={() => setOpen(true)} onBlur={() => setOpen(false)}
        style={{ display: 'inline-flex', padding: 2, margin: -2, border: 'none', background: 'transparent', color: 'var(--text-tertiary)', cursor: 'help', borderRadius: 'var(--radius-md)' }}>
        <Icon name="info" size={14} color="currentColor" />
      </button>
      <span role="tooltip" style={{
        position: 'absolute', left: '50%', transform: 'translateX(-50%)', zIndex: 'var(--z-tooltip)', pointerEvents: 'none',
        width: 'max-content', maxWidth: 260, padding: '8px 12px', borderRadius: 'var(--radius-md)',
        background: 'var(--surface-inverse)', color: 'var(--text-inverse)', textTransform: 'none', letterSpacing: 'normal',
        font: 'var(--weight-regular) var(--text-xs)/1.4 var(--font-core)', whiteSpace: 'normal', textAlign: 'left',
        boxShadow: 'var(--shadow-popover)', opacity: open ? 1 : 0, visibility: open ? 'visible' : 'hidden',
        transition: 'opacity var(--duration-fast) var(--ease-standard)', ...pos,
      }}>{content}</span>
    </span>
  );
}
