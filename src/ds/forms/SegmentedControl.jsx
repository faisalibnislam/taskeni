import React from 'react';
import { Icon } from '../icon/Icon.jsx';
import { onTabKeys, useThumb } from './useThumb.js';

/** Compact 2–4 option switch. Options are { value, label, icon, count }. */
export function SegmentedControl({
  options = [],
  value,
  defaultValue,
  size = 'md',
  fullWidth = false,
  disabled = false,
  onChange,
  style = {},
}) {
  const [internal, setInternal] = React.useState(defaultValue ?? (options[0] && options[0].value));
  const current = value !== undefined ? value : internal;
  const { box, at } = useThumb(current);
  const dims = size === 'sm'
    ? { h: 'var(--control-height-sm)', font: 'var(--weight-medium) var(--text-xs)/1 var(--font-core)', pad: '0 8px', icon: 13, radius: 'var(--radius-sm)' }
    : { h: 'var(--control-height-md)', font: 'var(--weight-medium) var(--text-sm)/1 var(--font-core)', pad: '0 12px', icon: 14, radius: 'var(--radius-md)' };

  return (
    <div
      ref={box}
      role="tablist"
      onKeyDown={onTabKeys}
      style={{
        position: 'relative', display: 'inline-flex', alignItems: 'center', gap: 2, padding: 2,
        background: 'var(--surface-muted)', borderRadius: size === 'sm' ? 'var(--radius-lg)' : 'var(--radius-xl)', // concentric: item + 2px padding
        width: fullWidth ? '100%' : undefined, opacity: disabled ? 0.5 : 1, ...style,
      }}
    >
      {at ? (
        <span aria-hidden="true" style={{
          position: 'absolute', left: 0, top: 2, height: dims.h, width: at.w, transform: `translateX(${at.x}px)`,
          borderRadius: dims.radius, background: 'var(--surface-thumb)', boxShadow: 'var(--shadow-thumb)', pointerEvents: 'none',
          transition: at.moving ? 'transform var(--duration-normal) var(--ease-standard), width var(--duration-normal) var(--ease-standard)' : 'none',
        }} />
      ) : null}
      {options.map((o) => {
        const active = o.value === current;
        return (
          <button className="tk-seg"
            key={o.value}
            type="button"
            role="tab"
            aria-selected={active}
            disabled={disabled}
            onClick={() => { setInternal(o.value); if (onChange) onChange(o.value); }}
            style={{
              position: 'relative', display: 'inline-flex', alignItems: 'center', justifyContent: 'center', gap: 6, whiteSpace: 'nowrap',
              flex: fullWidth ? 1 : undefined, height: dims.h, padding: dims.pad, font: dims.font,
              borderRadius: dims.radius, border: 'none', cursor: disabled ? 'not-allowed' : 'pointer',
              background: active && !at ? 'var(--surface-thumb)' : 'transparent',
              color: active ? 'var(--text-primary)' : 'var(--text-secondary)',
              transition: 'var(--transition-control)',
            }}
          >
            {o.icon ? <Icon name={o.icon} size={dims.icon} /> : null}
            {o.label}
            {o.count != null ? <span style={{ color: 'var(--text-tertiary)', fontVariantNumeric: 'tabular-nums' }}>{o.count}</span> : null}
          </button>
        );
      })}
    </div>
  );
}
