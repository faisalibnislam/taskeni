import React from 'react';
import { Icon } from '../icon/Icon.jsx';

export function Checkbox({
  checked,
  defaultChecked = false,
  indeterminate = false,
  label,
  description,
  disabled = false,
  invalid = false,
  ariaLabel,
  size = 'md',
  onChange,
  style = {},
}) {
  const [internal, setInternal] = React.useState(defaultChecked);
  const [focused, setFocused] = React.useState(false);
  const [hover, setHover] = React.useState(false);
  const on = checked !== undefined ? checked : internal;
  const box = size === 'sm' ? 15 : 18;
  const marked = on || indeterminate;

  return (
    // Ticking a box in a clickable row is only that: the row doesn't open too.
    <label
      onClick={(e) => e.stopPropagation()}
      onMouseEnter={() => setHover(true)}
      onMouseLeave={() => setHover(false)}
      style={{
        display: 'inline-flex', alignItems: description ? 'flex-start' : 'center', gap: 8,
        cursor: disabled ? 'not-allowed' : 'pointer', opacity: disabled ? 0.5 : 1, ...style,
      }}
    >
      <input
        type="checkbox"
        aria-label={ariaLabel}
        checked={on}
        disabled={disabled}
        onChange={(e) => { setInternal(e.target.checked); if (onChange) onChange(e); }}
        onFocus={(e) => setFocused(e.target.matches(':focus-visible'))}
        onBlur={() => setFocused(false)}
        style={{ position: 'absolute', opacity: 0, width: 0, height: 0 }}
      />
      <span style={{
        display: 'inline-flex', alignItems: 'center', justifyContent: 'center', flex: '0 0 auto',
        width: box, height: box, marginTop: description ? 1 : 0,
        borderRadius: size === 'sm' ? 'var(--radius-xs)' : 'var(--radius-sm)',
        background: marked ? 'var(--surface-accent)' : 'var(--surface-default)',
        border: '1px solid ' + (invalid ? 'var(--border-danger)' : marked ? 'var(--surface-accent)' : hover && !disabled ? 'var(--text-secondary)' : 'var(--border-control)'),
        boxShadow: focused ? 'var(--focus-ring)' : 'none',
        transition: 'var(--transition-control)',
      }}>
        {indeterminate ? (
          <span style={{ width: box - 8, height: 1.5, background: 'var(--text-inverse)', borderRadius: 1 }} />
        ) : on ? (
          <Icon name="check" size={box - 6} color="var(--text-inverse)" strokeWidth={2.25} />
        ) : null}
      </span>
      {label || description ? (
        <span style={{ display: 'block' }}>
          {label ? <span style={{ display: 'block', font: 'var(--type-body-sm)', color: 'var(--text-primary)' }}>{label}</span> : null}
          {description ? <span style={{ display: 'block', font: 'var(--type-meta)', color: 'var(--text-tertiary)', marginTop: 2 }}>{description}</span> : null}
        </span>
      ) : null}
    </label>
  );
}
