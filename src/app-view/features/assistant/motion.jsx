/*
 * Keni AI's mark comes alive. Live marks (the Ask Keni AI button and the panel) breathe while idle,
 * perk up on hover, think while any Keni AI request runs, and react once: a hop when it's done,
 * a head shake when it fails, a wave when the panel opens. The motion itself is CSS in
 * styles/keni.css; prefers-reduced-motion turns all of it off.
 */
import { useEffect, useRef } from 'react';

let running = 0;
const listeners = new Set();
const LENGTH = { ok: 700, no: 500, hi: 1000 };

function setThinking(delta) {
  running = Math.max(0, running + delta);
  if (typeof document === 'undefined') return;
  if (running) document.documentElement.setAttribute('data-keni-think', '');
  else document.documentElement.removeAttribute('data-keni-think');
}

/** Plays a one-off reaction on every live mark: 'ok', 'no' or 'hi'. */
export function keniReact(kind) {
  listeners.forEach((fn) => fn(kind));
}

/** Runs a Keni AI request: live marks think while it runs, then hop on success or shake on failure. Errors still throw. */
export async function keniRun(fn) {
  setThinking(1);
  try {
    const r = await fn();
    setThinking(-1);
    keniReact('ok');
    return r;
  } catch (err) {
    setThinking(-1);
    keniReact('no');
    throw err;
  }
}

/** Spread on a button whose own Keni AI icon should think while it's busy. */
export const thinkingWhile = (busy) => (busy ? { 'data-keni-think': '' } : {});

/** Wraps a Keni AI mark (or a button holding one) so it breathes, perks up and reacts. */
export function KeniLive({ children, idle = true }) {
  const ref = useRef(null);
  useEffect(() => {
    let timer;
    const play = (kind) => {
      const el = ref.current;
      if (!el) return;
      el.classList.remove('kn-ok', 'kn-no', 'kn-hi');
      void el.getBoundingClientRect();
      el.classList.add('kn-' + kind);
      clearTimeout(timer);
      timer = setTimeout(() => el.classList.remove('kn-' + kind), LENGTH[kind] || 700);
    };
    listeners.add(play);
    return () => { listeners.delete(play); clearTimeout(timer); };
  }, []);
  return <span ref={ref} className={'kn-live' + (idle ? ' kn-idle' : '')} style={{ display: 'contents' }}>{children}</span>;
}
