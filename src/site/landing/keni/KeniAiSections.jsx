'use client';

/*
 * The interactive parts of the Keni AI page (/features/ai, KeniAiPage.tsx): the hero's app window
 * with Keni AI docked beside a board, the capability explorer, the on/off switch, the MCP setup
 * tabs and the credits calculator. Facts come from ./data.js, src/shared/plans.ts and the feature
 * content (src/site/content/features/ai.ts, mcp.ts). Styles: ./keni-page.css (.kp-*).
 */
import { useEffect, useRef, useState } from 'react';
import { Icon } from '@/site/ui';
import { PLANS, TOPUP, monthlyCredits } from '@/shared/plans';
import { Cropped, KeniDesk } from '../home/AppScreens';
import { CAPS } from './data';
import { KeniConsole, KeniStage, Mark, UndoIcon } from './KeniConsole';
import { useKeniPlayer } from './player';

const byId = (ids) => ids.map((id) => CAPS.find((c) => c.id === id));
const HERO = byId(['plan', 'ask', 'catchup']);
const HERO_LABEL = { plan: 'Hand over Jun’s tasks', ask: 'Ask what’s due', catchup: 'Catch me up' };

const fmt = (n) => n.toLocaleString('en-US');

/** Width of an element, measured after mount (null until then). */
function useWidth(ref) {
  const [w, setW] = useState(null);
  useEffect(() => {
    const el = ref.current;
    if (!el) return undefined;
    const fit = () => setW(el.clientWidth);
    fit();
    const ro = typeof ResizeObserver !== 'undefined' ? new ResizeObserver(fit) : null;
    if (ro) ro.observe(el);
    return () => { if (ro) ro.disconnect(); };
  }, [ref]);
  return w;
}

function PlayPause({ auto, dispatch }) {
  return (
    <button type="button" className="kp-play" onClick={() => dispatch({ type: 'auto', on: !auto })} aria-label={auto ? 'Pause the tour' : 'Play the tour'}>
      {auto
        ? <svg width="12" height="12" viewBox="0 0 12 12" aria-hidden="true"><rect x="2" y="1.5" width="2.6" height="9" rx="1" fill="currentColor" /><rect x="7.4" y="1.5" width="2.6" height="9" rx="1" fill="currentColor" /></svg>
        : <svg width="12" height="12" viewBox="0 0 12 12" aria-hidden="true"><path d="M3 1.8v8.4a.6.6 0 0 0 .9.5l7-4.2a.6.6 0 0 0 0-1L3.9 1.3a.6.6 0 0 0-.9.5Z" fill="currentColor" /></svg>}
      <span>{auto ? 'Pause' : 'Play'}</span>
    </button>
  );
}

/** Arrow keys, Home and End move between tabs. */
function tabKeys(e, i, count, select, refs) {
  let next = null;
  if (e.key === 'ArrowDown' || e.key === 'ArrowRight') next = (i + 1) % count;
  else if (e.key === 'ArrowUp' || e.key === 'ArrowLeft') next = (i + count - 1) % count;
  else if (e.key === 'Home') next = 0;
  else if (e.key === 'End') next = count - 1;
  if (next == null) return;
  e.preventDefault();
  select(next);
  refs.current[next]?.focus();
}

/* ───────── hero: Keni AI docked beside the board ───────── */

export function KeniHero() {
  const { ref: demoRef, ...player } = useKeniPlayer(HERO);
  const wrap = useRef(null);
  const tabRefs = useRef([]);
  const w = useWidth(wrap);
  const narrow = w != null && w < 720;
  const { s, dispatch, select, progress, auto, reduce } = player;
  // Wide: the board's right half and the dock. Narrow: the dock alone, so the text stays readable.
  const crop = narrow ? { x: 1008, width: 432 } : { x: 260, width: 1180 };
  return (
    <div className="kp-hero-demo" ref={demoRef}
      onPointerEnter={() => dispatch({ type: 'hold', on: true })} onPointerLeave={() => dispatch({ type: 'hold', on: false })}>
      <div className="kp-window" ref={wrap}>
        <div className="kp-window-bar" aria-hidden="true"><i /><i /><i /><span>app.taskeni.app</span></div>
        <Cropped x={crop.x} y={0} width={crop.width} height={720} canvas={[1440, 720]}>
          <KeniDesk height={720}><KeniConsole player={player} docked id="kp-hero-panel" labelledBy={'kp-hero-tab-' + s.cap} /></KeniDesk>
        </Cropped>
      </div>
      <div className="kp-hero-controls">
        <div className="kp-hero-tabs" role="tablist" aria-label="Run Keni AI on the sample board">
          {HERO.map((c, i) => (
            <button key={c.id} id={'kp-hero-tab-' + i} ref={(el) => { tabRefs.current[i] = el; }} type="button" role="tab" className="kp-pill"
              aria-selected={s.cap === i} aria-controls="kp-hero-panel" tabIndex={s.cap === i ? 0 : -1}
              onClick={() => select(i)} onKeyDown={(e) => tabKeys(e, i, HERO.length, select, tabRefs)}>
              <Icon name={c.icon} size={15} />{HERO_LABEL[c.id]}
              {s.cap === i && progress > 0 ? <i className="kp-prog" style={{ transform: 'scaleX(' + progress + ')' }} aria-hidden="true" /> : null}
            </button>
          ))}
        </div>
        {!reduce ? <PlayPause auto={auto} dispatch={dispatch} /> : null}
      </div>
    </div>
  );
}

