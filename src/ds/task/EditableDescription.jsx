import React from 'react';
import { Button } from '../buttons/Button.jsx';

/** Click-to-edit rich description block. Reads as plain prose until focused. */
export function EditableDescription({ value = '', placeholder = 'Add a description…', editing: controlled, onSave, onCancel, render, style = {} }) {
  const [internal, setInternal] = React.useState(false);
  const [draft, setDraft] = React.useState(value);
  const [hover, setHover] = React.useState(false);
  const editing = controlled !== undefined ? controlled : internal;

  if (!editing) {
    return (
      <div
        onClick={(e) => { if (e.target.closest && e.target.closest('a, input, button')) return; setDraft(value); setInternal(true); }}
        role="button"
        tabIndex={0}
        aria-label={value ? undefined : placeholder}
        title={value ? 'Edit description' : undefined}
        onKeyDown={(e) => { if (e.target === e.currentTarget && (e.key === 'Enter' || e.key === ' ')) { e.preventDefault(); setDraft(value); setInternal(true); } }}
        onMouseEnter={() => setHover(true)}
        onMouseLeave={() => setHover(false)}
        style={{
          padding: '8px', margin: '-8px', borderRadius: 'var(--radius-lg)',
          background: hover ? 'var(--surface-hover)' : 'transparent',
          cursor: 'text', transition: 'var(--transition-control)',
          font: 'var(--type-body)', color: value ? 'var(--text-secondary)' : 'var(--text-placeholder)',
          textWrap: 'pretty', whiteSpace: value && render ? 'normal' : 'pre-wrap', maxWidth: 'var(--content-measure)', ...style,
        }}
      >
        {value ? (render ? render(value) : value) : placeholder}
      </div>
    );
  }

  return (
    <div style={{ ...style }}>
      <textarea
        autoFocus
        value={draft}
        onChange={(e) => setDraft(e.target.value)}
        onKeyDown={(e) => {
          if (e.key === 'Enter' && (e.metaKey || e.ctrlKey)) { e.preventDefault(); setInternal(false); if (onSave) onSave(draft); }
          else if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); setInternal(false); setDraft(value); if (onCancel) onCancel(); }
        }}
        rows={5}
        style={{
          display: 'block', width: '100%', padding: '12px 12px', resize: 'vertical', fieldSizing: 'content', minHeight: 120, maxHeight: '50vh',
          background: 'var(--surface-default)', border: '1px solid var(--border-accent)',
          borderRadius: 'var(--radius-lg)', boxShadow: 'var(--focus-ring)',
          font: 'var(--type-body)', color: 'var(--text-primary)', outline: 'none',
        }}
      />
      <div style={{ display: 'flex', gap: 8, marginTop: 8 }}>
        <Button variant="primary" size="sm" onClick={() => { setInternal(false); if (onSave) onSave(draft); }}>Save</Button>
        <Button variant="subtle" size="sm" onClick={() => { setInternal(false); setDraft(value); if (onCancel) onCancel(); }}>Cancel</Button>
      </div>
    </div>
  );
}
