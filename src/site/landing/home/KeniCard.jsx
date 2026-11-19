'use client';

/*
 * Keni AI on the home page, compact: four capabilities on the left, one console on the right that
 * plays each one's script from ../keni/data.js (the question types itself, Keni reads its sources,
 * the answer streams in, proposed changes wait for Apply, then the batch is applied with an Undo).
 * It tours by itself while on screen and stops on the one a visitor picks. Reduced motion shows
 * each capability finished. Styles: ./home.css (.kc-*).
 */
import { useEffect, useRef, useState } from 'react';
import { Icon } from '@/site/ui';
import { AV, PHOTO, useReducedMotion } from '../bits';
import { CAPS } from '../keni/data';
import { Cropped, KeniDesk } from './AppScreens';

const PICK = ['ask', 'plan', 'catchup', 'notes'];
const SHOWN = PICK.map((id) => CAPS.find((c) => c.id === id));
const NAME = { DF: 'Dana', PR: 'Priya', MR: 'Marco', AC: 'Amara', JW: 'Jun' };

/** When each beat of a script happens, in ms. */
function beats(cap) {
  const typed = cap.input ? Math.min(1500, cap.input.length * 18) : 0;
  const t0 = 300;
  const press = t0 + typed + (cap.press ? 350 : 0);
  const read = press + 300;
  const answer = read + 700;
  const words = cap.answer ? cap.answer.split(' ').length : 0;
  const items = answer + words * 35 + (words ? 250 : 0);
  const n = cap.items ? cap.items.length : 0;
  const ready = items + n * 230;
  const applied = cap.apply ? ready + 1500 : null;
  const end = (applied ?? ready) + 2600;
  return { t0, typed, press, read, answer, items, ready, applied, end };
}

const Av = ({ w }) => (
  <span className="kc-av" style={{ background: AV[w] }}>
    {w}
    {/* eslint-disable-next-line @next/next/no-img-element */}
    <img src={PHOTO[w]} alt="" loading="lazy" />
  </span>
);

function Console({ cap, t }) {
  const b = beats(cap);
  const typedChars = cap.input ? Math.round(Math.max(0, Math.min(1, (t - b.t0) / Math.max(1, b.typed))) * cap.input.length) : 0;
  const words = cap.answer ? cap.answer.split(' ') : [];
  const shownWords = t < b.answer ? 0 : Math.min(words.length, Math.floor((t - b.answer) / 35) + 1);
  const shownItems = cap.items ? (t < b.items ? 0 : Math.min(cap.items.length, Math.floor((t - b.items) / 230) + 1)) : 0;
  const applied = b.applied != null && t >= b.applied;
  const n = cap.items ? cap.items.length : 0;
  const isNotes = cap.id === 'notes';
  // A typed question is written in the chat box, then sent into the conversation.
  const sentAt = b.t0 + b.typed + 250;
  const asks = cap.input && !isNotes;
  const sent = asks && t >= sentAt;
  const drafting = asks && !sent ? cap.input.slice(0, typedChars) : '';
  return (
    <div className="kc-console" aria-hidden="true">
      <div className="kc-con-top">
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img src="/brand/keni-ai-mark.svg" alt="" width={20} height={20} />
        <b>{cap.place}</b><span>{cap.sub}</span><kbd>esc</kbd>
      </div>
      <div className="kc-con-body">
        {cap.input && !isNotes && sent ? (
          <div className="kc-ask"><span>{cap.input}</span><Av w="DF" /></div>
        ) : null}
        {isNotes ? (
          <div className="kc-notes"><span className="kc-notes-k">Meeting notes</span>{cap.input.slice(0, typedChars)}{typedChars < cap.input.length ? <i className="kc-caret" /> : null}</div>
        ) : null}
        {cap.press ? <span className="kc-press" data-on={t >= b.press ? '' : undefined}><Icon name="keni-ai" size={14} />{cap.press}</span> : null}
        {t >= b.read ? (
          <div className="kc-read"><Icon name="eye" size={13} />Read{cap.sources.map((s, i) => <span key={s} style={{ animationDelay: `${i * 90}ms` }}>{s}</span>)}</div>
        ) : null}
        {shownWords ? (
          <div className="kc-answer">
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img src="/brand/keni-ai-mark.svg" alt="" width={22} height={22} />
            <p>{words.slice(0, shownWords).join(' ')}</p>
          </div>
        ) : null}
        {cap.title && shownItems ? <div className="kc-items-h">{cap.title}</div> : null}
        {cap.itemsTitle && shownItems ? <div className="kc-items-h">{cap.itemsTitle}</div> : null}
        {shownItems ? (
          <ul className="kc-items" data-applied={applied ? '' : undefined}>
            {cap.items.slice(0, shownItems).map((it) => (
              <li key={it.text}>
                {cap.kind === 'points' ? <span className="kc-bullet" /> : <span className="kc-tick"><Icon name="check" size={11} strokeWidth={2.4} /></span>}
                <span className="kc-item-t">{it.text}</span>
                {it.keys ? it.keys.map((k) => <em key={k}>{k}</em>) : null}
                {it.who ? <span className="kc-item-meta"><Av w={it.who} />{NAME[it.who]} · {it.due}</span> : null}
              </li>
            ))}
          </ul>
        ) : null}
        {cap.apply && t >= b.ready ? (
          <div className="kc-apply">
            {applied
              ? <span className="kc-done"><Icon name="circle-check" size={15} />{cap.done(n)}{cap.undo ? <u>Undo</u> : null}</span>
              : <><span className="kc-btn" data-pulse="">{cap.apply(n)}</span><span className="kc-btn kc-btn-line">{cap.alt || 'Cancel'}</span></>}
          </div>
        ) : null}
      </div>
      <div className="kc-compose">
        <div className="kc-input" data-typing={drafting ? '' : undefined}>
          <span className="kc-input-t">{drafting ? <>{drafting}<i className="kc-caret" /></> : 'Ask about your boards, or type / for actions'}</span>
          <span className="kc-input-r">
            <Icon name="at-sign" size={15} />
            <Icon name="paperclip" size={15} />
            <span className="kc-send" data-on={drafting ? '' : undefined}><Icon name="arrow-up" size={15} strokeWidth={2.2} /></span>
          </span>
        </div>
        <p className="kc-con-foot">{cap.foot || 'Nothing changes until you click Apply.'}</p>
      </div>
    </div>
  );
}

