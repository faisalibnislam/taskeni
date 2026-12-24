import React from 'react';
import { Icon } from '../icon/Icon.jsx';
import { BoardIcon } from '../icon/BoardIcon.jsx';
import { Checkbox } from './Checkbox.jsx';
import { menuPanelStyle, menuItemStyle } from './Select.jsx';
import { Floating, isInside } from '../overlays/Floating.jsx';

/** Multi-select with removable chips in the trigger. Options are { value, label, color, board }; `board`
    ({ id, icon, color }) shows that board's colour tile. */
export function MultiSelect({
  options = [],
  value,
  defaultValue = [],
  placeholder = 'Select options',
  label,
  max,
  disabled = false,
  onChange,
  style = {},
}) {
  const [open, setOpen] = React.useState(false);
  const [hover, setHover] = React.useState(false);
  const [active, setActive] = React.useState(-1);
  const [internal, setInternal] = React.useState(defaultValue);
  const selected = value !== undefined ? value : internal;
  const ref = React.useRef(null);
  const trigger = React.useRef(null);
  const panel = React.useRef(null);

  const commit = (next) => { setInternal(next); if (onChange) onChange(next); };
  const toggle = (v) => {
    if (selected.includes(v)) commit(selected.filter((x) => x !== v));
    else if (!max || selected.length < max) commit(selected.concat([v]));
  };

  const onKey = (e) => {
    if (disabled || e.target !== e.currentTarget) return;
    if (e.key === 'ArrowDown') { e.preventDefault(); if (!open) { setOpen(true); setActive(0); } else setActive((i) => Math.min(options.length - 1, i + 1)); }
    else if (e.key === 'ArrowUp') { e.preventDefault(); setActive((i) => Math.max(0, i - 1)); }
    else if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); if (!open) setOpen(true); else if (options[active]) toggle(options[active].value); }
    else if (e.key === 'Tab') setOpen(false);
    else if (e.key === 'Backspace' && selected.length) commit(selected.slice(0, -1));
  };

  React.useEffect(() => {
    if (!open) return undefined;
    const away = (e) => { if (!isInside(e, ref, panel)) setOpen(false); };
    document.addEventListener('mousedown', away);
    return () => document.removeEventListener('mousedown', away);
  }, [open]);

  return (
    <div ref={ref} style={{ position: 'relative', width: '100%', maxWidth: 300, ...style }}>
      {label ? <label style={{ display: 'block', marginBottom: 8, font: 'var(--type-label)', color: 'var(--text-secondary)' }}>{label}</label> : null}
      <div
        ref={trigger}
        role="combobox"
        tabIndex={disabled ? -1 : 0}
        aria-haspopup="listbox"
        aria-expanded={open}
        aria-label={label || placeholder}
        onMouseEnter={() => setHover(true)}
        onMouseLeave={() => setHover(false)}
        onKeyDown={onKey}
        onClick={() => { if (disabled) return; setActive(-1); setOpen(!open); }}
        style={{
          display: 'flex', alignItems: 'center', flexWrap: 'wrap', gap: 4,
          minHeight: 'var(--control-height-lg)', padding: selected.length ? '3px 11px 3px 4px' : '0 11px 0 12px',
          borderRadius: 'var(--radius-lg)', background: disabled ? 'var(--surface-muted)' : 'var(--surface-default)',
          border: '1px solid ' + (open ? 'var(--border-accent)' : hover && !disabled ? 'var(--border-strong)' : 'var(--border-default)'),
          boxShadow: open ? 'var(--focus-ring)' : 'var(--shadow-xs)',
          cursor: disabled ? 'not-allowed' : 'pointer', transition: 'var(--transition-control)',
        }}
      >
        {selected.length === 0 ? (
          <span style={{ flex: 1, font: 'var(--type-body-sm)', color: 'var(--text-placeholder)' }}>{placeholder}</span>
        ) : (
          selected.map((v) => {
            const o = options.find((x) => x.value === v) || { label: v };
            return (
              <span key={v} style={{
                display: 'inline-flex', alignItems: 'center', gap: 4, padding: '3px 4px 3px 8px',
                borderRadius: 'var(--radius-xs)', background: 'var(--surface-muted)',
                font: 'var(--type-label-sm)', color: 'var(--text-primary)',
              }}>
                {o.board ? <BoardIcon board={o.board} size="xs" /> : o.color ? <span style={{ width: 6, height: 6, borderRadius: '50%', background: o.color }} /> : null}
                {o.label}
                <span
                  role="button"
                  aria-label={'Remove ' + o.label}
                  onClick={(e) => { e.stopPropagation(); commit(selected.filter((x) => x !== v)); }}
                  style={{ display: 'flex', padding: 1, color: 'var(--text-tertiary)' }}
                >
                  <Icon name="x" size={12} />
                </span>
              </span>
            );
          })
        )}
        <Icon name="chevron-down" size={15} color="var(--text-tertiary)" style={{ marginLeft: 'auto', transform: open ? 'rotate(180deg)' : 'none', transition: 'transform var(--duration-fast) var(--ease-standard)' }} />
      </div>
      <Floating ref={panel} anchorRef={trigger} open={open} onClose={() => setOpen(false)} matchWidth maxHeight={264} role="listbox" aria-multiselectable="true" style={menuPanelStyle}>
          {options.map((o, i) => (
            <div key={o.value} role="option" aria-selected={selected.includes(o.value)} onMouseEnter={() => setActive(i)} onClick={() => toggle(o.value)} style={menuItemStyle(active === i)}>
              <Checkbox size="sm" checked={selected.includes(o.value)} onChange={() => toggle(o.value)} ariaLabel={String(o.label)} />
              {o.board ? <BoardIcon board={o.board} size="xs" /> : o.color ? <span style={{ width: 8, height: 8, borderRadius: '50%', background: o.color }} /> : null}
              <span style={{ flex: 1 }}>{o.label}</span>
            </div>
          ))}
          {max ? <div style={{ padding: '8px 8px', font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{selected.length} of {max} selected</div> : null}
      </Floating>
    </div>
  );
}
