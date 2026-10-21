'use client';

/*
 * "Work gets lost between tools": a five-step story. Scraps of work from chat, email, Slack,
 * GitHub, a spreadsheet, meeting notes and Trello fly into the Product launch board and become
 * tasks the way the product really brings them in; then the same tasks show in five views, a
 * board rule, a merged pull request and a reminder move them along, Home says what's late, and
 * Keni AI plays four of its helpers on the same board (./Keni.jsx).
 *
 * The window keeps one height for every step and view, and each view fills it (problem.css).
 *
 * It plays by itself while on screen until the visitor touches anything, and every step, scrap and
 * view is a real button. With reduced motion it shows the organised end state and never flies.
 * Sample data only (./data.js); nothing here is a customer claim.
 */
import { useEffect, useLayoutEffect, useMemo, useReducer, useRef, useState } from 'react';
import { Icon } from '@/site/ui';
import { Avatars, useReducedMotion } from '../bits';
import { SCRAPS, SCRAP_BY, SCRAP_IDS, STEPS, LAST, VIEWS, VIEW_IDS, PHASE_NOTES, QA, QA_LINE, TODAY, KENI, KENI_ASK, buildTasks } from './data';
import { BoardView, ListView, TableView, CalendarView, TimelineView, HomeView, SourceMark } from './Views';
import { Scrap } from './Scraps';
import { KeniPanel, KeniLayer, KENI_END, keniBeat } from './Keni';
import './problem.css';

const N = SCRAPS.length;
const EASE = 'cubic-bezier(0.22, 1, 0.36, 1)';

/* ───────── story state ───────── */

// k / kb: step five's Keni AI feature and the beat it's on.
const INIT = { step: 0, pulled: [], view: 'board', phase: 0, k: 0, kb: 0, playing: true, finished: false, mode: null, note: null, seq: 0, say: '' };
const withAll = (pulled) => [...pulled, ...SCRAP_IDS.filter((id) => !pulled.includes(id))];

function reducer(s, a) {
  switch (a.type) {
    case 'PULL': {
      const id = a.id || SCRAP_IDS.find((x) => !s.pulled.includes(x));
      if (!id || s.pulled.includes(id)) return s;
      const sc = SCRAP_BY[id];
      const next = { ...s, pulled: [...s.pulled, id], note: { kind: 'scrap', id, seq: s.seq + 1 }, seq: s.seq + 1 };
      if (a.user) Object.assign(next, { playing: false, mode: null, say: `${sc.how}: ${sc.note}` });
      return next;
    }
    case 'PULL_ALL':
      return { ...s, playing: false, mode: 'all', say: 'Pulling everything into Taskeni.' };
    case 'STEP': {
      const step = a.step;
      // Going back to step one by hand puts the scraps back, so they can be pulled in again.
      const next = { ...s, step, mode: null, note: null, pulled: step >= 1 ? withAll(s.pulled) : a.user ? [] : s.pulled };
      if (step === 0 && a.user) next.view = 'board';
      if (step <= 1) next.phase = 0;
      if (step === 1 && !a.user) next.view = 'board';
      if (step === 2) Object.assign(next, { phase: 0, view: 'board', mode: 'phase' });
      if (step >= 3) next.phase = 4;
      // Keni AI plays its four helpers in turn; picked by hand, it still plays them all once.
      if (step === LAST) Object.assign(next, { k: 0, kb: 0, view: 'board', mode: a.user ? 'keni' : null });
      if (a.user) Object.assign(next, { playing: false, finished: false, say: `Step ${step + 1} of ${STEPS.length}, ${STEPS[step].title}: ${STEPS[step].line}` });
      return next;
    }
    case 'KENI': {
      const next = { ...s, k: a.k, kb: 0, note: null };
      if (a.user) Object.assign(next, { playing: false, finished: false, mode: 'keni1', say: `${KENI[a.k].name}: ${KENI[a.k].line}` });
      return next;
    }
    case 'KB':
      return { ...s, kb: s.kb + 1 };
    case 'VIEW': {
      // The views belong to step two: picking one during Keni AI goes back there.
      if (s.step === LAST && a.user) return { ...reducer(s, { type: 'STEP', step: 1, user: true }), view: a.view, say: `${VIEWS.find((v) => v.id === a.view).name} view.` };
      const next = { ...s, view: a.view };
      if (a.user) Object.assign(next, { playing: false, say: `${VIEWS.find((v) => v.id === a.view).name} view.` });
      return next;
    }
    case 'PHASE':
      return { ...s, phase: a.phase, note: { kind: 'phase', id: a.phase, seq: s.seq + 1 }, seq: s.seq + 1 };
    case 'RUN_PHASE':
      return { ...s, phase: 0, mode: 'phase', playing: false, view: 'board', say: 'Playing the rule, the pull request and the reminder again.' };
    case 'MODE':
      return { ...s, mode: a.mode };
    case 'NOTE_CLEAR':
      return s.note && s.note.seq === a.seq ? { ...s, note: null } : s;
    case 'END':
      return { ...s, playing: false, finished: true };
    // Back to autoplay after the visitor has left it alone (or after the last step): carry on from
    // here, or start over once the story has ended.
    case 'RESUME':
      return s.finished || s.step === LAST ? { ...INIT, seq: s.seq + 1 } : { ...s, playing: true, mode: null };
    default:
      return s;
  }
}

