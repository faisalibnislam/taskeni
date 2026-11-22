import React from 'react';
import { Avatar } from '../people/Avatar.jsx';

/** Inline @mention autocomplete list. Shown anchored above/below a composer. */
export function MentionSuggest({ query = '', people = [], activeIndex = 0, onPick, style = {} }) {
  const list = people.filter((p) => p.name.toLowerCase().includes(query.toLowerCase()));
  return (
    <div role="listbox" style={{
      width: 260, padding: 4, background: 'var(--surface-default)',
      border: '1px solid var(--border-subtle)', borderRadius: 'var(--radius-3xl)',
      boxShadow: 'var(--shadow-popover)', ...style,
    }}>
      {list.length === 0 ? (
        <div style={{ padding: '16px 12px', textAlign: 'center', font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>
          No teammate matches “{query}”
        </div>
      ) : list.map((p, i) => (
        <button
          key={p.id || p.name}
          type="button"
          role="option"
          aria-selected={i === activeIndex}
          onClick={() => onPick && onPick(p)}
          style={{
            display: 'flex', alignItems: 'center', gap: 8, width: '100%', padding: '8px 8px',
            border: 'none', borderRadius: 'var(--radius-md)', textAlign: 'left', cursor: 'pointer',
            background: i === activeIndex ? 'var(--surface-accent-subtle)' : 'transparent',
            transition: 'var(--transition-control)',
          }}
        >
          <Avatar name={p.name} src={p.src} color={p.color} size="sm" />
          <span style={{ flex: 1, minWidth: 0 }}>
            <span style={{ display: 'block', font: 'var(--type-body-sm)', color: 'var(--text-primary)' }}>{p.name}</span>
            {p.handle ? <span style={{ display: 'block', font: 'var(--type-label-sm)', color: 'var(--text-tertiary)' }}>{p.handle}</span> : null}
          </span>
        </button>
      ))}
    </div>
  );
}
