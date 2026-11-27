'use client';

/*
 * The home page (taskeni.app/). Kept short: a few words per section and real screenshots of the app
 * on its sample workspace (public/site/screens, captured from /demo?at=… at 1440 × 900, 2x).
 * The Mac menu bar and iPhone mocks below are only for the download page (AppsShowcase).
 * Order: a framed hero whose app window rises as you scroll, a strip of what Taskeni works with,
 * a statement that lights up word by word, the views as a pinned accordion, Keni AI, requests,
 * apps, a grid of everything else, pricing and questions. Scroll and reveal helpers: ./motion.js.
 * Styles: ./home.css (all under .hm).
 */
import { useEffect, useRef, useState, useSyncExternalStore } from 'react';
import { Reveal, useInView, useScrollProgress } from './motion';
import { Icon, SIGNUP } from '@/site/ui';
import { DownloadButton } from '@/site/PlatformDownload';
import { Scaled, useReducedMotion, money } from '../bits';
import { PEOPLE, MENU_TODAY, QUICK_ADD, INFLOW } from './data';
import { KeniCard } from './KeniCard';
import { TeamTour } from './team-tour';
import { PlatformLogo } from '@/site/PlatformLogo';
import { PLANS, PLAN_ORDER } from '@/shared/plans';
import { BrandIcon } from '@/app-view/features/settings/BrandIcon';
import '@/styles/keni.css';
import './home.css';
import { BoardScreen, DesktopWindow, HomeScreen, IPadScreen, PhoneScreen, ViewScreen } from './AppScreens';

/* ───────── motion helpers ───────── */

/**
 * A step counter 0..count-1 that advances every `ms` while the element is on screen. With reduced
 * motion it stays on `rest` (a finished, representative state).
 */
function useSteps(ref, count, ms, rest = count - 1) {
  const reduce = useReducedMotion();
  const on = useInView(ref);
  const [i, setI] = useState(0);
  const [paused, setPaused] = useState(false);
  useEffect(() => {
    if (reduce || !on || paused) return undefined;
    const id = setInterval(() => setI((x) => (x + 1) % count), ms);
    return () => clearInterval(id);
  }, [reduce, on, paused, count, ms]);
  return { step: reduce ? rest : i, reduce, setStep: setI, setPaused, playing: on && !reduce && !paused };
}

/* ───────── small UI pieces in the app's language ───────── */

const KeniMark = ({ size = 16 }) => (
  <span className="kn-live kn-idle hm-kmark"><Icon name="keni-ai" size={size} /></span>
);
const Label = ({ tint, children }) => <span className="hm-label" style={{ background: `var(--tint-${tint}-bg)`, color: `var(--tint-${tint}-fg)` }}>{children}</span>;
/** A sample person's photo (initials while it loads). */
// eslint-disable-next-line @next/next/no-img-element
const Av = ({ w }) => <span className="hm-av" style={{ background: PEOPLE[w].bg }} title={PEOPLE[w].name}>{w}<img src={PEOPLE[w].photo} alt="" loading="lazy" /></span>;
const Avs = ({ who }) => <span className="hm-avs">{who.map((w) => <Av key={w} w={w} />)}</span>;
const Check = ({ on }) => <span className="hm-check" data-on={on ? '' : undefined}>{on ? <Icon name="check" size={10} strokeWidth={2.4} /> : null}</span>;

function PhoneFrame({ children, label }) {
  return (
    <div className="hm-phone" role="img" aria-label={label}>
      <div className="hm-phone-screen" aria-hidden="true">
        <div className="hm-phone-status"><span>9:41</span><span className="hm-island" /><span className="hm-phone-icons"><i /><i /><i /></span></div>
        {children}
      </div>
    </div>
  );
}

/* ───────── hero: a framed panel, words centred, the app window rising out of it ───────── */

