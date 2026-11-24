import React from 'react';
import { Icon } from '../icon/Icon.jsx';
import { FieldMessage } from './FieldMessage.jsx';

export const fieldShellSizes = {
  md: { height: 'var(--control-height-lg)', font: 'var(--weight-regular) var(--text-md)/1 var(--font-core)', radius: 'var(--radius-lg)', padX: 12, icon: 16 },
  lg: { height: 'var(--control-height-xl)', font: 'var(--weight-regular) var(--text-base)/1 var(--font-core)', radius: 'var(--radius-xl)', padX: 14, icon: 18 },
};

/** Shared visual shell for inputs, selects, and search fields. */
export function fieldShellStyle({ size = 'md', focused, invalid, disabled, hover }) {
  const s = fieldShellSizes[size] || fieldShellSizes.md;
  return {
    display: 'flex',
    alignItems: 'center',
    gap: 8,
    width: '100%',
    height: s.height,
    padding: '0 ' + s.padX + 'px',
    borderRadius: s.radius,
    background: disabled ? 'var(--surface-muted)' : 'var(--surface-default)',
    border: '1px solid ' + (invalid ? 'var(--border-danger)' : focused ? 'var(--border-accent)' : hover && !disabled ? 'var(--border-strong)' : 'var(--border-default)'),
    boxShadow: focused ? (invalid ? 'var(--focus-ring-danger)' : 'var(--focus-ring)') : 'var(--shadow-xs)',
    color: disabled ? 'var(--text-disabled)' : 'var(--text-primary)',
    font: s.font,
    cursor: disabled ? 'not-allowed' : 'text',
    transition: 'var(--transition-control)',
  };
}

export function Input({
  label,
  hint,
  error,
  size = 'md',
  value,
  defaultValue,
  placeholder,
  iconLeft,
  suffix,
  disabled = false,
  required = false,
  onChange,
  id,
  style = {},
  ...rest
}) {
  const [focused, setFocused] = React.useState(false);
  const [hover, setHover] = React.useState(false);
  const s = fieldShellSizes[size] || fieldShellSizes.md;
  const autoId = React.useId();
  const fieldId = id || autoId;

  return (
    <div style={{ width: '100%', ...style }}>
      {label ? (
        <label htmlFor={fieldId} style={{ display: 'block', marginBottom: 8, font: 'var(--type-label)', color: 'var(--text-secondary)' }}>
          {label}{required ? <span style={{ color: 'var(--text-accent)' }}> *</span> : null}
        </label>
      ) : null}
      <div
        data-tk-field=""
        style={fieldShellStyle({ size, focused, invalid: !!error, disabled, hover })}
        onMouseEnter={() => setHover(true)}
        onMouseLeave={() => setHover(false)}
      >
        {iconLeft ? <Icon name={iconLeft} size={s.icon} color="var(--text-tertiary)" /> : null}
        <input
          id={fieldId}
          value={value}
          defaultValue={defaultValue}
          placeholder={placeholder}
          disabled={disabled}
          onChange={onChange}
          onFocus={() => setFocused(true)}
          onBlur={() => setFocused(false)}
          aria-invalid={error ? true : undefined}
          style={{
            // Full height, so a tap anywhere on the field lands in it.
            flex: 1, minWidth: 0, alignSelf: 'stretch', border: 'none', outline: 'none', background: 'transparent',
            font: 'inherit', color: 'inherit', padding: 0,
          }}
          {...rest}
        />
        {suffix ? <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)', whiteSpace: 'nowrap' }}>{suffix}</span> : null}
      </div>
      {error ? <FieldMessage tone="error">{error}</FieldMessage> : hint ? <FieldMessage>{hint}</FieldMessage> : null}
    </div>
  );
}
