import React from 'react';
import { Icon } from '../icon/Icon.jsx';
import { FieldMessage } from './FieldMessage.jsx';

export const menuPanelStyle = {
  position: 'absolute',
  zIndex: 'var(--z-dropdown)',
  minWidth: '100%',
  marginTop: 6,
  padding: 4,
  background: 'var(--surface-default)',
  border: '1px solid var(--border-subtle)',
  borderRadius: 'var(--radius-xl)',
  boxShadow: 'var(--shadow-popover)',
  maxHeight: 264,
  overflowY: 'auto',
};

export function menuItemStyle(active, tone) {
  return {
    display: 'flex', alignItems: 'center', gap: 8, width: '100%',
    padding: '7px 9px', borderRadius: 'var(--radius-md)', border: 'none',
    background: active ? 'var(--surface-hover)' : 'transparent',
    color: tone === 'danger' ? 'var(--text-danger)' : 'var(--text-primary)',
    font: 'var(--type-body-sm)', textAlign: 'left', cursor: 'pointer',
    transition: 'var(--transition-control)',
  };
}

/** Single-select dropdown. Options are { value, label, icon, hint }. */
export function Select({
  options = [],
  value,
  defaultValue,
  placeholder = 'Select',
  label,
  hint,
  error,
  size = 'md',
  disabled = false,
  onChange,
  style = {},
}) {
  const [open, setOpen] = React.useState(false);
  const [hover, setHover] = React.useState(false);
  const [activeIdx, setActiveIdx] = React.useState(-1);
  const [internal, setInternal] = React.useState(defaultValue);
  const current = value !== undefined ? value : internal;
  const selected = options.find((o) => o.value === current);
  const ref = React.useRef(null);
  const height = size === 'sm' ? 'var(--control-height-md)' : size === 'lg' ? 'var(--control-height-xl)' : 'var(--control-height-lg)';

  React.useEffect(() => {
    if (!open) return;
    const away = (e) => { if (ref.current && !ref.current.contains(e.target)) setOpen(false); };
    document.addEventListener('mousedown', away);
    return () => document.removeEventListener('mousedown', away);
  }, [open]);

  return (
    <div ref={ref} style={{ position: 'relative', width: '100%', maxWidth: 260, ...style }}>
      {label ? <label style={{ display: 'block', marginBottom: 6, font: 'var(--type-label)', color: 'var(--text-secondary)' }}>{label}</label> : null}
      <button
        type="button"
        disabled={disabled}
        aria-haspopup="listbox"
        aria-expanded={open}
        onClick={() => setOpen(!open)}
        onMouseEnter={() => setHover(true)}
        onMouseLeave={() => setHover(false)}
        style={{
          display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 8,
          width: '100%', height, padding: '0 10px 0 12px',
          borderRadius: 'var(--radius-lg)',
          background: disabled ? 'var(--surface-muted)' : 'var(--surface-default)',
          border: '1px solid ' + (error ? 'var(--border-danger)' : open ? 'var(--border-accent)' : hover && !disabled ? 'var(--border-strong)' : 'var(--border-default)'),
          boxShadow: open ? 'var(--focus-ring)' : 'var(--shadow-xs)',
          font: 'var(--type-body-sm)',
          color: disabled ? 'var(--text-disabled)' : selected ? 'var(--text-primary)' : 'var(--text-placeholder)',
          cursor: disabled ? 'not-allowed' : 'pointer', transition: 'var(--transition-control)',
        }}
      >
        <span style={{ display: 'flex', alignItems: 'center', gap: 8, overflow: 'hidden', whiteSpace: 'nowrap', textOverflow: 'ellipsis' }}>
          {selected && selected.icon ? <Icon name={selected.icon} size={15} color="var(--text-tertiary)" /> : null}
          {selected ? selected.label : placeholder}
        </span>
        <Icon name="chevron-down" size={15} color="var(--text-tertiary)" style={{ transform: open ? 'rotate(180deg)' : 'none', transition: 'transform var(--duration-fast) var(--ease-standard)' }} />
      </button>
      {open ? (
        <div role="listbox" className="tk-anim-pop" style={menuPanelStyle}>
          {options.map((o, i) => (
            <button
              key={o.value}
              type="button"
              role="option"
              aria-selected={o.value === current}
              onMouseEnter={() => setActiveIdx(i)}
              onClick={() => { setInternal(o.value); setOpen(false); if (onChange) onChange(o.value); }}
              style={menuItemStyle(activeIdx === i)}
            >
              {o.icon ? <Icon name={o.icon} size={15} color="var(--text-tertiary)" /> : null}
              <span style={{ flex: 1 }}>{o.label}</span>
              {o.hint ? <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{o.hint}</span> : null}
              {o.value === current ? <Icon name="check" size={15} color="var(--accent-primary)" strokeWidth={2} /> : null}
            </button>
          ))}
        </div>
      ) : null}
      {error ? <FieldMessage tone="error">{error}</FieldMessage> : hint ? <FieldMessage>{hint}</FieldMessage> : null}
    </div>
  );
}