/** The views the hero window steps through, as numbered tabs above it. */
const HERO_VIEWS = [
  ['Home', () => <HomeScreen />],
  ['Board', () => <BoardScreen />],
  ['Table', () => <ViewScreen view="Table" />],
  ['Calendar', () => <ViewScreen view="Calendar" />],
  ['Timeline', () => <ViewScreen view="Timeline" />],
];
const HERO_STEP_MS = 6000;

function Hero({ apps }) {
  const sec = useRef(null);
  const reduce = useReducedMotion();
  const onScreen = useInView(sec);
  const [view, setView] = useState(0);
  const [hold, setHold] = useState(false);
  // The window rises and settles over the first part of the scroll; --p drives it in CSS.
  useScrollProgress(sec, { start: 0, end: -0.6, disabled: reduce });
  // Step through the views while the hero is on screen, unless the visitor is pointing at the tabs.
  const playing = onScreen && !reduce && !hold;
  useEffect(() => {
    if (!playing) return undefined;
    const id = setTimeout(() => setView((v) => (v + 1) % HERO_VIEWS.length), HERO_STEP_MS);
    return () => clearTimeout(id);
  }, [playing, view]);
  const Screen = HERO_VIEWS[view][1];
  return (
    <section className="hm-hero" aria-labelledby="hm-h1" ref={sec}>
      <div className="hm-hero-frame">
        <div className="hm-wrap hm-hero-copy">
          <h1 id="hm-h1" className="hm-h1">Less chasing. <span className="hm-hi">More shipping.</span></h1>
          <p className="hm-lead">Taskeni is a task app for teams of any size. Plan on a board, switch to a table, calendar or timeline, and ask Keni AI what changed while you were away.</p>
          <div className="hm-ctas hm-ctas-c">
            <a className="hm-btn hm-btn-ink" href={SIGNUP}>Start free<Icon name="arrow-right" size={16} /></a>
            <DownloadButton apps={apps} className="hm-btn hm-btn-line" />
          </div>
        </div>
        <div className="hm-wrap hm-hero-stage">
          <div className="hm-hero-shot" id="hm-hero-shot" role="tabpanel">
            <div className="hm-hero-win" key={view}>
              <DesktopWindow label={`Taskeni on a computer: the ${HERO_VIEWS[view][0]} view of a board`}><Screen /></DesktopWindow>
            </div>
            <div className="hm-hero-phone"><Scaled width={300} height={620}><PhoneScreen /></Scaled></div>
          </div>
          <div className="hm-steps" role="tablist" aria-label="Views" onPointerEnter={() => setHold(true)} onPointerLeave={() => setHold(false)} onFocus={() => setHold(true)} onBlur={() => setHold(false)}>
            {HERO_VIEWS.map(([name], k) => (
              <button key={name} type="button" role="tab" aria-selected={k === view} aria-controls="hm-hero-shot" className="hm-step" onClick={() => setView(k)}>
                <span className="hm-step-n">{String(k + 1).padStart(2, '0')}</span>{name}
                {k === view && playing ? <i className="hm-step-bar" style={{ animationDuration: HERO_STEP_MS + 'ms' }} aria-hidden="true" /> : null}
              </button>
            ))}
          </div>
        </div>
      </div>
    </section>
  );
}

/* ───────── works with: a slow strip of the tools and screens Taskeni connects to ───────── */

const WORKS_WITH = [
  ['brand', 'slack', 'Slack'], ['brand', 'github', 'GitHub'], ['brand', 'claude', 'Claude'], ['brand', 'chatgpt', 'ChatGPT'],
  ['brand', 'cursor', 'Cursor'], ['icon', 'mail', 'Email to task'], ['icon', 'calendar-days', 'Calendar feeds'], ['brand', 'webhooks', 'Webhooks'],
  ['icon', 'upload', 'Trello and CSV import'], ['icon', 'monitor', 'Mac, Windows, Linux'], ['icon', 'smartphone', 'iPhone, iPad, Android'],
];

