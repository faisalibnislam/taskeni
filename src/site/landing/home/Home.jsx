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
import { useCallback, useEffect, useRef, useState, useSyncExternalStore } from 'react';
import { Reveal, useInView, useMedia, useScrollProgress } from './motion';
import { Icon, SIGNUP } from '@/site/ui';
import { availability, listNames } from '@/site/apps';
import { DownloadButton } from '@/site/PlatformDownload';
import { Scaled, useReducedMotion, money } from '../bits';
import { PEOPLE, MENU_TODAY, QUICK_ADD, INFLOW } from './data';
import { KeniCard } from './KeniCard';
import { TeamScreen } from './TeamScreen';
import { PlatformLogo } from '@/site/PlatformLogo';
import { PLANS, PLAN_ORDER } from '@/shared/plans';
import { BrandIcon } from '@/app-view/features/settings/BrandIcon';
import '@/styles/keni.css';
import './home.css';
import { BoardScreen, DesktopWindow, HomeScreen, IPadScreen, PhoneScreen, TaskScreen, ViewScreen } from './AppScreens';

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

/** The four facts under the buttons; the apps one names the apps that are out (src/site/apps.ts). */
function facts(apps) {
  const { live } = availability(apps);
  const appsFact = live.length > 4 ? 'Apps for every screen' : live.length ? `Apps for ${listNames(live)}` : 'Works in any browser';
  return ['Free for up to 10 people', 'Every view on every plan', appsFact, 'No card to start'];
}

/** The views the hero window steps through, as numbered tabs above it. */
const HERO_VIEWS = [
  ['Board', () => <BoardScreen />],
  ['Table', () => <ViewScreen view="Table" />],
  ['Calendar', () => <ViewScreen view="Calendar" />],
  ['Timeline', () => <ViewScreen view="Timeline" />],
];
const HERO_STEP_MS = 6000;

function Hero({ apps, news }) {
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
        <span className="hm-dots" aria-hidden="true" />
        <span className="hm-glow" aria-hidden="true" />
        <div className="hm-wrap hm-hero-copy">
          {news ? (
            <a className="hm-news" href="/changelog">
              <span className="hm-news-tag">New</span>
              <span className="hm-news-txt">Taskeni {news.version}: {news.title}</span>
              <Icon name="arrow-right" size={13} />
            </a>
          ) : null}
          <h1 id="hm-h1" className="hm-h1">All the work. Every view. <span className="hm-hi">Every screen.</span></h1>
          <p className="hm-lead">Boards, a home dashboard and five views for teams of 3 to 50, with Keni AI to clear the busywork.</p>
          <div className="hm-ctas hm-ctas-c">
            <a className="hm-btn hm-btn-ink" href={SIGNUP}>Start free<Icon name="arrow-right" size={16} /></a>
            <DownloadButton apps={apps} className="hm-btn hm-btn-line" />
          </div>
          <ul className="hm-facts">{facts(apps).map((f) => <li key={f}><Icon name="check" size={14} strokeWidth={2.2} />{f}</li>)}</ul>
        </div>
        <div className="hm-wrap hm-hero-stage">
          <div className="hm-steps" role="tablist" aria-label="Views" onPointerEnter={() => setHold(true)} onPointerLeave={() => setHold(false)} onFocus={() => setHold(true)} onBlur={() => setHold(false)}>
            {HERO_VIEWS.map(([name], k) => (
              <button key={name} type="button" role="tab" aria-selected={k === view} aria-controls="hm-hero-shot" className="hm-step" onClick={() => setView(k)}>
                <span className="hm-step-n">{String(k + 1).padStart(2, '0')}</span>{name}
                {k === view && playing ? <i className="hm-step-bar" style={{ animationDuration: HERO_STEP_MS + 'ms' }} aria-hidden="true" /> : null}
              </button>
            ))}
          </div>
          <div className="hm-hero-shot" id="hm-hero-shot" role="tabpanel">
            <div className="hm-hero-win" key={view}>
              <DesktopWindow label={`Taskeni on a computer: the ${HERO_VIEWS[view][0]} view of a board`}><Screen /></DesktopWindow>
            </div>
            <div className="hm-hero-phone"><Scaled width={300} height={620}><PhoneScreen /></Scaled></div>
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
      <h2 id="hm-ww-h" className="hm-ww-h">Works with the tools your team already uses</h2>
      <div className="hm-ww-track">
        <ul className="hm-ww-row">{row}</ul>
        {/* A second copy makes the loop seamless; screen readers get the list once. */}
        <ul className="hm-ww-row" aria-hidden="true">{row}</ul>
      </div>
    </section>
  );
}

