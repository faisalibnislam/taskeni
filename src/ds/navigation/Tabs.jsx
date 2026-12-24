import React from 'react';
import { Icon } from '../icon/Icon.jsx';
import { onTabKeys, useThumb } from '../forms/useThumb.js';

/** Underlined tab bar. Items are { value, label, count, icon }. */
export function Tabs({ items = [], value, defaultValue, onChange, size = 'md', style = {} }) {
  const [internal, setInternal] = React.useState(defaultValue ?? (items[0] && items[0].value));
  const [hover, setHover] = React.useState(null);
  const current = value !== undefined ? value : internal;
  const { box, at } = useThumb(current);
  const font = size === 'sm' ? 'var(--weight-medium) var(--text-sm)/1 var(--font-core)' : 'var(--weight-medium) var(--text-md)/1 var(--font-core)';

  return (
    <div ref={box} role="tablist" onKeyDown={onTabKeys} className="tk-noscrollbar" style={{ position: 'relative', display: 'flex', alignItems: 'stretch', gap: size === 'sm' ? 20 : 24, borderBottom: '1px solid var(--border-subtle)', overflowX: 'auto', overflowY: 'hidden', ...style }}>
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
              padding: size === 'sm' ? '4px 0 10px' : '4px 0 12px', border: 'none', background: 'transparent',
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
          </button>
        );
      })}
      {/* One underline slides under the selected label, as wide as the label, so it starts on the content edge. */}
      {at ? (
        <span aria-hidden="true" style={{
          position: 'absolute', left: 0, bottom: 0, height: 2, width: at.w, transform: `translateX(${at.x}px)`,
          borderRadius: '2px 2px 0 0', background: 'var(--accent-primary)',
          transition: at.moving ? 'transform var(--duration-normal) var(--ease-standard), width var(--duration-normal) var(--ease-standard)' : 'none',
        }} />
      ) : null}
    </div>
  );
}