function WorksWith() {
  const row = WORKS_WITH.map(([kind, id, name]) => (
    <li key={name}>{kind === 'brand' ? <BrandIcon kind={id} size={22} /> : <span className="hm-ww-ic"><Icon name={id} size={15} /></span>}{name}</li>
  ));
  return (
    <section className="hm-ww" aria-labelledby="hm-ww-h">
      <h2 id="hm-ww-h" className="hm-ww-h">Works with your tools</h2>
      <div className="hm-ww-track">
        <ul className="hm-ww-row">{row}</ul>
        {/* A second copy makes the loop seamless; screen readers get the list once. */}
        <ul className="hm-ww-row" aria-hidden="true">{row}</ul>
      </div>
    </section>
  );
}

/* ───────── work comes in: sources on the left, lines into a Requests list ───────── */

/** Where requests come from, in the order the list fills (matches INFLOW). */
const FEEDS = [
  { mark: 'form', name: 'Request form', line: 'No account needed' },
  { mark: 'mail', name: 'Email to task', line: 'Forward to the board' },
  { mark: 'slack', name: 'Slack', line: 'Turn a message into a task' },
  { mark: 'github', name: 'GitHub', line: 'Pull requests on their task' },
  { mark: 'ai', name: 'Claude, ChatGPT, Cursor', line: 'Through MCP' },
];
const ROW = 72;

function FeedMark({ mark, size = 36 }) {
  if (mark === 'ai') return <span className="hm-feed-stack"><BrandIcon kind="claude" size={26} /><BrandIcon kind="chatgpt" size={26} /><BrandIcon kind="cursor" size={26} /></span>;
  if (mark === 'form') {
    return (
      <span className="hm-feed-tile hm-feed-tk">
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img src="/brand/taskeni-mark.svg" alt="" width={size * 0.62} height={size * 0.62} />
      </span>
    );
  }
  if (mark === 'mail') return <span className="hm-feed-tile hm-feed-mail"><Icon name="mail" size={18} /></span>;
  return <BrandIcon kind={mark} size={size} />;
}

function Inflow() {
  const ref = useRef(null);
  const { step } = useSteps(ref, INFLOW.length + 2, 1500, INFLOW.length);
  const shown = Math.min(step, INFLOW.length);
  const active = step < INFLOW.length ? step : -1;
  const h = FEEDS.length * ROW - 12;
  return (
    <section className="hm-sec hm-flow" aria-labelledby="hm-in-h" ref={ref}>
      <div className="hm-wrap">
        <Reveal className="hm-block-head">
          <h2 id="hm-in-h" className="hm-h2">Requests go straight onto a board.</h2>
          <p className="hm-lead">Connect a form, an email address or Slack once, and requests land in a shared list.</p>
        </Reveal>
        <Reveal className="hm-flow-grid" delay={120} role="img" aria-label="Requests from a form, an email, Slack, GitHub and an AI assistant landing in a Requests list">
          <ul className="hm-feeds" aria-hidden="true">
            {FEEDS.map((f, k) => (
              <li key={f.name} data-on={k === active ? '' : undefined}><FeedMark mark={f.mark} /><div><b>{f.name}</b><span>{f.line}</span></div></li>
            ))}
          </ul>
          <svg className="hm-flow-lines" viewBox={`0 0 200 ${h}`} preserveAspectRatio="none" aria-hidden="true">
            {FEEDS.map((f, k) => {
              const y = k * ROW + (ROW - 12) / 2;
              return <path key={f.name} d={`M0 ${y} C 110 ${y}, 90 42, 200 42`} data-on={k === active ? '' : undefined} vectorEffect="non-scaling-stroke" />;
            })}
          </svg>
          <div className="hm-in-col" aria-hidden="true">
            <div className="hm-in-head"><Icon name="inbox" size={15} />Requests<span>{shown}</span></div>
            <div className="hm-in-cards">
              {INFLOW.slice(0, shown).slice().reverse().map((x, k) => {
                const f = FEEDS[INFLOW.indexOf(x)];
                return (
                  <div key={x.title} className="hm-in-card2" data-new={k === 0 && step < INFLOW.length + 1 ? '' : undefined}>
                    <span className="hm-in-src"><FeedMark mark={f.mark === 'ai' ? 'claude' : f.mark} size={18} />{x.source}</span>
                    <b>{x.title}</b>
                    <span>{x.meta}</span>
                  </div>
                );
              })}
              {shown === 0 ? <div className="hm-in-empty">New requests land here.</div> : null}
            </div>
          </div>
        </Reveal>
      </div>
    </section>
  );
}

