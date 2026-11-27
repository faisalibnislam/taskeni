'use client';

/*
 * The engine behind the Keni AI page's live mocks: each capability in ./data.js plays as a short
 * script (the question types itself, Keni AI reads its sources, the answer streams in, proposed
 * changes wait for Apply). A player tours its capabilities while on screen, stops as soon as the
 * visitor picks something, and lets them untick items, Apply and Undo. Reduced motion shows every
 * end state at once.
 */
import { useEffect, useMemo, useReducer, useRef } from 'react';
import { useReducedMotion } from '../bits';
import { TASKS } from './data';

export const END = 1e9; // "everything has happened"
const CHAR = 22;
const SOURCE = 260;
const WORD = 34;
const ITEM = 220;

/** When each beat of a capability's script happens, in ms from its start. */
export function timeline(cap) {
  let t = 350;
  const typeStart = t;
  const typeLen = cap.input ? Math.min(1700, cap.input.length * CHAR) : 0;
  t += typeLen;
  const pressAt = cap.press ? t + (cap.input ? 300 : 250) : null;
  t = pressAt != null ? pressAt + 350 : t + 300;
  const readStart = t;
  const readEnd = t + cap.sources.length * SOURCE + 350;
  const words = cap.answer ? cap.answer.split(' ').length : 0;
  const ansStart = readEnd;
  const ansEnd = ansStart + words * WORD;
  const itemsStart = ansEnd + (words ? 200 : 0);
  const n = cap.items ? cap.items.length : 0;
  const doneAt = itemsStart + n * ITEM + 120;
  const applyAt = cap.apply ? doneAt + 1900 : null;
  const end = applyAt != null ? applyAt + 3200 : doneAt + 4000;
  return { typeStart, typeLen, pressAt, readStart, readEnd, words, ansStart, ansEnd, itemsStart, doneAt, applyAt, end };
}

/** What's on screen at time t. */
export function beatsAt(cap, tl, t) {
  const typed = cap.input ? Math.round(Math.max(0, Math.min(1, (t - tl.typeStart) / tl.typeLen)) * cap.input.length) : 0;
  const lit = t < tl.readStart ? 0 : Math.min(cap.sources.length, Math.floor((t - tl.readStart) / SOURCE) + 1);
  const words = t < tl.ansStart ? 0 : Math.min(tl.words, Math.ceil((t - tl.ansStart) / WORD));
  const n = cap.items ? cap.items.length : 0;
  const shown = t < tl.itemsStart ? 0 : Math.min(n, Math.floor((t - tl.itemsStart) / ITEM) + 1);
  return {
    typed,
    typing: !!cap.input && t >= tl.typeStart && t < tl.typeStart + tl.typeLen,
    pressed: tl.pressAt != null && t >= tl.pressAt,
    readOn: t >= tl.readStart,
    reading: t >= tl.readStart && t < tl.readEnd,
    readDone: t >= tl.readEnd,
    lit,
    readFrac: t < tl.readStart ? 0 : Math.min(1, (t - tl.readStart) / (tl.readEnd - tl.readStart)),
    words,
    shown,
    answered: t >= tl.readEnd && t >= tl.ansEnd,
    done: t >= tl.doneAt,
  };
}

/** The sample tasks after an Apply: who, due dates and checklists change; notes add new tasks. */
export function stageTasks(cap, applied, picked) {
  const list = TASKS.map((x) => ({ ...x, who: x.who.slice() }));
  const changed = new Set();
  if (!applied) return { list, changed };
  const ops = cap.effect ? cap.effect(picked.length) : picked.map((i) => cap.items[i].op).filter(Boolean);
  for (const op of ops) {
    const x = list.find((y) => y.id === op.id);
    if (!x) continue;
    if (op.add && !x.who.includes(op.add)) x.who.push(op.add);
    if (op.remove) x.who = x.who.filter((w) => w !== op.remove);
    if (op.due) { x.due = op.due[0]; x.tone = op.due[1]; }
    if (op.check) x.check = op.check;
    changed.add(op.id);
  }
  if (cap.kind === 'notes') {
    list.unshift(...picked.map((i) => cap.items[i]).map((it) => ({ id: it.key, key: it.key, title: it.text, board: 'Content calendar', list: 'Ideas', who: [it.who], due: it.due, tone: 'sage', fresh: true })));
  }
  return { list, changed };
}

