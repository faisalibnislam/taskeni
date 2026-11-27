'use client';

/*
 * "When Taskeni fits better" on a comparison page: the page's own "Choose Taskeni when" lines on
 * the left, and the part of the app each one is about on the right, with the matching row of the
 * feature table under it. It steps through them by itself while on screen and stops on the one a
 * visitor picks; with reduced motion it waits for a pick. Arrow keys move between the lines.
 * Pairing: ./match.ts. Styles: ./compare.css (.cp-diff*).
 */
import { useEffect, useRef, useState } from 'react';
import { Icon } from '@/site/ui';
import { useReducedMotion } from '../bits';
import { Cell } from './bits';
import { Shot } from './Shots';

const STEP_MS = 7000;
const STAGE = { board: '#F7E6DE', list: '#E3E7E4', table: '#A9D0D4', calendar: '#F0CDBF', timeline: '#B4D18E', home: '#E3E7E4', task: '#F7E6DE', keni: '#ECE9F5' };

export function DiffSwitcher({ name, items }) {
  const ref = useRef(null);
  const tabs = useRef([]);
  const reduce = useReducedMotion();
  const [on, setOn] = useState(false);
  const [i, setI] = useState(0);
  const [held, setHeld] = useState(false);
  const [t, setT] = useState(0);

  useEffect(() => {
    const el = ref.current;
    if (!el || typeof IntersectionObserver === 'undefined') return undefined;
    const io = new IntersectionObserver(([e]) => setOn(e.isIntersecting), { threshold: 0.25 });
    io.observe(el);
    return () => io.disconnect();
  }, []);

  useEffect(() => {
    if (reduce || held || !on) return undefined;
    const start = performance.now();
    const id = setInterval(() => {
      const now = performance.now() - start;
      if (now >= STEP_MS) { setT(0); setI((x) => (x + 1) % items.length); } else setT(now);
    }, 80);
    return () => clearInterval(id);
  }, [i, on, reduce, held, items.length]);

  const pick = (k, focus) => {
    setI(k); setT(0); setHeld(true);
    if (focus) tabs.current[k]?.focus();
  };
  const onKey = (e) => {
    const n = items.length;
    const next = { ArrowDown: i + 1, ArrowRight: i + 1, ArrowUp: i - 1, ArrowLeft: i - 1, Home: 0, End: n - 1 }[e.key];
    if (next === undefined) return;
    e.preventDefault();
    pick((next + n) % n, true);
  };

  const d = items[i];
  return (
    <div className="cp-diff" ref={ref}>
      <div className="cp-diff-tabs" role="tablist" aria-orientation="vertical" aria-label={`Where Taskeni differs from ${name}`} onKeyDown={onKey}>
        {items.map((x, k) => (
          <button key={x.text} ref={(el) => { tabs.current[k] = el; }} type="button" role="tab" id={`cp-tab-${k}`} aria-selected={k === i} aria-controls="cp-diff-panel" tabIndex={k === i ? 0 : -1} className="cp-diff-tab" onClick={() => pick(k)}>
            <span className="cp-diff-ic"><Icon name="check" size={13} strokeWidth={2.2} /></span>
            <span>{x.text}</span>
            {k === i && !held && !reduce ? <span className="cp-diff-bar" style={{ transform: `scaleX(${Math.min(1, t / STEP_MS)})` }} /> : null}
          </button>
        ))}
      </div>
      <div className="cp-diff-stage" id="cp-diff-panel" role="tabpanel" aria-labelledby={`cp-tab-${i}`} style={{ background: STAGE[d.shot] }}>
        <div className="cp-diff-shot" key={d.shot}><Shot id={d.shot} label={`Taskeni: ${d.caption}`} /></div>
        <p className="cp-diff-cap">{d.caption}</p>
        {d.row ? (
          <div className="cp-diff-row">
            <p className="cp-diff-feat">{d.row.feature}</p>
            <dl>
              <div><dt>Taskeni</dt><dd><Cell v={d.row.taskeni} /></dd></div>
              <div><dt>{name}</dt><dd><Cell v={d.row.them} /></dd></div>
            </dl>
          </div>
        ) : null}
      </div>
    </div>
  );
}
