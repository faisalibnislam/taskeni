'use client';

/*
 * The app, coded in HTML for the home page: the desktop app at 1440 × 900 (sidebar card, top bar,
 * board header, views) and the iPhone app, drawn to the real app's measurements (src/styles/skin.css,
 * src/app-view) and scaled to fit. Sample data from the demo workspace; nothing here is live.
 *
 * Motion runs only while a screen is on screen and stops, in a finished state, with
 * prefers-reduced-motion: cards move along the board, the dashboard's gauge and week fill in,
 * checklists tick, the timeline grows, the phone completes a task.
 * Styles: ./screens.css (everything under .as).
 */
import { useEffect, useLayoutEffect, useRef, useState } from 'react';
import { Icon } from '@/site/ui';
import { Scaled, useReducedMotion } from '../bits';
import './screens.css';

/* ───────── motion helpers ───────── */

function useInView(ref) {
  const [on, setOn] = useState(false);
  useEffect(() => {
    const el = ref.current;
    if (!el || typeof IntersectionObserver === 'undefined') return undefined;
    const io = new IntersectionObserver(([e]) => setOn(e.isIntersecting), { rootMargin: '60px' });
    io.observe(el);
    return () => io.disconnect();
  }, [ref]);
  return on;
}

/** A step counter that advances every `ms` while on screen; with reduced motion it stays on `rest`. */
function useLoop(ref, count, ms, rest = count - 1) {
  const reduce = useReducedMotion();
  const on = useInView(ref);
  const [i, setI] = useState(0);
  useEffect(() => {
    if (reduce || !on) return undefined;
    const id = setInterval(() => setI((x) => (x + 1) % count), ms);
    return () => clearInterval(id);
  }, [reduce, on, count, ms]);
  return { step: reduce ? rest : i, on, reduce };
}

/* ───────── sample data ───────── */

/* Sample people: name, the tint behind the initials while the photo loads, and the photo
   (headshots from the in-house avatar set; the names are made up). */
const PEOPLE = {
  PN: ['Priya Nair', 'green', 'priya'], AO: ['Amara Okafor', 'peach', 'amara'], MR: ['Marco Ruiz', 'lavender', 'marco'],
  DF: ['Dana Fisk', 'green', 'dana'], JW: ['Jun Wei', 'yellow', 'jun'], OH: ['Omar Haddad', 'blue', 'omar'],
};
const LABEL = { Blog: 'blue', Docs: 'green', Social: 'lavender', Video: 'peach', Newsletter: 'yellow' };
const FLAG = { low: 'green', medium: 'blue', high: 'peach', urgent: 'red' };

const t = (id, title, label, prio, due, dueTone, who, extra = {}) => ({ id, title, label, prio, due, dueTone, who, ...extra });
const BOARD = [
  ['Ideas', [
    t('a1', 'How teams use board templates', 'Social', 'low', 'Nov 27', '', ['PN']),
    t('a2', 'Customer story: Northlight', 'Docs', '', '', '', ['AO']),
    t('a3', 'Year-in-review post', 'Blog', 'low', '', '', ['MR']),
    t('a4', 'Short video: three views in 60 seconds', 'Video', 'medium', 'Nov 30', '', ['JW']),
  ]],
  ['Drafting', [
    t('b1', 'September product notes', 'Docs', 'high', 'Tomorrow', 'soon', ['MR', 'DF']),
    t('b2', 'Onboarding checklist copy', 'Docs', 'medium', 'Nov 22', '', ['JW']),
    t('b3', 'November newsletter', 'Newsletter', 'high', 'Nov 21', 'amber', ['DF', 'AO'], { check: '2/4' }),
  ]],
  ['Editing', [
    t('c1', 'Pricing page FAQ', 'Video', 'urgent', 'Yesterday', 'late', ['DF', 'PN'], { comments: 2 }),
    t('c2', 'Permissions guide rewrite', 'Newsletter', 'medium', 'Nov 21', 'amber', ['JW']),
    t('c3', 'Help article: recurring tasks', 'Docs', 'medium', 'Nov 20', '', ['PN'], { check: '1/3' }),
  ]],
  ['Scheduled', [
    t('d1', 'Launch email for the calendar view', 'Blog', 'high', 'Nov 20', '', ['MR']),
    t('d2', 'Launch post: native iPhone and iPad apps', 'Blog', 'high', 'Tomorrow', 'soon', ['DF'], { check: '3/3' }),
    t('d3', 'Release notes video', 'Video', 'medium', 'Nov 22', '', ['AO']),
  ]],
  ['Published', [
    t('e1', 'October changelog', 'Blog', '', '', '', ['DF'], { done: true }),
    t('e2', 'Board templates guide', 'Docs', '', '', '', ['PN'], { done: true }),
  ]],
];
/** The moves the board makes, in order: [task id, to list]. */
const MOVES = [['b3', 'Editing'], ['c3', 'Scheduled'], ['d2', 'Published']];

/* ───────── small parts ───────── */

