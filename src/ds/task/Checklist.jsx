import React from 'react';
import { Icon } from '../icon/Icon.jsx';
import { Checkbox } from '../forms/Checkbox.jsx';
import { ProgressBar } from './ProgressBar.jsx';

/** Subtask checklist with a header count and progress bar. Items are { id, label, done }. */
export function Checklist({ title = 'Checklist', items = [], onToggle, onAdd, showProgress = true, style = {} }) {
  const done = items.filter((i) => i.done).length;
  return (
    <div style={{ ...style }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 12 }}>
        <span style={{ font: 'var(--type-label)', color: 'var(--text-secondary)' }}>{title}</span>
        <span style={{ font: 'var(--type-label-sm)', color: 'var(--text-tertiary)' }}>{done} of {items.length}</span>
      </div>
      {showProgress ? <ProgressBar value={done} max={items.length || 1} size="sm" tone={done === items.length && items.length ? 'success' : 'accent'} style={{ marginBottom: 12 }} /> : null}
      <div style={{ display: 'flex', flexDirection: 'column', gap: 1 }}>
        {items.map((it) => (
          <label key={it.id} style={{
            display: 'flex', alignItems: 'center', gap: 8, padding: '8px 8px', margin: '0 -8px',
            borderRadius: 'var(--radius-md)', cursor: 'pointer',
          }}
            onMouseEnter={(e) => { e.currentTarget.style.background = 'var(--surface-hover)'; }}
            onMouseLeave={(e) => { e.currentTarget.style.background = 'transparent'; }}
          >
            <Checkbox checked={it.done} onChange={() => onToggle && onToggle(it.id)} size="sm" />
            <span style={{
              flex: 1, font: 'var(--type-body-sm)',
              color: it.done ? 'var(--text-tertiary)' : 'var(--text-primary)',
              textDecoration: it.done ? 'line-through' : 'none',
            }}>{it.label}</span>
            {it.assignee ? <span style={{ font: 'var(--type-label-sm)', color: 'var(--text-tertiary)' }}>{it.assignee}</span> : null}
          </label>
        ))}
      </div>
      <button type="button" onClick={onAdd} style={{
        display: 'flex', alignItems: 'center', gap: 8, marginTop: 4, padding: '8px 8px',
        marginLeft: -8, border: 'none', background: 'transparent', borderRadius: 'var(--radius-md)',
        color: 'var(--text-tertiary)', font: 'var(--type-body-sm)', cursor: 'pointer',
      }}>
        <Icon name="plus" size={14} /> Add item
      </button>
    </div>
  );
}
