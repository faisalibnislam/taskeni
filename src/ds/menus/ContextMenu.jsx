import React from 'react';
import { Icon } from '../icon/Icon.jsx';
import { safeInsets } from '../overlays/safeArea.js';

/*
 * The right-click menu: the same items and look as DropdownMenu, opened at a point. Items are
 * { label, icon, shortcut, tone, disabled, onSelect, submenu } or { separator: true } or
 * { section: 'Title' }. Keyboard: ↑ ↓ to move, → to open a submenu, ← or Esc to go back,
 * Enter or Space to choose, Home and End, and a letter to jump. It stays inside the window,
 * and closes on a click elsewhere, a scroll, a resize, or when the window loses focus.
 */

const MARGIN = 8;

function useFit(ref, x, y, deps) {
  const [pos, setPos] = React.useState({ left: x, top: y, ready: false });
  React.useLayoutEffect(() => {
    const el = ref.current;
    if (!el) return;
    const r = el.getBoundingClientRect();
    const vw = window.innerWidth, vh = window.innerHeight;
    // Clear of the notch, home indicator and a Duo's side column too (edge-to-edge page).
    const safe = safeInsets();
    const minL = MARGIN + safe.left, maxR = vw - MARGIN - safe.right, minT = MARGIN + safe.top, maxB = vh - MARGIN - safe.bottom;
    let left = Math.max(x, minL), top = Math.max(y, minT);
    if (left + r.width > maxR) left = Math.max(minL, maxR - r.width);
    if (top + r.height > maxB) top = Math.max(minT, maxB - r.height);
    setPos({ left, top, ready: true });
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, deps);
  return pos;
}

const usable = (it) => it && !it.separator && !it.section && !it.disabled;

function MenuList({ items, x, y, onChoose, onBack, depth, autoFocus }) {
  const ref = React.useRef(null);
  const [active, setActive] = React.useState(-1);
  const [sub, setSub] = React.useState(null); // { index, x, y }
  const hoverTimer = React.useRef(0);
  const pos = useFit(ref, x, y, [x, y, items]);

  // Focus once it's placed and visible (a hidden element can't take focus).
  React.useEffect(() => { if (autoFocus && pos.ready && ref.current) ref.current.focus({ preventScroll: true }); }, [autoFocus, pos.ready]);
  React.useEffect(() => () => clearTimeout(hoverTimer.current), []);

  const openSub = (i, viaKey) => {
    const btn = ref.current && ref.current.querySelector(`[data-i="${i}"]`);
    if (!btn) return;
    const r = btn.getBoundingClientRect();
    const right = r.right + 2;
    const fitsRight = right + 220 < window.innerWidth;
    setSub({ index: i, x: fitsRight ? right : Math.max(MARGIN, r.left - 222), y: r.top - 5, viaKey });
  };
  const step = (dir) => {
    if (!items.some(usable)) return;
    let i = active;
    for (let n = 0; n < items.length; n++) {
      i = (i + dir + items.length) % items.length;
      if (usable(items[i])) { setActive(i); return; }
    }
  };
  const choose = (it, i) => {
    if (!usable(it)) return;
    if (it.submenu) { setActive(i); openSub(i, true); return; }
    onChoose(it);
  };
  const onKey = (e) => {
    if (sub) return; // the open submenu handles keys
    const k = e.key;
    if (k === 'ArrowDown') { e.preventDefault(); step(1); }
    else if (k === 'ArrowUp') { e.preventDefault(); step(-1); }
    else if (k === 'Home') { e.preventDefault(); setActive(-1); setTimeout(() => step(1)); }
    else if (k === 'End') { e.preventDefault(); setActive(items.length); setTimeout(() => step(-1)); }
    else if (k === 'ArrowRight') { e.preventDefault(); if (items[active] && items[active].submenu) openSub(active, true); }
    else if (k === 'ArrowLeft') { e.preventDefault(); if (depth > 0) onBack(); }
    else if (k === 'Escape') { e.preventDefault(); e.stopPropagation(); onBack(); }
    else if (k === 'Enter' || k === ' ') { e.preventDefault(); if (items[active]) choose(items[active], active); }
    else if (k === 'Tab') { e.preventDefault(); step(e.shiftKey ? -1 : 1); }
    else if (k.length === 1 && /\S/.test(k)) {
      const ch = k.toLowerCase();
      const n = items.length;
      for (let j = 1; j <= n; j++) {
        const i = (active + j) % n;
        const it = items[i];
        if (usable(it) && typeof it.label === 'string' && it.label.toLowerCase().startsWith(ch)) { setActive(i); break; }
      }
    }
  };

  return (
    <>
      <div
        ref={ref}
        role="menu"
        tabIndex={-1}
        aria-orientation="vertical"
        className="tk-anim-pop"
        onKeyDown={onKey}
        onContextMenu={(e) => e.preventDefault()}
        style={{
          position: 'fixed', left: pos.left, top: pos.top, visibility: pos.ready ? 'visible' : 'hidden',
          zIndex: 2147483000 + depth, minWidth: 200, maxWidth: 320, maxHeight: `calc(100dvh - ${MARGIN * 2}px - env(safe-area-inset-top, 0px) - env(safe-area-inset-bottom, 0px))`, overflowY: 'auto',
          padding: 4, outline: 'none',
          background: 'var(--surface-default)', border: '1px solid var(--border-subtle)',
          borderRadius: 'var(--radius-3xl)', boxShadow: 'var(--shadow-popover)',
        }}
      >
        {items.map((it, i) => it.separator ? (
          <div key={'sep' + i} role="separator" style={{ height: 1, background: 'var(--border-subtle)', margin: '4px 8px' }} />
        ) : it.section ? (
          <div key={'sec' + i} style={{ padding: '8px 8px 3px', font: 'var(--type-eyebrow)', letterSpacing: 'var(--tracking-caps)', textTransform: 'uppercase', color: 'var(--text-tertiary)' }}>{it.section}</div>
        ) : (
          <button
            key={(typeof it.label === 'string' ? it.label : 'item') + i}
            data-i={i}
            type="button"
            role="menuitem"
            tabIndex={-1}
            aria-disabled={it.disabled || undefined}
            aria-haspopup={it.submenu ? 'menu' : undefined}
            aria-expanded={it.submenu ? !!(sub && sub.index === i) : undefined}
            onMouseEnter={() => {
              setActive(i);
              clearTimeout(hoverTimer.current);
              if (it.submenu && !it.disabled) hoverTimer.current = setTimeout(() => openSub(i, false), 120);
              else if (sub) hoverTimer.current = setTimeout(() => setSub(null), 160);
            }}
            onClick={() => choose(it, i)}
            style={{
              display: 'flex', alignItems: 'center', gap: 8, width: '100%', padding: '8px 8px',
              border: 'none', borderRadius: 'var(--radius-md)', textAlign: 'left',
              background: active === i && !it.disabled ? (it.tone === 'danger' ? 'var(--surface-danger-subtle)' : 'var(--surface-hover)') : 'transparent',
              color: it.disabled ? 'var(--text-disabled)' : it.tone === 'danger' ? 'var(--text-danger)' : 'var(--text-primary)',
              font: 'var(--type-body-sm)', cursor: it.disabled ? 'default' : 'pointer', outline: 'none',
            }}
          >
            <span style={{ width: 15, display: 'inline-flex', flex: '0 0 auto' }}>
              {it.icon ? <Icon name={it.icon} size={15} color={it.disabled ? 'var(--text-disabled)' : it.tone === 'danger' ? 'var(--text-danger)' : 'var(--text-tertiary)'} /> : null}
            </span>
            <span style={{ flex: 1, minWidth: 0, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{it.label}</span>
            {it.shortcut ? <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)', flex: '0 0 auto' }}>{it.shortcut}</span> : null}
            {it.submenu ? <Icon name="chevron-right" size={14} color="var(--text-tertiary)" /> : null}
          </button>
        ))}
      </div>
      {sub && items[sub.index] && items[sub.index].submenu ? (
        <MenuList
          key={sub.index}
          items={items[sub.index].submenu}
          x={sub.x}
          y={sub.y}
          depth={depth + 1}
          autoFocus={sub.viaKey}
          onChoose={onChoose}
          onBack={() => { setSub(null); if (ref.current) ref.current.focus({ preventScroll: true }); }}
        />
      ) : null}
    </>
  );
}

/** A right-click menu at (x, y). `onClose` runs after a choice, Esc, or a click elsewhere. */
export function ContextMenu({ x, y, items, onClose }) {
  const root = React.useRef(null);
  const restore = React.useRef(typeof document !== 'undefined' ? document.activeElement : null);

  React.useEffect(() => {
    const away = (e) => { if (root.current && !root.current.contains(e.target)) onClose(); };
    const close = () => onClose();
    const onScroll = (e) => { if (root.current && root.current.contains(e.target)) return; onClose(); };
    document.addEventListener('mousedown', away, true);
    document.addEventListener('touchstart', away, true);
    window.addEventListener('scroll', onScroll, true);
    window.addEventListener('resize', close);
    window.addEventListener('blur', close);
    return () => {
      document.removeEventListener('mousedown', away, true);
      document.removeEventListener('touchstart', away, true);
      window.removeEventListener('scroll', onScroll, true);
      window.removeEventListener('resize', close);
      window.removeEventListener('blur', close);
    };
  }, [onClose]);

  const choose = (it) => {
    onClose();
    const back = restore.current;
    // Give focus back first, so an action that edits a field (paste, cut) lands where it was.
    if (back && typeof back.focus === 'function' && document.contains(back)) back.focus({ preventScroll: true });
    if (it.onSelect) it.onSelect();
  };

  return (
    <div ref={root}>
      <MenuList items={items} x={x} y={y} depth={0} autoFocus onChoose={choose} onBack={onClose} />
    </div>
  );
}
