'use client';

/*
 * The home page (taskeni.app/). Plan and copy: docs/marketing/site-strategy.md and landing-copy.md.
 * Every product picture is HTML and CSS drawn in the app's own tokens (src/styles/skin.css, tints),
 * so it follows light and dark like the app does. Mocks animate only while on screen and stand
 * still, in a finished state, with prefers-reduced-motion. Sample data only (./data.js).
 * Styles: ./home.css (all under .hm). The Keni AI band is the existing KeniStory.
 */
import { useEffect, useRef, useState } from 'react';
import { Icon, SIGNUP } from '@/site/ui';
import { Scaled, useReducedMotion, money } from '../bits';
import { KeniStory } from '../keni/KeniStory';
import {
  PEOPLE, HERO_COLUMNS, PHONE_HOME, VIEWS, ROWS, BUILT_IN, INFLOW, MENU_TODAY, QUICK_ADD, DIGEST, IMPORT_STEPS,
} from './data';
import '@/styles/keni.css';
import './home.css';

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

/** Plays CSS loops (`data-play`) only while on screen, so off-screen mocks cost nothing. */
function Playing({ as: Tag = 'div', className, children, ...rest }) {
  const ref = useRef(null);
  const on = useInView(ref, '80px');
  return <Tag ref={ref} className={className} data-play={on ? '' : undefined} {...rest}>{children}</Tag>;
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

function Card({ c, done }) {
  return (
    <div className="hm-card" data-done={done ? '' : undefined} data-mover={c.mover ? '' : undefined}>
      <div className="hm-card-top"><Label tint={c.label[1]}>{c.label[0]}</Label>{c.key ? <span className="hm-key">{c.key}</span> : null}</div>
      <div className="hm-card-title">{c.title}</div>
      <div className="hm-card-meta">
        {c.due ? <span className="hm-meta" data-today={c.due === 'Today' ? '' : undefined}><Icon name="calendar" size={11} />{c.due}</span> : null}
        {c.check ? <span className="hm-meta"><Icon name="circle-check" size={11} /><span className="hm-check-count">{c.check}</span></span> : null}
        {c.comments ? <span className="hm-meta"><Icon name="message-square" size={11} />{c.comments}</span> : null}
        {c.pr ? <span className="hm-meta hm-pr"><Icon name="git-pull-request" size={11} />{c.pr}</span> : null}
        <span style={{ marginLeft: 'auto' }}><Avs who={c.who} /></span>
      </div>
    </div>
  );
}

function Sidebar() {
  return (
    <aside className="hm-side">
      <div className="hm-ws"><span className="hm-ws-mark">S</span>Studio North<Icon name="chevron-down" size={12} /></div>
      <div className="hm-side-search"><Icon name="search" size={12} />Search<span className="hm-kbd">⌘K</span></div>
      {[['house', 'Home'], ['user', 'My tasks'], ['inbox', 'Inbox', '3'], ['chart-column', 'Reports']].map(([i, n, b]) => (
        <div key={n} className="hm-side-item"><Icon name={i} size={14} />{n}{b ? <span className="hm-badge">{b}</span> : null}</div>
      ))}
      <div className="hm-side-head">Boards</div>
      {[['#E3A58C', 'Website relaunch', true], ['#A9D0D4', 'Mobile apps'], ['#B4D18E', 'Content calendar'], ['#C9C3E3', 'Clients']].map(([c, n, on]) => (
        <div key={n} className="hm-side-item" data-on={on ? '' : undefined}><span className="hm-dot" style={{ background: c }} />{n}</div>
      ))}
    </aside>
  );
}

function BoardTop({ view = 'Board', title = 'Website relaunch' }) {
  return (
    <div className="hm-top">
      <div className="hm-top-title"><span className="hm-dot" style={{ background: '#E3A58C', width: 10, height: 10 }} />{title}<Icon name="star" size={13} /></div>
      <div className="hm-tabs">{VIEWS.map((v) => <span key={v} className="hm-tab" data-on={v === view ? '' : undefined}>{v}</span>)}</div>
      <div className="hm-top-right">
        <Avs who={['DF', 'PR', 'MR', 'AC']} />
        <span className="hm-ask"><KeniMark size={14} />Ask Keni AI</span>
        <span className="hm-add"><Icon name="plus" size={13} />Add task</span>
      </div>
    </div>
  );
}

/* ───────── hero ───────── */

function HeroBoard() {
  return (
    <Playing className="hm-window hm-hero-window">
      <div className="hm-chrome"><i /><i /><i /><span>app.taskeni.app</span></div>
      <div className="hm-app">
        <Sidebar />
        <div className="hm-main">
          <BoardTop />
          <div className="hm-board">
            {HERO_COLUMNS.map((col, ci) => (
              <div key={col.name} className="hm-col" data-col={ci}>
                <div className="hm-col-head"><span>{col.name}</span><span className="hm-col-count">{col.count}</span></div>
                {col.cards.map((c) => <Card key={c.title} c={c} done={col.done} />)}
                {ci === 2 ? <div className="hm-drop" aria-hidden="true" /> : null}
                {ci === 0 ? <div className="hm-col-add"><Icon name="plus" size={12} />Add a task</div> : null}
              </div>
            ))}
          </div>
        </div>
      </div>
    </Playing>
  );
}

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

function PhoneHome() {
  const ref = useRef(null);
  const { step } = useSteps(ref, 4, 1700, 2);
  const ticked = step >= 1 && step <= 2;
  return (
    <div ref={ref}>
      <PhoneFrame label="Taskeni on iPhone: Home with overdue, today and the next 7 days">
        <div className="hm-ph-head"><span className="hm-ph-ws">S</span><span>Home</span><KeniMark size={18} /></div>
        <div className="hm-ph-greet">Good morning, Priya</div>
        <div className="hm-ph-sub">3 due today · 1 overdue</div>
        {PHONE_HOME.map((g) => (
          <div key={g.group} className="hm-ph-group">
            <div className="hm-ph-gname" data-late={g.group === 'Overdue' ? '' : undefined}>{g.group}</div>
            {g.items.map((it) => {
              const on = it.checkable && ticked;
              return (
                <div key={it.title} className="hm-ph-row" data-on={on ? '' : undefined}>
                  <Check on={on} />
                  <div style={{ minWidth: 0 }}><div className="hm-ph-title">{it.title}</div><div className="hm-ph-meta" data-late={it.late ? '' : undefined}>{it.meta}</div></div>
                </div>
              );
            })}
          </div>
        ))}
        <div className="hm-ph-toast" data-on={step === 1 || step === 2 ? '' : undefined}><Icon name="circle-check" size={13} />Completed<span>Undo</span></div>
        <div className="hm-ph-bar">
          {[['house', true], ['inbox'], ['search'], ['layout-grid']].map(([i, on]) => <span key={i} data-on={on ? '' : undefined}><Icon name={i} size={17} /></span>)}
          <span className="hm-ph-plus"><Icon name="plus" size={17} /></span>
        </div>
      </PhoneFrame>
    </div>
  );
}

function Hero({ release, appStoreUrl }) {
  return (
    <section className="hm-hero" aria-labelledby="hm-h1">
      <div className="hm-wrap hm-hero-copy">
        <a className="hm-pill" href="/download"><span className="hm-live" />{appStoreUrl ? 'Now on iPhone, iPad and Mac' : 'Now on Mac · iPhone and iPad coming soon'}<Icon name="arrow-right" size={13} /></a>
        <h1 id="hm-h1" className="hm-h1">All the work. Every view. <span className="hm-hi">Every screen.</span></h1>
        <p className="hm-lead">Boards, lists, tables, calendars and timelines for teams of 3 to 50, with Keni AI to clear the busywork. Free for up to 10 people, on the web and on your iPhone, iPad and Mac.</p>
        <div className="hm-ctas">
          <a className="hm-btn hm-btn-ink" href={SIGNUP}>Start free<Icon name="arrow-right" size={16} /></a>
          <a className="hm-btn hm-btn-line" href="/download">Get the apps</a>
        </div>
        <p className="hm-fine">No card. Every view on Free.{release ? <> Version <a href="/changelog">{release.version}</a>, shipped {release.date}.</> : null}</p>
      </div>
      <div className="hm-wrap hm-stage">
        <div className="hm-stage-board" role="img" aria-label="A Taskeni board called Website relaunch, in Board view, with a card moving from Doing to Review">
          <div aria-hidden="true"><Scaled width={1180} height={640}><HeroBoard /></Scaled></div>
        </div>
        <div className="hm-stage-phone"><Scaled width={300} height={620}><PhoneHome /></Scaled></div>
      </div>
    </section>
  );
}

/* ───────── apps live strip ───────── */

function AppsStrip({ appStoreUrl }) {
  const items = [
    ['smartphone', 'iPhone', appStoreUrl || '/download#ios'],
    ['tablet', 'iPad', appStoreUrl || '/download#ios'],
    ['monitor', 'Mac', '/download#mac'],
    ['globe', 'Web', SIGNUP],
  ];
  return (
    <section className="hm-strip" aria-label="Where Taskeni runs">
      <div className="hm-wrap hm-strip-in">
        <p className="hm-strip-lead"><span className="hm-live" />Available now. Native apps, same boards, in sync with the web.</p>
        <ul className="hm-strip-list">
          {items.map(([i, n, href]) => <li key={n}><a href={href}><Icon name={i} size={18} />{n}</a></li>)}
        </ul>
      </div>
    </section>
  );
}

/* ───────── section header ───────── */

function Head({ id, label, title, children, center }) {
  return (
    <div className={'hm-head' + (center ? ' hm-head-c' : '')}>
      <p className="hm-label-sm">{label}</p>
      <h2 id={id} className="hm-h2">{title}</h2>
      {children ? <p className="hm-lead">{children}</p> : null}
    </div>
  );
}

/* ───────── five views ───────── */

function ViewBoard() {
  return (
    <div className="hm-board hm-board-sm">
      {HERO_COLUMNS.slice(0, 3).map((col) => (
        <div key={col.name} className="hm-col"><div className="hm-col-head"><span>{col.name}</span><span className="hm-col-count">{col.count}</span></div>{col.cards.slice(0, 2).map((c) => <Card key={c.title} c={c} />)}</div>
      ))}
    </div>
  );
}
function ViewList() {
  const groups = ['Doing', 'Review', 'To do'];
  return (
    <div className="hm-list">
      {groups.map((g) => (
        <div key={g}>
          <div className="hm-list-g"><Icon name="chevron-down" size={12} />{g}<span className="hm-col-count">{ROWS.filter((r) => r.list === g).length}</span></div>
          {ROWS.filter((r) => r.list === g).map((r) => (
            <div key={r.title} className="hm-list-row"><Check /><span className="hm-list-t">{r.title}</span><span className="hm-prio" data-p={r.prio}>{r.prio}</span><span className="hm-meta"><Icon name="calendar" size={11} />{r.due}</span><Avs who={[r.who]} /></div>
          ))}
        </div>
      ))}
    </div>
  );
}
function ViewTable() {
  return (
    <div className="hm-table">
      <div className="hm-tr hm-th"><span>Task</span><span>List</span><span>Owner</span><span>Due</span><span>Estimate</span><span>Logged</span></div>
      {ROWS.map((r) => (
        <div key={r.title} className="hm-tr"><span className="hm-list-t">{r.title}</span><span>{r.list}</span><span><Avs who={[r.who]} /></span><span>{r.due}</span><span>{r.est}</span><span>{r.logged}</span></div>
      ))}
      <div className="hm-tr hm-tf"><span>5 tasks</span><span /><span /><span /><span><Icon name="sigma" size={11} />19h</span><span><Icon name="sigma" size={11} />8.5h</span></div>
    </div>
  );
}
function ViewCalendar() {
  const days = Array.from({ length: 21 }, (_, i) => i + 3);
  const ev = { 6: ['Changelog for 1.3', 'blue'], 7: ['Reset link fix', 'red'], 8: ['Hero animation', 'lavender'], 12: ['App Store copy', 'peach'], 14: ['Pricing table', 'lavender'], 17: ['Launch', 'green'] };
  return (
    <div className="hm-cal">
      {['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'].map((d) => <span key={d} className="hm-cal-d">{d}</span>)}
      {days.map((d) => (
        <div key={d} className="hm-cal-cell" data-today={d === 6 ? '' : undefined}><span className="hm-cal-n">{d}</span>{ev[d] ? <Label tint={ev[d][1]}>{ev[d][0]}</Label> : null}</div>
      ))}
    </div>
  );
}
function ViewTimeline() {
  const bars = [['Design', 1, 6, 'lavender'], ['Hero animation', 3, 4, 'lavender'], ['Reset link fix', 4, 2, 'red'], ['Copy and changelog', 2, 6, 'yellow'], ['App Store assets', 6, 5, 'peach'], ['Launch', 11, 1, 'green']];
  return (
    <div className="hm-tl">
      <div className="hm-tl-head">{Array.from({ length: 12 }, (_, i) => <span key={i}>{['M', 'T', 'W', 'T', 'F', 'S', 'S'][(i + 0) % 7]}</span>)}</div>
      {bars.map(([n, s, l, t], i) => (
        <div key={n} className="hm-tl-row">
          <span className="hm-tl-bar" style={{ gridColumn: `${s} / span ${l}`, background: `var(--tint-${t}-bg)`, color: `var(--tint-${t}-fg)`, animationDelay: `${i * 90}ms` }}>{n}</span>
        </div>
      ))}
      <span className="hm-tl-today" aria-hidden="true" />
    </div>
  );
}
const VIEW_MOCKS = { Board: ViewBoard, List: ViewList, Table: ViewTable, Calendar: ViewCalendar, Timeline: ViewTimeline };

function Views() {
  const ref = useRef(null);
  const { step, setStep, setPaused } = useSteps(ref, VIEWS.length, 3200, 2);
  const view = VIEWS[step];
  const Mock = VIEW_MOCKS[view];
  return (
    <section className="hm-sec" aria-labelledby="hm-views-h" ref={ref}>
      <div className="hm-wrap">
        <Head id="hm-views-h" label="Views" title="Five views. Zero upgrades.">
          Board, List, Table, Calendar and Timeline sit side by side on every board, on every plan. Trello puts Table and Timeline on Premium; Asana puts Timeline on Starter. Taskeni puts them on Free.
        </Head>
        <p className="hm-note">Competitor plans as of November 2026. Sources on the <a href="/compare/trello">Trello</a> and <a href="/compare/asana">Asana</a> comparisons.</p>
        <div className="hm-viewtabs" role="tablist" aria-label="Views">
          {VIEWS.map((v, i) => (
            <button key={v} type="button" role="tab" aria-selected={v === view} aria-controls="hm-view-panel" className="hm-viewtab" onClick={() => { setStep(i); setPaused(true); }}>
              <Icon name={{ Board: 'columns-3', List: 'list', Table: 'table-2', Calendar: 'calendar-days', Timeline: 'sliders-horizontal' }[v]} size={15} />{v}
            </button>
          ))}
        </div>
        <div id="hm-view-panel" role="tabpanel" className="hm-window hm-view-window" aria-label={`${view} view of the Website relaunch board`}>
          <div aria-hidden="true">
            <BoardTop view={view} />
            <div className="hm-view-body" key={view}><Mock /></div>
          </div>
        </div>
      </div>
    </section>
  );
}

/* ───────── built in ───────── */

function Mini({ k }) {
  switch (k) {
    case 'stale': return (
      <div className="hm-mini-stack">
        <div className="hm-mini-card"><span className="hm-mini-t">Pricing page table</span><span className="hm-chip-sm"><Icon name="clock" size={10} />2d in Doing</span></div>
        <div className="hm-mini-card hm-fade"><span className="hm-mini-t">Partner logos</span><span className="hm-chip-sm hm-chip-warn"><Icon name="clock" size={10} />Idle 9 days</span></div>
      </div>
    );
    case 'snooze': return (
      <div className="hm-mini-stack">
        <div className="hm-mini-card hm-snooze"><span className="hm-mini-t">Renew domain</span><span className="hm-chip-sm"><Icon name="moon" size={10} />Until Mon</span></div>
        <div className="hm-mini-inbox"><Icon name="alarm-clock" size={11} />Back from snooze: Renew domain</div>
      </div>
    );
    case 'totals': return (
      <div className="hm-mini-col">
        <div className="hm-mini-colhead">Doing <b>5</b><span className="hm-sum"><Icon name="sigma" size={10} />14h</span></div>
        {[['Hero animation', '6h'], ['Reset link fix', '3h'], ['Changelog', '2h']].map(([t, h]) => <div key={t} className="hm-mini-line"><span>{t}</span><span>{h}</span></div>)}
      </div>
    );
    case 'rollup': return (
      <div className="hm-mini-card hm-mini-block">
        <span className="hm-mini-t">Launch checklist</span>
        <div className="hm-progress"><span className="hm-progress-fill" style={{ '--to': '60%' }} /></div>
        <span className="hm-mini-sub">3 of 5 subtasks · 11h of 18h</span>
      </div>
    );
    case 'formula': return (
      <div className="hm-mini-table">
        <div><span>Hours</span><span>Rate</span><span>Cost</span></div>
        <div><span>12</span><span>$95</span><span className="hm-formula">$1,140</span></div>
        <div className="hm-mini-expr">{'{Hours} * {Rate}'}</div>
      </div>
    );
    case 'guide': return (
      <div className="hm-mini-doc">
        <b>How we use this board</b>
        <span>Requests land in <i>Inbox</i>. Move to <i>Doing</i> when you start.</span>
        <div className="hm-mini-legend"><Label tint="red">Bug</Label><Label tint="lavender">Design</Label><Label tint="green">Ship it</Label></div>
      </div>
    );
    case 'multi': return (
      <div className="hm-mini-card hm-mini-block">
        <span className="hm-mini-t">Launch email</span>
        <div className="hm-mini-boards"><span><i style={{ background: '#E3A58C' }} />Website relaunch · Doing</span><span className="hm-also"><i style={{ background: '#B4D18E' }} />Content calendar · Week 46</span></div>
      </div>
    );
    case 'votes': return (
      <div className="hm-mini-stack">
        {[['Dark mode for share links', 24], ['CSV export per view', 17]].map(([t, n], i) => (
          <div key={t} className="hm-mini-card"><span className="hm-vote" data-first={i === 0 ? '' : undefined}><Icon name="thumbs-up" size={11} /><span className="hm-vote-n" data-n={n}>{n}</span></span><span className="hm-mini-t">{t}</span></div>
        ))}
      </div>
    );
    case 'lanes': return (
      <div className="hm-mini-lanes">
        {[['DF', 2, 1], ['PR', 1, 2]].map(([w, a, b]) => (
          <div key={w} className="hm-lane"><Av w={w} />{Array.from({ length: a }, (_, i) => <span key={'a' + i} className="hm-lane-c" />)}<span className="hm-lane-gap" />{Array.from({ length: b }, (_, i) => <span key={'b' + i} className="hm-lane-c hm-lane-c2" />)}</div>
        ))}
      </div>
    );
    case 'timesheets': return (
      <div className="hm-mini-sheet">
        <div><span /><span>M</span><span>T</span><span>W</span><span>T</span><span>F</span></div>
        {[['DF', [6, 7, 5, 8, 4]], ['PR', [7, 6, 8, 6, 5]]].map(([w, hs]) => (
          <div key={w}><Av w={w} />{hs.map((h, i) => <span key={i} className="hm-hcell" style={{ '--h': h / 8 }}>{h}</span>)}</div>
        ))}
      </div>
    );
    case 'backups': return (
      <div className="hm-mini-stack">
        {['Tonight, 02:20', 'Nov 5, 02:20', 'Nov 4, 02:20'].map((d, i) => (
          <div key={d} className="hm-mini-line hm-backup"><Icon name={i === 0 ? 'loader-circle' : 'archive'} size={11} /><span>{d}</span><span className="hm-restore">{i === 0 ? 'Running' : 'Restore'}</span></div>
        ))}
      </div>
    );
    default: return null;
  }
}

function BuiltIn() {
  return (
    <section className="hm-sec" aria-labelledby="hm-built-h">
      <div className="hm-wrap">
        <Head id="hm-built-h" label="Built in" title="The Power-Ups are already in the box.">
          Stop stacking add-ons. Taskeni ships the things teams usually bolt on, and most of them are on Free.
        </Head>
        <Playing as="ul" className="hm-built">
          {BUILT_IN.map((f) => (
            <li key={f.key} className="hm-tile" data-k={f.key}>
              <div className="hm-tile-art" aria-hidden="true"><Mini k={f.key} /></div>
              <div className="hm-tile-name"><Icon name={f.icon} size={15} />{f.name}{f.plan ? <span className="hm-plan">{f.plan}</span> : null}</div>
              <p className="hm-tile-body">{f.body}</p>
            </li>
          ))}
          <li className="hm-tile hm-tile-more">
            <p className="hm-tile-name">And the basics, on every plan</p>
            <p className="hm-tile-body">Subtasks, blocked-by links, checklists, custom fields, time tracking, recurring tasks, reminders, guests, CSV and JSON export.</p>
            <a className="hm-link" href="/features/built-in">Everything built in<Icon name="arrow-right" size={14} /></a>
          </li>
        </Playing>
      </div>
    </section>
  );
}

/* ───────── work comes in ───────── */

function Inflow() {
  const ref = useRef(null);
  const { step } = useSteps(ref, INFLOW.length + 2, 1500, INFLOW.length);
  const shown = Math.min(step, INFLOW.length);
  const active = step < INFLOW.length ? step : -1;
  return (
    <section className="hm-sec" aria-labelledby="hm-in-h" ref={ref}>
      <div className="hm-wrap hm-two">
        <div>
          <Head id="hm-in-h" label="Capture" title="Work arrives on its own." />
          <ul className="hm-sources">
            {[
              ['file-text', 'Request forms', 'A public form drops tasks into the right list. No account needed.'],
              ['mail', 'Email to task', 'Forward an email to a board’s address. Attachments come along.'],
              ['message-square', 'Slack', 'File any message as a task. Channel updates and link previews.'],
              ['git-pull-request', 'GitHub', 'Pull requests show on the task they mention, with their state.'],
              ['bot', 'MCP server', 'Connect Claude, ChatGPT or Cursor to your boards. Every plan.'],
              ['zap', 'Automations', 'One trigger, up to three actions, no loops. On Pro.'],
            ].map(([i, n, b], idx) => (
              <li key={n} data-on={idx === active ? '' : undefined}><span className="hm-src-ic"><Icon name={i} size={16} /></span><div><b>{n}</b><span>{b}</span></div></li>
            ))}
          </ul>
          <a className="hm-link" href="/features/integrations">How each one works<Icon name="arrow-right" size={14} /></a>
        </div>
        <div className="hm-window hm-inflow" role="img" aria-label="An Inbox list filling with tasks from a form, an email, Slack, GitHub and an AI assistant">
          <div aria-hidden="true" className="hm-inflow-in">
            <div className="hm-col-head"><span><Icon name="inbox" size={13} />Requests</span><span className="hm-col-count">{shown}</span></div>
            {INFLOW.slice(0, shown).slice().reverse().map((x) => (
              <div key={x.title} className="hm-card hm-in-card">
                <div className="hm-card-top"><span className="hm-src" style={{ background: `var(--tint-${x.tint}-bg)`, color: `var(--tint-${x.tint}-fg)` }}><Icon name={x.icon} size={11} />{x.source}</span></div>
                <div className="hm-card-title">{x.title}</div>
                <div className="hm-card-meta"><span className="hm-meta">{x.meta}</span></div>
              </div>
            ))}
            {shown === 0 ? <div className="hm-empty">Nothing waiting. New requests land here.</div> : null}
          </div>
        </div>
      </div>
    </section>
  );
}

/* ───────── native apps ───────── */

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
          <span className="hm-mac-apple" /><b>Finder</b><span>File</span><span>Edit</span><span>View</span>
          <span className="hm-mac-right"><span className="hm-mac-tk"><Icon name="circle-check" size={13} /><b>3</b></span><span>Thu 9:41</span></span>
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

function Apps({ appStoreUrl }) {
  return (
    <section className="hm-sec hm-apps" aria-labelledby="hm-apps-h" id="apps">
      <div className="hm-wrap">
        <Head id="hm-apps-h" label="iPhone · iPad · Mac" title={appStoreUrl ? 'Native apps. Live now.' : 'Native apps. Mac now, iPhone and iPad soon.'}>
          The same boards on every screen, in sync with the web. On iPhone, Home shows what’s overdue, due today and coming up. On iPad, Keni opens beside your work. On the Mac, Taskeni lives in your menu bar.
        </Head>
        <div className="hm-apps-stage">
          <div className="hm-apps-mac"><Scaled width={560} height={470}><MenuBar /></Scaled></div>
          <div className="hm-apps-phone"><Scaled width={300} height={620}><PhoneTask /></Scaled></div>
        </div>
        <ul className="hm-apps-facts">
          <li><b>Quick add from anywhere</b><span>Press ⌃⌥Space in any Mac app. Dates, times, people and labels are read as you type.</span></li>
          <li><b>Today, Upcoming and Inbox</b><span>In the menu bar, with the running timer. Tick work off without opening a window.</span></li>
          <li><b>Windows and tabs</b><span>A real Mac app that reopens your boards where you left them.</span></li>
          <li><b>Swipe, search, share</b><span>On iPhone and iPad: swipe to complete, search everything, share pages into a board.</span></li>
        </ul>
        <div className="hm-ctas">
          {appStoreUrl ? <a className="hm-btn hm-btn-ink" href={appStoreUrl}><Icon name="smartphone" size={16} />Download on the App Store</a> : <a className="hm-btn hm-btn-ink" href="/download#ios"><Icon name="smartphone" size={16} />iPhone and iPad: coming soon</a>}
          <a className="hm-btn hm-btn-line" href="/download#mac"><Icon name="download" size={16} />Download for Mac</a>
        </div>
      </div>
    </section>
  );
}

/* ───────── calm notifications ───────── */

function Digest() {
  return (
    <section className="hm-sec" aria-labelledby="hm-dg-h">
      <div className="hm-wrap hm-two">
        <div>
          <Head id="hm-dg-h" label="Notifications" title="Fewer pings. Better ones.">
            You choose what notifies you. A daily digest at 8:00 in your time zone says what’s overdue, due today and unread. Every email shares one clean layout, with the task and the next step up top. If you’ve already read it in the app, we don’t email it.
          </Head>
          <a className="hm-link" href="/features/notifications">How notifications work<Icon name="arrow-right" size={14} /></a>
        </div>
        <Playing className="hm-mail" role="img" aria-label="A Taskeni daily digest email listing one overdue task, two due today and one unread mention">
          <div aria-hidden="true">
            <div className="hm-mail-head">{/* eslint-disable-next-line @next/next/no-img-element */}
            <span className="hm-mail-from"><img src="/brand/taskeni-mark.svg" alt="" width={22} height={22} />Taskeni</span><span>8:00 AM</span></div>
            <div className="hm-mail-subj">Your day: 1 overdue, 2 due today</div>
            {DIGEST.map((g, gi) => (
              <div key={g.group} className="hm-mail-g" style={{ animationDelay: `${gi * 160}ms` }}>
                <div className="hm-mail-gname" data-late={g.group === 'Overdue' ? '' : undefined}>{g.group}</div>
                {g.rows.map(([t, m]) => <div key={t} className="hm-mail-row"><b>{t}</b><span>{m}</span></div>)}
              </div>
            ))}
            <div className="hm-mail-btn">Open Taskeni</div>
          </div>
        </Playing>
      </div>
    </section>
  );
}

/* ───────── shipped in the open ───────── */

function Shipping({ releases }) {
  if (!releases?.length) return null;
  return (
    <section className="hm-sec" aria-labelledby="hm-ship-h">
      <div className="hm-wrap">
        <Head id="hm-ship-h" label="In the open" title="We ship in the open.">
          We don’t have customer logos to show you yet, and we won’t fake them. Here’s what we do have: a public changelog with a version on every release, pricing with the math shown, and comparisons with dates and sources.
        </Head>
        <ol className="hm-ship">
          {releases.map((r, i) => (
            <li key={r.version ?? r.title} className="hm-rel" data-first={i === 0 ? '' : undefined}>
              <div className="hm-rel-top"><span className="hm-rel-v">v{r.version}</span><span className="hm-rel-type">{r.releaseLabel}</span></div>
              <b>{r.title}</b>
              <span className="hm-rel-date">{r.date}</span>
            </li>
          ))}
        </ol>
        <a className="hm-link" href="/changelog">Read the changelog<Icon name="arrow-right" size={14} /></a>
      </div>
    </section>
  );
}

/* ───────── switch ───────── */

function Switch() {
  const ref = useRef(null);
  const { step } = useSteps(ref, IMPORT_STEPS.length + 3, 700, IMPORT_STEPS.length + 1);
  return (
    <section className="hm-sec" aria-labelledby="hm-sw-h" ref={ref}>
      <div className="hm-wrap hm-two">
        <div className="hm-window hm-import" role="img" aria-label="Importing a Trello board: lists, cards, checklists, labels, dates and assignees come across">
          <div aria-hidden="true">
            <div className="hm-import-head"><Icon name="upload" size={14} />Import from Trello<span>marketing-board.json</span></div>
            <ul>
              {IMPORT_STEPS.map(([n, v], i) => (
                <li key={n} data-on={step > i ? '' : undefined}><span className="hm-imp-ic">{step > i ? <Icon name="check" size={11} strokeWidth={2.4} /> : null}</span>{n}<b>{v}</b></li>
              ))}
            </ul>
            <div className="hm-import-done" data-on={step > IMPORT_STEPS.length ? '' : undefined}><Icon name="circle-check" size={14} />Board ready. Open it</div>
          </div>
        </div>
        <div>
          <Head id="hm-sw-h" label="Switch" title="Bring your Trello boards. Keep your habits.">
            Export a Trello board as JSON and import it in one go: lists, cards, checklists, labels, dates and matched assignees. Coming from Asana or anywhere else? Import a CSV into any board.
          </Head>
          <div className="hm-ctas">
            <a className="hm-btn hm-btn-line" href="/compare/trello">Taskeni vs Trello</a>
            <a className="hm-btn hm-btn-line" href="/compare/asana">Taskeni vs Asana</a>
            <a className="hm-link" href="/compare">All comparisons<Icon name="arrow-right" size={14} /></a>
          </div>
        </div>
      </div>
    </section>
  );
}

/* ───────── pricing teaser ───────── */

function Pricing({ prices }) {
  const plans = [
    { name: 'Free', price: '$0', sub: 'Up to 10 members', body: 'Every view, unlimited boards, integrations, MCP and the apps.' },
    { name: 'Pro', price: money(prices.plans.pro.priceYearly), sub: 'per member / month, billed yearly', body: 'Automations, reports, share links, formulas, timesheets. Try it free for 14 days.', on: true },
    { name: 'Business', price: money(prices.plans.business.priceYearly), sub: 'per member / month, billed yearly', body: 'Everything in Pro, audit log, nightly backups, priority support.' },
  ];
  return (
    <section className="hm-sec" aria-labelledby="hm-pr-h">
      <div className="hm-wrap">
        <Head id="hm-pr-h" label="Pricing" title="Free for 10. Fair after that." center>Guests are always free. Keni AI credits are included on every plan and metered in the open.</Head>
        <div className="hm-plans">
          {plans.map((p) => (
            <div key={p.name} className="hm-plan-card" data-on={p.on ? '' : undefined}>
              <b>{p.name}</b>
              <div className="hm-plan-price">{p.price}</div>
              <span className="hm-plan-sub">{p.sub}</span>
              <p>{p.body}</p>
            </div>
          ))}
        </div>
        <div className="hm-ctas hm-ctas-c"><a className="hm-link" href="/pricing">Compare plans<Icon name="arrow-right" size={14} /></a></div>
      </div>
    </section>
  );
}

/* ───────── FAQ and close ───────── */

function Questions({ faq }) {
  return (
    <section className="hm-sec" aria-labelledby="hm-faq-h">
      <div className="hm-wrap hm-faq">
        <h2 id="hm-faq-h" className="hm-h2" style={{ textAlign: 'center' }}>Common questions</h2>
        <div className="hm-faq-list">
          {faq.map(([q, a]) => (
            <details key={q}><summary>{q}</summary><p>{a}</p></details>
          ))}
        </div>
      </div>
    </section>
  );
}

function Close() {
  return (
    <section className="hm-close" aria-labelledby="hm-close-h" data-field="ink">
      <div className="hm-wrap">
        <KeniMark size={40} />
        <h2 id="hm-close-h" className="hm-h2">Your team’s next board starts here.</h2>
        <p>Free for up to 10 people. On the web, iPhone, iPad and Mac.</p>
        <div className="hm-ctas hm-ctas-c">
          <a className="hm-btn hm-btn-sun" href={SIGNUP}>Start free<Icon name="arrow-right" size={16} /></a>
          <a className="hm-btn hm-btn-ghost" href="/download">Get the apps</a>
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

export default function Home({ prices, faq, releases, appStoreUrl }) {
  return (
    <div className="hm">
      <Hero release={releases?.[0]} appStoreUrl={appStoreUrl} />
      <AppsStrip appStoreUrl={appStoreUrl} />
      <Views />
      <BuiltIn />
      <KeniStory />
      <Inflow />
      <Apps appStoreUrl={appStoreUrl} />
      <Digest />
      <Shipping releases={releases} />
      <Switch />
      <Pricing prices={prices} />
      <Questions faq={faq} />
      <Close />
    </div>
  );
}
