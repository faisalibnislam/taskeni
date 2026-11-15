'use client';

/*
 * The Keni AI band: a working tour of Keni AI on the dark field. A rail of real capabilities, a
 * console drawn in the app's language where each one plays a short script (the question types
 * itself, Keni AI reads the work it cites, the answer streams in, proposed changes wait for
 * Apply), and a stage of tasks that light up as they're read and change when you Apply; Undo puts
 * them back. It tours by itself while in view and stops as soon as the visitor picks something.
 * Reduced motion shows every end state at once. Without script, the first capability reads in full.
 * Scripts and sources: ./data.js. Styles: ./keni.css (all under .kn).
 */
import { useEffect, useReducer, useRef, useState } from 'react';
import { Icon } from '@/site/ui';
import { AV, PHOTO, TINT, useReducedMotion } from '../bits';
import { CAPS, CREDITS, PEOPLE, TASKS } from './data';
import './keni.css';

const END = 1e9; // "everything has happened": the state shown before the tour starts and with reduced motion
const CHAR = 24;
const SOURCE = 300;
const WORD = 36;
const ITEM = 220;

/** When each beat of a capability's script happens, in ms from its start. */
function timeline(cap) {
  let t = 350;
  const typeStart = t;
  const typeLen = cap.input ? Math.min(1800, cap.input.length * CHAR) : 0;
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
const TL = CAPS.map(timeline);

/* ───────── state ───────── */

const INITIAL = { cap: 0, t: END, started: false, inView: false, auto: true, hold: false, touched: false, applied: null, off: [] };

function reducer(s, a) {
  const tl = TL[s.cap];
  switch (a.type) {
    case 'view':
      return a.on && !s.started ? { ...s, inView: true, started: true, t: 0 } : { ...s, inView: a.on };
    case 'tick': {
      if (!s.started) return s;
      const t = s.t + a.dt;
      if (s.auto && t >= tl.end) {
        if (s.hold) return { ...s, t: tl.end };
        return { ...s, cap: (s.cap + 1) % CAPS.length, t: 0, applied: null, off: [] };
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
}

/** What's on screen at time t, derived from the script. */
function beats(cap, tl, t) {
  const typed = cap.input ? Math.round(Math.max(0, Math.min(1, (t - tl.typeStart) / tl.typeLen)) * cap.input.length) : 0;
  const lit = t < tl.readStart ? 0 : Math.min(cap.sources.length, Math.floor((t - tl.readStart) / SOURCE) + 1);
  const words = t < tl.ansStart ? 0 : Math.min(tl.words, Math.ceil((t - tl.ansStart) / WORD));
  const n = cap.items ? cap.items.length : 0;
  const shown = t < tl.itemsStart ? 0 : Math.min(n, Math.floor((t - tl.itemsStart) / ITEM) + 1);
  return {
    typed,
    typing: cap.input && t >= tl.typeStart && t < tl.typeStart + tl.typeLen,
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

/* ───────── small pieces ───────── */

const Mark = ({ size = 22, className }) => (
  // eslint-disable-next-line @next/next/no-img-element
  <img src="/brand/keni-ai-mark.svg" alt="" width={size} height={size} className={className || 'kn-mark'} />
);
// eslint-disable-next-line @next/next/no-img-element
const Av = ({ who }) => <span className="kn-av" style={{ background: AV[who] }} title={PEOPLE[who]}>{PHOTO[who] ? <img src={PHOTO[who]} alt="" width={24} height={24} className="kn-av-img" /> : who}</span>;
const Chip = ({ tint = 'sage', children }) => <span className="kn-chip" style={{ background: TINT[tint][0], color: TINT[tint][1] }}>{children}</span>;
const UndoIcon = () => (
  <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><path d="M9 14 4 9l5-5" /><path d="M4 9h10.5a5.5 5.5 0 0 1 0 11H11" /></svg>
);

/** Text that arrives a piece at a time; the rest holds its space so nothing jumps. */
function Stream({ text, count, by = 'word', caret }) {
  const parts = by === 'word' ? text.split(' ') : null;
  const head = by === 'word' ? parts.slice(0, count).join(' ') : text.slice(0, count);
  const rest = by === 'word' ? (count < parts.length ? (count ? ' ' : '') + parts.slice(count).join(' ') : '') : text.slice(count);
  return (
    <>
      {head}
      {caret ? <span className="kn-caret" aria-hidden="true" /> : null}
      {rest ? <span className="kn-ghost" aria-hidden="true">{rest}</span> : null}
    </>
  );
}

function Reading({ cap, b }) {
  return (
    <div className="kn-reading" data-on={b.readOn || undefined} aria-hidden={!b.readOn || undefined}>
      <span className="kn-reading-label">
        {b.reading ? <><span className="kn-spin" aria-hidden="true" />{cap.reading}</> : <><Icon name="eye" size={14} />Read</>}
      </span>
      <span className="kn-sources">
        {cap.sources.map((src, i) => (
          <span key={src} className="kn-src" data-lit={i < b.lit || undefined} data-now={b.reading && i === b.lit - 1 ? '' : undefined}>{src}</span>
        ))}
      </span>
    </div>
  );
}

/* ───────── the console ───────── */

function Actions({ cap, b, applied, picked, dispatch }) {
  const n = picked.length;
  if (!b.done) return null;
  if (applied) {
    return (
      <div className="kn-actions" data-applied="">
        <span className="kn-ok"><Icon name="circle-check" size={16} />{cap.done(n)}</span>
        {cap.undo ? <button type="button" className="kn-btn kn-btn-line" onClick={() => dispatch({ type: 'undo' })}><UndoIcon />Undo</button> : <button type="button" className="kn-btn kn-btn-line" onClick={() => dispatch({ type: 'replay' })}><Icon name="repeat" size={14} />Replay</button>}
      </div>
    );
  }
  return (
    <div className="kn-actions">
      {cap.alt ? <span className="kn-btn kn-btn-quiet" aria-hidden="true">{cap.alt}</span> : null}
      <button type="button" className="kn-btn kn-btn-sun" disabled={!n} onClick={() => dispatch({ type: 'apply' })}>
        <Icon name="check" size={15} />{cap.apply(n)}
      </button>
    </div>
  );
}

function Checks({ cap, b, applied, off, dispatch, render }) {
  return (
    <ul className="kn-checks" aria-label={cap.itemsTitle}>
      {cap.items.map((it, i) => {
        const shown = i < b.shown;
        const on = !off.includes(i);
        return (
          <li key={it.text} className="kn-check" data-show={shown || undefined} data-on={on || undefined} data-done={applied && on ? '' : undefined} inert={!shown || undefined}>
            <label>
              <input type="checkbox" checked={on} disabled={!!applied} onChange={() => dispatch({ type: 'toggle', i })} />
              <span className="kn-box" aria-hidden="true"><Icon name="check" size={12} strokeWidth={2.2} /></span>
              {render ? render(it) : <span className="kn-check-text">{it.text}</span>}
            </label>
          </li>
        );
      })}
    </ul>
  );
}

function Body({ cap, tl, b, applied, off, picked, dispatch, onCite }) {
  const cites = (keys) => (
    <span className="kn-cites">
      {keys.map((k) => <span key={k} className="kn-cite" onPointerEnter={() => onCite(k)} onPointerLeave={() => onCite(null)}>{k}</span>)}
    </span>
  );
  const press = (label, alt) => (
    <div className="kn-press-row">
      {alt ? <span className="kn-btn kn-btn-line kn-fake" aria-hidden="true"><Mark size={14} className="kn-mark-sm" />{alt}</span> : null}
      <span className="kn-btn kn-btn-line kn-fake" data-pressed={b.pressed || undefined} aria-hidden="true">
        <Mark size={14} className="kn-mark-sm" />{b.reading ? cap.busy : label}
      </span>
    </div>
  );

  if (cap.kind === 'ask') {
    const keys = TASKS.filter((x) => cap.cites.includes(x.id)).map((x) => x.key);
    return (
      <>
        <div className="kn-q">
          <span className="kn-q-text"><Stream text={cap.input} count={b.typed} by="char" caret={b.typing} /></span>
          <Av who="DF" />
        </div>
        <Reading cap={cap} b={b} />
        <div className="kn-a" data-on={b.words > 0 || undefined}>
          <Mark size={26} className="kn-a-mark" />
          <div className="kn-a-main">
            <p className="kn-a-text"><Stream text={cap.answer} count={b.words} /></p>
            {!cap.items ? <div className="kn-fade" data-on={b.done || undefined}>{cites(keys)}</div> : null}
            {cap.items ? (
              <div className="kn-fade" data-on={b.shown > 0 || undefined}>
                <p className="kn-sub">{cap.itemsTitle}</p>
                <Checks cap={cap} b={b} applied={applied} off={off} dispatch={dispatch} />
                <Actions cap={cap} b={b} applied={applied} picked={picked} dispatch={dispatch} />
              </div>
            ) : null}
          </div>
        </div>
        {cap.foot ? <p className="kn-foot kn-fade" data-on={b.done || undefined}>{cap.foot}</p> : null}
      </>
    );
  }

  if (cap.kind === 'points') {
    return (
      <>
        <div className="kn-card-box">
          <div className="kn-box-head"><b>At a glance</b>{press(cap.press)}</div>
          <div className="kn-glance">
            <span><b>12</b><small>Open</small></span><span><b>2</b><small>Overdue</small></span><span><b>3</b><small>Due this week</small></span>
          </div>
        </div>
        <Reading cap={cap} b={b} />
        <div className="kn-fade" data-on={b.shown > 0 || undefined}>
          <p className="kn-sub"><Mark size={14} className="kn-mark-sm" />{cap.title}</p>
          <ul className="kn-points">
            {cap.items.map((it, i) => (
              <li key={it.text} data-show={i < b.shown || undefined}>{it.text} {cites(it.keys)}</li>
            ))}
          </ul>
        </div>
        <p className="kn-foot kn-fade" data-on={b.done || undefined}>{cap.foot}</p>
      </>
    );
  }

  if (cap.kind === 'steps') {
    return (
      <>
        <div className="kn-task-head">
          <span className="kn-key">TSK-274</span>
          <b>Launch email for the calendar view</b>
          <span className="kn-task-meta"><Chip tint="melon">Email</Chip><span>Content calendar · Scheduled</span><Av who="MR" /></span>
        </div>
        {press(cap.press, cap.pressAlt)}
        <Reading cap={cap} b={b} />
        <div className="kn-panel-soft kn-fade" data-on={b.shown > 0 || undefined}>
          <p className="kn-sub">{cap.itemsTitle}</p>
          <Checks cap={cap} b={b} applied={applied} off={off} dispatch={dispatch} />
          <Actions cap={cap} b={b} applied={applied} picked={picked} dispatch={dispatch} />
        </div>
      </>
    );
  }

  if (cap.kind === 'notes') {
    return (
      <>
        <div className="kn-field">
          <span className="kn-field-label">Task</span>
          <div className="kn-textarea"><Stream text={cap.input} count={b.typed} by="char" caret={b.typing} /></div>
        </div>
        {press(cap.press)}
        <Reading cap={cap} b={b} />
        <div className="kn-fade" data-on={b.shown > 0 || undefined}>
          <p className="kn-sub">{cap.itemsTitle}</p>
          <Checks cap={cap} b={b} applied={applied} off={off} dispatch={dispatch} render={(it) => (
            <span className="kn-draft">
              <span className="kn-check-text">{it.text}</span>
              <span className="kn-draft-meta"><Av who={it.who} /><Chip tint="sage">{it.due}</Chip>{it.label ? <Chip tint={it.label[1]}>{it.label[0]}</Chip> : null}</span>
            </span>
          )} />
          <Actions cap={cap} b={b} applied={applied} picked={picked} dispatch={dispatch} />
        </div>
      </>
    );
  }

  if (cap.kind === 'prose') {
    return (
      <>
        <div className="kn-card-box">
          <div className="kn-box-head"><b>This week</b>{press(cap.press)}</div>
          <div className="kn-glance">
            {cap.stats.map(([n, l]) => <span key={l}><b>{n}</b><small>{l}</small></span>)}
          </div>
        </div>
        <Reading cap={cap} b={b} />
        <div className="kn-a" data-on={b.words > 0 || undefined}>
          <Mark size={26} className="kn-a-mark" />
          <div className="kn-a-main">
            <p className="kn-sub">Summary</p>
            <p className="kn-a-text"><Stream text={cap.answer} count={b.words} /></p>
            <div className="kn-press-row kn-fade" data-on={b.done || undefined} aria-hidden="true">
              <span className="kn-btn kn-btn-line kn-fake"><Icon name="copy" size={14} />Copy</span>
              <span className="kn-btn kn-btn-quiet kn-fake">Rewrite summary</span>
            </div>
          </div>
        </div>
        <p className="kn-foot kn-fade" data-on={b.done || undefined}>{cap.foot}</p>
      </>
    );
  }

  // search
  return (
    <>
      <div className="kn-search">
        <Icon name="search" size={17} />
        <span className="kn-search-text"><Stream text={cap.input} count={b.typed} by="char" caret={b.typing || (!b.readOn && tl.typeLen > 0)} /></span>
        <span className="kn-kbd" aria-hidden="true">esc</span>
      </div>
      <Reading cap={cap} b={b} />
      <div className="kn-fade" data-on={b.shown > 0 || undefined}>
        <p className="kn-group">Tasks</p>
        <p className="kn-none">No tasks with those words</p>
        <p className="kn-group"><Mark size={14} className="kn-mark-sm" />Keni AI search</p>
        <ul className="kn-results">
          {cap.items.map((it, i) => (
            <li key={it.text} data-show={i < b.shown || undefined}>
              <Mark size={16} className="kn-mark-sm" />
              <span><b>{it.text}</b><small>{it.meta}</small></span>
            </li>
          ))}
        </ul>
      </div>
      <p className="kn-foot kn-fade" data-on={b.done || undefined}>{cap.foot}</p>
    </>
  );
}

/* ───────── the stage: the work Keni AI reads ───────── */

function stageTasks(cap, applied, picked) {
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

function Stage({ cap, b, applied, picked, hover }) {
  const { list, changed } = stageTasks(cap, applied, picked);
  const boards = ['Content calendar', 'Product launch'];
  const nRead = cap.reads.length;
  const readNow = b.reading ? Math.ceil(b.readFrac * nRead) : b.readDone ? nRead : 0;
  const litIds = new Set(cap.reads.slice(0, readNow));
  const cited = b.answered && (cap.answer ? true : b.shown > 0);
  let status = 'Sample workspace';
  if (b.reading) status = cap.reads.length ? 'Reading ' + cap.reads.length + (cap.reads.length === 1 ? ' task' : ' tasks') : 'Reading your notes';
  else if (applied && (changed.size || cap.kind === 'notes')) status = 'Applied: one batch';
  else if (b.readDone && cap.cites.length) status = cap.kind === 'search' ? 'Found by meaning' : 'Cited in the answer';
  return (
    <div className="kn-stage" data-reading={b.reading || undefined} aria-label="Sample tasks Keni AI reads" role="group">
      <div className="kn-stage-head">
        <span className="kn-ws"><span className="kn-ws-tile">T</span><b>Taskeni Team</b></span>
        <span className="kn-stage-status" data-live={b.reading || undefined}>{status}</span>
      </div>
      <div className="kn-scan" aria-hidden="true" />
      {boards.map((board) => (
        <div key={board} className="kn-board">
          <p className="kn-board-name">{board}</p>
          <ul className="kn-cards">
            {list.filter((x) => x.board === board).map((x) => {
              const isCited = cited && cap.cites.includes(x.id);
              return (
                <li key={x.id} className="kn-task" data-lit={litIds.has(x.id) || undefined} data-cited={isCited || hover === x.key || undefined} data-changed={changed.has(x.id) || undefined} data-fresh={x.fresh || undefined}>
                  <span className="kn-task-dot" aria-hidden="true" />
                  <span className="kn-task-main">
                    <span className="kn-task-title">{x.title}</span>
                    <span className="kn-task-sub">{x.key} · {x.list}{x.fresh ? <span className="kn-new">New</span> : null}</span>
                  </span>
                  <span className="kn-task-side">
                    {x.check ? <span key={'c' + x.check} className="kn-pop kn-chip kn-chip-line"><Icon name="circle-check" size={12} />{x.check}</span> : null}
                    <span key={'d' + x.due} className="kn-pop"><Chip tint={x.tone}>{x.due}</Chip></span>
                    <span key={'w' + x.who.join()} className="kn-pop kn-avs">{x.who.map((w) => <Av key={w} who={w} />)}</span>
                  </span>
                </li>
              );
            })}
          </ul>
        </div>
      ))}
      <p className="kn-legend"><span><i data-k="lit" />Read</span><span><i data-k="cited" />Cited</span><span><i data-k="changed" />Changed</span><small>Sample data</small></p>
    </div>
  );
}

/* ───────── trust strip ───────── */

function Trust() {
  const top = Math.max(...CREDITS.map((c) => c.n));
  return (
    <ul className="kn-trust" aria-label="How Keni AI stays in your control">
      <li className="kn-tile" data-rise="">
        <div className="kn-viz" aria-hidden="true">
          <span className="kn-vchip"><Icon name="check" size={12} />Content calendar</span>
          <span className="kn-vchip"><Icon name="check" size={12} />Product launch</span>
          <span className="kn-vchip" data-off=""><Icon name="lock" size={12} />A private board you’re not on</span>
        </div>
        <b>Reads only what you can see</b>
        <span>Answers come from the boards you can open. Private boards you’re not on stay out.</span>
      </li>
      <li className="kn-tile" data-rise="" style={{ '--i': 1 }}>
        <div className="kn-viz" aria-hidden="true">
          <span className="kn-vstack"><i /><i /><i /></span>
          <span className="kn-btn kn-btn-sun kn-fake"><Icon name="check" size={14} />Apply 3 changes</span>
        </div>
        <b>Nothing changes until Apply</b>
        <span>Keni AI proposes. You untick what you don’t want, then Apply.</span>
      </li>
      <li className="kn-tile" data-rise="" style={{ '--i': 2 }}>
        <div className="kn-viz" aria-hidden="true">
          <span className="kn-key-cap">⌘</span><span className="kn-key-cap">Z</span>
          <span className="kn-vundo"><UndoIcon />5 changes, one Undo</span>
        </div>
        <b>One Undo takes back the batch</b>
        <span>Every change from one Apply goes back together.</span>
      </li>
      <li className="kn-tile" data-rise="">
        <div className="kn-viz" aria-hidden="true">
          <span className="kn-switch"><i /></span>
          <span className="kn-switch-label">Turn on Keni AI for this workspace</span>
        </div>
        <b>Off until an owner turns it on</b>
        <span>An owner or admin decides. While it’s off, nothing from your workspace is sent.</span>
      </li>
      <li className="kn-tile" data-rise="" style={{ '--i': 1 }}>
        <div className="kn-viz kn-viz-qa" aria-hidden="true">
          <span className="kn-vq">Delete the old drafts</span>
          <span className="kn-va"><Mark size={14} className="kn-mark-sm" />I don’t delete. I can archive it instead.</span>
        </div>
        <b>Never deletes</b>
        <span>Nothing is ever deleted. Archiving can be undone, and invites, roles and settings are for owners and admins only.</span>
      </li>
      <li className="kn-tile" data-rise="" style={{ '--i': 2 }}>
        <div className="kn-viz kn-viz-bars">
          {CREDITS.map((c) => (
            <span key={c.id} className="kn-bar">
              <span className="kn-bar-name">{c.name}</span>
              <span className="kn-bar-track" aria-hidden="true"><i style={{ '--w': Math.max(0.1, c.n / top) }} /></span>
              <span className="kn-bar-n">{c.n.toLocaleString('en-GB')}</span>
            </span>
          ))}
        </div>
        <b>Credits on every plan</b>
        <span>A monthly allowance: per workspace on Free, per member and pooled on Pro and Business. Search by meaning uses none.</span>
      </li>
    </ul>
  );
}

/* ───────── the band ───────── */

export function KeniStory() {
  const reduce = useReducedMotion();
  const [s, dispatch] = useReducer(reducer, INITIAL);
  const [hover, setHover] = useState(null);
  const consoleRef = useRef(null);
  const tabRefs = useRef([]);

  const cap = CAPS[s.cap];
  const tl = TL[s.cap];
  const t = reduce ? END : s.t;
  const auto = s.auto && !reduce;
  const b = beats(cap, tl, t);
  const applied = s.applied ?? (auto && tl.applyAt != null && t >= tl.applyAt);
  const picked = cap.items ? cap.items.map((_, i) => i).filter((i) => !s.off.includes(i)) : [];
  const running = s.started && s.inView && !reduce && (auto || s.t < tl.end);

  // Start when the console comes into view; pause while it's off screen.
  useEffect(() => {
    const el = consoleRef.current;
    if (!el || typeof IntersectionObserver === 'undefined') return undefined;
    const io = new IntersectionObserver(([e]) => dispatch({ type: 'view', on: e.isIntersecting }), { threshold: 0.35 });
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

  // On narrow screens the rail scrolls sideways: keep the current capability in sight (the rail only, never the page).
  useEffect(() => {
    const tab = tabRefs.current[s.cap];
    const rail = tab && tab.parentElement;
    if (!rail || rail.scrollWidth <= rail.clientWidth) return;
    const left = tab.offsetLeft - 24;
    if (tab.offsetLeft < rail.scrollLeft || tab.offsetLeft + tab.offsetWidth > rail.scrollLeft + rail.clientWidth - 32) rail.scrollTo({ left, behavior: reduce ? 'auto' : 'smooth' });
  }, [s.cap, reduce]);

  const select = (i) => dispatch({ type: 'select', i, reduce });
  const onKey = (e) => {
    const k = e.key;
    let next = null;
    if (k === 'ArrowDown' || k === 'ArrowRight') next = (s.cap + 1) % CAPS.length;
    else if (k === 'ArrowUp' || k === 'ArrowLeft') next = (s.cap + CAPS.length - 1) % CAPS.length;
    else if (k === 'Home') next = 0;
    else if (k === 'End') next = CAPS.length - 1;
    if (next == null) return;
    e.preventDefault();
    select(next);
    tabRefs.current[next]?.focus();
  };

  const progress = auto && s.started ? Math.min(1, s.t / tl.end) : 0;
  let live = '';
  // Announced only after the visitor picks something, so the self-running tour stays quiet.
  if (s.touched && !auto && b.done) {
    if (applied && cap.done) live = cap.done(picked.length);
    else if (cap.answer) live = cap.answer;
    else if (cap.items) live = (cap.title || cap.itemsTitle || 'Keni AI search') + ': ' + cap.items.map((x) => x.text).join('; ');
  }

  return (
    <section className="kn" data-field="ink" aria-labelledby="kn-h">
      <div className="kn-glow" aria-hidden="true" />
      <div className="kn-wrap">
        <div className="kn-head" data-rise="">
          <div>
            <p className="kn-eyebrow"><Mark size={28} className="kn-eyebrow-mark" />Keni AI</p>
            <h2 id="kn-h" className="kn-h2">Keni AI reads your boards, <span className="kn-nowrap">then waits</span> for your OK</h2>
          </div>
          <div className="kn-head-r">
            <p className="kn-lead">Ask in plain words, catch up in seconds, turn notes into tasks. Every change waits for Apply, and one Undo takes the whole batch back.</p>
            <p className="kn-hint"><span className="kn-keys"><span className="kn-key-cap">⌘</span><span className="kn-key-cap">J</span></span> opens Ask Keni AI from anywhere</p>
          </div>
        </div>

        <div className="kn-demo" data-rise="" style={{ '--i': 1 }}
          onPointerEnter={() => dispatch({ type: 'hold', on: true })} onPointerLeave={() => dispatch({ type: 'hold', on: false })}>
          <div className="kn-rail">
            <div className="kn-rail-top">
              <span className="kn-label" id="kn-rail-label">See it work</span>
              {!reduce ? (
                <button type="button" className="kn-play" onClick={() => dispatch({ type: 'auto', on: !auto })} aria-label={auto ? 'Pause the tour' : 'Play the tour'}>
                  {auto
                    ? <svg width="12" height="12" viewBox="0 0 12 12" aria-hidden="true"><rect x="2" y="1.5" width="2.6" height="9" rx="1" fill="currentColor" /><rect x="7.4" y="1.5" width="2.6" height="9" rx="1" fill="currentColor" /></svg>
                    : <svg width="12" height="12" viewBox="0 0 12 12" aria-hidden="true"><path d="M3 1.8v8.4a.6.6 0 0 0 .9.5l7-4.2a.6.6 0 0 0 0-1L3.9 1.3a.6.6 0 0 0-.9.5Z" fill="currentColor" /></svg>}
                  <span>{auto ? 'Pause' : 'Play'}</span>
                </button>
              ) : null}
            </div>
            <div className="kn-tabs" role="tablist" aria-labelledby="kn-rail-label" onKeyDown={onKey}>
              {CAPS.map((c, i) => (
                <button key={c.id} id={'kn-tab-' + i} ref={(el) => { tabRefs.current[i] = el; }} type="button" role="tab" className="kn-tab"
                  aria-selected={s.cap === i} aria-controls="kn-panel" tabIndex={s.cap === i ? 0 : -1} onClick={() => select(i)}>
                  <span className="kn-tab-icon"><Icon name={c.icon} size={16} /></span>
                  <span className="kn-tab-text"><b>{c.label}</b><small>{c.blurb}</small></span>
                  {s.cap === i && progress > 0 ? <i className="kn-prog" style={{ transform: 'scaleX(' + progress + ')' }} aria-hidden="true" /> : null}
                </button>
              ))}
            </div>
          </div>

          <div className="kn-console" ref={consoleRef} id="kn-panel" role="tabpanel" aria-labelledby={'kn-tab-' + s.cap}>
            <div className="kn-console-bar">
              <span className="kn-console-title"><Mark size={20} className="kn-mark" /><b>{cap.place}</b><small>{cap.sub}</small></span>
              {!auto && b.done && !reduce ? (
                <button type="button" className="kn-icon-btn" onClick={() => dispatch({ type: 'replay' })} aria-label="Play this again"><Icon name="repeat" size={15} /></button>
              ) : <span className="kn-kbd" aria-hidden="true">esc</span>}
            </div>
            <div className="kn-console-body" key={cap.id}>
              <Body cap={cap} tl={tl} b={b} applied={applied} off={s.off} picked={picked} dispatch={dispatch} onCite={setHover} />
            </div>
          </div>

          <Stage cap={cap} b={b} applied={applied} picked={picked} hover={hover} />
          <p className="kn-sr" aria-live="polite">{live}</p>
        </div>

        <Trust />

        <div className="kn-more" data-rise="">
          <p><Icon name="bot" size={18} /><span><b>Prefer your own assistant?</b> Connect Claude, ChatGPT, Cursor or Claude Code through the Taskeni MCP server. It works as you, and uses no Keni AI credits.</span></p>
          <span className="kn-links">
            <a className="kn-link" href="/features/ai">How Keni AI works <Icon name="arrow-right" size={14} /></a>
            <a className="kn-link" href="/features/mcp">The MCP server <Icon name="arrow-right" size={14} /></a>
          </span>
        </div>
      </div>
    </section>
  );
}