export function KeniCard() {
  const ref = useRef(null);
  const reduce = useReducedMotion();
  const [on, setOn] = useState(false);
  const [i, setI] = useState(0);
  const [t, setT] = useState(0);
  const [held, setHeld] = useState(false);

  useEffect(() => {
    const el = ref.current;
    if (!el || typeof IntersectionObserver === 'undefined') return undefined;
    const io = new IntersectionObserver(([e]) => setOn(e.isIntersecting), { rootMargin: '0px' });
    io.observe(el);
    return () => io.disconnect();
  }, []);

  // One clock per capability; at the end, the next one (unless the visitor picked one).
  useEffect(() => {
    if (reduce || !on) return undefined;
    const start = performance.now() - t;
    const end = beats(SHOWN[i]).end;
    const id = setInterval(() => {
      const now = performance.now() - start;
      if (now >= end) {
        if (held) { setT(end - 1); clearInterval(id); return; }
        setT(0); setI((x) => (x + 1) % SHOWN.length);
      } else setT(now);
    }, 50);
    return () => clearInterval(id);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [i, on, reduce, held]);

  const cap = SHOWN[i];
  const shownT = reduce ? 1e9 : t;
  const progress = reduce ? 0 : Math.min(1, t / beats(cap).end);
  return (
    <section className="kc" aria-labelledby="kc-h" ref={ref}>
      <div className="hm-wrap kc-grid">
        <div className="kc-left">
          <p className="kc-eyebrow">
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img src="/brand/keni-ai-mark.svg" alt="" width={24} height={24} />Keni AI
          </p>
          <h2 id="kc-h" className="kc-h2">Keni AI reads your boards, then waits for your OK.</h2>
          <p className="kc-lead">Ask in plain words or press a button. Every change waits for Apply, and one Undo takes the whole batch back.</p>
          <div className="kc-tabs" role="tablist" aria-label="What Keni AI does">
            {SHOWN.map((c, k) => (
              <button key={c.id} type="button" role="tab" aria-selected={k === i} className="kc-tab" onClick={() => { setI(k); setT(0); setHeld(true); }}>
                <span className="kc-tab-ic"><Icon name={c.icon} size={16} /></span>
                <span className="kc-tab-txt"><b>{c.label}</b><span>{c.blurb}</span></span>
                {k === i && !held ? <span className="kc-tab-bar" style={{ transform: `scaleX(${progress})` }} /> : null}
              </button>
            ))}
          </div>
          <ul className="kc-trust">
            <li><Icon name="shield" size={14} />Off until an owner or admin turns it on</li>
            <li><Icon name="rotate-ccw" size={14} />Never deletes anything</li>
            <li><Icon name="sigma" size={14} />Metered in credits you can see</li>
          </ul>
        </div>
        <div className="kc-right" role="img" aria-label={`Keni AI open beside the Content calendar board: ${cap.label}. ${cap.blurb}.`}>
          {/* The app's right side: the board's edge and Keni AI docked beside it. */}
          <div className="kc-app" aria-hidden="true">
            <Cropped x={700} y={0} width={740} height={660} canvas={[1440, 660]}>
              <KeniDesk height={660}><Console key={cap.id} cap={cap} t={shownT} /></KeniDesk>
            </Cropped>
          </div>
        </div>
      </div>
    </section>
  );
}
