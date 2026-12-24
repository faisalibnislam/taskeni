import React from 'react';
import { activateModal } from './modalFocus.js';
import { IconButton } from '../buttons/IconButton.jsx';

/** Right-edge panel for task detail and settings. `inline` renders it in flow for showcases. */
export function Drawer({ open = false, onClose, title, subtitle, children, footer, actions, width = 'var(--drawer-width)', inline = false, style = {} }) {
  const id = React.useId();
  const panelRef = React.useRef(null);
  const closeRef = React.useRef(onClose);
  React.useEffect(() => { closeRef.current = onClose; });
  React.useEffect(() => {
    if (!open || inline || !panelRef.current) return undefined;
    return activateModal(panelRef.current, () => closeRef.current?.());
  }, [open, inline]);
  if (!open) return null;

  const panel = (
    <aside id={id} data-tk-modal={inline ? undefined : true} ref={panelRef} role={inline ? undefined : 'dialog'} aria-modal={inline ? undefined : true} aria-label={title ? undefined : 'Task details'} aria-labelledby={title ? id + '-title' : undefined} tabIndex={-1} style={{
      display: 'flex', flexDirection: 'column', width: inline ? '100%' : width, maxWidth: '100%',
      height: inline ? '100%' : '100dvh', background: 'var(--surface-default)',
      borderLeft: inline ? 'none' : '1px solid var(--border-subtle)',
      borderRadius: inline ? 'var(--radius-3xl)' : 0,
      boxShadow: inline ? 'var(--shadow-card)' : 'var(--shadow-dialog)', overflow: 'hidden', ...style,
    }}>
      <header style={{ display: 'flex', alignItems: title ? 'flex-start' : 'center', gap: 12, padding: title ? '18px 18px 14px 24px' : '12px 18px 12px 24px', borderBottom: '1px solid var(--border-subtle)' }}>
        <div style={{ flex: 1, minWidth: 0 }}>
          {subtitle ? <div style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)', marginBottom: title ? 4 : 0 }}>{subtitle}</div> : null}
          {title ? <h2 id={id + '-title'} style={{ font: 'var(--type-h3)', letterSpacing: 'var(--tracking-tight)', textWrap: 'pretty' }}>{title}</h2> : null}
        </div>
        <div style={{ display: 'flex', gap: 4 }}>
          {actions}
          {onClose ? <IconButton icon="x" label="Close" variant="subtle" size="sm" onClick={onClose} /> : null}
        </div>
      </header>
      <div style={{ flex: 1, minHeight: 0, overflowY: 'auto', padding: '20px 24px' }}>{children}</div>
      {footer ? (
        <footer style={{ padding: '16px 24px', borderTop: '1px solid var(--border-subtle)', background: 'var(--surface-subtle)' }}>{footer}</footer>
      ) : null}
    </aside>
  );

  if (inline) return panel;

  return (
    <div className="tk-drawer-scrim" onClick={(e) => { if (e.target === e.currentTarget && onClose) onClose(); }} style={{
      position: 'fixed', inset: 0, zIndex: 'var(--z-drawer)', display: 'flex', justifyContent: 'flex-end',
      background: 'var(--surface-scrim)',
    }}>{panel}</div>
  );
}
