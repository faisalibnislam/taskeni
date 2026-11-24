import React from 'react';
import { IconButton } from '../buttons/IconButton.jsx';
import { activateModal } from '../overlays/modalFocus.js';

/** Full-screen file preview. Dark scrim, floating title bar, centered stage.
    The scrim stays dark in both themes, so the text on it uses fixed light inks (scoped below)
    rather than --text-inverse, which flips to ink in the dark theme. */
const ON_SCRIM = { '--preview-ink': '#FFFFFF', '--preview-ink-soft': 'rgba(255,255,255,.66)', '--preview-line': 'rgba(255,255,255,.14)' };

export function FilePreviewOverlay({ open = false, name, meta, index, total, children, onClose, onPrev, onNext, inline = false, style = {} }) {
  // Opened over a task, it is the top modal layer: Escape and Tab stay here, focus returns after.
  const panelRef = React.useRef(null);
  const closeRef = React.useRef(onClose);
  React.useEffect(() => { closeRef.current = onClose; });
  React.useEffect(() => {
    if (!open || inline || !panelRef.current) return undefined;
    return activateModal(panelRef.current, () => closeRef.current?.());
  }, [open, inline]);
  if (!open) return null;
  return (
    <div ref={panelRef} role={inline ? undefined : 'dialog'} aria-modal={inline ? undefined : 'true'} aria-label={name ? 'Preview: ' + name : 'File preview'} tabIndex={-1} data-tk-modal={inline ? undefined : true} className={inline ? undefined : 'tk-fold-left'} style={{
      display: 'flex', flexDirection: 'column',
      ...(inline
        ? { position: 'relative', height: 320, borderRadius: 'var(--radius-2xl)', overflow: 'hidden' }
        : { position: 'fixed', inset: 0, zIndex: 'var(--z-dialog)' }),
      background: 'rgba(23,24,26,.88)', ...ON_SCRIM, ...style,
    }}>
      <header style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '12px 16px' }}>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ font: 'var(--weight-medium) var(--text-sm)/1.35 var(--font-core)', color: 'var(--preview-ink)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{name}</div>
          {meta ? <div style={{ font: 'var(--type-label-sm)', color: 'var(--preview-ink-soft)' }}>{meta}</div> : null}
        </div>
        <IconButton icon="download" label="Download" variant="inverse" size="sm" />
        <IconButton icon="x" label="Close preview" variant="inverse" size="sm" onClick={onClose} />
      </header>
      <div style={{ flex: 1, minHeight: 0, display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 16, padding: '0 16px 16px' }}>
        <IconButton icon="chevron-left" label="Previous file" variant="inverse" size="lg" onClick={onPrev} />
        <div style={{
          flex: 1, height: '100%', display: 'flex', alignItems: 'center', justifyContent: 'center',
          background: 'rgba(255,255,255,.06)', border: '1px solid var(--preview-line)',
          borderRadius: 'var(--radius-xl)', overflow: 'hidden',
          color: 'var(--preview-ink-soft)', font: 'var(--type-body-sm)',
        }}>{children}</div>
        <IconButton icon="chevron-right" label="Next file" variant="inverse" size="lg" onClick={onNext} />
      </div>
      {total ? (
        <div style={{ padding: '0 16px 12px', textAlign: 'center', font: 'var(--type-label-sm)', color: 'var(--preview-ink-soft)' }}>
          {index} of {total}
        </div>
      ) : null}
    </div>
  );
}
