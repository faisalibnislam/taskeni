'use client';

/*
 * The home page (taskeni.app/). Kept short: a few words per section and real screenshots of the app
 * on its sample workspace (public/site/screens, captured from /demo?at=… at 1440 × 900, 2x).
 * The Mac menu bar and iPhone mocks below are only for the download page (AppsShowcase).
 * Styles: ./home.css (all under .hm).
 */
import { useEffect, useRef, useState } from 'react';
import { Icon, SIGNUP } from '@/site/ui';
import { availability } from '@/site/apps';
import { DownloadButton } from '@/site/PlatformDownload';
import { PlatformLogo } from '@/site/PlatformLogo';
import { Scaled, useReducedMotion, money } from '../bits';
import { PEOPLE, MENU_TODAY, QUICK_ADD, INFLOW } from './data';
import { KeniCard } from './KeniCard';
import { TeamScreen } from './TeamScreen';
import { PLANS, PLAN_ORDER } from '@/shared/plans';
import { BrandIcon } from '@/app-view/features/settings/BrandIcon';
import '@/styles/keni.css';
import './home.css';
import { BoardScreen, DesktopWindow, HomeScreen, IPadScreen, PhoneScreen, TaskScreen, ViewScreen } from './AppScreens';

/* ───────── motion helpers ───────── */

/** True while the element is at least partly on screen. */
function useInView(ref, margin = '0px') {
  const [on, setOn] = useState(false);
  useEffect(() => {
    const el = ref.current;
    if (!el || typeof IntersectionObserver === 'undefined') return undefined;
    const io = new IntersectionObserver(([e]) => setOn(e.isIntersecting), { rootMargin: margin });
    io.observe(el);
    return () => io.disconnect();
  }, [ref, margin]);
  return on;
}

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

/* ───────── hero: words top left, four facts, the app below ───────── */

/** The four facts under the headline; the apps one names the apps that are out (src/site/apps.ts). */
function Hero({ apps }) {
  return (
    <section className="hm-hero" aria-labelledby="hm-h1">
      <div className="hm-sky">
        <div className="hm-wrap hm-hero-copy">
          <h1 id="hm-h1" className="hm-h1">All the work. Every view. <span className="hm-hi">Every screen.</span></h1>
          <div className="hm-hero-row">
            <p className="hm-lead">Boards, a home dashboard and five views for teams of 3 to 50, with Keni AI to clear the busywork.</p>
            <div className="hm-ctas">
              <a className="hm-btn hm-btn-sun" href={SIGNUP}>Start free<Icon name="arrow-right" size={16} /></a>
              <DownloadButton apps={apps} className="hm-btn hm-btn-ghost" />
            </div>
          </div>
        </div>
      </div>
      <div className="hm-wrap hm-hero-shot">
        <DesktopWindow label="Taskeni on a computer: the Content calendar board, with cards moving from list to list"><BoardScreen /></DesktopWindow>
        <div className="hm-hero-phone"><Scaled width={300} height={620}><PhoneScreen /></Scaled></div>
      </div>
    </section>
  );
}

