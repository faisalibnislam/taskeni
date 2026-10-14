import React from 'react';
import { Icon } from '../icon/Icon.jsx';

/** Floating translucent mobile nav. Active item is a dark rounded square, as in the references. */
export function MobileNav({ items = [], active, onSelect, style = {} }) {
  return (
    <nav style={{
      display: 'flex', alignItems: 'center', gap: 2, padding: 6,
      borderRadius: 'var(--radius-3xl)',
      background: 'var(--surface-translucent)',
      backdropFilter: 'var(--blur-nav)', WebkitBackdropFilter: 'var(--blur-nav)',
      border: '1px solid color-mix(in srgb, var(--surface-default) 60%, transparent)',
      boxShadow: 'var(--shadow-nav-float)', ...style,
    }}>
      {items.map((it) => {
        const on = active === it.id;
        return (
          <button
            key={it.id}
            type="button"
            aria-label={it.label}
            aria-current={on ? 'page' : undefined}
            onClick={() => onSelect && onSelect(it.id)}
            style={{
              position: 'relative', display: 'flex', alignItems: 'center', justifyContent: 'center',
              width: 46, height: 40, border: 'none', borderRadius: 'var(--radius-xl)',
              background: on ? 'var(--surface-inverse)' : 'transparent',
              color: on ? 'var(--text-inverse)' : 'var(--text-secondary)',
              cursor: 'pointer', transition: 'var(--transition-control)',
            }}
          >
            <Icon name={it.icon} size={19} />
            {it.badge ? (
              <span style={{
                position: 'absolute', top: 6, right: 9, minWidth: 7, height: 7,
                borderRadius: 'var(--radius-pill)', background: 'var(--accent-primary)',
              }} />
            ) : null}
          </button>
        );
      })}
    </nav>
  );
}