const Av = ({ w, size = 24 }) => (
  <span className="as-av" style={{ width: size, height: size, fontSize: size * 0.42, background: `var(--tint-${PEOPLE[w][1]}-solid)` }} title={PEOPLE[w][0]}>
    {w}
    {/* eslint-disable-next-line @next/next/no-img-element */}
    <img src={`/brand/people/${PEOPLE[w][2]}.jpg`} alt="" loading="lazy" />
  </span>
);
const Avs = ({ who, size }) => <span className="as-avs">{who.map((w) => <Av key={w} w={w} size={size} />)}</span>;
const Label = ({ name }) => <span className="as-label" style={{ background: `var(--tint-${LABEL[name]}-bg)`, color: `var(--tint-${LABEL[name]}-fg)` }}>{name}</span>;
const Flag = ({ p }) => (p ? <span className="as-flag" style={{ background: `var(--tint-${FLAG[p]}-bg)`, color: `var(--tint-${FLAG[p]}-fg)` }}><Icon name="flag" size={11} /></span> : null);
const Due = ({ d, tone }) => {
  if (!d) return null;
  const tint = { soon: 'peach', late: 'red', amber: 'yellow' }[tone];
  return <span className="as-due" style={tint ? { background: `var(--tint-${tint}-bg)`, color: `var(--tint-${tint}-fg)` } : undefined}><Icon name="calendar" size={11} />{d}</span>;
};
const Check = ({ on, size = 16 }) => <span className="as-check" data-on={on ? '' : undefined} style={{ width: size, height: size }}>{on ? <Icon name="check" size={size * 0.62} strokeWidth={2.4} /> : null}</span>;
const Mark = ({ size = 26 }) => (
  // eslint-disable-next-line @next/next/no-img-element
  <img src="/brand/taskeni-mark.svg" alt="" width={size} height={size} style={{ display: 'block' }} />
);
const Cursor = () => (
  <svg className="as-cursor" width="22" height="22" viewBox="0 0 24 24" aria-hidden="true">
    <path d="M5 3l14 7.5-6.2 1.6L10 18.5z" fill="#1E2120" stroke="#FFFFFF" strokeWidth="1.5" strokeLinejoin="round" />
  </svg>
);

function TaskCard({ c, lifted, style, cardRef }) {
  return (
    <article ref={cardRef} className="as-card" data-lift={lifted ? '' : undefined} data-done={c.done ? '' : undefined} style={style}>
      <div className="as-card-top"><Label name={c.label} /><span className="as-more"><Icon name="ellipsis" size={14} /></span></div>
      <div className="as-card-title">{c.title}</div>
      {(c.prio || c.due) ? <div className="as-card-meta"><Flag p={c.prio} /><Due d={c.due} tone={c.dueTone} /></div> : null}
      <div className="as-card-foot">
        {c.comments ? <span className="as-meta"><Icon name="message-square" size={12} />{c.comments}</span> : null}
        {c.check ? <span className="as-meta"><Icon name="circle-check" size={12} />{c.check}</span> : null}
        <Avs who={c.who} />
      </div>
      {lifted ? <Cursor /> : null}
    </article>
  );
}

/* ───────── the desktop app's frame: sidebar card and top bar ───────── */

const NAV = [['house', 'Home'], ['circle-check', 'My tasks', '10'], ['inbox', 'Inbox', '1', true], ['chart-column', 'Reports'], ['users', 'Team monitoring'], ['message-square', 'Activities']];
const BOARDS = [['calendar', 'Content calendar', '14', 'blue'], ['inbox', 'Customer support', '5', 'green'], ['layout-grid', 'Design studio', '4', 'green'], ['users', 'Hiring pipeline', '5', 'lavender'], ['star', 'Marketing campaigns', '4', 'blue'], ['flag', 'Product launch', '6', 'green']];

function Sidebar({ active }) {
  return (
    <aside className="as-side">
      <div className="as-brand"><Mark size={26} /><span>Taskeni</span><Icon name="chevron-left" size={14} /></div>
      <div className="as-ws"><span className="as-ws-mark">T</span>Taskeni Team<Icon name="chevron-down" size={14} /></div>
      <div className="as-side-head">Taskeni team</div>
      {NAV.map(([i, n, b, red]) => (
        <div key={n} className="as-nav" data-on={active === n ? '' : undefined}><Icon name={i} size={16} />{n}{b ? <span className="as-count" data-red={red ? '' : undefined}>{b}</span> : null}</div>
      ))}
      <div className="as-side-rule" />
      <div className="as-side-head">Starred <Icon name="chevron-down" size={11} /></div>
      <div className="as-side-note">Star boards to keep them here</div>
      <div className="as-side-rule" />
      <div className="as-side-head">Boards <Icon name="chevron-down" size={11} /></div>
      {BOARDS.map(([i, n, b, tint]) => (
        <div key={n} className="as-nav" data-on={active === n ? '' : undefined}>
          <span className="as-bicon" style={{ background: `var(--tint-${tint}-bg)`, color: `var(--tint-${tint}-fg)` }}><Icon name={i} size={12} /></span>{n}<span className="as-count">{b}</span>
        </div>
      ))}
      <div className="as-nav"><Icon name="layout-grid" size={16} />All boards</div>
      <div className="as-side-rule" />
      <div className="as-side-head">Workspace</div>
      <div className="as-nav"><Icon name="users" size={16} />Members<span className="as-count">8</span></div>
    </aside>
  );
}

