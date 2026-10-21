'use client';

/*
 * Step five, Keni AI: the left card that lists the four things it plays, and what it draws over the
 * Taskeni window. Ask Keni AI opens as a drawer (as in the app, AssistantPanel.jsx), Catch me up as
 * a dialog on Home (HomeExtras.jsx), Summarise writes into Home's board card (HomeView), and Find
 * action items lives in Quick add (QuickAdd.jsx), drawn here as the same side drawer.
 * Everything in the window is a picture (aria-hidden); the real controls are the left card's buttons.
 * Sample data only (./data.js).
 */
import { Icon } from '@/site/ui';
import { Avatars, TINT } from '../bits';
import { KENI, KENI_ASK, KENI_CATCHUP, KENI_NOTES, KENI_WEEK, shortDate, longDate } from './data';
import { KeniMark, Typed } from './Views';

const UndoIcon = () => (
  <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><path d="M9 14 4 9l5-5" /><path d="M4 9h10.5a5.5 5.5 0 0 1 0 11H11" /></svg>
);

/** How long each beat of a feature lasts; typing and writing beats last as long as their text. */
export function keniBeat(k, kb) {
  const f = KENI[k];
  const d = f.beats[kb];
  if (d != null) return d;
  if (f.id === 'ask') return KENI_ASK.q.length * 38 + 700;
  if (f.id === 'notes') return KENI_NOTES.text.length * 20 + 900;
  return KENI_WEEK.split(' ').length * 55 + 1200;
}
/** The beat each feature rests on with reduced motion: its outcome, all at once. */
export const KENI_END = KENI.map((f) => ({ ask: 4, catchup: 2, week: 2, notes: 4 })[f.id]);

/* ───────── the left card ───────── */

export function KeniPanel({ k, kb, dispatch, reduce }) {
  return (
    <div className="ps-panel">
      <div className="ps-panel-head">
        <span className="lp-label ps-label-mark"><KeniMark size={16} />Keni AI</span>
        <h3 className="ps-panel-h">Ask in plain words, then Apply</h3>
        <p className="ps-panel-foot">It reads only the boards you can see. Nothing changes until you Apply, and one Undo takes the batch back.</p>
      </div>
      <div className="ps-spread ps-kitems">
        {KENI.map((f, i) => {
          const last = KENI[i].beats.length - 1;
          const state = i < k || (i === k && (reduce || kb >= last)) ? 'done' : i === k ? 'now' : 'next';
          return (
            <button key={f.id} type="button" className="ps-view-btn ps-kitem" aria-pressed={i === k} data-state={state}
              onClick={() => dispatch({ type: 'KENI', k: i, user: true })}>
              <span className="ps-view-ic">{f.icon === 'keni-ai' ? <KeniMark size={18} className="ps-kmark" /> : <Icon name={f.icon} size={18} />}</span>
              <span><b>{f.name}</b><small>{f.line}</small></span>
            </button>
          );
        })}
      </div>
    </div>
  );
}

/* ───────── over the window ───────── */

function Check({ on, children, i = 0 }) {
  return (
    <span className="ps-kcheck" data-on={on ? '' : undefined} style={{ '--i': i }}>
      <span className="ps-kbox">{on ? <Icon name="check" size={11} strokeWidth={2.2} /> : null}</span>
      <span className="ps-kcheck-text">{children}</span>
    </span>
  );
}

function Drawer({ title, sub, children, foot }) {
  return (
    <div className="ps-kd">
      <div className="ps-kd-head">
        <KeniMark size={20} />
        <span><b>{title}</b><small>{sub}</small></span>
        <Icon name="x" size={15} />
      </div>
      <div className="ps-kd-body">{children}</div>
      {foot ? <div className="ps-kd-foot">{foot}</div> : null}
    </div>
  );
}

