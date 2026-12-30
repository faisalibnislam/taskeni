import React from 'react';

export function Switch({
  checked,
  defaultChecked = false,
  label,
  description,
  size = 'md',
  disabled = false,
  ariaLabel,
  onChange,
  style = {},
}) {
  const [internal, setInternal] = React.useState(defaultChecked);
  const [focused, setFocused] = React.useState(false);
  const on = checked !== undefined ? checked : internal;
  const dims = size === 'sm' ? { w: 30, h: 18, knob: 14 } : { w: 38, h: 22, knob: 18 };

  return (
    <label className={disabled ? undefined : 'tk-switch'} style={{ display: 'inline-flex', alignItems: description ? 'flex-start' : 'center', gap: 12, cursor: disabled ? 'not-allowed' : 'pointer', opacity: disabled ? 0.5 : 1, ...style }}>
      <input
        type="checkbox"
        role="switch"
        aria-label={ariaLabel}
        checked={on}
        disabled={disabled}
        onChange={(e) => { setInternal(e.target.checked); if (onChange) onChange(e); }}
        onFocus={(e) => setFocused(e.target.matches(':focus-visible'))}
        onBlur={() => setFocused(false)}
        style={{ position: 'absolute', opacity: 0, width: 0, height: 0 }}
      />
      <span style={{
        position: 'relative', flex: '0 0 auto', width: dims.w, height: dims.h,
        borderRadius: 'var(--radius-pill)',
        background: on ? 'var(--surface-accent)' : 'var(--sage-400)',
        boxShadow: focused ? 'var(--focus-ring)' : 'none',
        transition: 'background-color var(--duration-normal) var(--ease-standard), box-shadow var(--duration-fast) var(--ease-standard)',
      }}>
        <span style={{
          position: 'absolute', top: (dims.h - dims.knob) / 2,
          left: on ? dims.w - dims.knob - (dims.h - dims.knob) / 2 : (dims.h - dims.knob) / 2,
          // Same shape as the track (a rounded rectangle in this skin), inset by the 2px gap.
          width: dims.knob, height: dims.knob, borderRadius: 'calc(var(--radius-pill) - ' + (dims.h - dims.knob) / 2 + 'px)',
          // Off, the dark theme's track is mid-grey, so the knob turns cream there to keep 3:1.
          background: on ? 'var(--surface-default)' : 'light-dark(var(--surface-default), var(--sage-800))',
          boxShadow: '0 1px 2px rgba(26,22,20,.2)',
          transition: 'left var(--duration-normal) var(--ease-standard)',
        }} />
      </span>
      {label || description ? (
        <span>
          {label ? <span style={{ display: 'block', font: 'var(--type-body-sm)', color: 'var(--text-primary)' }}>{label}</span> : null}
          {description ? <span style={{ display: 'block', font: 'var(--type-meta)', color: 'var(--text-tertiary)', marginTop: 2 }}>{description}</span> : null}
        </span>
      ) : null}
    </label>
  );
}
