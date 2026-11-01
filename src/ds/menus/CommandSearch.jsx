import React from 'react';
import { Icon } from '../icon/Icon.jsx';

/** Command palette. Groups are { title, items: [{ label, icon, hint, shortcut }] }. */
export function CommandSearch({
  groups = [],
  placeholder = 'Search tasks, projects, people',
  query: controlledQuery,
  footerHint = 'Enter to open',
  onQueryChange,
  onSelect,
  style = {},
}) {
  const [query, setQuery] = React.useState('');
  const text = controlledQuery !== undefined ? controlledQuery : query;
  const [active, setActive] = React.useState('0-0');

  const filtered = groups
    .map((g) => ({ ...g, items: g.items.filter((it) => it.label.toLowerCase().includes(text.toLowerCase())) }))
    .filter((g) => g.items.length);

  return (
    <div style={{
      width: '100%', maxWidth: 520, background: 'var(--surface-default)',
      border: '1px solid var(--border-subtle)', borderRadius: 'var(--radius-2xl)',
      boxShadow: 'var(--shadow-dialog)', overflow: 'hidden', ...style,
    }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '0 16px', height: 'var(--control-height-2xl)', borderBottom: '1px solid var(--border-subtle)' }}>
        <Icon name="search" size={17} color="var(--text-tertiary)" />
        <input
          autoFocus
          value={text}
          placeholder={placeholder}
          onChange={(e) => { setQuery(e.target.value); if (onQueryChange) onQueryChange(e.target.value); }}
          style={{ flex: 1, border: 'none', outline: 'none', background: 'transparent', font: 'var(--type-body)', color: 'var(--text-primary)' }}
        />
        <span style={{ padding: '2px 8px', borderRadius: 'var(--radius-sm)', background: 'var(--surface-muted)', color: 'var(--text-tertiary)', font: 'var(--weight-medium) var(--text-2xs)/1.4 var(--font-core)' }}>Esc</span>
      </div>
      <div data-cut-lines="" style={{ maxHeight: 300, overflowY: 'auto', padding: 8 }}>
        {filtered.length === 0 ? (
          <div style={{ padding: '28px 16px', textAlign: 'center', font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' }}>
            No matches for “{text}”
          </div>
        ) : filtered.map((g, gi) => (
          <div key={g.title || gi} style={{ marginBottom: 4 }}>
            {g.title ? (
              <div style={{ padding: '8px 8px 4px', font: 'var(--type-eyebrow)', letterSpacing: 'var(--tracking-caps)', textTransform: 'uppercase', color: 'var(--text-tertiary)' }}>{g.title}</div>
            ) : null}
            {g.items.map((it, ii) => {
              const key = gi + '-' + ii;
              const on = active === key;
              return (
                <button
                  key={key}
                  type="button"
                  onMouseEnter={() => setActive(key)}
                  onClick={() => onSelect && onSelect(it)}
                  style={{
                    display: 'flex', alignItems: 'center', gap: 12, width: '100%', padding: '8px 8px',
                    border: 'none', borderRadius: 'var(--radius-md)', textAlign: 'left',
                    background: on ? 'var(--surface-accent-subtle)' : 'transparent',
                    color: 'var(--text-primary)', font: 'var(--type-body-sm)', cursor: 'pointer',
                    transition: 'var(--transition-control)',
                  }}
                >
                  <Icon name={it.icon || 'circle-check'} size={16} color={on ? 'var(--accent-primary)' : 'var(--text-tertiary)'} />
                  <span style={{ flex: 1 }}>{it.label}</span>
                  {it.hint ? <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{it.hint}</span> : null}
                  {it.shortcut ? <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{it.shortcut}</span> : null}
                </button>
              );
            })}
          </div>
        ))}
      </div>
      <div style={{ display: 'flex', alignItems: 'center', gap: 8, padding: '8px 16px', borderTop: '1px solid var(--border-subtle)', background: 'var(--surface-subtle)', font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>
        <Icon name="arrow-right" size={13} />
        {footerHint}
      </div>
    </div>
  );
}