/** What the story does next on its own, and after how long. */
function nextBeat(step, count, view, phase, playing, mode, k, kb) {
  if (mode === 'all') return count < N ? { d: count ? 420 : 60, a: { type: 'PULL' }, own: true } : { d: 0, a: { type: 'MODE', mode: null }, own: true };
  if (mode === 'phase') {
    if (phase < 4) return { d: phase === 0 ? 900 : 1900, a: { type: 'PHASE', phase: phase + 1 }, own: !playing };
    return playing ? { d: 2600, a: { type: 'STEP', step: 3 } } : { d: 0, a: { type: 'MODE', mode: null }, own: true };
  }
  if (step === LAST && (playing || mode === 'keni' || mode === 'keni1')) {
    const own = !playing;
    const d = keniBeat(k, kb);
    if (kb < KENI[k].beats.length - 1) return { d, a: { type: 'KB' }, own };
    if (k < KENI.length - 1 && mode !== 'keni1') return { d, a: { type: 'KENI', k: k + 1 }, own };
    return playing ? { d, a: { type: 'END' } } : { d, a: { type: 'MODE', mode: null }, own: true };
  }
  if (!playing) return null;
  if (step === 0) return count < N ? { d: count ? 1500 : 800, a: { type: 'PULL' } } : { d: 1900, a: { type: 'STEP', step: 1 } };
  if (step === 1) {
    const i = VIEW_IDS.indexOf(view);
    return i < VIEW_IDS.length - 1 ? { d: 2300, a: { type: 'VIEW', view: VIEW_IDS[i + 1] } } : { d: 2300, a: { type: 'STEP', step: 2 } };
  }
  if (step === 2) return { d: 0, a: phase < 4 ? { type: 'MODE', mode: 'phase' } : { type: 'STEP', step: 3 } };
  if (step === 3) return { d: 6000, a: { type: 'STEP', step: LAST } };
  return null;
}

/* ───────── motion helpers (imperative, run from the layout effect) ───────── */

/** Where an element sits inside root by layout alone, ignoring any transforms in flight. */
function layoutPos(el, root) {
  if (!el.offsetParent) return null;
  let x = 0, y = 0, n = el;
  while (n && n !== root) {
    x += n.offsetLeft; y += n.offsetTop;
    const p = n.offsetParent;
    if (!p) return null;
    if (p !== root) { x += p.clientLeft; y += p.clientTop; }
    n = p;
  }
  return n === root ? { x, y, w: el.offsetWidth, h: el.offsetHeight } : null;
}

