import React from 'react';
import { Floating, isInside } from './Floating.jsx';
import { focusAnchor, useTrigger } from './useTrigger.js';

/** White floating panel anchored to a trigger. Use for filters, pickers, and property editors. */
export function Popover({ trigger, children, open: controlled, onOpenChange, align = 'start', side = 'bottom', width = 260, title, block = false, style = {} }) {
  const [internal, setInternal] = React.useState(false);
  const open = controlled !== undefined ? controlled : internal;
  const ref = React.useRef(null);
  const anchor = React.useRef(null);
  const panel = React.useRef(null);
  const set = (v) => { if (controlled === undefined) setInternal(v); if (onOpenChange) onOpenChange(v); };

  const triggerProps = useTrigger({ anchor, open, setOpen: set, popup: 'dialog', label: title });
  const close = () => { const had = panel.current && panel.current.contains(document.activeElement); set(false); if (had) focusAnchor(anchor); };

  // Opened from the keyboard, the panel's first control takes the focus (the panel is drawn at the end of the page, out of Tab's way).
  React.useEffect(() => {
    const a = anchor.current;
    if (!open || !a || !(a.matches(':focus-visible') || a.querySelector(':focus-visible'))) return undefined;
    const id = requestAnimationFrame(() => {
      const el = panel.current && panel.current.querySelector('button:not(:disabled), input, [tabindex]:not([tabindex="-1"])');
      if (el) el.focus({ preventScroll: true });
    });
    return () => cancelAnimationFrame(id);
  }, [open]);

  React.useEffect(() => {
    if (!open) return undefined;
    const away = (e) => { if (!isInside(e, ref, panel)) set(false); };
    document.addEventListener('mousedown', away);
    return () => document.removeEventListener('mousedown', away);
  });

  return (
    <div ref={ref} style={{ position: 'relative', display: 'inline-flex', ...style }}>
      <span ref={anchor} {...triggerProps} style={{ display: 'inline-flex', width: block ? '100%' : undefined }}>{trigger}</span>
      <Floating
        ref={panel}
        anchorRef={anchor}
        open={open}
        onClose={close}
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
            padding: '12px', borderBottom: '1px solid var(--border-subtle)',
            font: 'var(--type-label)', color: 'var(--text-secondary)',
          }}>{title}</div>
        ) : null}
        <div style={{ padding: 12 }}>{children}</div>
      </Floating>
    </div>
  );
}