/* ───────── at a glance: four small cards, like the app's Home widgets ───────── */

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
function Views() {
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
      <GlanceCard title="Every view" link={{ href: '/features/views', label: 'Views' }}><Views /></GlanceCard>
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

/* ───────── product tour: features on the left, the app on the right ───────── */

const TOUR = [
  ['house', 'Home', 'Your day on one screen: what’s overdue, what’s next and who needs you.', () => <HomeScreen />],
  ['columns-3', 'Board', 'Drag cards from list to list. Labels, dates and owners at a glance.', () => <BoardScreen />],
  ['table-2', 'List and Table', 'Sort, filter and total your tasks like a spreadsheet.', () => <ViewScreen view="Table" />],
  ['calendar-days', 'Calendar', 'Plan the month and drag a card to a new day.', () => <ViewScreen view="Calendar" />],
  ['sliders-horizontal', 'Timeline', 'See how the work lines up, day by day, and what’s late.', () => <ViewScreen view="Timeline" />],
  ['circle-check', 'Tasks', 'Owners, dates, checklists, files and comments in one place.', () => <TaskScreen />],
];
/**
 * The tour: the section pins under the nav while you scroll, the page's scroll moves the slides
 * sideways (one pixel down = one pixel across), it settles on the nearest slide when you stop, and
 * after the last slide the page carries on. Arrows and the feature buttons scroll to a slide.
 */
const NAV_SPACE = 104; // the floating nav (64) and the frame gaps above and below it

function Tour() {
  const sec = useRef(null);
  const rail = useRef(null);
  const [i, setI] = useState(0);
  const [x, setX] = useState(0);
  const [progress, setProgress] = useState(0);
  const geo = useRef({ top: 0, dist: 0, stops: [] });

  useEffect(() => {
    const s = sec.current; const r = rail.current;
    if (!s || !r) return undefined;
    const measure = () => {
      const slides = [...r.children];
      const first = slides[0]?.offsetLeft ?? 0;
      const stops = slides.map((el) => el.offsetLeft - first);
      const viewport = r.parentElement.clientWidth;
      const pad = parseFloat(getComputedStyle(r).paddingLeft);
      const dist = Math.max(0, r.scrollWidth - viewport, stops[stops.length - 1] || 0);
      const sticky = s.firstElementChild.offsetHeight;
      s.style.height = sticky + dist + 'px';
      geo.current = { top: s.getBoundingClientRect().top + window.scrollY - NAV_SPACE, dist, stops: stops.map((v) => Math.min(v, dist)), pad };
    };
    let settle = null;
    const onScroll = () => {
      const g = geo.current;
      const p = Math.max(0, Math.min(g.dist, window.scrollY - g.top));
      setX(p);
      setProgress(g.dist ? p / g.dist : 0);
      let best = 0; let d = Infinity;
      g.stops.forEach((v, k) => { if (Math.abs(v - p) < d) { d = Math.abs(v - p); best = k; } });
      setI(best);
      // Settle on the nearest slide once scrolling stops, while the section is pinned.
      clearTimeout(settle);
      if (p > 0 && p < g.dist && d > 2) settle = setTimeout(() => window.scrollTo({ top: g.top + g.stops[best], behavior: 'smooth' }), 160);
    };
    measure(); onScroll();
    const ro = typeof ResizeObserver !== 'undefined' ? new ResizeObserver(() => { measure(); onScroll(); }) : null;
    if (ro) { ro.observe(r); ro.observe(document.body); }
    window.addEventListener('scroll', onScroll, { passive: true });
    window.addEventListener('resize', measure);
    return () => { clearTimeout(settle); if (ro) ro.disconnect(); window.removeEventListener('scroll', onScroll); window.removeEventListener('resize', measure); };
  }, []);

  const go = (k) => {
    const g = geo.current;
    const stop = g.stops[Math.max(0, Math.min(TOUR.length - 1, k))] ?? 0;
    window.scrollTo({ top: g.top + stop, behavior: 'smooth' });
  };
  return (
    <section className="hm-tour2" aria-labelledby="hm-tour-h" ref={sec}>
      <div className="hm-tour-pin">
        <div className="hm-wrap">
          <div className="hm-tour-head">
            <div>
              <h2 id="hm-tour-h" className="hm-h2">See Taskeni at work.</h2>
              <p className="hm-lead">Every board has five views, on every plan. Keep scrolling, or pick a feature.</p>
            </div>
            <div className="hm-tour-nav">
              <span className="hm-tour-count" aria-hidden="true"><b>{String(i + 1).padStart(2, '0')}</b> / {String(TOUR.length).padStart(2, '0')}</span>
              <button type="button" className="hm-arrow" aria-label="Previous feature" onClick={() => go(i - 1)} disabled={i === 0}><Icon name="chevron-left" size={18} /></button>
              <button type="button" className="hm-arrow" aria-label="Next feature" onClick={() => go(i + 1)} disabled={i === TOUR.length - 1}><Icon name="chevron-right" size={18} /></button>
            </div>
          </div>
          <div className="hm-tour-tabs" role="tablist" aria-label="Features">
            {TOUR.map(([ic, name], k) => (
              <button key={name} type="button" role="tab" aria-selected={k === i} aria-controls={'hm-slide-' + k} className="hm-pill2" onClick={() => go(k)}>
                <Icon name={ic} size={15} />{name}
              </button>
            ))}
          </div>
          <span className="hm-tour-prog" aria-hidden="true"><i style={{ transform: `scaleX(${progress})` }} /></span>
        </div>
        <div className="hm-track2">
          <div className="hm-rail" ref={rail} style={{ transform: `translate3d(${-x}px, 0, 0)` }}>
            {TOUR.map(([ic, name, line, Screen], k) => (
              <article key={name} id={'hm-slide-' + k} className="hm-slide" data-on={k === i ? '' : undefined} aria-label={`${k + 1} of ${TOUR.length}: ${name}`}>
                <div className="hm-slide-cap">
                  <span className="hm-slide-ic"><Icon name={ic} size={17} /></span>
                  <div><b>{name}</b><span>{line}</span></div>
                </div>
                <DesktopWindow label={`Taskeni: ${name}. ${line}`}><Screen /></DesktopWindow>
              </article>
            ))}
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
        <div className="hm-split-head">
          <h2 id="hm-in-h" className="hm-h2">Requests go straight onto a board.</h2>
          <p className="hm-lead">Set up a form, an email address or Slack once, and new requests land in a list your team can see. Automations on Pro sort them for you.</p>
        </div>
        <div className="hm-flow-grid" role="img" aria-label="Requests from a form, an email, Slack, GitHub and an AI assistant landing in a Requests list">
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
        </div>
      </div>
    </section>
  );
}

/* ───────── apps: words left, the Mac menu bar and iPhone rising from the card's edge ───────── */

/** The apps by platform (ids from src/site/apps.ts); a row whose apps aren't out yet says "Soon". */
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
            {DEVICES.map(([ids, ic, n, line]) => (
              <li key={n}><span><Icon name={ic} size={18} /></span><div><b>{n}{isLive(ids) ? null : <em className="hm-soon">Soon</em>}</b>{line}</div></li>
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
        <div className="hm-split-head">
          <div>
            <p className="hm-label-sm">Pricing</p>
            <h2 id="hm-pr-h" className="hm-h2">Free for up to 10 people.</h2>
          </div>
          <p className="hm-lead">Every view is on every plan. Pay per member when you need more people, automations, reports or more Keni AI. Guests never count as members.</p>
        </div>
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

export default function Home({ prices, faq, apps }) {
  return (
    <div className="hm hm-cards">
      <Hero apps={apps} />
      <Glance apps={apps} />
      <TeamMonitoring />
      <Tour />
      <KeniCard />
      <Inflow />
      <Apps apps={apps} />
      <Pricing prices={prices} />
      <Questions faq={faq} />
    </div>
  );
}