function TopBar() {
  return (
    <div className="as-top">
      <div className="as-search"><Icon name="search" size={16} />Search<span className="as-kbd">⌘K</span></div>
      <span className="as-saved"><Icon name="check" size={13} />Saved</span>
      <span className="as-ask"><Icon name="keni-ai" size={18} />Ask Keni AI</span>
      <span className="as-add"><Icon name="plus" size={15} />Add a task</span>
      <Av w="DF" size={30} />
    </div>
  );
}

/** The whole desktop app, drawn at 1440 × 900. */
function Desktop({ active, children, height }) {
  return (
    <div className="as as-desk" style={height ? { height } : undefined}>
      <Sidebar active={active} />
      <main className="as-main"><TopBar />{children}</main>
    </div>
  );
}

const VIEWS = ['Board', 'List', 'Table', 'Calendar', 'Timeline'];

function BoardHead({ view, board = 'Content calendar', icon = 'calendar', tint = 'blue', desc = 'Everything published under the Taskeni name, from first idea to live.' }) {
  return (
    <div className="as-bhead">
      <div className="as-btitle">
        <span className="as-bigicon" style={{ background: `var(--tint-${tint}-solid)` }}><Icon name={icon} size={22} /></span>
        <h3>{board}</h3><Icon name="star" size={20} />
        <span className="as-vis"><Icon name="users" size={12} />Workspace visible</span>
        <span className="as-bhead-r"><span className="as-btn"><Icon name="user-plus" size={14} />Invite</span><span className="as-btn as-btn-sq"><Icon name="sliders-horizontal" size={14} /></span><span className="as-btn as-btn-ink"><Icon name="plus" size={14} />New task</span></span>
      </div>
      <p className="as-desc">{desc}</p>
      <div className="as-tabsrow">
        <div className="as-tabs">{[...VIEWS, 'Guide'].map((v) => <span key={v} data-on={v === view ? '' : undefined}>{v}</span>)}</div>
        <div className="as-bsearch"><Icon name="search" size={15} />Search this board</div>
        <span className="as-btn"><Icon name="filter" size={14} />Filter</span>
        {view === 'Board' ? <span className="as-btn"><Icon name="rows-3" size={14} />Rows</span> : null}
      </div>
      <div className="as-chips"><span>Mine</span><span>Due this week</span><span>Hide done</span></div>
    </div>
  );
}

/* ───────── board (Kanban) with cards moving between lists ───────── */

const offsetIn = (el, root) => {
  let x = 0; let y = 0;
  while (el && el !== root) { x += el.offsetLeft; y += el.offsetTop; el = el.offsetParent; }
  return [x, y];
};

function BoardBody({ live = true }) {
  const root = useRef(null);
  const reduce = useReducedMotion();
  const on = useInView(root);
  const [cols, setCols] = useState(BOARD);
  const [move, setMove] = useState(0); // which move in MOVES
  const [phase, setPhase] = useState('idle'); // idle → lift → fly → (land) idle
  const [fly, setFly] = useState(null);
  const cardRefs = useRef({});
  const slotRef = useRef(null);

  // Drive the loop: lift, fly to the slot, land; after the last move, start over.
  useEffect(() => {
    if (!live || reduce || !on) return undefined;
    const timers = [];
    const at = (ms, fn) => timers.push(setTimeout(fn, ms));
    if (phase === 'idle') at(1800, () => setPhase(move >= MOVES.length ? 'reset' : 'lift'));
    if (phase === 'lift') at(450, () => setPhase('fly'));
    if (phase === 'fly') at(900, () => {
      const [id, to] = MOVES[move];
      setCols((cs) => {
        const card = cs.flatMap(([, cards]) => cards).find((c) => c.id === id);
        return cs.map(([n, cards]) => [n, n === to ? [card, ...cards.filter((c) => c.id !== id)] : cards.filter((c) => c.id !== id)]);
      });
      setFly(null); setMove((m) => m + 1); setPhase('idle');
    });
    if (phase === 'reset') at(500, () => { setCols(BOARD); setMove(0); setPhase('idle'); });
    return () => timers.forEach(clearTimeout);
  }, [phase, move, on, reduce, live]);

  // Measure the flight once the slot has opened in the target list.
  useLayoutEffect(() => {
    if (phase !== 'fly' || !root.current) return;
    const [id] = MOVES[move];
    const card = cardRefs.current[id];
    if (!card || !slotRef.current) return;
    const [x0, y0] = offsetIn(card, root.current);
    const [x1, y1] = offsetIn(slotRef.current, root.current);
    setFly({ id, dx: x1 - x0, dy: y1 - y0 });
  }, [phase, move]);

  const moving = phase === 'lift' || phase === 'fly' ? MOVES[move] : null;
  return (
    <div className="as-board" ref={root} data-reset={phase === 'reset' ? '' : undefined}>
      {cols.map(([name, cards]) => {
        const incoming = moving && moving[1] === name;
        return (
          <section key={name} className="as-col">
            <div className="as-col-head"><Icon name="grip-vertical" size={13} /><span className="as-dot" />{name}<span className="as-col-n">{cards.length}</span><span className="as-col-r"><Icon name="plus" size={15} /><Icon name="ellipsis" size={15} /></span></div>
            <div className="as-col-cards">
              {incoming ? <div ref={slotRef} className="as-slot" data-open={phase === 'fly' ? '' : undefined} /> : null}
              {cards.map((c) => {
                const isMoving = moving && moving[0] === c.id;
                const style = isMoving && fly && fly.id === c.id ? { transform: `translate(${fly.dx}px, ${fly.dy}px) rotate(2deg) scale(1.03)` } : undefined;
                return <TaskCard key={c.id} c={c} lifted={isMoving} style={style} cardRef={(el) => { cardRefs.current[c.id] = el; }} />;
              })}
            </div>
            <div className="as-col-add"><Icon name="plus" size={14} />Add task</div>
          </section>
        );
      })}
    </div>
  );
}

