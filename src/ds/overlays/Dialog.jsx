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
    <div id={titleId + "-dialog"} data-tk-modal data-tk-sheet={inline ? undefined : width >= 480 ? 'large' : 'small'} ref={sheetRef} role="dialog" aria-modal={inline ? undefined : 'true'} aria-labelledby={titleId} aria-describedby={description ? descId : undefined} tabIndex={-1} data-tone={tone} className={inline ? undefined : 'tk-anim-sheet'} style={{
      width: '100%', maxWidth: width, background: 'var(--surface-default)',
      borderRadius: 'var(--radius-3xl)', boxShadow: 'var(--shadow-dialog)', outline: 'none', display: 'flex', flexDirection: 'column', overflow: 'hidden', maxHeight: inline ? undefined : 'calc(100dvh - 48px)', ...style,
    }}>
      <div style={{ flex: '0 0 auto', display: 'flex', alignItems: 'flex-start', gap: 12, padding: '20px 18px 0 24px' }}>
        <div style={{ flex: 1, minWidth: 0 }}>
          <h2 id={titleId} style={{ font: 'var(--type-h3)', color: tone === 'danger' ? 'var(--text-danger)' : 'var(--text-primary)', letterSpacing: 'var(--tracking-tight)' }}>{title}</h2>
          {description ? <p id={descId} style={{ marginTop: 8, font: 'var(--type-body-sm)', color: 'var(--text-secondary)', textWrap: 'pretty' }}>{description}</p> : null}
        </div>
        {onClose ? <IconButton icon="x" label="Close" variant="subtle" size="sm" onClick={onClose} /> : null}
      </div>
      {/* The title and the buttons stay put; only what's between them scrolls. */}
      {children ? <div className="tkscroll" data-cut-lines={footer ? 'top' : ''} style={{ flex: '1 1 auto', minHeight: 0, overflowY: 'auto', overscrollBehavior: 'contain', padding: '15px 24px 24px' }}>{children}</div> : <div style={{ flex: '0 0 auto', height: 20 }} />}
      {footer ? (
        <div className="tk-dialog-footer" style={{ flex: '0 0 auto', display: 'flex', flexWrap: 'wrap', justifyContent: 'flex-end', gap: 8, padding: '16px 24px', borderTop: '1px solid var(--border-subtle)', background: 'var(--surface-subtle)' }}>
          {footer}
        </div>
      ) : null}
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
