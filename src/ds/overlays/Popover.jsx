import React from 'react';
import { Floating, isInside } from './Floating.jsx';

/** White floating panel anchored to a trigger. Use for filters, pickers, and property editors. */
export function Popover({ trigger, children, open: controlled, onOpenChange, align = 'start', side = 'bottom', width = 260, title, style = {} }) {
  const [internal, setInternal] = React.useState(false);
  const open = controlled !== undefined ? controlled : internal;
  const ref = React.useRef(null);
  const anchor = React.useRef(null);
  const panel = React.useRef(null);
  const set = (v) => { if (controlled === undefined) setInternal(v); if (onOpenChange) onOpenChange(v); };

  React.useEffect(() => {
    if (!open) return undefined;
    const away = (e) => { if (!isInside(e, ref, panel)) set(false); };
    document.addEventListener('mousedown', away);
    return () => document.removeEventListener('mousedown', away);
  });

  return (
    <div ref={ref} style={{ position: 'relative', display: 'inline-flex', ...style }}>
      <span ref={anchor} onClick={() => set(!open)} style={{ display: 'inline-flex' }}>{trigger}</span>
      <Floating
        ref={panel}
        anchorRef={anchor}
        open={open}
        onClose={() => set(false)}
        role="dialog"
        side={side === 'top' ? 'top' : 'bottom'}
        align={align === 'end' ? 'end' : align === 'center' ? 'center' : 'start'}
        width={width}
        style={{
          background: 'var(--surface-default)', border: '1px solid var(--border-subtle)',
          borderRadius: 'var(--radius-xl)', boxShadow: 'var(--shadow-popover)', overflow: 'auto',
        }}
      >
        {title ? (
          <div style={{
            padding: '10px 14px', borderBottom: '1px solid var(--border-subtle)',
            font: 'var(--type-label)', color: 'var(--text-secondary)',
          }}>{title}</div>
        ) : null}
        <div style={{ padding: 12 }}>{children}</div>
      </Floating>
    </div>
  );
}