/* ───────── apps: words left, the Mac menu bar and iPhone rising from the card's edge ───────── */

/** The apps by platform (ids from src/site/apps.ts); a row whose apps aren't out yet says "Soon". */
const DEVICE_LOGO = { ios: 'apple', mac: 'apple', windows: 'windows', linux: 'linux', android: 'android' };
const DEVICES = [
  [['ios'], 'smartphone', 'iPhone and iPad', 'Today at a glance. On iPad, Keni sits beside your work.'],
  [['mac'], 'monitor', 'Mac', 'Quick add with ⌃⌥Space from the menu bar.'],
  [['windows', 'linux'], 'monitor', 'Windows and Linux', 'Quick add and Inbox in the tray.'],
  [['android'], 'smartphone', 'Android', 'Widgets, and share to Taskeni from any app.'],
];

function Apps({ apps }) {
  const isLive = (ids) => ids.some((id) => apps.some((a) => a.id === id && a.live));
  return (
    <section className="hm-apps3" aria-labelledby="hm-apps-h" id="apps">
      <div className="hm-wrap hm-apps3-grid">
        <div className="hm-apps3-copy">
          <h2 id="hm-apps-h" className="hm-h2">Apps for every screen, synced with the web.</h2>
          <ul className="hm-apps3-dev">
            {DEVICES.map(([ids, , n, line]) => (
              <li key={n}><span>{ids.map((id) => <PlatformLogo key={id} kind={DEVICE_LOGO[id]} size={ids.length > 1 ? 15 : 18} />)}</span><div><b>{n}{isLive(ids) ? null : <em className="hm-soon">Soon</em>}</b>{line}</div></li>
            ))}
          </ul>
          <div className="hm-ctas">
            <DownloadButton apps={apps} className="hm-btn hm-btn-sun" />
            <a className="hm-btn hm-btn-ghost" href="/download"><Icon name="layout-grid" size={16} />All apps</a>
          </div>
        </div>
        <div className="hm-apps3-stage" role="img" aria-label="Taskeni on an iPad showing a board, on an iPhone showing Home, and in the Mac menu bar with quick add">
          <div className="hm-ipad" aria-hidden="true">
            <span className="hm-ipad-cam" />
            <div className="hm-ipad-screen"><Scaled width={1440} height={1000}><IPadScreen /></Scaled></div>
          </div>
          <div className="hm-apps3-mac" aria-hidden="true"><Scaled width={560} height={470}><MenuBar /></Scaled></div>
          <div className="hm-apps3-phone" aria-hidden="true"><Scaled width={300} height={620}><PhoneScreen /></Scaled></div>
        </div>
      </div>
    </section>
  );
}

/* ───────── native apps (download page only) ───────── */

