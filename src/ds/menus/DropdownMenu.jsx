import React from 'react';
import { Icon } from '../icon/Icon.jsx';
import { Floating, isInside } from '../overlays/Floating.jsx';
import { focusAnchor, useTrigger } from '../overlays/useTrigger.js';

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
  const anchor = React.useRef(null);
  const panel = React.useRef(null);
  const anchorId = React.useId();
  // When some items have an icon, the rest keep its space, so every label starts on the same line.
  const icons = items.some((it) => it.icon);
  const rows = () => Array.from(panel.current ? panel.current.querySelectorAll('[role="menuitem"]:not(:disabled)') : []);
  const focusTrigger = () => focusAnchor(anchor);
  const triggerProps = useTrigger({ anchor, open: isOpen, setOpen, popup: 'menu' });

  // Opened from the keyboard, the menu takes the focus: ↑ ↓ Home End move, Enter picks, a letter jumps.
  React.useEffect(() => {
    if (!isOpen || !anchor.current || !(anchor.current.matches(':focus-visible') || anchor.current.querySelector(':focus-visible'))) return undefined;
    const id = requestAnimationFrame(() => { const r = rows(); if (r[0]) r[0].focus({ preventScroll: true }); });
    return () => cancelAnimationFrame(id);
  }, [isOpen]);
  // A menu taller than its panel fades at the bottom until its last row is in view (hover.css .tk-menu-more).
  React.useEffect(() => {
    if (!isOpen) return undefined;
    let el = null;
    const mark = () => { if (el) el.toggleAttribute('data-more', el.scrollHeight - el.scrollTop - el.clientHeight > 6); };
    const id = requestAnimationFrame(() => { el = panel.current; if (el) { mark(); el.addEventListener('scroll', mark, { passive: true }); } });
    return () => { cancelAnimationFrame(id); if (el) el.removeEventListener('scroll', mark); };
  }, [isOpen, items.length]);
  const onMenuKey = (e) => {
    const r = rows();
    const i = r.indexOf(document.activeElement);
    const to = e.key === 'ArrowDown' ? (i + 1) % r.length : e.key === 'ArrowUp' ? (i - 1 + r.length) % r.length : e.key === 'Home' ? 0 : e.key === 'End' ? r.length - 1
      : e.key.length === 1 && /\S/.test(e.key) && !e.metaKey && !e.ctrlKey ? r.findIndex((x, j) => j > i && x.textContent.trim().toLowerCase().startsWith(e.key.toLowerCase())) : -2;
    if (e.key === 'Tab') { e.preventDefault(); setOpen(false); focusTrigger(); return; }
    if (to === -2) return;
    e.preventDefault(); e.stopPropagation();
    if (r[to]) r[to].focus();
  };

  React.useEffect(() => {
    if (!isOpen || controlledOpen !== undefined) return;
    const away = (e) => { if (!isInside(e, ref, panel)) setOpen(false); };
    document.addEventListener('mousedown', away);
    return () => document.removeEventListener('mousedown', away);
  }, [isOpen, controlledOpen]);

  return (
    <div ref={ref} style={{ position: 'relative', display: 'inline-flex', ...style }}>
      <span ref={anchor} id={anchorId} {...triggerProps} style={{ display: 'inline-flex', width: '100%' }}>{trigger}</span>
      <Floating
        ref={panel}
        anchorRef={anchor}
        open={isOpen}
        onClose={controlledOpen !== undefined ? undefined : () => { const had = panel.current && panel.current.contains(document.activeElement); setOpen(false); if (had) focusTrigger(); }}
        onKeyDown={onMenuKey}
        role="menu"
        aria-labelledby={anchorId}
        align={align === 'right' ? 'end' : 'start'}
        width={width}
        maxHeight={600}
        style={{
            overflowY: 'auto', padding: 4,
            background: 'var(--surface-default)', border: '1px solid var(--border-subtle)',
            borderRadius: 'var(--radius-3xl)', boxShadow: 'var(--shadow-popover)',
          }}
      >
          {items.map((it, i) => it.separator ? (
            <div key={'sep' + i} style={{ height: 1, background: 'var(--border-subtle)', margin: '4px 10px' }} />
          ) : it.section ? (
            <div key={'sec' + i} style={{ padding: '8px 10px 4px', font: 'var(--type-eyebrow)', letterSpacing: 'var(--tracking-caps)', textTransform: 'uppercase', color: 'var(--text-tertiary)' }}>{it.section}</div>
          ) : (
            <button
              key={it.label + i}
              type="button"
              role="menuitem"
              disabled={it.disabled}
              onFocus={() => setActive(i)}
              onBlur={() => setActive(-1)}
              onMouseEnter={() => setActive(i)}
              onMouseLeave={() => setActive(-1)}
              onClick={(e) => { const keyed = e.detail === 0; setOpen(false); if (keyed) focusTrigger(); if (onSelect) onSelect(it); }}
              style={{
                display: 'flex', alignItems: 'center', gap: 10, width: '100%', minHeight: 34, padding: '7px 10px',
                border: 'none', borderRadius: 'var(--radius-md)', textAlign: 'left',
                background: active === i && !it.disabled ? (it.tone === 'danger' ? 'var(--surface-danger-subtle)' : 'var(--surface-hover)') : 'transparent',
                color: it.disabled ? 'var(--text-disabled)' : it.tone === 'danger' ? 'var(--text-danger)' : 'var(--text-primary)',
                font: 'var(--type-body-sm)', cursor: it.disabled ? 'not-allowed' : 'pointer',
                transition: 'var(--transition-control)',
              }}
            >
              {it.icon ? <Icon name={it.icon} size={15} color={it.tone === 'danger' ? 'var(--text-danger)' : active === i && !it.disabled ? 'var(--text-primary)' : 'var(--text-tertiary)'} /> : icons && typeof it.label === 'string' ? <span aria-hidden="true" style={{ width: 15, flex: '0 0 auto' }} /> : null}
              <span style={{ flex: 1 }}>{it.label}</span>
              {it.shortcut ? <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{it.shortcut}</span> : null}
            </button>
          ))}
          <div aria-hidden="true" className="tk-menu-more" />
      </Floating>
    </div>
  );
}