/* ───────── statement: the problem in one paragraph, lit word by word as it scrolls past ───────── */

/** Words in *stars* are the ones that stay strong. */
const STATEMENT = 'Most teams keep a board for the work, a spreadsheet for the numbers and a calendar for the dates, then copy every task into all three. *Taskeni* *keeps* *one* *task* *and* *shows* *it* *five* *ways,* on every screen you own.';

function Statement() {
  const ref = useRef(null);
  const reduce = useReducedMotion();
  useScrollProgress(ref, { start: 0.85, end: 0.2, disabled: reduce });
  const words = STATEMENT.split(' ');
  return (
    <section className="hm-say" aria-label="Why Taskeni">
      <div className="hm-wrap">
        <p className="hm-say-p" ref={ref}>
          {words.map((w, k) => {
            const strong = w.startsWith('*');
            return <span key={k} className={strong ? 'hm-say-w hm-say-hi' : 'hm-say-w'} style={{ '--i': (k / words.length).toFixed(3) }}>{w.replaceAll('*', '')} </span>;
          })}
        </p>
      </div>
    </section>
  );
}

/* ───────── views: a numbered list that opens one row at a time beside a pinned app window ───────── */

const VIEWS = [
  ['house', 'Home', 'Your day on one screen: what’s overdue, what’s next and who needs you.', '/features/planning', () => <HomeScreen />],
  ['columns-3', 'Board', 'Drag cards from list to list. Labels, dates and owners at a glance.', '/features/views', () => <BoardScreen />],
  ['table-2', 'List and Table', 'Sort, filter and total your tasks like a spreadsheet.', '/features/views', () => <ViewScreen view="Table" />],
  ['calendar-days', 'Calendar', 'Plan the month and drag a card to a new day.', '/features/views', () => <ViewScreen view="Calendar" />],
  ['sliders-horizontal', 'Timeline', 'See how the work lines up, day by day, and what’s late.', '/features/views', () => <ViewScreen view="Timeline" />],
  ['circle-check', 'Tasks', 'Owners, dates, checklists, files and comments in one place.', '/features/tasks', () => <TaskScreen />],
];
/** Scroll distance per row while the section is pinned, as a fraction of the viewport height. */
const ROW_VH = 0.55;
/** Where the pinned card sits: under the floating nav (64) and the frame gaps above and below it. */
const NAV_SPACE = 104;

/**
 * On wide screens the section pins under the nav and the page's scroll opens one row after the
 * other (clicking a row scrolls to it). On narrow screens, or with reduced motion, it is a plain
 * accordion: rows open when tapped and nothing is pinned.
 */
function Views() {
  const sec = useRef(null);
  const wide = useMedia('(min-width: 960px)');
  const reduce = useReducedMotion();
  const pinned = wide && !reduce;
  const [open, setOpen] = useState(0);
  const onProgress = useCallback((p) => {
    setOpen(Math.min(VIEWS.length - 1, Math.floor(p * VIEWS.length)));
  }, []);
  useScrollProgress(sec, { start: 0, end: -(VIEWS.length * ROW_VH), offset: NAV_SPACE, onProgress: pinned ? onProgress : undefined, disabled: !pinned });
  const pick = (k) => {
    const el = sec.current;
    if (!pinned || !el) { setOpen(k); return; }
    const top = el.getBoundingClientRect().top + window.scrollY;
    window.scrollTo({ top: top - NAV_SPACE + (k + 0.5) * ROW_VH * window.innerHeight, behavior: 'smooth' });
  };
  const Screen = VIEWS[open][4];
  return (
    <section className="hm-views" aria-labelledby="hm-views-h" ref={sec} data-pinned={pinned ? '' : undefined} style={pinned ? { '--rows': VIEWS.length, '--row-vh': ROW_VH } : undefined}>
      <div className="hm-views-pin">
        <div className="hm-wrap hm-views-grid">
          <div className="hm-views-l">
            <span className="hm-tag">Views</span>
            <h2 id="hm-views-h" className="hm-h2">One task list, shown every way your team works.</h2>
            <ol className="hm-acc">
              {VIEWS.map(([ic, name, line, href], k) => (
                <li key={name} data-open={k === open ? '' : undefined}>
                  <button type="button" className="hm-acc-row" aria-expanded={k === open} aria-controls={'hm-acc-' + k} onClick={() => pick(k)}>
                    <span className="hm-acc-n">{String(k + 1).padStart(2, '0')}</span>
                    <span className="hm-acc-name"><Icon name={ic} size={16} />{name}</span>
                    <span className="hm-acc-x" aria-hidden="true" />
                  </button>
                  <div className="hm-acc-body" id={'hm-acc-' + k}>
                    <div>
                      <p>{line}</p>
                      <a className="hm-pill-link" href={href} tabIndex={k === open ? undefined : -1}>More about {name}<Icon name="arrow-right" size={13} /></a>
                    </div>
                  </div>
                </li>
              ))}
            </ol>
          </div>
          <div className="hm-views-r">
            <div className="hm-views-win" key={open}>
              <DesktopWindow label={`Taskeni: ${VIEWS[open][1]}. ${VIEWS[open][2]}`}><Screen /></DesktopWindow>
            </div>
          </div>
        </div>
      </div>
    </section>
  );
}

