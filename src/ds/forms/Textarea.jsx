import React from 'react';
import { FieldMessage } from './FieldMessage.jsx';
import { fieldShellSizes } from './Input.jsx';

export function Textarea({
  label,
  hint,
  error,
  value,
  defaultValue,
  placeholder,
  rows = 4,
  size,
  maxLength,
  disabled = false,
  onChange,
  id,
  style = {},
  ...rest
}) {
  const [focused, setFocused] = React.useState(false);
  const [hover, setHover] = React.useState(false);
  const [count, setCount] = React.useState((value || defaultValue || '').length);
  const autoId = React.useId();
  const fieldId = id || autoId;
  // With a size, the text matches an Input of that size: same font, same inset.
  const s = fieldShellSizes[size];

  return (
    <div style={{ width: '100%', ...style }}>
      {label ? (
        <label htmlFor={fieldId} style={{ display: 'block', marginBottom: 8, font: 'var(--type-label)', color: 'var(--text-secondary)' }}>{label}</label>
      ) : null}
      <textarea
        id={fieldId}
        rows={rows}
        value={value}
        defaultValue={defaultValue}
        placeholder={placeholder}
        disabled={disabled}
        maxLength={maxLength}
        onChange={(e) => { setCount(e.target.value.length); if (onChange) onChange(e); }}
        onFocus={() => setFocused(true)}
        onBlur={() => setFocused(false)}
        onMouseEnter={() => setHover(true)}
        onMouseLeave={() => setHover(false)}
        aria-invalid={error ? true : undefined}
        style={{
          display: 'block', width: '100%', padding: '12px ' + (s ? s.padX : 12) + 'px', resize: 'vertical',
          borderRadius: 'var(--radius-xl)',
          background: disabled ? 'var(--surface-muted)' : 'var(--surface-default)',
          border: '1px solid ' + (error ? 'var(--border-danger)' : focused ? 'var(--border-accent)' : hover && !disabled ? 'var(--border-strong)' : 'var(--border-default)'),
          boxShadow: focused ? (error ? 'var(--focus-ring-danger)' : 'var(--focus-ring)') : 'var(--shadow-xs)',
          font: s ? s.font.replace('/1 ', '/1.45 ') : 'var(--type-body-sm)', color: disabled ? 'var(--text-disabled)' : 'var(--text-primary)',
          outline: 'none', transition: 'var(--transition-control)',
        }}
        {...rest}
      />
      <div style={{ display: 'flex', justifyContent: 'space-between', gap: 12 }}>
        <div>{error ? <FieldMessage tone="error">{error}</FieldMessage> : hint ? <FieldMessage>{hint}</FieldMessage> : null}</div>
        {maxLength ? <FieldMessage style={{ whiteSpace: 'nowrap' }}>{count}/{maxLength}</FieldMessage> : null}
      </div>
    </div>
  );
}