export function BoardScreen({ live = true, height }) {
  return (
    <Desktop active="Content calendar" height={height}>
      <BoardHead view="Board" />
      <BoardBody live={live} />
    </Desktop>
  );
}

/* ───────── Home dashboard ───────── */

const NEXT_UP = [
  { tag: 'Overdue · 2 days', title: 'Fix the password-reset redirect', meta: 'Customer support · due Nov 16', tint: '#E9A58C' },
  { tag: 'Due today', title: 'Pricing page FAQ', meta: 'Content calendar · due today', tint: '#F2C6A6' },
  { tag: 'Due tomorrow', title: 'Release checklist for v2.4', meta: 'Product launch · due Nov 19', tint: '#AED8DC' },
];

function HomeScreen() {
  const ref = useRef(null);
  const { step, on, reduce } = useLoop(ref, 3, 3200, 0);
  const pct = 67;
  const filled = on || reduce;
  const card = NEXT_UP[step];
  return (
    <div ref={ref}>
      <Desktop active="Home">
        <div className="as-home">
          <div className="as-tile as-glance">
            <div className="as-tile-h">At a glance<span className="as-catch"><Icon name="keni-ai" size={16} />Catch me up</span></div>
            <span className="as-pill-sm">Assigned to you</span>
            <svg className="as-gauge" viewBox="0 0 200 130" aria-hidden="true">
              <path d="M30 115 A75 75 0 1 1 170 115" fill="none" stroke="rgba(30,33,32,.12)" strokeWidth="16" strokeLinecap="round" />
              <path d="M30 115 A75 75 0 1 1 170 115" fill="none" stroke="#1E2120" strokeWidth="16" strokeLinecap="round" pathLength="100" strokeDasharray="100" style={{ strokeDashoffset: filled ? 100 - pct : 100 }} />
            </svg>
            <div className="as-gauge-n"><b>{pct}%</b><span>16 of 24 done</span></div>
            <div className="as-gauge-legend"><span>▾ 16 done</span><span>▴ 8 open</span></div>
            <div className="as-stat"><Icon name="triangle-alert" size={14} />Overdue<b>2 tasks</b></div>
            <div className="as-stat"><Icon name="calendar" size={14} />Due in 7 days<b>5 tasks</b></div>
          </div>
          <div className="as-tile as-tasks">
            <div className="as-tile-h">Your tasks<span className="as-seg"><span data-on=""><Icon name="layout-grid" size={12} />Cards</span><span><Icon name="list" size={12} />List</span></span><span className="as-link">See all<Icon name="arrow-right" size={13} /></span></div>
            <div className="as-seg as-seg-wide"><span data-on="">All</span><span>Overdue</span><span>Due soon</span><span>No date</span></div>
            <div className="as-stack">
              <div className="as-stack-back" />
              <div className="as-next" key={step} style={{ background: card.tint }}>
                <div className="as-next-top"><span>{card.tag}</span><span className="as-next-n">{step + 1} of 7<i><Icon name="chevron-left" size={13} /></i><i><Icon name="chevron-right" size={13} /></i></span></div>
                <div className="as-next-t">{card.title}</div>
                <div className="as-next-m">{card.meta}</div>
                <div className="as-next-b"><span><Icon name="check" size={14} />Mark done</span><span>Open</span></div>
              </div>
            </div>
            <div className="as-mini"><i style={{ background: '#C68577' }} />Pricing page FAQ<span>Nov 17</span></div>
            <div className="as-mini"><i style={{ background: '#7A5A12' }} />Release checklist for v2.4<span>Nov 18</span></div>
          </div>
          <div className="as-tile as-inbox">
            <div className="as-tile-h">Inbox<span className="as-count" data-red="">1</span><span className="as-link">Open Inbox<Icon name="arrow-right" size={13} /></span></div>
            <div className="as-note"><b>Pricing page FAQ</b><div className="as-note-who"><Av w="PN" size={26} /><span>Priya Nair mentioned you</span><em>just now</em><i className="as-unread" /></div><p>Support gets the seat question every week. Can we lead with it?</p></div>
            <div className="as-note"><b>Release checklist for v2.4</b><div className="as-note-who"><Av w="AO" size={26} /><span>Amara Okafor assigned you</span><em>21 hours ago</em></div></div>
          </div>
          <div className="as-tile as-week">
            <div className="as-tile-h">My week ahead<span className="as-late"><Icon name="triangle-alert" size={13} />2 overdue</span></div>
            <div className="as-sub">Next 7 days</div>
            <div className="as-bars">
              {[['Today', 18, 1, true], ['Thu', 19, 3], ['Fri', 20, 1], ['Sat', 21, 0], ['Sun', 22, 0], ['Mon', 23, 0], ['Tue', 24, 0]].map(([d, n, v, today], i) => (
                <div key={d} className="as-bar">
                  <span className="as-bar-v">{v || ''}</span>
                  <span className="as-bar-f" data-today={today ? '' : undefined} style={{ height: filled ? Math.max(3, v * 52) : 3, transitionDelay: `${i * 70}ms` }} />
                  <b>{d}</b><span>{n}</span>
                </div>
              ))}
            </div>
          </div>
          <div className="as-tile as-wait">
            <div className="as-tile-h">Waiting on me<Icon name="info" size={14} /></div>
            <div className="as-seg as-seg-wide"><span data-on="">Holding up 0</span><span>To sign off 0</span></div>
            <p className="as-empty">None of your tasks is holding anyone up.</p>
          </div>
        </div>
      </Desktop>
    </div>
  );
}

