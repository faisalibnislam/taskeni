import React from 'react';
import { Icon } from '../icon/Icon.jsx';
import { BoardIcon } from '../icon/BoardIcon.jsx';
import { FieldMessage } from './FieldMessage.jsx';
import { Floating, isInside } from '../overlays/Floating.jsx';

/** The look of a dropdown panel. Placement comes from Floating (it's drawn above everything). */
export const menuPanelStyle = {
  padding: 4,
  background: 'var(--surface-default)',
  border: '1px solid var(--border-subtle)',
  borderRadius: 'var(--radius-3xl)',
  boxShadow: 'var(--shadow-popover)',
  overflowY: 'auto',
};

export function menuItemStyle(active, tone) {
  return {
    display: 'flex', alignItems: 'center', gap: 8, width: '100%',
    padding: '8px 8px', borderRadius: 'var(--radius-md)', border: 'none',
    background: active ? 'var(--surface-hover)' : 'transparent',
    color: tone === 'danger' ? 'var(--text-danger)' : 'var(--text-primary)',
    font: 'var(--type-body-sm)', textAlign: 'left', cursor: 'pointer',
    transition: 'var(--transition-control)',
  };
}

/**
 * Single-select dropdown. Options are { value, label, icon, board, hint, description }: a hint sits on the
 * right ("GMT+6"), a description goes under the label; `board` ({ id, icon, color }) leads with
 * that board's colour tile. Long lists (more than 12
 * options, or `searchable`) get a search box; type to filter, ↑ ↓ to move, Enter to pick.
 */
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
  searchable,
  searchPlaceholder = 'Search',
  onChange,
  style = {},
}) {
  const [open, setOpen] = React.useState(false);
  const [hover, setHover] = React.useState(false);
  const [activeIdx, setActiveIdx] = React.useState(-1);
  const [q, setQ] = React.useState('');
  const [internal, setInternal] = React.useState(defaultValue);
  const current = value !== undefined ? value : internal;
  const selected = options.find((o) => o.value === current);
  const ref = React.useRef(null);
  const trigger = React.useRef(null);
  const panel = React.useRef(null);
  const search = React.useRef(null);
  const listId = React.useId();
  const height = size === 'sm' ? 'var(--control-height-md)' : size === 'lg' ? 'var(--control-height-xl)' : 'var(--control-height-lg)';
  const canSearch = searchable !== undefined ? searchable : options.length > 12;
  const hasDescriptions = options.some((o) => o.description);
  const needle = q.trim().toLowerCase();
  const shown = needle
    ? options.filter((o) => (String(o.label) + ' ' + String(o.value) + ' ' + (o.keywords || '')).toLowerCase().replace(/_/g, ' ').includes(needle))
    : options;

  const close = React.useCallback(() => { setOpen(false); setQ(''); setActiveIdx(-1); }, []);
  const choose = (o) => { setInternal(o.value); close(); if (onChange) onChange(o.value); if (trigger.current) trigger.current.focus({ preventScroll: true }); };

  React.useEffect(() => {
    if (!open) return undefined;
    const away = (e) => { if (!isInside(e, ref, panel)) close(); };
    document.addEventListener('mousedown', away);
    return () => document.removeEventListener('mousedown', away);
  }, [open, close]);

  // On open: focus the search box, and show the current choice.
  React.useEffect(() => {
    if (!open) return;
    const id = requestAnimationFrame(() => {
      if (canSearch && search.current) search.current.focus({ preventScroll: true });
      const el = panel.current && panel.current.querySelector('[aria-selected="true"]');
      if (el) el.scrollIntoView({ block: 'nearest' });
    });
    return () => cancelAnimationFrame(id);
  }, [open, canSearch]);

  const onKey = (e) => {
    if (e.key === 'ArrowDown') { e.preventDefault(); if (!open) { setOpen(true); return; } setActiveIdx((i) => Math.min(shown.length - 1, i + 1)); }
    else if (e.key === 'ArrowUp') { e.preventDefault(); setActiveIdx((i) => Math.max(0, i - 1)); }
    else if (e.key === 'Enter' && open) { e.preventDefault(); const o = shown[activeIdx] || (shown.length === 1 ? shown[0] : null); if (o) choose(o); }
  };
  React.useEffect(() => {
    if (activeIdx < 0 || !panel.current) return;
    const el = panel.current.querySelector(`[data-i="${activeIdx}"]`);
    if (el) el.scrollIntoView({ block: 'nearest' });
  }, [activeIdx]);

  return (
    <div ref={ref} style={{ position: 'relative', width: '100%', maxWidth: 260, ...style }}>
      {label ? <label style={{ display: 'block', marginBottom: 8, font: 'var(--type-label)', color: 'var(--text-secondary)' }}>{label}</label> : null}
      <button
        ref={trigger}
        type="button"
        disabled={disabled}
        aria-haspopup="listbox"
        aria-expanded={open}
        aria-controls={open ? listId : undefined}
        onClick={() => (open ? close() : setOpen(true))}
        onKeyDown={onKey}
        onMouseEnter={() => setHover(true)}
        onMouseLeave={() => setHover(false)}
        style={{
          display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 8,
          width: '100%', height, padding: '0 12px 0 12px',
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
          {selected && selected.board ? <BoardIcon board={selected.board} size="xs" /> : selected && selected.icon ? <Icon name={selected.icon} size={15} color="var(--text-tertiary)" /> : null}
          {selected ? selected.label : placeholder}
        </span>
        <Icon name="chevron-down" size={15} color="var(--text-tertiary)" style={{ transform: open ? 'rotate(180deg)' : 'none', transition: 'transform var(--duration-fast) var(--ease-standard)' }} />
      </button>
      <Floating
        ref={panel}
        anchorRef={trigger}
        open={open}
        onClose={close}
        matchWidth
        width={hasDescriptions ? 340 : undefined}
        maxHeight={hasDescriptions ? 420 : canSearch ? 340 : 264}
        style={{ ...menuPanelStyle, padding: 0, display: 'flex', flexDirection: 'column', overflowY: 'hidden' }}
      >
        {canSearch ? (
          <div style={{ padding: 8, borderBottom: '1px solid var(--border-subtle)' }}>
            <input
              ref={search}
              value={q}
              onChange={(e) => { setQ(e.target.value); setActiveIdx(0); }}
              onKeyDown={onKey}
              placeholder={searchPlaceholder}
              aria-label={searchPlaceholder}
              aria-controls={listId}
              style={{ width: '100%', height: 32, padding: '0 12px', border: '1px solid var(--border-default)', borderRadius: 'var(--radius-md)', background: 'var(--surface-default)', color: 'var(--text-primary)', font: 'var(--type-body-sm)' }}
            />
          </div>
        ) : null}
        <div id={listId} role="listbox" data-cut-lines="" style={{ padding: 4, overflowY: 'auto', minHeight: 0, display: 'flex', flexDirection: 'column', gap: 1 }}>
          {shown.map((o, i) => (
            <button
              key={o.value}
              data-i={i}
              type="button"
              role="option"
              aria-selected={o.value === current}
              onMouseEnter={() => setActiveIdx(i)}
              onClick={() => choose(o)}
              style={{
                ...menuItemStyle(activeIdx === i),
                alignItems: o.description ? 'flex-start' : 'center',
                gap: 12,
                padding: o.description ? '9px 10px' : '8px 10px',
                background: activeIdx === i ? 'var(--surface-hover)' : o.value === current ? 'var(--surface-subtle)' : 'transparent',
              }}
            >
              {o.board ? <BoardIcon board={o.board} size="xs" style={o.description ? { marginTop: 2 } : undefined} /> : o.icon ? <Icon name={o.icon} size={15} color="var(--text-tertiary)" style={o.description ? { marginTop: 2 } : undefined} /> : null}
              <span style={{ flex: 1, minWidth: 0 }}>
                <span style={{ display: 'block', font: o.description ? 'var(--weight-medium) var(--text-sm)/1.35 var(--font-core)' : 'inherit', color: 'var(--text-primary)' }}>{o.label}</span>
                {o.description ? <span style={{ display: 'block', marginTop: 2, font: 'var(--type-meta)', lineHeight: 1.45, color: 'var(--text-tertiary)', textWrap: 'pretty' }}>{o.description}</span> : null}
              </span>
              {o.hint ? <span style={{ flex: '0 0 auto', font: 'var(--type-meta)', color: 'var(--text-tertiary)', whiteSpace: 'nowrap' }}>{o.hint}</span> : null}
              <span style={{ flex: '0 0 auto', width: 15, marginTop: o.description ? 2 : 0 }}>
                {o.value === current ? <Icon name="check" size={15} color="var(--accent-primary)" strokeWidth={2} /> : null}
              </span>
            </button>
          ))}
          {!shown.length ? <div style={{ padding: '12px 8px', font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' }}>No matches for “{q.trim()}”</div> : null}
        </div>
      </Floating>
      {error ? <FieldMessage tone="error">{error}</FieldMessage> : hint ? <FieldMessage>{hint}</FieldMessage> : null}
    </div>
  );
}