function MenuBar() {
  const ref = useRef(null);
  const { step, reduce } = useSteps(ref, 7, 1100, 6);
  const typed = reduce ? QUICK_ADD.length : Math.min(QUICK_ADD.length, Math.round((step / 3) * QUICK_ADD.length));
  const parsed = step >= 3;
  const landed = step >= 5;
  return (
    <div ref={ref} className="hm-mac" role="img" aria-label="The Taskeni menu bar on a Mac: quick add parses a date, time and label, and the task lands in Today">
      <div aria-hidden="true">
        <div className="hm-mac-bar">
          <b>Finder</b><span>File</span><span>Edit</span><span>View</span><span>Go</span>
          <span className="hm-mac-right">
            {/* The Taskeni menu bar item, highlighted because its popover is open. */}
            <span className="hm-mac-tk">
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img src="/brand/taskeni-mark.svg" alt="" width={14} height={14} /><b>3</b>
            </span>
            <span className="hm-mac-ic"><Icon name="wifi" size={14} strokeWidth={2} /></span>
            <span className="hm-mac-ic"><Icon name="battery-full" size={16} strokeWidth={1.8} /></span>
            <span className="hm-mac-ic"><Icon name="search" size={13} strokeWidth={2} /></span>
            <span className="hm-mac-ic"><Icon name="sliders-horizontal" size={13} strokeWidth={2} /></span>
            <span className="hm-mac-clock">Thu Nov 19<i>9:41 AM</i></span>
          </span>
        </div>
        <div className="hm-pop">
          <div className="hm-pop-add">
            <Icon name="plus" size={13} />
            <span className="hm-pop-input">{QUICK_ADD.slice(0, typed)}<span className="hm-caret" data-on={!parsed && !reduce ? '' : undefined} /></span>
            <span className="hm-kbd">⌃⌥Space</span>
          </div>
          <div className="hm-pop-chips" data-on={parsed ? '' : undefined}>
            <span className="hm-chip-sm"><Icon name="calendar" size={10} />Tomorrow 3:00 PM</span>
            <span className="hm-chip-sm" style={{ background: 'var(--tint-green-bg)', color: 'var(--tint-green-fg)' }}><Icon name="tag" size={10} />finance</span>
          </div>
          <div className="hm-pop-tabs"><span data-on="">Today</span><span>Upcoming</span><span>Inbox <b>2</b></span></div>
          <div className="hm-pop-list">
            {landed ? <div className="hm-pop-row hm-pop-new"><Check /><div><div>Send invoice to Acme</div><span>Tomorrow 3:00 PM · Finance</span></div></div> : null}
            {MENU_TODAY.map((t, i) => (
              <div key={t.title} className="hm-pop-row" data-on={i === 0 && step === 6 ? '' : undefined}><Check on={i === 0 && step === 6} /><div><div>{t.title}</div><span>{t.time ? t.time + ' · ' : ''}{t.board}</span></div></div>
            ))}
          </div>
          <div className="hm-pop-foot"><span><Icon name="clock" size={11} />Hero animation · 0:42:10</span><span>Open Taskeni</span></div>
        </div>
      </div>
    </div>
  );
}

function PhoneTask() {
  return (
    <PhoneFrame label="A task open on iPhone with a checklist and Keni AI in the bottom bar">
      <div className="hm-ph-nav"><Icon name="chevron-left" size={16} />Website relaunch<Icon name="ellipsis" size={16} /></div>
      <div className="hm-ph-task">
        <div className="hm-card-top"><Label tint="lavender">Design</Label><span className="hm-key">TSK-131</span></div>
        <div className="hm-ph-ttl">Hero animation</div>
        <div className="hm-ph-props">
          <span><Icon name="columns-3" size={12} />Doing</span><span><Icon name="calendar" size={12} />Nov 8</span><span><Avs who={['PR', 'AC']} /></span>
        </div>
        <div className="hm-ph-sec">Checklist <span>2/4</span></div>
        {[['Storyboard', true], ['Board motion', true], ['Phone overlay', false], ['Reduced-motion pass', false]].map(([t, on]) => (
          <div key={t} className="hm-ph-check" data-on={on ? '' : undefined}><Check on={on} />{t}</div>
        ))}
        <div className="hm-ph-sec">Time <span>4h of 6h</span></div>
        <div className="hm-progress"><span className="hm-progress-fill" style={{ '--to': '66%' }} /></div>
      </div>
      <div className="hm-ph-keni"><KeniMark size={16} />Ask Keni about this task…</div>
    </PhoneFrame>
  );
}