function drawTrail(root, sx, sy, tx, ty, lift, delay) {
  const svg = root.querySelector('.ps-trails');
  if (!svg) return;
  const p = document.createElementNS('http://www.w3.org/2000/svg', 'path');
  const cx = (sx + tx) / 2, cy = (sy + ty) / 2 - lift * 2;
  p.setAttribute('d', `M ${sx} ${sy} Q ${cx} ${cy} ${tx} ${ty}`);
  svg.appendChild(p);
  const len = p.getTotalLength ? p.getTotalLength() : 600;
  p.style.strokeDasharray = `${len}`;
  const an = p.animate([{ strokeDashoffset: len, opacity: 1 }, { strokeDashoffset: 0, opacity: 1, offset: 0.6 }, { strokeDashoffset: 0, opacity: 0 }], { duration: 1400, delay, easing: 'ease-out', fill: 'both' });
  an.onfinish = () => p.remove();
  an.oncancel = () => p.remove();
}

function flyIn(el, src, rootBox, to, delay, root) {
  const sx = src.left - rootBox.left + src.width / 2, sy = src.top - rootBox.top + src.height / 2;
  const tx = to.x + to.w / 2, ty = to.y + to.h / 2;
  const dx = sx - tx, dy = sy - ty;
  const s0 = Math.max(0.6, Math.min(1.5, src.width / Math.max(1, to.w)));
  const lift = Math.min(80, Math.abs(dx) * 0.12 + 24);
  el.getAnimations().forEach((a) => a.cancel());
  el.style.zIndex = '6';
  const an = el.animate([
    { transform: `translate(${dx}px, ${dy}px) scale(${s0}) rotate(-3deg)`, opacity: 0 },
    { transform: `translate(${dx}px, ${dy}px) scale(${s0}) rotate(-3deg)`, opacity: 1, offset: 0.1 },
    { transform: `translate(${dx * 0.5}px, ${dy * 0.5 - lift}px) scale(${(s0 + 1) / 2 + 0.04}) rotate(-1.5deg)`, offset: 0.55 },
    { transform: 'none', opacity: 1 },
  ], { duration: 1000, delay, easing: 'cubic-bezier(0.45, 0.05, 0.25, 1)', fill: 'backwards' });
  const done = () => { el.style.zIndex = ''; };
  an.onfinish = done;
  an.oncancel = done;
  drawTrail(root, sx, sy, tx, ty, lift, delay);
}

/* ───────── small pieces ───────── */

/** The quick-add line with the parts the parser picked out underlined. */
function ParsedLine() {
  const out = [];
  let at = 0;
  QA.tokens.forEach((t) => {
    if (t.start > at) out.push(<span key={'p' + at}>{QA_LINE.slice(at, t.start)}</span>);
    out.push(<mark key={'t' + t.start} data-kind={t.kind}>{QA_LINE.slice(t.start, t.end)}</mark>);
    at = t.end;
  });
  if (at < QA_LINE.length) out.push(<span key="end">{QA_LINE.slice(at)}</span>);
  return <code className="ps-qa-line">{out}</code>;
}

function Toast({ note }) {
  if (!note) return null;
  const isScrap = note.kind === 'scrap';
  const n = isScrap ? SCRAP_BY[note.id] : PHASE_NOTES[note.id];
  if (!n) return null;
  return (
    <div className="ps-toast" key={note.seq} aria-hidden="true">
      <span className="ps-toast-head">
        {isScrap ? <SourceMark id={note.id} size={18} /> : <span className="ps-toast-ic"><Icon name={note.id === 3 ? 'git-pull-request' : note.id === 4 ? 'bell' : note.id === 2 ? 'zap' : 'columns-3'} size={12} /></span>}
        <b>{n.how}</b>
      </span>
      {isScrap && note.id === 'chat' ? <ParsedLine /> : null}
      <span className="ps-toast-text">{n.note}</span>
    </div>
  );
}

/* ───────── left side: what each step is about ───────── */

