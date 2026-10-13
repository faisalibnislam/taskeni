import React from 'react';
import { IconButton } from '../buttons/IconButton.jsx';

/** Centered modal. Scrim + soft-shadow sheet. `footer` holds the action row. */
export function Dialog({ open = false, onClose, title, description, children, footer, width = 460, tone = 'default', inline = false, style = {} }) {
  React.useEffect(() => {
    if (!open || inline) return undefined;
    const esc = (e) => { if (e.key === 'Escape' && onClose) onClose(); };
    document.addEventListener('keydown', esc);
    return () => document.removeEventListener('keydown', esc);
  }, [open, inline, onClose]);

  if (!open) return null;

  const sheet = (
    <div role="dialog" aria-modal="true" style={{
      width: '100%', maxWidth: width, background: 'var(--surface-default)',
      borderRadius: 'var(--radius-3xl)', boxShadow: 'var(--shadow-dialog)', overflow: 'hidden', ...style,
    }}>
      <div style={{ display: 'flex', alignItems: 'flex-start', gap: 12, padding: '20px 20px 0 24px' }}>
        <div style={{ flex: 1, minWidth: 0 }}>
          <h2 style={{ font: 'var(--type-h3)', color: tone === 'danger' ? 'var(--text-danger)' : 'var(--text-primary)', letterSpacing: 'var(--tracking-tight)' }}>{title}</h2>
          {description ? <p style={{ marginTop: 6, font: 'var(--type-body-sm)', color: 'var(--text-secondary)', textWrap: 'pretty' }}>{description}</p> : null}
        </div>
        {onClose ? <IconButton icon="x" label="Close" variant="subtle" size="sm" onClick={onClose} /> : null}
      </div>
      {children ? <div style={{ padding: '16px 24px 0' }}>{children}</div> : null}
      {footer ? (
        <div style={{ display: 'flex', justifyContent: 'flex-end', gap: 8, padding: '20px 24px 20px', marginTop: 20, borderTop: '1px solid var(--border-subtle)', background: 'var(--surface-subtle)' }}>
          {footer}
        </div>
      ) : <div style={{ height: 20 }} />}
    </div>
  );

  if (inline) return sheet;

  return (
    <div onClick={(e) => { if (e.target === e.currentTarget && onClose) onClose(); }} style={{
      position: 'fixed', inset: 0, zIndex: 'var(--z-dialog)',
      display: 'flex', alignItems: 'center', justifyContent: 'center', padding: 24,
      background: 'var(--surface-scrim)', backdropFilter: 'var(--blur-overlay)',
    }}>{sheet}</div>
  );
}
