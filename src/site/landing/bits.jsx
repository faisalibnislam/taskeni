'use client';

/* Small pieces shared by the landing page's sections, in the app's own tints (src/styles/skin.css). */
import { useEffect, useRef, useState } from 'react';
import { Icon } from '@/site/ui';

// App tints: a soft fill with the deep ink of the same hue.
export const TINT = {
  melon: ['#F7E6DE', '#96391F'],
  blue: ['#EAF3F4', '#36707A'],
  leaf: ['#EEF4E6', '#4F6A2E'],
  amber: ['#F8F1DF', '#7A5A12'],
  sage: ['#E3E7E4', '#4A514D'],
  lilac: ['#ECE9F5', '#4E4582'],
};
export const AV = { DF: '#E3A58C', PR: '#A9D0D4', MR: '#C9C3E3', AC: '#B4D18E', JW: '#E2C680' };
/** Sample people's photos (headshots supplied for the site, from the in-house avatar set; the names are made up). */
export const PHOTO = { DF: '/brand/people/dana.jpg', PR: '/brand/people/priya.jpg', MR: '/brand/people/marco.jpg', AC: '/brand/people/amara.jpg', JW: '/brand/people/jun.jpg' };

export const money = (n) => '$' + (Number.isInteger(n) ? n : n.toFixed(2));

export const Avatars = ({ who }) => (
  <span className="lp-avs" aria-hidden="true">{who.map((w) => <span key={w} className="lp-av" style={{ background: AV[w] }}>{w}</span>)}</span>
);
export const Tile = ({ icon, tint, size = 28 }) => (
  <span className="lp-tile" style={{ width: size, height: size, background: TINT[tint][0] }}><Icon name={icon} size={Math.round(size * 0.55)} color={TINT[tint][1]} /></span>
);
export const Chip = ({ tint = 'sage', children }) => (
  <span className="lp-chip" style={{ background: TINT[tint][0], color: TINT[tint][1] }}>{children}</span>
);

/** Draws its child on a fixed canvas (default 1120 × 660) and scales it to the container, like AppMock. */
export function Scaled({ width = 1120, height = 660, children }) {
  const ref = useRef(null);
  const [scale, setScale] = useState(null);
  useEffect(() => {
    const el = ref.current;
    if (!el) return undefined;
    const fit = () => { if (el.clientWidth) setScale(el.clientWidth / width); };
    fit();
    const ro = typeof ResizeObserver !== 'undefined' ? new ResizeObserver(fit) : null;
    if (ro) ro.observe(el);
    return () => { if (ro) ro.disconnect(); };
  }, [width]);
  const s = scale || 0.8;
  return (
    <div ref={ref} style={{ position: 'relative', width: '100%', aspectRatio: width + ' / ' + height, overflow: 'hidden', opacity: scale ? 1 : 0, transition: 'opacity 200ms' }}>
      <div style={{ position: 'absolute', left: 0, top: 0, width, height, transform: 'scale(' + s + ')', transformOrigin: 'top left' }}>{children}</div>
    </div>
  );
}

/** True when the visitor asked for less motion (checked after mount, so server and browser agree). */
export function useReducedMotion() {
  const [reduce, setReduce] = useState(false);
  useEffect(() => {
    const m = window.matchMedia('(prefers-reduced-motion: reduce)');
    const on = () => setReduce(m.matches);
    on();
    m.addEventListener('change', on);
    return () => m.removeEventListener('change', on);
  }, []);
  return reduce;
}