/* ───────── features: every important feature at a glance, in six groups ───────── */

/** [icon, name, line, plan]. `brand` icons use the integration's own logo; plan marks what isn't on Free. */
const FEATURE_GROUPS = [
  { title: 'Plan', tint: 'blue', href: '/features/planning', items: [
    ['columns-3', 'Five views', 'Board, List, Table, Calendar and Timeline of the same tasks.'],
    ['repeat', 'Recurring tasks', 'Weekly reports and monthly invoices come back on their own.'],
    ['alarm-clock', 'Reminders', 'Sent to whoever owns the task, before the date.'],
    ['upload', 'Import from Trello or CSV', 'Lists, cards and checklists come across.'],
  ] },
  { title: 'Get it done', tint: 'green', href: '/features/tasks', items: [
    ['circle-check', 'Subtasks and checklists', 'Break big work into steps people can finish.'],
    ['link', 'Blocked-by links', 'See what’s waiting on what before it’s late.'],
    ['sliders-horizontal', 'Custom fields', 'Numbers, dates, dropdowns and formulas.'],
    ['message-square', 'Comments and mentions', 'The conversation stays on the task.'],
  ] },
  { title: 'Track', tint: 'yellow', href: '/features/team-monitoring', items: [
    ['eye', 'Team monitoring', 'Who’s on track, who’s overloaded, what’s blocked.'],
    ['clock', 'Time tracking', 'Timers on any task, next to the estimate.'],
    ['chart-column', 'Reports', 'Cycle time, throughput and the overdue trend.', 'Pro'],
    ['moon', 'Stale work and snooze', 'Spot what’s sitting still. Hide what can wait.'],
  ] },
  { title: 'Automate', tint: 'peach', href: '/features/automations', items: [
    ['keni-ai', 'Keni AI', 'Catch-ups, task breakdowns and meeting notes into tasks.'],
    ['zap', 'Automations', 'Simple rules for the moves your team repeats.', 'Pro'],
    ['mail', 'Email to task', 'Forward an email to a board and it becomes a task.'],
    ['file-text', 'Request forms', 'A public form anyone can fill in, no account needed.'],
  ] },
  { title: 'Share', tint: 'lavender', href: '/features/client-sharing', items: [
    ['user-plus', 'Free guests', 'Clients and freelancers see only the boards they’re on.'],
    ['share-2', 'Share links', 'A read-only status page for any board.', 'Pro'],
    ['lock', 'Private boards and two-step sign-in', 'Keep internal work internal.'],
    ['bell', 'Notifications', 'In-app, push and a daily email digest.'],
  ] },
  { title: 'Connect', tint: 'red', href: '/features/integrations', items: [
    ['brand:slack', 'Slack', 'Turn any message into a task.'],
    ['brand:github', 'GitHub', 'Pull requests show up on the task they mention.'],
    ['sparkles', 'Claude, ChatGPT and Cursor', 'Your assistant reads and updates tasks through MCP.'],
    ['code', 'REST API, webhooks and iCal', 'Build on Taskeni or put due dates in your calendar.'],
  ] },
];