function Field({ pulled, reduce, dispatch, onPull, hitWindow, onDrag, mode }) {
  const left = N - pulled.length;
  return (
    <div className="ps-field">
      <div className="ps-field-top">
        <span className="lp-label">Elsewhere</span>
        <span className="ps-field-count" aria-hidden="true">{left ? `${left} of ${N} still outside Taskeni` : 'Nothing left behind'}</span>
      </div>
      <div className="ps-scraps">
        {SCRAPS.map((s, i) => <Scrap key={s.id} s={s} i={i} pulled={pulled.includes(s.id)} onPull={onPull} hitWindow={hitWindow} onDrag={onDrag} />)}
      </div>
      <div className="ps-field-foot">
        {left && !reduce ? (
          <>
            <button type="button" className="lp-btn ps-btn-yellow" onClick={() => dispatch({ type: 'PULL_ALL' })} disabled={mode === 'all'}>
              Pull it into Taskeni<Icon name="arrow-right" size={16} />
            </button>
            <span className="ps-hint"><span className="ps-hint-fine">Or click, drag or press Enter on any scrap.</span><span className="ps-hint-touch">Or tap any scrap.</span></span>
          </>
        ) : (
          <button type="button" className="lp-btn lp-btn-ink" onClick={() => dispatch({ type: 'STEP', step: 1, user: true })}>
            Next: see the plan<Icon name="arrow-right" size={16} color="#fff" />
          </button>
        )}
      </div>
    </div>
  );
}

function PlanPanel({ view, dispatch }) {
  return (
    <div className="ps-panel">
      <div className="ps-panel-head">
        <span className="lp-label">Plan</span>
        <h3 className="ps-panel-h">Five views of the same tasks</h3>
        <p className="ps-panel-foot">All five on every plan, Free included. Each board reopens in the view you used last.</p>
      </div>
      <div className="ps-views ps-spread">
        {VIEWS.map((v) => (
          <button key={v.id} type="button" className="ps-view-btn" aria-pressed={view === v.id} onClick={() => dispatch({ type: 'VIEW', view: v.id, user: true })}>
            <span className="ps-view-ic"><Icon name={v.icon} size={18} /></span>
            <span><b>{v.name}</b><small>{v.line}</small></span>
          </button>
        ))}
      </div>
    </div>
  );
}

function RulesPanel({ phase, dispatch, reduce }) {
  const items = [
    { at: 2, icon: 'zap', name: 'Review handoff', tag: 'Pro and Business', body: <>When a task moves to <b>Review</b>, assign <b>Priya</b> and set the due date <b>2 days out</b>.</>, done: 'Ran on TSK-62' },
    { at: 3, icon: 'git-pull-request', name: 'Done when merged', body: <>When a linked pull request merges, the task moves to <b>Done</b>.</>, done: '#214 merged, TSK-61 done' },
    { at: 4, icon: 'bell', name: 'Reminder', body: <>A day before the due date, the people on the task get a nudge.</>, done: 'Sent to Amara' },
  ];
  return (
    <div className="ps-panel">
      <div className="ps-panel-head">
        <span className="ps-panel-top">
          <span className="lp-label">Routine</span>
          {!reduce ? <button type="button" className="lp-btn lp-btn-line lp-btn-sm" onClick={() => dispatch({ type: 'RUN_PHASE' })}><Icon name="repeat" size={14} />Run it again</button> : null}
        </span>
        <h3 className="ps-panel-h">The board does the routine moves</h3>
      </div>
      <ol className="ps-rules ps-spread">
        {items.map((it) => {
          const state = phase >= it.at ? 'done' : phase === it.at - 1 ? 'next' : 'wait';
          return (
            <li key={it.name} className="ps-rule" data-state={state}>
              <span className="ps-rule-ic"><Icon name={it.icon} size={16} /></span>
              <span className="ps-rule-text">
                <span className="ps-rule-top"><b>{it.name}</b>{it.tag ? <span className="ps-tag">{it.tag}</span> : null}</span>
                <span className="ps-rule-body">{it.body}</span>
                <span className="ps-rule-state">{state === 'done' ? <><Icon name="check" size={12} />{it.done}</> : state === 'next' ? 'Up next' : 'Waiting'}</span>
              </span>
            </li>
          );
        })}
      </ol>
    </div>
  );
}