const INITIAL = { cap: 0, t: END, started: false, inView: false, auto: true, hold: false, touched: false, applied: null, off: [] };

function makeReducer(tls) {
  return function reducer(s, a) {
    const tl = tls[s.cap];
    switch (a.type) {
      case 'view':
        return a.on && !s.started ? { ...s, inView: true, started: true, t: 0 } : { ...s, inView: a.on };
      case 'tick': {
        if (!s.started) return s;
        const t = s.t + a.dt;
        if (s.auto && t >= tl.end) {
          if (s.hold) return { ...s, t: tl.end };
          return { ...s, cap: (s.cap + 1) % tls.length, t: 0, applied: null, off: [] };
        }
        return { ...s, t: Math.min(t, tl.end) };
      }
      case 'select':
        return { ...s, cap: a.i, t: a.reduce ? END : 0, started: true, auto: false, touched: true, applied: null, off: [] };
      case 'apply':
        return { ...s, auto: false, touched: true, applied: true, t: Math.max(s.t, tl.doneAt) };
      case 'undo':
        return { ...s, auto: false, touched: true, applied: false };
      case 'toggle':
        return { ...s, auto: false, touched: true, off: s.off.includes(a.i) ? s.off.filter((x) => x !== a.i) : s.off.concat(a.i) };
      case 'replay':
        return { ...s, t: 0, started: true, applied: null, off: [] };
      case 'auto':
        // Pausing keeps whatever the tour had already applied.
        return a.on ? { ...s, auto: true, started: true } : { ...s, auto: false, applied: s.applied ?? (tl.applyAt != null && s.t >= tl.applyAt) };
      case 'hold':
        return { ...s, hold: a.on };
      default:
        return s;
    }
  };
}

/** Runs a set of capabilities. Attach `ref` to the element whose visibility starts and pauses it. */
export function useKeniPlayer(caps) {
  const reduce = useReducedMotion();
  const tls = useMemo(() => caps.map(timeline), [caps]);
  const reducer = useMemo(() => makeReducer(tls), [tls]);
  const [s, dispatch] = useReducer(reducer, INITIAL);
  const ref = useRef(null);

  const cap = caps[s.cap];
  const tl = tls[s.cap];
  const t = reduce ? END : s.t;
  const auto = s.auto && !reduce;
  const b = beatsAt(cap, tl, t);
  const applied = s.applied ?? (auto && tl.applyAt != null && t >= tl.applyAt);
  const picked = cap.items ? cap.items.map((_, i) => i).filter((i) => !s.off.includes(i)) : [];
  const running = s.started && s.inView && !reduce && (auto || s.t < tl.end);

  useEffect(() => {
    const el = ref.current;
    if (!el || typeof IntersectionObserver === 'undefined') return undefined;
    const io = new IntersectionObserver(([e]) => dispatch({ type: 'view', on: e.isIntersecting }), { threshold: 0.3 });
    io.observe(el);
    return () => io.disconnect();
  }, []);

  useEffect(() => {
    if (!running) return undefined;
    let last = performance.now();
    const id = setInterval(() => {
      const now = performance.now();
      dispatch({ type: 'tick', dt: Math.min(120, now - last) });
      last = now;
    }, 40);
    return () => clearInterval(id);
  }, [running]);

  const progress = auto && s.started ? Math.min(1, s.t / tl.end) : 0;
  let live = '';
  // Announced only after the visitor acts, so the self-running tour stays quiet.
  if (s.touched && !auto && b.done) {
    if (applied && cap.done) live = cap.done(picked.length);
    else if (cap.answer) live = cap.answer;
    else if (cap.items) live = (cap.title || cap.itemsTitle || 'Keni AI search') + ': ' + cap.items.map((x) => x.text).join('; ');
  }

  return { s, dispatch, cap, tl, b, applied, picked, auto, reduce, ref, progress, live, select: (i) => dispatch({ type: 'select', i, reduce }) };
}
