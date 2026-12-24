import React from 'react';
import { Icon } from '../icon/Icon.jsx';
import { fieldShellStyle, fieldShellSizes } from './Input.jsx';

export function SearchField({
  value,
  defaultValue,
  placeholder = 'Search',
  size = 'md',
  shortcut,
  disabled = false,
  onChange,
  onClear,
  style = {},
  ...rest
}) {
  const [focused, setFocused] = React.useState(false);
  const [hover, setHover] = React.useState(false);
  const [internal, setInternal] = React.useState(defaultValue || '');
  const text = value !== undefined ? value : internal;
  const s = fieldShellSizes[size] || fieldShellSizes.md;

  return (
    <div
      data-tk-field=""
      // The shortcut chip sits as far from the right edge as from the top and bottom.
      style={{ ...fieldShellStyle({ size, focused, disabled, hover }), maxWidth: 320, ...(shortcut && !text ? { paddingRight: 8 } : null), ...style }}
      onMouseEnter={() => setHover(true)}
      onMouseLeave={() => setHover(false)}
    >
      <Icon name="search" size={s.icon} color="var(--text-tertiary)" />
      <input
        type="search"
        value={text}
        placeholder={placeholder}
        disabled={disabled}
        onChange={(e) => { setInternal(e.target.value); if (onChange) onChange(e); }}
        onFocus={() => setFocused(true)}
        onBlur={() => setFocused(false)}
        style={{ flex: 1, minWidth: 0, alignSelf: 'stretch', border: 'none', outline: 'none', background: 'transparent', font: 'inherit', color: 'inherit', padding: 0, appearance: 'none', WebkitAppearance: 'none' }}
        {...rest}
      />
      {text ? (
        <button
          type="button"
          aria-label="Clear search"
          onClick={() => { setInternal(''); if (onClear) onClear(); }}
          style={{ display: 'flex', flex: '0 0 auto', border: 'none', background: 'transparent', padding: 4, marginRight: -4, cursor: 'pointer', color: 'var(--text-tertiary)', borderRadius: 'var(--radius-sm)' }}
        >
          <Icon name="x" size={14} />
        </button>
      ) : shortcut ? (
        <span style={{
          padding: '2px 8px', borderRadius: 'var(--radius-sm)', background: 'var(--surface-muted)',
          color: 'var(--text-tertiary)', font: 'var(--weight-medium) var(--text-2xs)/1.4 var(--font-core)',
        }}>{shortcut}</span>
      ) : null}
    </div>
  );
}