/* ───────── the other views ───────── */

const ROWS = [
  ['How teams use board templates', 'Ideas', 'PN', 'Nov 27', 'low', 'Social'],
  ['September product notes', 'Drafting', 'MR', 'Tomorrow', 'high', 'Docs'],
  ['November newsletter', 'Drafting', 'DF', 'Nov 21', 'high', 'Newsletter'],
  ['Pricing page FAQ', 'Editing', 'PN', 'Yesterday', 'urgent', 'Video'],
  ['Permissions guide rewrite', 'Editing', 'JW', 'Nov 21', 'medium', 'Newsletter'],
  ['Help article: recurring tasks', 'Editing', 'PN', 'Nov 20', 'medium', 'Docs'],
  ['Launch email for the calendar view', 'Scheduled', 'MR', 'Nov 20', 'high', 'Blog'],
  ['Launch post: native iPhone and iPad apps', 'Scheduled', 'DF', 'Tomorrow', 'high', 'Blog'],
  ['Release notes video', 'Scheduled', 'AO', 'Nov 22', 'medium', 'Video'],
];
const PRIO = { low: 'Low', medium: 'Medium', high: 'High', urgent: 'Urgent' };

function ListBody() {
  return (
    <div className="as-list">
      {['Drafting', 'Editing', 'Scheduled'].map((g) => (
        <div key={g} className="as-list-g">
          <div className="as-list-h"><Icon name="chevron-down" size={14} /><span className="as-dot" />{g}<span className="as-col-n">{ROWS.filter((r) => r[1] === g).length}</span></div>
          {ROWS.filter((r) => r[1] === g).map(([title, , who, due, prio, label], i) => (
            <div key={title} className="as-row" style={{ animationDelay: `${i * 60}ms` }}>
              <Check /><span className="as-row-t">{title}</span><Label name={label} /><Flag p={prio} /><Due d={due} tone={due === 'Yesterday' ? 'late' : due === 'Tomorrow' ? 'soon' : ''} /><Av w={who} />
            </div>
          ))}
        </div>
      ))}
    </div>
  );
}

function TableBody() {
  return (
    <div className="as-table">
      <div className="as-tr as-th"><span>Task</span><span>List</span><span>Label</span><span>Priority</span><span>Assignee</span><span>Due</span><span>Estimate</span></div>
      {ROWS.map(([title, list, who, due, prio, label], i) => (
        <div key={title} className="as-tr" style={{ animationDelay: `${i * 45}ms` }}>
          <span className="as-row-t">{title}</span><span>{list}</span><span><Label name={label} /></span><span><Flag p={prio} />{PRIO[prio]}</span><span><Av w={who} size={22} />{PEOPLE[who][0].split(' ')[0]}</span><span>{due}</span><span>{[3, 2, 4, 5, 2, 3, 2, 1, 4][i]}h</span>
        </div>
      ))}
      <div className="as-tr as-tf"><span>9 tasks</span><span /><span /><span /><span /><span /><span><Icon name="sigma" size={12} />26h</span></div>
    </div>
  );
}

function CalendarBody() {
  const ev = { 12: [['Pricing page FAQ', 'red']], 13: [['Webinar recap', 'gray', true], ['Pricing page FAQ', 'red']], 17: [['Pricing page FAQ', 'red'], ['Launch email', 'lavender']], 18: [['Launch email', 'lavender'], ['September notes', 'lavender'], ['Onboarding copy', 'lavender']], 19: [['Launch email', 'lavender'], ['September notes', 'lavender']], 20: [['Launch email', 'lavender'], ['Help article', 'lavender']], 21: [['Onboarding copy', 'lavender'], ['November newsletter', 'lavender']], 22: [['Release notes video', 'lavender']], 24: [['LinkedIn carousel', 'lavender']], 27: [['How teams use…', 'lavender']] };
  const days = Array.from({ length: 35 }, (_, i) => i + 1);
  return (
    <div className="as-cal">
      <div className="as-cal-bar"><div className="as-tabs as-tabs-sm"><span data-on="">Month</span><span>Week</span><span>Agenda</span></div><span className="as-btn as-btn-sq"><Icon name="chevron-left" size={14} /></span><span className="as-btn as-btn-sq"><Icon name="chevron-right" size={14} /></span><span className="as-cal-today">Today</span><b>November 2026</b></div>
      <div className="as-cal-grid">
        {['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'].map((d) => <span key={d} className="as-cal-d">{d}</span>)}
        {days.map((d) => (
          <div key={d} className="as-cal-cell" data-out={d > 30 ? '' : undefined} data-today={d === 18 ? '' : undefined}>
            <span className="as-cal-n">{d > 30 ? d - 30 : d}</span>
            {(ev[d] || []).slice(0, 3).map(([n, tint, done], i) => (
              <span key={n + i} className="as-ev" data-done={done ? '' : undefined} style={{ background: `var(--tint-${tint}-bg)`, color: `var(--tint-${tint}-fg)`, animationDelay: `${(d % 7) * 40 + i * 30}ms` }}>{n}</span>
            ))}
          </div>
        ))}
      </div>
    </div>
  );
}