/* ───────── capability explorer ───────── */

export function KeniExplorer() {
  const { ref: demoRef, ...player } = useKeniPlayer(CAPS);
  const [hover, setHover] = useState(null);
  const tabRefs = useRef([]);
  const { s, dispatch, select, progress, auto, reduce } = player;

  // On narrow screens the rail scrolls sideways: keep the current tab in sight (the rail only, never the page).
  useEffect(() => {
    const tab = tabRefs.current[s.cap];
    const rail = tab && tab.parentElement;
    if (!rail || rail.scrollWidth <= rail.clientWidth) return;
    if (tab.offsetLeft < rail.scrollLeft || tab.offsetLeft + tab.offsetWidth > rail.scrollLeft + rail.clientWidth) {
      rail.scrollTo({ left: tab.offsetLeft - 8, behavior: reduce ? 'auto' : 'smooth' });
    }
  }, [s.cap, reduce]);

  return (
    <div className="kp-explorer" ref={demoRef}
      onPointerEnter={() => dispatch({ type: 'hold', on: true })} onPointerLeave={() => dispatch({ type: 'hold', on: false })}>
      <div className="kp-rail">
        <div className="kp-rail-top">
          <span className="kp-rail-label" id="kp-rail-label">Pick a helper</span>
          {!reduce ? <PlayPause auto={auto} dispatch={dispatch} /> : null}
        </div>
        <div className="kp-tabs" role="tablist" aria-labelledby="kp-rail-label" aria-orientation="vertical">
          {CAPS.map((c, i) => (
            <button key={c.id} id={'kp-tab-' + i} ref={(el) => { tabRefs.current[i] = el; }} type="button" role="tab" className="kp-tab"
              aria-selected={s.cap === i} aria-controls="kp-panel" tabIndex={s.cap === i ? 0 : -1}
              onClick={() => select(i)} onKeyDown={(e) => tabKeys(e, i, CAPS.length, select, tabRefs)}>
              <span className="kp-tab-icon"><Icon name={c.icon} size={16} /></span>
              <span className="kp-tab-text"><b>{c.label}</b><small>{c.blurb}</small></span>
              {s.cap === i && progress > 0 ? <i className="kp-prog" style={{ transform: 'scaleX(' + progress + ')' }} aria-hidden="true" /> : null}
            </button>
          ))}
        </div>
      </div>
      <KeniConsole player={player} onCite={setHover} id="kp-panel" labelledBy={'kp-tab-' + s.cap} />
      <KeniStage player={player} hover={hover} />
    </div>
  );
}

/* ───────── you stay in control ───────── */

export function KeniSwitch() {
  const [on, setOn] = useState(false);
  return (
    <div className="kp-switch-demo">
      <div className="kp-setting">
        <span className="kp-setting-text">
          <b id="kp-switch-label">Keni AI for this workspace</b>
          <small>Settings → Workspace · owners and admins</small>
        </span>
        <button type="button" role="switch" aria-checked={on} aria-labelledby="kp-switch-label" className="kp-switch" onClick={() => setOn((x) => !x)}><i /></button>
      </div>
      <p className="kp-switch-state" aria-live="polite">
        {on
          ? <><Mark size={16} className="kp-mark-sm" />On. Members can ask Keni AI, and search also finds tasks by meaning.</>
          : <><Icon name="lock" size={15} />Off. No workspace data is sent to the model provider, and search stays keyword-only.</>}
      </p>
    </div>
  );
}

