import React from 'react';
import { Icon } from '../icon/Icon.jsx';

/** Underlined tab bar. Items are { value, label, count, icon }. */
export function Tabs({ items = [], value, defaultValue, onChange, size = 'md', style = {} }) {
  const [internal, setInternal] = React.useState(defaultValue ?? (items[0] && items[0].value));
  const [hover, setHover] = React.useState(null);
  const current = value !== undefined ? value : internal;
  const font = size === 'sm' ? 'var(--weight-medium) var(--text-sm)/1 var(--font-core)' : 'var(--weight-medium) var(--text-md)/1 var(--font-core)';

  return (
    <div role="tablist" className="tk-noscrollbar" style={{ display: 'flex', alignItems: 'stretch', gap: 2, borderBottom: '1px solid var(--border-subtle)', overflowX: 'auto', overflowY: 'hidden', ...style }}>
      {items.map((it) => {
        const active = it.value === current;
        return (
          <button
            key={it.value}
            type="button"
            role="tab"
            aria-selected={active}
            onMouseEnter={() => setHover(it.value)}
            onMouseLeave={() => setHover(null)}
            onClick={() => { setInternal(it.value); if (onChange) onChange(it.value); }}
            style={{
              position: 'relative', display: 'inline-flex', alignItems: 'center', gap: 8, flex: '0 0 auto', whiteSpace: 'nowrap',
              padding: size === 'sm' ? '0 10px 9px' : '0 12px 11px', border: 'none', background: 'transparent',
              font, cursor: 'pointer', transition: 'var(--transition-control)',
              color: active ? 'var(--text-primary)' : hover === it.value ? 'var(--text-primary)' : 'var(--text-tertiary)',
            }}
          >
            {it.icon ? <Icon name={it.icon} size={15} /> : null}
            {it.label}
            {it.count != null ? (
              <span style={{
                minWidth: 18, padding: '2px 4px', borderRadius: 'var(--radius-sm)',
                background: active ? 'var(--melon-50)' : 'var(--surface-muted)',
                color: active ? 'var(--text-accent)' : 'var(--text-tertiary)',
                font: 'var(--weight-medium) var(--text-2xs)/1.3 var(--font-core)', textAlign: 'center',
              }}>{it.count}</span>
            ) : null}
            <span style={{
              position: 'absolute', left: 4, right: 4, bottom: -1, height: 2, borderRadius: 2,
              background: active ? 'var(--accent-primary)' : 'transparent',
              transition: 'background-color var(--duration-fast) var(--ease-standard)',
            }} />
          </button>
        );
      })}
    </div>
  );
}
