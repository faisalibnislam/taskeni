import React from 'react';
import { IconButton } from '../buttons/IconButton.jsx';

/** Full-screen file preview. Dark scrim, floating title bar, centered stage.
    The scrim stays dark in both themes, so the text on it uses fixed light inks (scoped below)
    rather than --text-inverse, which flips to ink in the dark theme. */
const ON_SCRIM = { '--preview-ink': '#FFFFFF', '--preview-ink-soft': 'rgba(255,255,255,.66)', '--preview-line': 'rgba(255,255,255,.14)' };

export function FilePreviewOverlay({ open = false, name, meta, index, total, children, onClose, onPrev, onNext, inline = false, style = {} }) {
  if (!open) return null;
  return (
    <div style={{
      display: 'flex', flexDirection: 'column',
      ...(inline
        ? { position: 'relative', height: 320, borderRadius: 'var(--radius-2xl)', overflow: 'hidden' }
        : { position: 'fixed', inset: 0, zIndex: 'var(--z-dialog)' }),
      background: 'rgba(23,24,26,.88)', backdropFilter: 'var(--blur-overlay)', ...ON_SCRIM, ...style,
    }}>
      <header style={{ display: 'flex', alignItems: 'center', gap: 10, padding: '12px 14px' }}>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ font: 'var(--weight-medium) var(--text-sm)/1.35 var(--font-core)', color: 'var(--preview-ink)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{name}</div>
          {meta ? <div style={{ font: 'var(--type-label-sm)', color: 'var(--preview-ink-soft)' }}>{meta}</div> : null}
        </div>
        <IconButton icon="download" label="Download" variant="inverse" size="sm" />
        <IconButton icon="x" label="Close preview" variant="inverse" size="sm" onClick={onClose} />
      </header>
      <div style={{ flex: 1, minHeight: 0, display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 14, padding: '0 14px 14px' }}>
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
        <div style={{ padding: '0 14px 12px', textAlign: 'center', font: 'var(--type-label-sm)', color: 'var(--preview-ink-soft)' }}>
          {index} of {total}
        </div>
      ) : null}
    </div>
  );
}
