import React from 'react';
import { activateModal } from './modalFocus.js';
import { IconButton } from '../buttons/IconButton.jsx';

/** Centered modal. Scrim + soft-shadow sheet. `footer` holds the action row. */
export function Dialog({ open = false, onClose, title, description, children, footer, width = 460, tone = 'default', inline = false, style = {} }) {
  const titleId = React.useId();
  const descId = React.useId();
  const sheetRef = React.useRef(null);
  const closeRef = React.useRef(onClose);
  React.useEffect(() => { closeRef.current = onClose; });
  React.useEffect(() => {
    if (!open || inline || !sheetRef.current) return undefined;
    return activateModal(sheetRef.current, () => closeRef.current?.());
  }, [open, inline]);

  if (!open) return null;

  const sheet = (
    <div id={titleId + "-dialog"} data-tk-modal data-tk-sheet={inline ? undefined : width >= 480 ? 'large' : 'small'} ref={sheetRef} role="dialog" aria-modal={inline ? undefined : 'true'} aria-labelledby={titleId} aria-describedby={description ? descId : undefined} tabIndex={-1} className={inline ? undefined : 'tk-anim-sheet'} style={{
      width: '100%', maxWidth: width, background: 'var(--surface-default)',
      borderRadius: 'var(--radius-3xl)', boxShadow: 'var(--shadow-dialog)', overflowY: 'auto', maxHeight: inline ? undefined : 'calc(100dvh - 48px)', overscrollBehavior: 'contain', ...style,
    }}>
      <div style={{ display: 'flex', alignItems: 'flex-start', gap: 12, padding: '20px 20px 0 24px' }}>
        <div style={{ flex: 1, minWidth: 0 }}>
          <h2 id={titleId} style={{ font: 'var(--type-h3)', color: tone === 'danger' ? 'var(--text-danger)' : 'var(--text-primary)', letterSpacing: 'var(--tracking-tight)' }}>{title}</h2>
          {description ? <p id={descId} style={{ marginTop: 8, font: 'var(--type-body-sm)', color: 'var(--text-secondary)', textWrap: 'pretty' }}>{description}</p> : null}
        </div>
        {onClose ? <IconButton icon="x" label="Close" variant="subtle" size="sm" onClick={onClose} /> : null}
      </div>
      {children ? <div style={{ padding: footer ? '16px 24px 0' : '16px 24px 22px' }}>{children}</div> : null}
      {footer ? (
        <div className="tk-dialog-footer" style={{ display: 'flex', flexWrap: 'wrap', justifyContent: 'flex-end', gap: 8, padding: '20px 24px 20px', marginTop: 20, borderTop: '1px solid var(--border-subtle)', background: 'var(--surface-subtle)' }}>
          {footer}
        </div>
      ) : <div style={{ height: 20 }} />}
    </div>
  );

  if (inline) return sheet;

  return (
    <div className="tk-anim-scrim tk-dialog-scrim" onClick={(e) => { if (e.target === e.currentTarget && onClose) onClose(); }} style={{
      position: 'fixed', inset: 0, zIndex: 'var(--z-dialog)',
      display: 'flex', alignItems: 'center', justifyContent: 'center', padding: 24,
      background: 'var(--surface-scrim)',
    }}>{sheet}</div>
  );
}