function More() {
  return (
    <section className="hm-sec hm-ft" aria-labelledby="hm-more-h">
      <div className="hm-wrap">
        <Reveal className="hm-block-head">
          <h2 id="hm-more-h" className="hm-h2">Everything your team needs, in one app.</h2>
          <p className="hm-lead">Teams of three and teams of three hundred plan, track and share their work the same way.</p>
        </Reveal>
        <div className="hm-ft-grid">
          {FEATURE_GROUPS.map((g, k) => (
            <Reveal key={g.title} className="hm-ft-group" style={{ '--d': `${(k % 3) * 80}ms`, '--ft-bg': `var(--tint-${g.tint}-bg)`, '--ft-fg': `var(--tint-${g.tint}-fg)` }}>
              <div className="hm-ft-head">
                <h3>{g.title}</h3>
                <a href={g.href} aria-label={`More about ${g.title.toLowerCase()}`}><Icon name="arrow-right" size={14} /></a>
              </div>
              <ul>
                {g.items.map(([icon, name, line, plan]) => (
                  <li key={name}>
                    <span className="hm-ft-ic">{icon.startsWith('brand:') ? <BrandIcon kind={icon.slice(6)} size={18} /> : <Icon name={icon} size={16} />}</span>
                    <div><b>{name}{plan ? <em>{plan}</em> : null}</b><span>{line}</span></div>
                  </li>
                ))}
              </ul>
            </Reveal>
          ))}
        </div>
        <a className="hm-link hm-ft-all" href="/features">See every feature<Icon name="arrow-right" size={14} /></a>
      </div>
    </section>
  );
}

/* ───────── pricing teaser ───────── */

function Pricing({ prices }) {
  const [yearly, setYearly] = useState(true);
  const trial = prices.plans.pro.trialDays;
  const plans = PLAN_ORDER.map((id) => PLANS[id]).map((p) => {
    const live = p.id === 'free' ? null : prices.plans[p.id];
    const price = live ? (yearly ? live.priceYearly : live.priceMonthly) : 0;
    return {
      ...p,
      price: money(price),
      unit: p.id === 'free' ? 'free for up to 10 members' : 'per member a month',
      note: p.id === 'free' ? 'No card needed' : yearly ? `Billed yearly, ${money(price * 12)} per member` : 'Billed monthly',
      cta: p.id === 'free' ? 'Start free' : p.id === 'pro' && trial ? `Start a ${trial}-day free trial` : `Choose ${p.name}`,
      featured: p.id === 'pro',
    };
  });
  return (
    <section className="hm-sec hm-price" aria-labelledby="hm-pr-h">
      <div className="hm-wrap">
        <Reveal className="hm-block-head">
          <h2 id="hm-pr-h" className="hm-h2">Free for up to 10 people.</h2>
          <p className="hm-lead">Every plan has every view, and guests are always free.</p>
        </Reveal>
        <div className="hm-bill" role="group" aria-label="Billing period">
          <button type="button" aria-pressed={yearly} onClick={() => setYearly(true)}>Yearly<span>Save 20%</span></button>
          <button type="button" aria-pressed={!yearly} onClick={() => setYearly(false)}>Monthly</button>
        </div>
        <div className="hm-plans2">
          {plans.map((p) => (
            <article key={p.id} className="hm-plan2" data-featured={p.featured ? '' : undefined}>
              <div className="hm-plan2-top">
                <b>{p.name}</b>
                {p.featured && trial ? <span className="hm-plan2-badge">{trial}-day free trial</span> : null}
              </div>
              <p className="hm-plan2-tag">{p.tagline}</p>
              <div className="hm-plan2-price"><span>{p.price}</span><em>{p.unit}</em></div>
              <p className="hm-plan2-note">{p.note}</p>
              <a className={'hm-btn ' + (p.featured ? 'hm-btn-sun' : 'hm-btn-ink')} href={SIGNUP}>{p.cta}<Icon name="arrow-right" size={16} /></a>
              <ul>{p.highlights.slice(0, 4).map((h) => <li key={h}><Icon name="check" size={14} strokeWidth={2.2} />{h}</li>)}</ul>
            </article>
          ))}
        </div>
        <div className="hm-price-foot">
          <span>Prices in US dollars.</span>
          <a className="hm-link" href="/pricing">Compare every feature<Icon name="arrow-right" size={14} /></a>
        </div>
      </div>
    </section>
  );
}

/* ───────── FAQ and close ───────── */