/* ───────── work comes in: sources on the left, lines into a Requests list ───────── */

/** Where requests come from, in the order the list fills (matches INFLOW). */
const FEEDS = [
  { mark: 'form', name: 'Request form', line: 'A public form, no account needed' },
  { mark: 'mail', name: 'Email to task', line: 'Forward to the board’s address' },
  { mark: 'slack', name: 'Slack', line: 'File any message as a task' },
  { mark: 'github', name: 'GitHub', line: 'Pull requests on the task they mention' },
  { mark: 'ai', name: 'Claude, ChatGPT, Cursor', line: 'Your assistant, through MCP' },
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
          <a className="hm-tag hm-tag-link" href="/features/integrations">Requests<Icon name="arrow-right" size={12} /></a>
          <h2 id="hm-in-h" className="hm-h2">Requests go straight onto a board.</h2>
          <p className="hm-lead">Set up a form, an email address or Slack once, and new requests land in a list your team can see. Automations on Pro sort them for you.</p>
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
  [['ios'], 'smartphone', 'iPhone and iPad', 'Home shows what’s overdue and due today. On iPad, Keni sits beside your work.'],
  [['mac'], 'monitor', 'Mac', 'Quick add from any app with ⌃⌥Space, Today in the menu bar.'],
  [['windows', 'linux'], 'monitor', 'Windows and Linux', 'Quick add and your Inbox from the tray.'],
  [['android'], 'smartphone', 'Android', 'Your boards in your pocket, with widgets and share to Taskeni.'],
];

