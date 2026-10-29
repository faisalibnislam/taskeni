import { useCallback, useEffect, useRef, useState } from 'react';

/* The board's horizontal scroll bar: a slim track and handle pinned under the lists, always
   showing while the board is wider than the window (the browser's own bar is hidden; see
   .tkboard in skin.css). Drag the handle, or click the track to page left or right. It follows
   the board however it scrolls (trackpad, Shift+wheel, keyboard, dragging a card to the edge).
   Rendered right after the board canvas, which it finds as its previous sibling. Hidden on phones,
   where the board is swiped. */
export function BoardScrollbar() {
  const barRef = useRef(null);
  const drag = useRef(null);
  const [m, setM] = useState({ left: 0, width: 0, show: false });

  const target = () => barRef.current && barRef.current.previousElementSibling;

  const measure = useCallback(() => {
    const el = target(); const bar = barRef.current;
    if (!el || !bar) return;
    const track = bar.clientWidth;
    const show = el.scrollWidth > el.clientWidth + 1;
    const width = show ? Math.max(40, (el.clientWidth / el.scrollWidth) * track) : 0;
    const max = el.scrollWidth - el.clientWidth;
    const left = show && max > 0 ? (el.scrollLeft / max) * (track - width) : 0;
    setM((p) => (p.left === left && p.width === width && p.show === show ? p : { left, width, show }));
  }, []);

  useEffect(() => {
    const el = target();
    if (!el) return undefined;
    measure();
    el.addEventListener('scroll', measure, { passive: true });
    const ro = new ResizeObserver(measure);
    ro.observe(el);
    // Lists and cards come and go: watch the content too.
    const mo = new MutationObserver(measure);
    mo.observe(el, { childList: true, subtree: true });
    window.addEventListener('resize', measure);
    return () => { el.removeEventListener('scroll', measure); ro.disconnect(); mo.disconnect(); window.removeEventListener('resize', measure); };
  }, [measure]);

  const onThumbDown = (e) => {
    const el = target(); if (!el) return;
    e.preventDefault(); e.stopPropagation();
    e.currentTarget.setPointerCapture(e.pointerId);
    drag.current = { x: e.clientX, start: el.scrollLeft };
  };
  const onThumbMove = (e) => {
    const el = target(); const bar = barRef.current; const d = drag.current;
    if (!el || !bar || !d) return;
    const room = bar.clientWidth - m.width;
    if (room <= 0) return;
    el.scrollLeft = d.start + ((e.clientX - d.x) / room) * (el.scrollWidth - el.clientWidth);
  };
  const onThumbUp = () => { drag.current = null; };

  // A click on the track pages one screen towards the click.
  const onTrackDown = (e) => {
    const el = target(); const bar = barRef.current;
    if (!el || !bar || e.target !== bar) return;
    const x = e.clientX - bar.getBoundingClientRect().left;
    el.scrollBy({ left: (x < m.left ? -1 : 1) * el.clientWidth * 0.9, behavior: 'smooth' });
  };

  return (
    <div ref={barRef} className="tk-board-hbar" aria-hidden="true" data-show={m.show ? 'true' : 'false'} onPointerDown={onTrackDown}>
      <div className="tk-board-hbar-thumb" style={{ width: m.width, transform: 'translateX(' + m.left + 'px)' }}
        onPointerDown={onThumbDown} onPointerMove={onThumbMove} onPointerUp={onThumbUp} onPointerCancel={onThumbUp} />
    </div>
  );
}