function Questions({ faq }) {
  return (
    <section className="hm-sec hm-qa" aria-labelledby="hm-faq-h">
      <div className="hm-wrap hm-qa-grid">
        <div className="hm-qa-l">
          <h2 id="hm-faq-h" className="hm-h2">Common questions</h2>
          <div className="hm-qa-help">
            <b>Still deciding?</b>
            <span>A person reads every message.</span>
            <a className="hm-btn hm-btn-ink hm-btn-sm" href="/contact">Talk to a person<Icon name="arrow-right" size={14} /></a>
          </div>
        </div>
        <div className="hm-qa-list">
          {faq.map(([q, a], k) => (
            <details key={q} open={k === 0 ? true : undefined}>
              <summary><span className="hm-qa-n">{String(k + 1).padStart(2, '0')}</span><span className="hm-qa-q">{q}</span><span className="hm-qa-x" aria-hidden="true" /></summary>
              <p>{a}</p>
            </details>
          ))}
        </div>
      </div>
    </section>
  );
}

/** The Mac menu bar and iPhone pair, for the download page. */
export function AppsShowcase() {
  return (
    <div className="hm hm-bare">
      <div className="hm-apps-stage" style={{ marginTop: 0 }}>
        <div className="hm-apps-mac"><Scaled width={560} height={470}><MenuBar /></Scaled></div>
        <div className="hm-apps-phone"><Scaled width={300} height={620}><PhoneTask /></Scaled></div>
      </div>
    </div>
  );
}

const noSubscribe = () => () => {};

/* ───────── at a glance and team monitoring (app-shell redesign, 2026-11-27) ───────── */

/* ───────── team monitoring: the owner's view of everyone ─────────
   What the app's Team monitoring page shows owners and admins (src/app-view/features/team), drawn
   with the sample team. Every number is made up; every kind of number is one the page really has. */

const TEAM_POINTS = [
  { tab: 'people', icon: 'users', title: 'Who’s on track', body: 'Everyone sorted by on-time rate and overdue work.' },
  { tab: 'today', icon: 'circle-check', title: 'Today’s standup', body: 'Done, due and blocked for each person, already written.' },
  { tab: 'boards', icon: 'layout-grid', title: 'Every board’s health', body: 'Boards falling behind, and who’s spread too thin.' },
  { tab: 'insights', icon: 'clock', title: 'Hours against estimates', body: 'Logged time next to the estimate, person by person.' },
];

function TeamMonitoring() {
  return (
    <section className="hm-sec hm-team" aria-labelledby="hm-team-h">
      <TeamTour points={TEAM_POINTS} footer={<p className="hm-team-note"><Icon name="bell" size={14} />An alert when someone’s overloaded, checked every hour, and a digest every Monday.</p>}>
        <h2 id="hm-team-h" className="hm-h2">See how everyone is doing without asking.</h2>
        <div className="hm-team-intro">
          <p className="hm-lead">One page for owners and admins, built from the work itself. Nobody fills in a status report.</p>
          <div className="hm-ctas">
            <a className="hm-btn hm-btn-ink" href="/features/team-monitoring">See Team monitoring<Icon name="arrow-right" size={16} /></a>
            <a className="hm-btn hm-btn-line" href={SIGNUP}>Start free</a>
          </div>
        </div>
      </TeamTour>
    </section>
  );
}

export default function Home({ prices, faq, apps }) {
  // Reveal start states (hidden, lifted) only apply once this flag is set, so the page reads fine
  // before hydration and without JavaScript.
  const motion = useSyncExternalStore(noSubscribe, () => true, () => false);
  return (
    <div className="hm hm-cards" data-motion={motion ? '' : undefined}>
      <Hero apps={apps} />
      <WorksWith />
      <TeamMonitoring />
      <KeniCard />
      <Inflow />
      <Apps apps={apps} />
      <More />
      <Pricing prices={prices} />
      <Questions faq={faq} />
    </div>
  );
}