function Apps({ apps }) {
  const isLive = (ids) => ids.some((id) => apps.some((a) => a.id === id && a.live));
  const { live } = availability(apps);
  return (
    <section className="hm-apps3" aria-labelledby="hm-apps-h" id="apps">
      <div className="hm-wrap hm-apps3-grid">
        <div className="hm-apps3-copy">
          <p className="hm-label-sm">{live.join(' · ')}</p>
          <h2 id="hm-apps-h" className="hm-h2">Apps for every screen, in sync with the web.</h2>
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

/* ───────── everything else: a grid of smaller features, each with a small piece of the app ───────── */

function MiniSubtasks() {
  return (
    <div className="hm-bm hm-bm-task">
      <div className="hm-bm-head"><Label tint="lavender">Design</Label><span className="hm-key">TSK-131</span></div>
      <b>Hero animation</b>
      {[['Storyboard', true], ['Board motion', true], ['Phone overlay', false]].map(([t, on]) => <div key={t} className="hm-bm-row" data-on={on ? '' : undefined}><Check on={on} />{t}</div>)}
      <span className="hm-bm-block"><Icon name="lock" size={11} />Blocked by TSK-128 · Reset link lands on sign-in</span>
    </div>
  );
}
function MiniTime() {
  return (
    <div className="hm-bm hm-bm-time">
      <span className="hm-bm-timer"><Icon name="clock" size={14} />0:42:10</span>
      <div className="hm-bm-bar"><i style={{ '--to': '66%' }} /></div>
      <span className="hm-bm-cap">4h of 6h estimated</span>
    </div>
  );
}
function MiniGuests() {
  return (
    <div className="hm-bm hm-bm-guests">
      <Avs who={['DF', 'PR', 'MR']} />
      <span className="hm-bm-guest"><Av w="JW" />Jun · Guest</span>
      <span className="hm-bm-cap">Sees only Website relaunch</span>
    </div>
  );
}
function MiniRepeat() {
  return (
    <div className="hm-bm hm-bm-repeat">
      <div className="hm-bm-card"><b>Weekly report</b><span><Icon name="repeat" size={11} />Every Monday</span></div>
      <div className="hm-bm-card" data-ghost=""><b>Weekly report</b><span><Icon name="calendar" size={11} />Next Monday</span></div>
    </div>
  );
}
function MiniVotes() {
  const rows = [['Dark mode for exports', 12, 8], ['Bulk edit due dates', 9, 5], ['Board templates', 7, 13]];
  return (
    <div className="hm-bm hm-bm-votes">
      {rows.map(([t, v, pts]) => <div key={t} className="hm-bm-vote"><span className="hm-bm-up"><Icon name="thumbs-up" size={12} />{v}</span><b>{t}</b><em>{pts} pts</em></div>)}
      <div className="hm-bm-sum"><Icon name="sigma" size={12} />26 pts in this list</div>
    </div>
  );
}
function MiniImport() {
  return (
    <div className="hm-bm hm-bm-import">
      {['Lists and cards', 'Checklists and labels', 'Dates and assignees'].map((t) => <div key={t} className="hm-bm-row" data-on=""><Check on />{t}</div>)}
    </div>
  );
}
function MiniTwoStep() {
  return (
    <div className="hm-bm hm-bm-2fa">
      <span className="hm-bm-shield"><Icon name="shield" size={18} /></span>
      <div className="hm-bm-code" aria-hidden="true">{'482913'.split('').map((d, k) => <i key={k}>{d}</i>)}</div>
    </div>
  );
}

const MORE = [
  ['Subtasks and blocked-by links', 'Break work down, and see what’s waiting on what before it’s late.', MiniSubtasks, 'wide', '/features/tasks'],
  ['Time tracking', 'Start a timer on any task and compare it with the estimate.', MiniTime, '', '/features/time-tracking'],
  ['Guests are free', 'Invite clients to one board. They never count as members.', MiniGuests, '', '/features/client-sharing'],
  ['Recurring work', 'Weekly reports and monthly invoices come back on their own.', MiniRepeat, '', '/features/built-in'],
  ['Two-step verification', 'Backup codes, private boards and expiring invite links.', MiniTwoStep, '', '/security'],
  ['Votes, swimlanes and totals', 'The extras other tools sell as add-ons, on the free plan.', MiniVotes, 'wide', '/features/built-in'],
  ['Import from Trello or CSV', 'Bring a board across with its lists, cards and checklists.', MiniImport, '', '/compare/trello'],
];

function More() {
  return (
    <section className="hm-sec hm-extra" aria-labelledby="hm-more-h">
      <div className="hm-wrap">
        <Reveal className="hm-block-head">
          <span className="hm-tag">Built in</span>
          <h2 id="hm-more-h" className="hm-h2">And everything else a small team needs, on every plan.</h2>
        </Reveal>
        <ul className="hm-bento">
          {MORE.map(([title, line, Mini, span, href], k) => (
            <Reveal as="li" key={title} className="hm-bento-cell" data-span={span || undefined} delay={(k % 3) * 80}>
              <a className="hm-bento-card" href={href}>
                <div className="hm-bento-art" aria-hidden="true"><Mini /></div>
                <h3>{title}</h3>
                <p>{line}</p>
              </a>
            </Reveal>
          ))}
        </ul>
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
          <a className="hm-tag hm-tag-link" href="/pricing">Pricing<Icon name="arrow-right" size={12} /></a>
          <h2 id="hm-pr-h" className="hm-h2">Free for up to 10 people.</h2>
          <p className="hm-lead">Every view is on every plan. Pay per member when you need more people, automations, reports or more Keni AI. Guests never count as members.</p>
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
              <ul>{p.highlights.map((h) => <li key={h}><Icon name="check" size={14} strokeWidth={2.2} />{h}</li>)}</ul>
            </article>
          ))}
        </div>
        <div className="hm-price-foot">
          <span>Prices in US dollars. Keni AI top-ups are available on paid plans.</span>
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
            <span>If your question isn’t here, write to us. A person reads every message.</span>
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

const VERSION = process.env.NEXT_PUBLIC_TASKENI_VERSION ?? '';

function GlanceCard({ title, link, children, tone, className = '' }) {
  return (
    <div className={`hm-gl ${className}`} data-tone={tone}>
      <div className="hm-gl-head">
        <h2 className="hm-gl-t">{title}</h2>
        {link ? <a className="hm-gl-link" href={link.href}>{link.label}<Icon name="arrow-right" size={13} /></a> : null}
      </div>
      {children}
    </div>
  );
}

/* Free plan: ten seats, like the app's progress widgets; the first five taken by the sample team. */
function Seats() {
  const team = Object.values(PEOPLE);
  return (
    <>
      <p className="hm-gl-big">$0<span>for up to 10 people</span></p>
      <div className="hm-seats" role="img" aria-label="Ten seats on the Free plan, five of them taken">
        {Array.from({ length: 10 }, (_, i) => team[i]
          // eslint-disable-next-line @next/next/no-img-element -- small decorative headshots, like the rest of the page's mocks
          ? <span key={i} className="hm-seat" style={{ background: team[i].bg }}><img src={team[i].photo} alt="" loading="lazy" /></span>
          : <span key={i} className="hm-seat hm-seat-open" />)}
      </div>
      <div className="hm-gl-foot"><span><b>5</b> of 10 seats used</span><span>No card</span></div>
    </>
  );
}

/* Every view: the app's segmented control over a small drawing of each view. */
const VIEW_TABS = [['Board', 'columns-3'], ['List', 'list'], ['Table', 'table-2'], ['Calendar', 'calendar-days'], ['Timeline', 'sliders-horizontal']];
function MiniView({ view }) {
  if (view === 'Board') return (
    <div className="hm-mv hm-mv-board">{[3, 2, 1].map((n, c) => <div key={c}>{Array.from({ length: n }, (_, i) => <i key={i} data-t={(c + i) % 4} />)}</div>)}</div>
  );
  if (view === 'List') return (
    <div className="hm-mv hm-mv-list">{[72, 54, 64, 40].map((w, i) => <div key={i}><b data-on={i === 1 ? '' : undefined} /><i style={{ width: `${w}%` }} /><em data-t={i % 4} /></div>)}</div>
  );
  if (view === 'Table') return (
    <div className="hm-mv hm-mv-table">{Array.from({ length: 16 }, (_, i) => <i key={i} data-h={i < 4 ? '' : undefined} />)}</div>
  );
  if (view === 'Calendar') return (
    <div className="hm-mv hm-mv-cal">{Array.from({ length: 21 }, (_, i) => <i key={i}>{[3, 8, 9, 15, 18].includes(i) ? <em data-t={i % 4} /> : null}</i>)}</div>
  );
  return (
    <div className="hm-mv hm-mv-time">{[[0, 45], [20, 40], [35, 50], [60, 30]].map(([l, w], i) => <div key={i}><i data-t={i % 4} style={{ marginLeft: `${l}%`, width: `${w}%` }} /></div>)}</div>
  );
}
function GlanceViews() {
  const [v, setV] = useState('Board');
  return (
    <>
      <div className="hm-seg" role="tablist" aria-label="Views">
        {VIEW_TABS.map(([name, icon]) => (
          <button key={name} type="button" role="tab" aria-selected={v === name} title={name} onClick={() => setV(name)} onMouseEnter={() => setV(name)}>
            <Icon name={icon} size={14} /><span>{name}</span>
          </button>
        ))}
      </div>
      <div className="hm-mv-wrap" role="tabpanel" aria-label={`${v} view`}><MiniView view={v} /></div>
      <div className="hm-gl-foot"><span><b>5</b> views per board</span><span>Every plan</span></div>
    </>
  );
}

/* Your apps: every platform with its logo, linked from the same config as the download page. */
const APP_LOGO = { mac: 'apple', windows: 'windows', linux: 'linux', ios: 'apple', android: 'android' };
const APP_SHORT = { mac: 'Mac', windows: 'Windows', linux: 'Linux', ios: 'iPhone and iPad', android: 'Android', web: 'Browser' };
function AppGrid({ apps }) {
  return (
    <ul className="hm-appgrid">
      {apps.map((a) => (
        <li key={a.id}>
          <a href={a.href} data-live={a.live ? '' : undefined}>
            {APP_LOGO[a.id] ? <PlatformLogo kind={APP_LOGO[a.id]} size={18} /> : <Icon name="globe" size={18} />}
            <b>{APP_SHORT[a.id] ?? a.name}</b>
            <span>{!a.live ? 'Soon' : a.id === 'ios' && a.href.includes('testflight') ? 'Beta' : a.id === 'web' ? 'Open' : 'Get'}</span>
          </a>
        </li>
      ))}
    </ul>
  );
}

/* Keni AI: a catch-up, as it reads in the app's Keni panel. Sample words, not a real workspace. */
function KeniChat() {
  return (
    <div className="hm-chat">
      <p className="hm-chat-me">Catch me up on this week.</p>
      <div className="hm-chat-keni">
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img src="/brand/keni-ai-mark.svg" alt="" width={22} height={22} />
        <p><b>12 done, 3 in review.</b> Website relaunch is 2 days behind: Marco has the hero animation.</p>
      </div>
      <div className="hm-chat-acts"><span>Nudge Marco</span><span>Move to Friday</span></div>
    </div>
  );
}

function Glance({ apps }) {
  return (
    <section className="hm-glance" aria-label="Taskeni at a glance">
      <GlanceCard title="Free plan" link={{ href: '/pricing', label: 'Pricing' }}><Seats /></GlanceCard>
      <GlanceCard title="Every view" link={{ href: '/features/views', label: 'Views' }}><GlanceViews /></GlanceCard>
      <GlanceCard title="Your apps" link={{ href: '/download', label: 'All apps' }}><AppGrid apps={apps} /></GlanceCard>
      <GlanceCard title="Keni AI" tone="sun" link={{ href: '/features/ai', label: 'Meet Keni' }}>
        <KeniChat />
        {VERSION ? <a className="hm-gl-new" href="/changelog">New in {VERSION}<Icon name="arrow-right" size={12} /></a> : null}
      </GlanceCard>
    </section>
  );
}

/* ───────── team monitoring: the owner's view of everyone ─────────
   What the app's Team monitoring page shows owners and admins (src/app-view/features/team), drawn
   with the sample team. Every number is made up; every kind of number is one the page really has. */

const TEAM_POINTS = [
  ['users', 'Everyone, sorted for you', 'On time, overdue and blocked for each person over 30 days, 90 days, 6 months or a year.'],
  ['circle-check', 'Today’s standup, already written', 'What each person finished, what’s due today, what’s overdue and what’s blocked.'],
  ['bell', 'Alerts before it slips', 'A notification when someone’s overloaded or a board falls behind, checked every hour.'],
  ['clock', 'Hours against estimates', 'Logged time per person next to what was estimated, and a Monday 8:00 digest of the week.'],
];

function TeamMonitoring() {
  return (
    <section className="hm-sec hm-team" aria-labelledby="hm-team-h">
      <div className="hm-wrap hm-team-grid">
        <div className="hm-team-copy">
          <span className="hm-team-eyebrow"><Icon name="eye" size={14} />Team monitoring<span>On every plan</span></span>
          <h2 id="hm-team-h" className="hm-h2">See how every person is doing, without asking.</h2>
          <p className="hm-lead">One page for owners and admins: who’s on track, who needs support, what’s overdue or blocked, and where the hours went. No status meetings, no chasing.</p>
          <ul className="hm-team-points">
            {TEAM_POINTS.map(([icon, title, body]) => (
              <li key={title}><span><Icon name={icon} size={16} /></span><div><b>{title}</b>{body}</div></li>
            ))}
          </ul>
          <div className="hm-ctas">
            <a className="hm-btn hm-btn-ink" href="/features/team-monitoring">See Team monitoring<Icon name="arrow-right" size={16} /></a>
            <a className="hm-btn hm-btn-line" href={SIGNUP}>Start free</a>
          </div>
        </div>
        <TeamScreen />
      </div>
    </section>
  );
}

export default function Home({ prices, faq, apps, news }) {
  // Reveal start states (hidden, lifted) only apply once this flag is set, so the page reads fine
  // before hydration and without JavaScript.
  const motion = useSyncExternalStore(noSubscribe, () => true, () => false);
  return (
    <div className="hm hm-cards" data-motion={motion ? '' : undefined}>
      <Hero apps={apps} news={news} />
      <WorksWith />
      <Glance apps={apps} />
      <TeamMonitoring />
      <Statement />
      <Views />
      <KeniCard />
      <Inflow />
      <Apps apps={apps} />
      <More />
      <Pricing prices={prices} />
      <Questions faq={faq} />
    </div>
  );
}
