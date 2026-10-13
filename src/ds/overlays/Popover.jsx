import React from 'react';

/** White floating panel anchored to a trigger. Use for filters, pickers, and property editors. */
export function Popover({ trigger, children, open: controlled, onOpenChange, align = 'start', side = 'bottom', width = 260, title, style = {} }) {
  const [internal, setInternal] = React.useState(false);
  const open = controlled !== undefined ? controlled : internal;
  const ref = React.useRef(null);
  const set = (v) => { if (controlled === undefined) setInternal(v); if (onOpenChange) onOpenChange(v); };

  React.useEffect(() => {
    if (!open) return undefined;
    const away = (e) => { if (ref.current && !ref.current.contains(e.target)) set(false); };
    const esc = (e) => { if (e.key === 'Escape') set(false); };
    document.addEventListener('mousedown', away);
    document.addEventListener('keydown', esc);
    return () => { document.removeEventListener('mousedown', away); document.removeEventListener('keydown', esc); };
  });

  const place = {
    ...(side === 'top' ? { bottom: '100%', marginBottom: 6 } : { top: '100%', marginTop: 6 }),
    ...(align === 'end' ? { right: 0 } : align === 'center' ? { left: '50%', transform: 'translateX(-50%)' } : { left: 0 }),
  };

  return (
    <div ref={ref} style={{ position: 'relative', display: 'inline-flex', ...style }}>
      <span onClick={() => set(!open)} style={{ display: 'inline-flex' }}>{trigger}</span>
      {open ? (
        <div role="dialog" className="tk-anim-pop" style={{
          position: 'absolute', zIndex: 'var(--z-popover)', width,
          background: 'var(--surface-default)', border: '1px solid var(--border-subtle)',
          borderRadius: 'var(--radius-xl)', boxShadow: 'var(--shadow-popover)', overflow: 'hidden',
          ...place,
        }}>
          {title ? (
            <div style={{
              padding: '10px 14px', borderBottom: '1px solid var(--border-subtle)',
              font: 'var(--type-label)', color: 'var(--text-secondary)',
            }}>{title}</div>
          ) : null}
          <div style={{ padding: 12 }}>{children}</div>
        </div>
      ) : null}
    </div>
  );
}