function AskDrawer({ kb, reduce }) {
  const asked = kb >= 3;
  const n = KENI_ASK.changes.length;
  let foot = null;
  if (kb === 3) foot = <><span className="ps-kb ps-kb-quiet">Discard</span><span className="ps-kb ps-kb-ink"><Icon name="check" size={14} color="#fff" />Apply {n} changes</span></>;
  if (kb >= 4) {
    foot = (
      <span className="ps-knote" data-tone={kb === 5 ? 'undo' : 'ok'} key={kb}>
        <Icon name={kb === 5 ? 'repeat' : 'circle-check'} size={15} />
        <span>{kb === 5 ? `Undone: the ${n} due dates are back as they were.` : `${n} changes applied. Press ⌘Z to undo the batch.`}</span>
        {kb === 4 ? <span className="ps-kb ps-kb-line" data-press={reduce ? undefined : ''}><UndoIcon />Undo</span> : null}
      </span>
    );
  }
  return (
    <Drawer title="Keni AI" sub="Answers from the work you can see · ⌘J" foot={foot}>
      <span className="ps-kfield">
        <small>Ask Keni AI about your work, or describe a change</small>
        <span className="ps-karea" data-empty={kb === 0 || asked ? '' : undefined}>
          {kb === 0 || asked ? 'What’s overdue for Priya this week?' : <Typed key="q" text={KENI_ASK.q} run={kb === 1} full={reduce || kb > 1} every={38} />}
        </span>
      </span>
      <span className="ps-krow">
        <span className="ps-kb ps-kb-ink" data-dim={kb !== 1 ? '' : undefined}><KeniMark size={14} />{kb === 2 ? 'Keni AI is thinking…' : 'Ask Keni AI'}</span>
        <small>Enter to ask</small>
      </span>
      {kb === 2 ? <span className="ps-kstatus"><span className="ps-spin" />Looking through the work you can see…</span> : null}
      {asked ? (
        <div className="ps-kres">
          <small className="ps-kmeta">You asked: {KENI_ASK.q}</small>
          <p className="ps-ktext">{KENI_ASK.answer}</p>
          <span className="ps-ksub">{kb === 4 ? 'Applied as one batch' : 'Proposed changes'}</span>
          <span className="ps-kchecks" data-applied={kb === 4 ? '' : undefined}>{KENI_ASK.changes.map((c, i) => <Check key={c} on={kb !== 5} i={i}>{c}</Check>)}</span>
          <small className="ps-kmeta">Nothing changes until you click Apply. One Undo (⌘Z) reverts the whole batch.</small>
        </div>
      ) : null}
    </Drawer>
  );
}

function NotesDrawer({ kb, reduce }) {
  const drafts = KENI_NOTES.drafts.map((d) => ({ ...d, on: kb >= 3 ? d.on : true }));
  const n = drafts.filter((d) => d.on).length;
  return (
    <Drawer title="New task" sub="Product launch → To do · press Q"
      foot={kb >= 2 ? <><span className="ps-kb ps-kb-quiet">Back</span><span className="ps-kb ps-kb-ink"><Icon name="check" size={14} color="#fff" />Create {n} tasks</span></> : null}>
      <span className="ps-kfield">
        <small>Task</small>
        <span className="ps-karea ps-karea-tall"><Typed key="notes" text={KENI_NOTES.text} run={kb === 0} full={reduce || kb > 0} every={20} /></span>
      </span>
      <span className="ps-krow">
        <span className="ps-kb ps-kb-line" data-dim={kb >= 2 ? '' : undefined}><KeniMark size={14} />{kb === 1 ? 'Keni AI is reading…' : 'Find action items'}</span>
      </span>
      {kb === 1 ? <span className="ps-kstatus"><span className="ps-spin" />Reading your notes…</span> : null}
      {kb >= 2 ? (
        <div className="ps-kres">
          <span className="ps-ksub">Action items found: untick what you don’t want</span>
          <span className="ps-kchecks">
            {drafts.map((d, i) => (
              <Check key={d.id} on={d.on} i={i}>
                <span className="ps-kdraft">
                  <b>{d.title}</b>
                  <span className="ps-kdraft-meta"><Avatars who={[d.who]} /><span className="ps-chip" style={{ background: TINT.sage[0], color: TINT.sage[1] }}>{d.due ? longDate(d.due) : 'No date'}</span></span>
                </span>
              </Check>
            ))}
          </span>
        </div>
      ) : null}
    </Drawer>
  );
}

function CatchUpDialog() {
  return (
    <div className="ps-kscrim">
      <div className="ps-kdlg">
        <div className="ps-kd-head"><span><b>Catch me up</b></span><Icon name="x" size={15} /></div>
        <span className="ps-ksub ps-ksub-mark"><KeniMark size={14} />What changed since {KENI_CATCHUP.since}</span>
        <ul className="ps-kpoints">
          {KENI_CATCHUP.points.map((p, i) => (
            <li key={p.text} style={{ '--i': i }}>{p.text} {p.keys.map((key) => <span key={key} className="ps-klink">{key}</span>)}</li>
          ))}
        </ul>
      </div>
    </div>
  );
}

/** What Keni AI draws over the window for feature `k` at beat `kb`. */
export function KeniLayer({ k, kb, reduce }) {
  const f = KENI[k];
  if (f.id === 'ask') return <AskDrawer kb={kb} reduce={reduce} />;
  if (f.id === 'catchup') return kb >= 2 ? <CatchUpDialog /> : null;
  if (f.id === 'notes') {
    if (kb < 4) return <NotesDrawer kb={kb} reduce={reduce} />;
    const made = KENI_NOTES.drafts.filter((d) => d.on);
    // The app's own toast after Create (QuickAdd.jsx): count, where they went, and Undo.
    return (
      <div className="ps-toast ps-ktoast">
        <span className="ps-toast-head"><Icon name="circle-check" size={16} />{made.length} tasks created<span className="ps-ktoast-undo">Undo</span></span>
        <span className="ps-toast-text">In Product launch → To do: {made.map((d) => `${d.title} (${shortDate(d.due)})`).join(' and ')}.</span>
      </div>
    );
  }
  return null;
}
