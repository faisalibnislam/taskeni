'use client';

/*
 * Scroll and reveal helpers for the home page. Everything here is a no-op under
 * prefers-reduced-motion: reveals show at once, scroll-linked values sit at their resting state
 * (the CSS reads [data-reduce] and media queries too, so nothing moves before hydration either).
 */
import { useEffect, useRef, useState } from 'react';
import { useReducedMotion } from '../bits';

/** True while the element is at least partly on screen (or, with `once`, after it first was). */
export function useInView(ref, { margin = '0px', once = false } = {}) {
  const [on, setOn] = useState(false);
  useEffect(() => {
    const el = ref.current;
    if (!el || typeof IntersectionObserver === 'undefined') { setOn(true); return undefined; }
    const io = new IntersectionObserver(([e]) => {
      if (e.isIntersecting) { setOn(true); if (once) io.disconnect(); } else if (!once) setOn(false);
    }, { rootMargin: margin });
    io.observe(el);
    return () => io.disconnect();
  }, [ref, margin, once]);
  return on;
}

/** Whether a media query matches (false on the server and before mount). */
export function useMedia(query) {
  const [on, setOn] = useState(false);
  useEffect(() => {
    const m = window.matchMedia(query);
    const f = () => setOn(m.matches);
    f();
    m.addEventListener('change', f);
    return () => m.removeEventListener('change', f);
  }, [query]);
  return on;
}

/**
 * Calls `onProgress(p)` on every animation frame the page scrolls, with p going 0 → 1 as the
 * element travels from `start` to `end`. Both are "element top relative to the viewport", given as
 * fractions of the viewport height (1 = element top at the bottom edge), measured `offset` px
 * below the top of the window (e.g. under a floating nav). Writes `--p` on the
 * element too, so CSS can use it without a React render per frame.
 */
export function useScrollProgress(ref, { start = 1, end = 0, offset = 0, onProgress, disabled = false } = {}) {
  const cb = useRef(onProgress);
  useEffect(() => { cb.current = onProgress; });
  useEffect(() => {
    const el = ref.current;
    if (!el) return undefined;
    if (disabled) { el.style.setProperty('--p', '1'); cb.current?.(1); return undefined; }
    let raf = 0;
    const run = () => {
      raf = 0;
      const vh = window.innerHeight || 1;
      const top = (el.getBoundingClientRect().top - offset) / vh;
      const p = Math.min(1, Math.max(0, (start - top) / (start - end)));
      el.style.setProperty('--p', p.toFixed(4));
      cb.current?.(p);
    };
    const on = () => { if (!raf) raf = requestAnimationFrame(run); };
    run();
    window.addEventListener('scroll', on, { passive: true });
    window.addEventListener('resize', on);
    return () => { cancelAnimationFrame(raf); window.removeEventListener('scroll', on); window.removeEventListener('resize', on); };
  }, [ref, start, end, offset, disabled]);
}

/**
 * Fades and lifts its children in the first time they scroll into view. Rendered visible on the
 * server; the hidden start state only applies once the page has hydrated (.hm[data-motion]).
 */
export function Reveal({ as: Tag = 'div', delay = 0, className = '', children, ...rest }) {
  const ref = useRef(null);
  const reduce = useReducedMotion();
  const on = useInView(ref, { margin: '0px 0px -12% 0px', once: true });
  return (
    <Tag ref={ref} className={('hm-rv ' + className).trim()} data-in={on || reduce ? '' : undefined} style={delay ? { '--d': delay + 'ms' } : undefined} {...rest}>
      {children}
    </Tag>
  );
}