function TimelineBody() {
  const rows = [['Release checklist for v2.4', 'Build', 1, 7, 'Dana, Amara'], ['Pricing page update', 'Build', 2, 8, 'Priya, Marco'], ['Feature flags for rollout', 'Shipped', 4, 1, 'Leo'], ['Beta feedback round-up', 'Ready', 4, 5, 'Amara'], ['Launch-day support rota', 'Shipped', 6, 1, 'Dana'], ['Migration guide', 'Build', 7, 6, 'Leo'], ['Press kit and screenshots', 'Plan', 12, 3, 'Marco'], ['Partner announcement', 'Plan', 12, 6, 'Priya']];
  const days = Array.from({ length: 22 }, (_, i) => i + 11);
  return (
    <div className="as-tl">
      <div className="as-tl-head"><span>Task</span>{days.map((d) => <span key={d} data-today={d === 18 ? '' : undefined}><i>{['W', 'T', 'F', 'S', 'S', 'M', 'T'][(d - 11) % 7]}</i>{d > 30 ? d - 30 : d}</span>)}</div>
      {rows.map(([n, list, s, l, who], i) => (
        <div key={n} className="as-tl-row">
          <span className="as-tl-name"><b>{n}</b>{list}</span>
          <span className="as-tl-bar" data-done={list === 'Shipped' ? '' : undefined} style={{ gridColumn: `${s + 1} / span ${l}`, animationDelay: `${i * 90}ms` }}>{l > 2 ? who : ''}</span>
        </div>
      ))}
      <span className="as-tl-now" aria-hidden="true" />
    </div>
  );
}

const VIEW_BODY = { Board: () => <BoardBody live={false} />, List: ListBody, Table: TableBody, Calendar: CalendarBody, Timeline: TimelineBody };

/** One board in the chosen view. */
export function ViewScreen({ view }) {
  const Body = VIEW_BODY[view];
  const launch = view === 'Table' || view === 'Timeline';
  return (
    <Desktop active={launch ? 'Product launch' : 'Content calendar'}>
      {launch
        ? <BoardHead view={view} board="Product launch" icon="flag" tint="green" desc="Everything that has to be ready before v2.4 goes out." />
        : <BoardHead view={view} />}
      <div className="as-view" key={view}><Body /></div>
    </Desktop>
  );
}

/* ───────── a task, open over its board ───────── */

const STEPS = ['Outline', 'First draft', 'Links and images', 'Send test'];

function TaskScreen() {
  const ref = useRef(null);
  const { step } = useLoop(ref, 6, 1100, 4);
  const done = Math.min(step, STEPS.length);
  return (
    <div ref={ref}>
      <Desktop active="Content calendar">
        <BoardHead view="Board" />
        <BoardBody live={false} />
        <div className="as-scrim" />
        <div className="as-modal">
          <div className="as-modal-top"><span className="as-bicon" style={{ background: 'var(--tint-blue-bg)', color: 'var(--tint-blue-fg)' }}><Icon name="calendar" size={12} /></span>Content calendar · Drafting · TSK-292<span className="as-modal-r"><Icon name="link" size={16} /><Icon name="ellipsis" size={16} /><Icon name="x" size={16} /></span></div>
          <div className="as-modal-body">
            <h4>November newsletter</h4>
            <div className="as-by"><Av w="OH" size={22} />Omar Haddad created this on Nov 15 · updated 19 hours ago</div>
            <div className="as-props">
              <span><Icon name="users" size={15} />Assignees</span><span><Avs who={['DF', 'AO']} /></span>
              <span><Icon name="flag" size={15} />Priority</span><span><span className="as-due" style={{ background: 'var(--tint-peach-bg)', color: 'var(--tint-peach-fg)' }}><Icon name="flag" size={12} />High</span></span>
              <span><Icon name="tag" size={15} />Labels</span><span><Label name="Newsletter" /></span>
              <span><Icon name="calendar" size={15} />Due date</span><span><Due d="Nov 21, 2026" tone="amber" /></span>
              <span><Icon name="repeat" size={15} />Repeats</span><span className="as-muted">Does not repeat</span>
              <span><Icon name="columns-3" size={15} />List</span><span>Drafting<Icon name="chevron-down" size={13} /></span>
            </div>
            <div className="as-cl-h">Checklist<span>{done}/{STEPS.length}</span></div>
            <div className="as-progress"><span style={{ width: `${(done / STEPS.length) * 100}%` }} /></div>
            {STEPS.map((s, i) => <div key={s} className="as-cl" data-on={i < done ? '' : undefined}><Check on={i < done} />{s}</div>)}
            <div className="as-modal-acts"><span className="as-btn as-btn-ink as-btn-lg" data-ready={done === STEPS.length ? '' : undefined}><Icon name="circle-check" size={16} />Mark complete and move to Published</span><span className="as-btn as-btn-lg"><Icon name="link" size={15} />Copy link</span></div>
          </div>
        </div>
      </Desktop>
    </div>
  );
}

