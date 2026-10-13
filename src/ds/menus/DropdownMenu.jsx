import React from 'react';
import { Icon } from '../icon/Icon.jsx';

/** Contextual action menu. Items are { label, icon, shortcut, tone, disabled } or { separator: true }. */
export function DropdownMenu({
  trigger,
  items = [],
  align = 'left',
  open: controlledOpen,
  width = 208,
  onSelect,
  style = {},
}) {
  const [open, setOpen] = React.useState(false);
  const [active, setActive] = React.useState(-1);
  const isOpen = controlledOpen !== undefined ? controlledOpen : open;
  const ref = React.useRef(null);

  React.useEffect(() => {
    if (!isOpen || controlledOpen !== undefined) return;
    const away = (e) => { if (ref.current && !ref.current.contains(e.target)) setOpen(false); };
    document.addEventListener('mousedown', away);
    return () => document.removeEventListener('mousedown', away);
  }, [isOpen, controlledOpen]);

  return (
    <div ref={ref} style={{ position: 'relative', display: 'inline-flex', ...style }}>
      <span onClick={() => setOpen(!open)}>{trigger}</span>
      {isOpen ? (
        <div
          role="menu"
          className="tk-anim-pop"
          style={{
            position: 'absolute', top: '100%', [align === 'right' ? 'right' : 'left']: 0,
            zIndex: 'var(--z-dropdown)', width, marginTop: 6, padding: 4,
            background: 'var(--surface-default)', border: '1px solid var(--border-subtle)',
            borderRadius: 'var(--radius-xl)', boxShadow: 'var(--shadow-popover)',
          }}
        >
          {items.map((it, i) => it.separator ? (
            <div key={'sep' + i} style={{ height: 1, background: 'var(--border-subtle)', margin: '4px 6px' }} />
          ) : it.section ? (
            <div key={'sec' + i} style={{ padding: '6px 9px 3px', font: 'var(--type-eyebrow)', letterSpacing: 'var(--tracking-caps)', textTransform: 'uppercase', color: 'var(--text-tertiary)' }}>{it.section}</div>
          ) : (
            <button
              key={it.label + i}
              type="button"
              role="menuitem"
              disabled={it.disabled}
              onMouseEnter={() => setActive(i)}
              onMouseLeave={() => setActive(-1)}
              onClick={() => { setOpen(false); if (onSelect) onSelect(it); }}
              style={{
                display: 'flex', alignItems: 'center', gap: 9, width: '100%', padding: '7px 9px',
                border: 'none', borderRadius: 'var(--radius-md)', textAlign: 'left',
                background: active === i && !it.disabled ? (it.tone === 'danger' ? 'var(--surface-danger-subtle)' : 'var(--surface-hover)') : 'transparent',
                color: it.disabled ? 'var(--text-disabled)' : it.tone === 'danger' ? 'var(--text-danger)' : 'var(--text-primary)',
                font: 'var(--type-body-sm)', cursor: it.disabled ? 'not-allowed' : 'pointer',
                transition: 'var(--transition-control)',
              }}
            >
              {it.icon ? <Icon name={it.icon} size={15} color={it.tone === 'danger' ? 'var(--text-danger)' : 'var(--text-tertiary)'} /> : null}
              <span style={{ flex: 1 }}>{it.label}</span>
              {it.shortcut ? <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{it.shortcut}</span> : null}
            </button>
          ))}
        </div>
      ) : null}
    </div>
  );
}