function StatusPanel({ tasks }) {
  const mine = tasks.filter((t) => t.who.includes('MR') && !t.done);
  const late = mine.filter((t) => t.due && t.due < TODAY);
  const today = mine.filter((t) => t.due === TODAY);
  return (
    <div className="ps-panel">
      <div className="ps-panel-head">
        <span className="lp-label">Status</span>
        <h3 className="ps-panel-h">Nobody has to ask for an update</h3>
        <p className="ps-panel-foot">Home shows every board’s health with the reason, so Friday’s status round-up is already written.</p>
      </div>
      <div className="ps-spread">
      <div className="ps-was">
        <span className="ps-was-top"><SourceMark id="chat" size={18} />Team chat<em>Fri 3:40 PM</em></span>
        <span className="ps-was-text"><span className="lp-sr">No longer needed: </span>Can everyone send me a status update by 4?</span>
      </div>
      <div className="ps-mini">
        <span className="ps-mini-top"><Icon name="mail" size={14} /><b>Marco’s daily digest</b><span className="ps-tag">8:00</span></span>
        <span className="ps-mini-row ps-mini-sum">{late.length} overdue</span>
        {late.map((t) => <span key={t.id} className="ps-mini-row"><span className="ps-dot" data-tone="late" />{t.title}</span>)}
        <span className="ps-mini-row"><span className="ps-dot" data-tone="today" />{today.length ? `${today.length} due today` : 'Nothing due today'}</span>
      </div>
      <div className="ps-mini">
        <span className="ps-mini-top"><Icon name="user" size={14} /><b>My tasks</b><span className="ps-mini-who"><Avatars who={['MR']} />Marco</span></span>
        {mine.map((t) => <span key={t.id} className="ps-mini-row"><span className="ps-dot" data-tone={t.due && t.due < TODAY ? 'late' : 'ok'} />{t.title}</span>)}
      </div>
      </div>
    </div>
  );
}

/* ───────── the section ───────── */

/** `intro` (optional) is the page's opening (headline and sign-up), shown above the story so the
    two read as one first screen. */