/* ───────── iPhone ───────── */

const PHONE = [
  ['Overdue', [['Send Q4 invoice', 'Yesterday · Finance', true]]],
  ['Today', [['Review hero animation', 'Website relaunch', false, true], ['Standup notes', '10:00 · Team'], ['Reply to Acme brief', 'Clients']]],
  ['Next 7 days', [['App Store screenshots', 'Mon · Launch'], ['Pricing page table', 'Fri · Website relaunch']]],
];

export function PhoneScreen() {
  const ref = useRef(null);
  const { step } = useLoop(ref, 4, 1700, 0);
  const ticked = step === 1 || step === 2;
  return (
    <div ref={ref} className="as as-phone" role="img" aria-label="Taskeni on iPhone: Home with what's overdue, due today and coming up">
      <div className="as-phone-screen" aria-hidden="true">
        <div className="as-ph-status"><span>9:41</span><span className="as-island" /><span className="as-ph-icons"><i /><i /><i /></span></div>
        <div className="as-ph-head"><span className="as-ws-mark">T</span>Taskeni Team<span className="as-ph-keni"><Icon name="keni-ai" size={22} /></span></div>
        <div className="as-ph-greet">Good morning, Dana</div>
        <div className="as-ph-sub">3 due today · 1 overdue</div>
        {PHONE.map(([g, items]) => (
          <div key={g} className="as-ph-group">
            <div className="as-ph-g" data-late={g === 'Overdue' ? '' : undefined}>{g}</div>
            {items.map(([title, meta, late, tickable]) => {
              const on = tickable && ticked;
              return (
                <div key={title} className="as-ph-row" data-on={on ? '' : undefined}>
                  <Check on={on} size={20} />
                  <div><div className="as-ph-t">{title}</div><div className="as-ph-m" data-late={late ? '' : undefined}>{meta}</div></div>
                </div>
              );
            })}
          </div>
        ))}
        <div className="as-ph-toast" data-on={ticked ? '' : undefined}><Icon name="circle-check" size={14} />Completed<span>Undo</span></div>
        <div className="as-ph-bar">
          {[['house', true], ['inbox'], ['search'], ['layout-grid']].map(([i, on]) => <span key={i} data-on={on ? '' : undefined}><Icon name={i} size={20} /></span>)}
          <span className="as-ph-plus"><Icon name="plus" size={20} /></span>
        </div>
      </div>
    </div>
  );
}

/* ───────── Keni AI docked beside a board ───────── */

/** The desktop app with Keni AI open as the docked panel on the right (420px, like the real dock). */
export function KeniDesk({ children, height = 900 }) {
  return (
    <div className="as as-desk" style={{ height }}>
      <Sidebar active="Content calendar" />
      <main className="as-main as-main-docked"><TopBar /><BoardHead view="Board" /><BoardBody live={false} /></main>
      <aside className="as-dock">{children}</aside>
    </div>
  );
}

/** Shows one region of a fixed canvas, scaled to the container's width. */
export function Cropped({ x = 0, y = 0, width, height, canvas = [1440, 900], children }) {
  const ref = useRef(null);
  const [scale, setScale] = useState(null);
  useEffect(() => {
    const el = ref.current;
    if (!el) return undefined;
    const fit = () => { if (el.clientWidth) setScale(el.clientWidth / width); };
    fit();
    const ro = typeof ResizeObserver !== 'undefined' ? new ResizeObserver(fit) : null;
    if (ro) ro.observe(el);
    return () => { if (ro) ro.disconnect(); };
  }, [width]);
  const s = scale || 0.8;
  return (
    <div ref={ref} style={{ position: 'relative', width: '100%', aspectRatio: `${width} / ${height}`, overflow: 'hidden', opacity: scale ? 1 : 0, transition: 'opacity 200ms' }}>
      <div style={{ position: 'absolute', left: 0, top: 0, width: canvas[0], height: canvas[1], transformOrigin: 'top left', transform: `scale(${s}) translate(${-x}px, ${-y}px)` }}>{children}</div>
    </div>
  );
}

/* ───────── iPad ───────── */

/**
 * The iPad app in landscape on an 11-inch iPad Air (2360 × 1640 pixels, 1180 × 820 points), drawn
 * at 1440 × 1000. The status bar (time, date, Wi-Fi, battery) sits over the app's own background,
 * the app starts below it, and the home indicator sits at the bottom, as on the device.
 */
export function IPadScreen() {
  return (
    <div className="as as-ipad">
      <div className="as-ipad-status">
        <span>9:41 AM</span><span>Thu Nov 19</span>
        <span className="as-ipad-status-r"><Icon name="wifi" size={17} strokeWidth={2.4} /><b>100%</b><Icon name="battery-full" size={24} strokeWidth={1.7} /></span>
      </div>
      <div className="as-ipad-app"><BoardScreen height={966} /></div>
      <span className="as-ipad-home" />
    </div>
  );
}

/* ───────── Settings › Security, and the cards that sit beside it on the home page ─────────
   Drawn from the app's Settings page (src/app-view/features/settings/SettingsPage.jsx): the same
   tabs in the same groups, and the Security tab's Password, Two-step verification and Signed-in
   devices sections. */

