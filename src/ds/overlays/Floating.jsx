import React from 'react';
import { createPortal } from 'react-dom';
import { safeInsets } from './safeArea.js';

/*
 * A panel anchored to a trigger and drawn at the top of the page (portal + position: fixed), so no
 * dialog, sheet, card or scroll area can clip it and it always sits above them (--z-floating).
 * It opens below the trigger, or above when there's more room there; stays inside the window and
 * clear of the safe-area insets (notch, home indicator, a Duo's side column: ./safeArea.js);
 * follows the trigger on scroll and resize; and Esc closes it without closing what's under it.
 * Selects, dropdown menus, popovers and pickers all use it.
 */

const MARGIN = 8;

export const Floating = React.forwardRef(function Floating({
  anchorRef,
  open,
  onClose,
  side = 'bottom',
  align = 'start',
  gap = 6,
  matchWidth = false,
  width,
  maxHeight,
  className = 'tk-anim-pop',
  style = {},
  children,
  ...rest
}, ref) {
  const panel = React.useRef(null);
  const generatedId = React.useId();
  const floatingId = rest.id || generatedId;
  React.useEffect(() => {
    if (!open) return undefined;
    const modal = anchorRef?.current?.closest('[data-tk-modal]');
    if (!modal) return undefined;
    const previous = modal.getAttribute('aria-owns');
    modal.setAttribute('aria-owns', [previous, floatingId].filter(Boolean).join(' '));
    return () => {
      const remaining = (modal.getAttribute('aria-owns') || '').split(' ').filter(id => id && id !== floatingId);
      if (remaining.length) modal.setAttribute('aria-owns', remaining.join(' '));
      else modal.removeAttribute('aria-owns');
    };
  }, [open, anchorRef, floatingId]);
  const [pos, setPos] = React.useState(null);
  const setRefs = React.useCallback((el) => {
    panel.current = el;
    if (typeof ref === 'function') ref(el); else if (ref) ref.current = el;
  }, [ref]);

  React.useLayoutEffect(() => {
    if (!open) { setPos(null); return undefined; }
    let raf = 0;
    const place = () => {
      const a = anchorRef && anchorRef.current;
      const p = panel.current;
      if (!a || !p) return;
      const r = a.getBoundingClientRect();
      const vw = window.innerWidth;
      const vh = window.innerHeight;
      const safe = safeInsets();
      const natural = p.scrollHeight;
      const below = vh - safe.bottom - r.bottom - gap - MARGIN;
      const above = r.top - safe.top - gap - MARGIN;
      const up = side === 'top' ? !(natural > above && below > above) : natural > below && above > below;
      const room = Math.max(80, up ? above : below);
      const maxH = Math.min(maxHeight || Infinity, room);
      const h = Math.min(natural, maxH);
      const pw = p.offsetWidth;
      let left = align === 'end' ? r.right - pw : align === 'center' ? r.left + r.width / 2 - pw / 2 : r.left;
      left = Math.max(MARGIN + safe.left, Math.min(left, vw - MARGIN - safe.right - pw));
      const top = up ? r.top - gap - h : r.bottom + gap;
      const next = { top: Math.round(top), left: Math.round(left), maxH: maxH === Infinity ? undefined : Math.floor(maxH), minW: matchWidth ? Math.round(r.width) : undefined, up };
      setPos((prev) => (prev && prev.top === next.top && prev.left === next.left && prev.maxH === next.maxH && prev.minW === next.minW ? prev : next));
    };
    const schedule = () => { cancelAnimationFrame(raf); raf = requestAnimationFrame(place); };
    place();
    window.addEventListener('scroll', schedule, true);
    window.addEventListener('resize', schedule);
    const ro = typeof ResizeObserver !== 'undefined' ? new ResizeObserver(schedule) : null;
    if (ro && panel.current) ro.observe(panel.current);
    if (ro && anchorRef && anchorRef.current) ro.observe(anchorRef.current);
    return () => {
      cancelAnimationFrame(raf);
      window.removeEventListener('scroll', schedule, true);
      window.removeEventListener('resize', schedule);
      if (ro) ro.disconnect();
    };
  }, [open, anchorRef, side, align, gap, matchWidth, maxHeight]);

  // Esc closes this panel first, not the dialog or sheet it was opened from.
  React.useEffect(() => {
    if (!open || !onClose) return undefined;
    const onKey = (e) => {
      if (e.key !== 'Escape') return;
      e.preventDefault();
      e.stopPropagation();
      onClose();
    };
    window.addEventListener('keydown', onKey, true);
    return () => window.removeEventListener('keydown', onKey, true);
  }, [open, onClose]);

  if (!open || typeof document === 'undefined') return null;
  return createPortal(
    <div
      ref={setRefs}
      id={floatingId}
      data-tk-floating
      data-tk-modal-owner={anchorRef?.current?.closest('[data-tk-modal]')?.id || anchorRef?.current?.closest('[data-tk-modal-owner]')?.dataset.tkModalOwner}
      className={className}
      {...rest}
      style={{
        position: 'fixed',
        top: pos ? pos.top : -9999,
        left: pos ? pos.left : -9999,
        visibility: pos ? 'visible' : 'hidden',
        zIndex: 'var(--z-floating)',
        width,
        minWidth: pos && pos.minW ? pos.minW : undefined,
        maxWidth: `calc(100vw - ${MARGIN * 2}px)`,
        maxHeight: pos && pos.maxH ? pos.maxH : undefined,
        transformOrigin: pos && pos.up ? 'bottom center' : 'top center',
        ...style,
      }}
    >
      {children}
    </div>,
    document.body,
  );
});

/** True when the event happened inside any of the given elements (trigger and panel). */
export function isInside(e, ...refs) {
  return refs.some((r) => r && r.current && r.current.contains(e.target));
}