export function ProblemStory({ intro = null }) {
  const [s, dispatch] = useReducer(reducer, INIT);
  const reduce = useReducedMotion();
  const [inView, setInView] = useState(false);
  const stageRef = useRef(null);
  const winRef = useRef(null);
  const fromRect = useRef(new Map());
  const prevPos = useRef(new Map());
  const prevPulled = useRef(null);

  // What's on screen, derived: reduced motion skips straight to the organised state.
  const pulled = useMemo(() => (reduce || s.step >= 1 ? withAll(s.pulled) : s.pulled), [reduce, s.step, s.pulled]);
  const phase = reduce ? (s.step >= 2 ? 4 : 0) : s.step >= 3 ? 4 : s.step === 2 ? s.phase : 0;
  // Step five: which Keni AI feature is playing and how far it got (its outcome with reduced motion).
  const keniOn = s.step === LAST;
  const feat = KENI[s.k];
  const kb = reduce ? KENI_END[s.k] : s.kb;
  const moved = keniOn && feat.id === 'ask' && kb === 4;
  const created = keniOn && feat.id === 'notes' && kb === 4;
  const tasks = useMemo(() => buildTasks(pulled, phase, { moved, created }), [pulled, phase, moved, created]);
  const view = s.step === 3 ? 'home' : keniOn ? feat.view : s.view;
  const changed = keniOn && feat.id === 'ask' && kb >= 4 ? KENI_ASK.moved : [];
  const fresh = created ? ['k1', 'k2'] : s.note && s.note.kind === 'scrap' ? SCRAP_BY[s.note.id].fly : s.note && s.note.kind === 'phase' ? ({ 1: ['qa'], 2: ['qa'], 3: ['t61'], 4: ['n1'] })[s.note.id] || [] : [];
  const trello = pulled.includes('trello');
  const homeKeni = keniOn ? { catching: feat.id === 'catchup' && kb === 1, week: feat.id === 'week' ? [null, 'writing', 'typing', 'copied'][kb] : null } : {};

  // Start when the stage is on screen, pause when it leaves.
  useEffect(() => {
    const el = stageRef.current;
    if (!el || typeof IntersectionObserver === 'undefined') return undefined;
    const io = new IntersectionObserver(([e]) => setInView(e.isIntersecting), { rootMargin: '-18% 0px -18% 0px' });
    io.observe(el);
    return () => io.disconnect();
  }, []);

  // The story's own clock.
  const beat = useMemo(() => nextBeat(s.step, s.pulled.length, s.view, s.phase, s.playing, s.mode, s.k, s.kb), [s.step, s.pulled.length, s.view, s.phase, s.playing, s.mode, s.k, s.kb]);
  useEffect(() => {
    // Autoplay waits for the stage to be on screen; what the visitor started (pull all, run again) carries on.
    if (!beat || reduce || (!inView && !beat.own)) return undefined;
    const t = setTimeout(() => dispatch(beat.a), beat.d);
    return () => clearTimeout(t);
  }, [beat, inView, reduce]);

  // Any touch inside the story stops autoplay; it picks up again 20 seconds after the last one.
  const [touchedAt, setTouchedAt] = useState(0);
  useEffect(() => {
    const el = stageRef.current && stageRef.current.closest('section');
    if (!el) return undefined;
    const touch = () => setTouchedAt(Date.now());
    el.addEventListener('pointerdown', touch);
    el.addEventListener('keydown', touch);
    return () => { el.removeEventListener('pointerdown', touch); el.removeEventListener('keydown', touch); };
  }, []);
  useEffect(() => {
    if (s.playing || reduce || s.mode) return undefined;
    const t = setTimeout(() => dispatch({ type: 'RESUME' }), 20000);
    return () => clearTimeout(t);
  }, [s.playing, s.mode, touchedAt, reduce]);

  // On narrow screens the rail scrolls sideways: keep the current step in sight (the rail only, never the page).
  const railRef = useRef(null);
  useEffect(() => {
    const bar = railRef.current;
    const btn = bar && bar.querySelectorAll('.ps-step')[s.step];
    if (!btn || bar.scrollWidth <= bar.clientWidth + 1) return;
    const li = btn.parentElement;
    if (li.offsetLeft < bar.scrollLeft || li.offsetLeft + li.offsetWidth > bar.scrollLeft + bar.clientWidth) {
      bar.scrollTo({ left: Math.max(0, li.offsetLeft - 16), behavior: reduce ? 'auto' : 'smooth' });
    }
  }, [s.step, reduce]);

  // Notes fade after a few seconds.
  const note = s.note;
  useEffect(() => {
    if (!note) return undefined;
    const t = setTimeout(() => dispatch({ type: 'NOTE_CLEAR', seq: note.seq }), 3600);
    return () => clearTimeout(t);
  }, [note]);

  // Fly new arrivals in from their scrap, slide everything that moved, fade in what's new.
  // Positions are measured inside the window, so the window itself moving (a taller panel above
  // it on narrow screens) doesn't make every card slide.
  useLayoutEffect(() => {
    const root = stageRef.current;
    const win = winRef.current;
    if (!root || !win) return;
    const els = [...win.querySelectorAll('[data-flip]')];
    const pos = new Map();
    els.forEach((el) => { const p = layoutPos(el, win); if (p) pos.set(el.dataset.flip, p); });
    const first = prevPulled.current === null;
    const before = prevPulled.current || [];
    prevPulled.current = pulled;
    const prev = prevPos.current;
    prevPos.current = pos;
    if (first || reduce || typeof win.animate !== 'function') return;
    const rootBox = root.getBoundingClientRect();
    const winAt = layoutPos(win, root) || { x: 0, y: 0 };
    const flown = new Set();
    pulled.forEach((id) => {
      if (before.includes(id)) return;
      const scrapEl = root.querySelector(`[data-scrap="${id}"]`);
      const src = fromRect.current.get(id) || (scrapEl ? scrapEl.getBoundingClientRect() : null);
      fromRect.current.delete(id);
      if (!src) return;
      SCRAP_BY[id].fly.forEach((fid, k) => {
        const el = els.find((e) => e.dataset.flip === fid);
        const to = pos.get(fid);
        if (!el || !to) return;
        flown.add(fid);
        flyIn(el, src, rootBox, { ...to, x: to.x + winAt.x, y: to.y + winAt.y }, k * 160, root);
      });
    });
    els.forEach((el, i) => {
      const id = el.dataset.flip;
      const now = pos.get(id);
      if (!now || flown.has(id)) return;
      const was = prev.get(id);
      if (!was) {
        el.animate([{ opacity: 0, transform: 'translateY(8px)' }, { opacity: 1, transform: 'none' }], { duration: 420, delay: Math.min(i, 12) * 22, easing: EASE, fill: 'backwards' });
        return;
      }
      const dx = was.x - now.x, dy = was.y - now.y;
      if (Math.abs(dx) < 1 && Math.abs(dy) < 1) return;
      el.getAnimations().forEach((a) => a.cancel());
      el.animate([{ transform: `translate(${dx}px, ${dy}px)` }, { transform: 'none' }], { duration: 620, easing: EASE });
    });
  });

  const onPull = (id, from) => {
    if (from) fromRect.current.set(id, from);
    dispatch({ type: 'PULL', id, user: true });
  };
  const hitWindow = (x, y) => {
    const w = winRef.current;
    if (!w) return false;
    const r = w.getBoundingClientRect();
    return x >= r.left && x <= r.right && y >= r.top && y <= r.bottom;
  };
  const onDrag = (over) => {
    const el = stageRef.current;
    if (!el) return;
    if (over === null) { delete el.dataset.dragging; delete el.dataset.over; return; }
    el.dataset.dragging = '';
    if (over) el.dataset.over = ''; else delete el.dataset.over;
  };

  const progress = s.step === 0 ? pulled.length / N : s.step === 1 ? VIEW_IDS.indexOf(s.view) / (VIEW_IDS.length - 1) : s.step === 2 ? phase / 4
    : s.step === LAST ? (s.k + (kb + 1) / feat.beats.length) / KENI.length : 1;
  const ViewEl = { board: BoardView, list: ListView, table: TableView, calendar: CalendarView, timeline: TimelineView }[view];

  return (
    <section className={'lp-sec ps' + (intro ? ' ps-first' : '')} data-field="page" aria-labelledby={intro ? 'lp-hero-h' : 'ps-h'}>
      {intro}
      {intro ? null : (
        <div className="lp-wrap">
          <div className="lp-center-head" data-rise="">
            <p className="lp-label">Why projects slip</p>
            <h2 id="ps-h" className="lp-h2">Work gets lost between tools</h2>
            <p className="lp-lead">Requests in chat, dates in a spreadsheet, action items in meeting notes. Bring them onto one board, and the plan, the work and the status stay together.</p>
          </div>
        </div>
      )}

      <div className="ps-wide" data-rise="" style={{ '--i': 1 }}>
        <div className="ps-railbar" ref={railRef}>
          <ol className="ps-rail" aria-label="The story, step by step">
            {STEPS.map((st, i) => (
              <li key={st.n}>
                <button type="button" className="ps-step" aria-current={s.step === i ? 'step' : undefined} data-state={i < s.step ? 'done' : i === s.step ? 'on' : 'next'}
                  onClick={() => dispatch({ type: 'STEP', step: i, user: true })}>
                  <span className="ps-step-bar" aria-hidden="true"><i style={{ transform: `scaleX(${i < s.step ? 1 : i === s.step ? Math.max(0.04, progress) : 0})` }} /></span>
                  <span className="ps-step-n" aria-hidden="true">{st.n}</span>
                  <span className="ps-step-title">{st.title}</span>
                  <span className="ps-step-line">{st.line}</span>
                  <span className="ps-step-was"><span className="lp-sr">Instead of: </span><s>{st.was}</s></span>
                </button>
              </li>
            ))}
          </ol>
        </div>
        <p className="ps-rail-now" aria-hidden="true"><b>{STEPS[s.step].title}.</b> {STEPS[s.step].line}</p>

        <div ref={stageRef} className="ps-stage" data-step={s.step} data-inview={inView ? '' : undefined} data-reduce={reduce ? '' : undefined}>
          <div className="ps-side" key={s.step}>
            {s.step === 0 ? <Field pulled={pulled} reduce={reduce} dispatch={dispatch} onPull={onPull} hitWindow={hitWindow} onDrag={onDrag} mode={s.mode} /> : null}
            {s.step === 1 ? <PlanPanel view={s.view} dispatch={dispatch} /> : null}
            {s.step === 2 ? <RulesPanel phase={phase} dispatch={dispatch} reduce={reduce} /> : null}
            {s.step === 3 ? <StatusPanel tasks={tasks} /> : null}
            {keniOn ? <KeniPanel k={s.k} kb={kb} dispatch={dispatch} reduce={reduce} /> : null}
          </div>

          <div ref={winRef} className="ps-win">
            <div className="ps-win-bar">
              <span className="ps-win-where">
                {/* eslint-disable-next-line @next/next/no-img-element */}
                <img src="/brand/taskeni-mark.svg" alt="" width={20} height={20} />
                <span className="ps-win-crumb"><small>Taskeni Team</small><b>{view === 'home' ? 'Home' : 'Product launch'}</b></span>
              </span>
              <span className="ps-win-boards" aria-hidden="true">
                <Icon name="layout-grid" size={13} />{trello ? 5 : 4} boards
                {trello ? <span className="ps-win-new" data-flip="trello"><SourceMark id="trello" size={16} />Press kit</span> : null}
              </span>
              <span className="ps-win-tools" aria-hidden="true">
                <span className="ps-bell"><Icon name="bell" size={16} />{phase >= 4 ? <i>1</i> : null}</span>
                <Avatars who={['DF', 'PR', 'MR', 'AC', 'JW']} />
              </span>
            </div>
            {view !== 'home' ? (
              <div className="ps-tabs" role="group" aria-label="Board views">
                {VIEWS.map((v) => (
                  <button key={v.id} type="button" className="ps-tab" aria-pressed={view === v.id} onClick={() => dispatch({ type: 'VIEW', view: v.id, user: true })}>
                    <Icon name={v.icon} size={14} /><span>{v.name}</span>
                  </button>
                ))}
              </div>
            ) : null}
            <div className="ps-win-body" aria-hidden="true" data-keni={keniOn ? feat.id : undefined}>
              <div className="ps-view" key={view} data-view={view}>
                {view === 'home' ? <HomeView tasks={tasks} trello={trello} keni={homeKeni} reduce={reduce} /> : <ViewEl tasks={tasks} fresh={fresh} changed={changed} ran={s.step === 2 && phase >= 2} />}
              </div>
              {keniOn ? <KeniLayer k={s.k} kb={kb} reduce={reduce} /> : null}
              {s.step === 2 && phase >= 4 ? (
                <div className="ps-pop">
                  <span className="ps-pop-top"><Icon name="bell" size={13} /><b>Reminder</b><em>now</em></span>
                  <span className="ps-pop-text">Draft the pricing FAQ is due tomorrow</span>
                  <span className="ps-pop-who"><Avatars who={['AC']} />Amara Cole · Product launch</span>
                </div>
              ) : null}
              <Toast note={s.note} />
            </div>
          </div>
          <svg className="ps-trails" aria-hidden="true" />
        </div>
      </div>
      <p className="lp-sr" aria-live="polite">{s.say}</p>
    </section>
  );
}