export function ApplyDemo() {
  const [state, setState] = useState('ready'); // ready → applied → undone (ready)
  const applied = state === 'applied';
  return (
    <div className="kp-mini" data-applied={applied || undefined}>
      <ul className="kp-mini-list" aria-label="Proposed changes">
        <li><span className="kp-tick" aria-hidden="true"><Icon name="check" size={11} strokeWidth={2.4} /></span>Assign Amara Cole to TSK-273</li>
        <li><span className="kp-tick" aria-hidden="true"><Icon name="check" size={11} strokeWidth={2.4} /></span>Set the due date of TSK-273 to Friday</li>
        <li><span className="kp-tick" aria-hidden="true"><Icon name="check" size={11} strokeWidth={2.4} /></span>Unassign Jun Wei from TSK-277</li>
      </ul>
      <div className="kp-actions" aria-live="polite">
        {applied
          ? <><span className="kp-ok"><Icon name="circle-check" size={16} />3 changes applied.</span><button type="button" className="kp-mbtn kp-mbtn-line" onClick={() => setState('ready')}><UndoIcon />Undo</button></>
          : <button type="button" className="kp-mbtn kp-mbtn-ink" onClick={() => setState('applied')}><Icon name="check" size={15} />Apply 3 changes</button>}
      </div>
    </div>
  );
}

/* ───────── MCP ───────── */

const CLIENTS = [
  { id: 'claude', name: 'Claude', step: 'Settings → Connectors → Add custom connector. Paste the server URL, then approve it in Taskeni.' },
  { id: 'chatgpt', name: 'ChatGPT', step: 'Turn on developer mode in ChatGPT’s settings, create a connector with the server URL, and approve it in Taskeni.' },
  { id: 'code', name: 'Claude Code', step: 'Run the command below, then /mcp to sign in through your browser.', code: 'claude mcp add --transport http taskeni <server URL>' },
  { id: 'cursor', name: 'Cursor', step: 'Add the server URL to .cursor/mcp.json in your project.' },
  { id: 'other', name: 'Anything else', step: 'Create an agent API key in Settings → API & agents and send it as a Bearer token. The key is shown once.' },
];

export function McpTabs() {
  const [i, setI] = useState(0);
  const refs = useRef([]);
  const c = CLIENTS[i];
  return (
    <div className="kp-mcp-demo">
      <div className="kp-mcp-tabs" role="tablist" aria-label="Set up your assistant">
        {CLIENTS.map((x, k) => (
          <button key={x.id} id={'kp-mcp-tab-' + k} ref={(el) => { refs.current[k] = el; }} type="button" role="tab" className="kp-pill"
            aria-selected={k === i} aria-controls="kp-mcp-panel" tabIndex={k === i ? 0 : -1}
            onClick={() => setI(k)} onKeyDown={(e) => tabKeys(e, k, CLIENTS.length, setI, refs)}>{x.name}</button>
        ))}
      </div>
      <div className="kp-mcp-panel" id="kp-mcp-panel" role="tabpanel" aria-labelledby={'kp-mcp-tab-' + i}>
        <ol className="kp-mcp-steps">
          <li><span className="kp-step-n" aria-hidden="true">1</span><span>Copy the server URL from <b>Settings → API &amp; agents</b>.</span></li>
          <li><span className="kp-step-n" aria-hidden="true">2</span><span>{c.step}</span></li>
          <li><span className="kp-step-n" aria-hidden="true">3</span><span>Choose <b>Read only</b> or <b>Read &amp; write</b> when you approve. Disconnect it any time under Connected agents.</span></li>
        </ol>
        {c.code ? <code className="kp-code">{c.code}</code> : null}
      </div>
    </div>
  );
}

/* ───────── credits ───────── */

const PLAN_IDS = ['free', 'pro', 'business'];

export function CreditsCalc() {
  const [members, setMembers] = useState(6);
  return (
    <div className="kp-credits">
      <div className="kp-members">
        <label htmlFor="kp-members"><b>{members}</b> {members === 1 ? 'member' : 'members'} in your workspace</label>
        <input id="kp-members" type="range" min={1} max={50} value={members} onChange={(e) => setMembers(Number(e.target.value))} />
      </div>
      <ul className="kp-plans">
        {PLAN_IDS.map((id) => {
          const p = PLANS[id];
          const each = p.aiCreditsPerMember > 0;
          return (
            <li key={id} className="kp-plan" data-plan={id}>
              <b className="kp-plan-name">{p.name}</b>
              <span className="kp-plan-n">{fmt(monthlyCredits(p, members))}</span>
              <span className="kp-plan-unit">credits a month</span>
              <small>{each ? `${fmt(p.aiCreditsPerMember)} per member, pooled across the workspace` : `${fmt(p.aiCreditsPerWorkspace)} per workspace, as a trial`}</small>
            </li>
          );
        })}
      </ul>
      <p className="kp-topup"><Icon name="plus" size={15} />Top-ups: {fmt(TOPUP.credits)} credits for ${TOPUP.priceUsd}, on every plan. They’re used after the monthly allowance and never expire.</p>
    </div>
  );
}