const SET_TABS = [
  ['You', [['user', 'Profile', 'blue'], ['sliders-horizontal', 'Preferences', 'green'], ['bell', 'Notifications', 'peach'], ['lock', 'Security', 'green'], ['folder', 'Your account', 'lavender']]],
  ['Workspace', [['settings', 'General', 'gray'], ['users', 'Members', 'blue'], ['star', 'Plan & billing', 'yellow'], ['keni-ai', 'Keni AI', 'yellow'], ['table-2', 'Data & Trash', 'green'], ['eye', 'Audit log', 'gray']]],
  ['Connections', [['link', 'Integrations', 'peach'], ['zap', 'API & agents', 'lavender']]],
];

function SetSection({ title, help, action, children }) {
  return (
    <section className="as-set-sec">
      <div className="as-set-sec-h"><div><h4>{title}</h4>{help ? <p>{help}</p> : null}</div>{action}</div>
      {children}
    </section>
  );
}

export function SecurityScreen() {
  return (
    <Desktop>
      <div className="as-set">
        <nav className="as-set-nav">
          <h3>Settings</h3>
          {SET_TABS.map(([g, tabs]) => (
            <div key={g}>
              <div className="as-set-g">{g}</div>
              {tabs.map(([i, n, tone]) => (
                <div key={n} className="as-set-tab" data-on={n === 'Security' ? '' : undefined}>
                  <span className="as-set-ic" style={{ background: `var(--tint-${tone}-bg)`, color: `var(--tint-${tone}-fg)` }}><Icon name={i} size={13} /></span>{n}
                </div>
              ))}
            </div>
          ))}
        </nav>
        <div className="as-set-body">
          <h3 className="as-set-title">Security</h3>
          <SetSection title="Password" help="Changed 3 weeks ago." action={<span className="as-btn">Change password</span>} />
          <SetSection title="Two-step verification" help="Sign-in asks for a 6-digit code from your authenticator app. 10 backup codes left." action={<span className="as-set-on"><Icon name="check" size={12} strokeWidth={2.4} />On</span>}>
            <div className="as-set-btns"><span className="as-btn"><Icon name="lock" size={13} />Turn off</span><span className="as-btn">New backup codes</span></div>
          </SetSection>
          <SetSection title="Signed-in devices" help="Sessions end after 30 days. Changing your password signs out your other devices." action={<span className="as-btn"><Icon name="arrow-right" size={13} />Sign out everywhere</span>}>
            <ul className="as-set-devs">
              <li><Icon name="monitor" size={16} /><b>Mac app</b><span>This device</span></li>
              <li><Icon name="smartphone" size={16} /><b>iPhone</b><span>2 hours ago</span></li>
              <li><Icon name="globe" size={16} /><b>Safari on iPad</b><span>Yesterday</span></li>
            </ul>
          </SetSection>
        </div>
      </div>
    </Desktop>
  );
}

const ROLES = [['DF', 'Owner', 'Every board'], ['PN', 'Admin', 'Every board'], ['MR', 'Member', '4 boards'], ['JW', 'Guest', 'Product launch only']];

/** Members and their roles: who can see and change what. */
export function RolesCard() {
  return (
    <div className="as as-set-card">
      <div className="as-set-card-h"><Icon name="users" size={15} />Members</div>
      {ROLES.map(([w, role, access]) => (
        <div key={w} className="as-set-role"><Av w={w} size={28} /><span><b>{PEOPLE[w][0]}</b><small>{access}</small></span><em data-role={role}>{role}</em></div>
      ))}
    </div>
  );
}

/** Settings › Your account: download your data, or delete the account. */
export function AccountCard() {
  return (
    <div className="as as-set-card">
      <div className="as-set-card-h"><Icon name="folder" size={15} />Your account</div>
      <div className="as-set-row"><span><b>Download my data</b><small>Profile, tasks and comments, as JSON</small></span><span className="as-btn"><Icon name="download" size={13} />Download</span></div>
      <div className="as-set-row"><span><b>Delete your account</b><small>This can’t be undone</small></span><span className="as-btn as-btn-danger"><Icon name="trash" size={13} />Delete</span></div>
    </div>
  );
}

/** Settings › Keni AI with the switch off, as every workspace starts. */
export function KeniOffCard() {
  return (
    <div className="as as-set-card">
      <div className="as-set-card-h"><Icon name="keni-ai" size={15} />Keni AI</div>
      <div className="as-set-switch"><span className="as-set-toggle" aria-hidden="true" />Turn on Keni AI for this workspace</div>
      <p className="as-set-note">While it’s off, nothing from this workspace is sent anywhere.</p>
    </div>
  );
}

/* ───────── framed and scaled for the page ───────── */

/** A screen in a plain desktop window, scaled to the width it's given. */
export function DesktopWindow({ children, label }) {
  return (
    <figure className="as-window" role="img" aria-label={label}>
      <div className="as-window-bar" aria-hidden="true"><i /><i /><i /><span>app.taskeni.app</span></div>
      <div aria-hidden="true"><Scaled width={1440} height={900}>{children}</Scaled></div>
    </figure>
  );
}

export { HomeScreen, TaskScreen, VIEWS };
