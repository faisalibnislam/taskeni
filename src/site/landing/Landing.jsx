'use client';

/*
 * The landing page (taskeni.app/). A product-first layout (the app shown big and early, then
 * one idea per section); look and feel from the app itself: the sage page, white panels with
 * 8px corners, light Geist titles, ink buttons, soft tinted chips, and the app drawn in code
 * with sample data (src/site/AppMock.jsx and sections.jsx). No customer claims anywhere.
 *
 * Order: a centred hero with work flowing in from both sides, the app view by view (tabs), what
 * every plan includes, how work gets lost between tools, a clickable map of everything built in,
 * the feature showcase (quick add parsed live by the app's own parser), a dark Keni AI band with
 * a working review-then-Apply demo, solutions by team, team analytics, plain-number facts, board
 * templates, security, a pricing teaser, questions, and a dark closing band with the app.
 * Each section says which field it is (data-field) for the site nav.
 */
import { useEffect, useMemo, useRef, useState, useSyncExternalStore } from 'react';
import { AppMock } from '@/site/AppMock';
import { parseQuickAdd } from '@/shared/quickAdd';
import { Icon, SIGNUP } from '@/site/ui';
import { AV, Tile, Chip, Avatars } from './bits';
import { HeroShot, Problem, BuiltIn, KeniBand, Solutions, Numbers, PricingTeaser, CloseShot, AnalyticsPicture } from './sections';
import './landing.css';

/* ───────── hero ───────── */

// Anchors in a 1000 × 600 box; each line runs from a card to the edge of the headline.
const LINES = [
  'M 170 92 C 240 92, 250 170, 300 200',
  'M 150 300 C 210 300, 240 300, 290 300',
  'M 200 505 C 255 505, 270 430, 300 400',
  'M 830 92 C 760 92, 750 170, 700 200',
  'M 850 300 C 790 300, 760 300, 710 300',
  'M 800 505 C 745 505, 730 430, 700 400',
];
const DOTS = [[300, 200], [290, 300], [300, 400], [700, 200], [710, 300], [700, 400]];

// The six pieces of work around the headline. Visitors can tick them off ("planned and done").
const NODES = [
  { pos: { left: '1%', top: '9%' }, depth: 1.2, before: <Tile icon="rocket" tint="melon" />, title: 'Q4 launch plan', sub: 'Due in 4 weeks · 18 tasks' },
  { pos: { left: '3%', top: '45%' }, depth: 0.7, before: <Chip tint="blue">Onboarding</Chip>, title: 'New client kickoff' },
  { pos: { left: '5%', top: '79%' }, depth: 1, before: <Tile icon="repeat" tint="sage" />, title: 'Weekly report', sub: 'Repeats every Friday' },
  { pos: { right: '1%', top: '9%' }, depth: 1.1, title: 'Design review', sub: 'Homepage hero · due Fri', after: <Avatars who={['PR', 'MR', 'DF']} /> },
  { pos: { right: '3%', top: '45%' }, depth: 0.8, title: 'Ship the launch', before: <Tile icon="rocket" tint="leaf" /> },
  { pos: { right: '5%', top: '79%' }, depth: 1.3, before: <Avatars who={['AC']} />, title: 'Approve launch copy', after: <Chip tint="amber">Today</Chip> },
];
// Phones and tablets don't show the floating cards; they get three of them as a short checklist.
const MINI = [0, 3, 5];

function Check({ on }) {
  return (
    <span className="lp-check" data-on={on ? '' : undefined} aria-hidden="true">
      {on ? <Icon name="check" size={12} color="#FFFFFF" strokeWidth={2.4} /> : null}
    </span>
  );
}

function HeroFlow({ done, toggle, layer }) {
  return (
    <div className="lp-flow" ref={layer}>
      <svg viewBox="0 0 1000 600" preserveAspectRatio="none" aria-hidden="true">
        {LINES.map((d, i) => <path key={d} d={d} pathLength="1" className="lp-flow-line" data-done={done[i] ? '' : undefined} />)}
      </svg>
      {DOTS.map(([x, y], i) => <span key={`${x}-${y}`} className="lp-dot" data-done={done[i] ? '' : undefined} style={{ left: `${x / 10}%`, top: `${y / 6}%` }} aria-hidden="true" />)}
      {NODES.map((n, i) => (
        <div key={n.title} className="lp-node-wrap" style={{ ...n.pos, '--depth': n.depth }}>
          <button type="button" className="lp-node" style={{ '--i': i }} aria-pressed={done[i]} data-done={done[i] ? '' : undefined}
            aria-label={(done[i] ? 'Mark not done: ' : 'Mark done: ') + n.title} onClick={() => toggle(i)}>
            <Check on={done[i]} />
            {n.before || null}
            <span className="lp-node-text">{n.title}{n.sub ? <small>{n.sub}</small> : null}</span>
            {n.after || null}
          </button>
        </div>
      ))}
    </div>
  );
}

function HeroTry({ done, toggle, reset }) {
  const n = done.filter(Boolean).length;
  const all = n === done.length;
  const miniDone = MINI.filter((i) => done[i]).length;
  return (
    <div className="lp-try" data-rise="" style={{ '--i': 5 }}>
      <p className="lp-try-wide" aria-live="polite">
        {all
          ? <><Icon name="circle-check" size={16} color="#4F6A2E" /><b>All six done.</b> That’s the idea. <button type="button" className="lp-try-reset" onClick={reset}>Start again</button></>
          : <><Icon name="sparkles" size={15} color="#B35A3E" />{n ? <><b>{n} of 6 done.</b> Keep going.</> : <>Try it: tick off the work around this page.</>}<span className="lp-try-bar" aria-hidden="true"><i style={{ width: (n / 6) * 100 + '%' }} /></span></>}
      </p>
      <div className="lp-try-mini" role="group" aria-label="Try it: tick these off">
        {MINI.map((i) => (
          <button key={i} type="button" className="lp-try-item" aria-pressed={done[i]} data-done={done[i] ? '' : undefined} onClick={() => toggle(i)}>
            <Check on={done[i]} /><span>{NODES[i].title}</span>
          </button>
        ))}
        <span className="lp-try-count" aria-live="polite">{miniDone === MINI.length ? 'All done. That’s the idea.' : miniDone + ' of ' + MINI.length + ' done'}</span>
      </div>
    </div>
  );
}

function Hero({ pro }) {
  const [email, setEmail] = useState('');
  const [done, setDone] = useState(() => NODES.map(() => false));
  const layer = useRef(null);
  const toggle = (i) => setDone((d) => d.map((x, k) => (k === i ? !x : x)));
  const reset = () => setDone(NODES.map(() => false));
  const all = done.every(Boolean);
  const start = (e) => {
    e.preventDefault();
    const v = email.trim();
    window.location.assign(SIGNUP + (v ? '?email=' + encodeURIComponent(v) : ''));
  };
  // A little depth: the floating work drifts with the pointer (never for reduced motion).
  useEffect(() => {
    const el = layer.current;
    if (!el || window.matchMedia('(prefers-reduced-motion: reduce)').matches) return undefined;
    let raf = 0;
    const move = (e) => {
      cancelAnimationFrame(raf);
      raf = requestAnimationFrame(() => {
        el.style.setProperty('--mx', ((e.clientX / window.innerWidth) - 0.5).toFixed(3));
        el.style.setProperty('--my', ((e.clientY / window.innerHeight) - 0.5).toFixed(3));
      });
    };
    window.addEventListener('pointermove', move, { passive: true });
    return () => { cancelAnimationFrame(raf); window.removeEventListener('pointermove', move); };
  }, []);
  return (
    <header className="lp-hero" data-field="page" data-all={all ? '' : undefined} aria-labelledby="lp-hero-h">
      <HeroFlow done={done} toggle={toggle} layer={layer} />
      <div className="lp-hero-inner">
        <a className="lp-badge" href="/pricing" data-rise="">
          <Icon name="sparkles" size={14} color="#4F6A2E" />
          {pro.trialDays ? `Pro and Business, with a ${pro.trialDays}-day trial` : 'Pro and Business plans'}
          <Icon name="arrow-right" size={14} color="#4F6A2E" />
        </a>
        <h1 id="lp-hero-h" className="lp-h1" data-rise="" style={{ '--i': 1 }}>
          Your team’s work,<br /><span className="lp-hi">planned and done.</span><span className="lp-hi-check" aria-hidden="true"><Icon name="check" size={36} color="#FFFFFF" strokeWidth={2.4} /></span>
        </h1>
        <p className="lp-lead" data-rise="" style={{ '--i': 2 }}>Boards, lists, tables, calendars and timelines in one workspace, with time tracking, team analytics and Keni AI, which never acts without your OK.</p>
        <form className="lp-signup" onSubmit={start} data-rise="" style={{ '--i': 3 }}>
          <label htmlFor="lp-email" className="lp-sr">Work email</label>
          <input id="lp-email" className="lp-input" type="email" autoComplete="email" placeholder="name@company.com" value={email} onChange={(e) => setEmail(e.target.value)} />
          <button type="submit" className="lp-btn lp-btn-ink">Get started free</button>
        </form>
        <p className="lp-fine" data-rise="" style={{ '--i': 4 }}>Free for up to 10 members · No card needed · <a href="/contact">Talk to us</a></p>
        <HeroTry done={done} toggle={toggle} reset={reset} />
      </div>
    </header>
  );
}

/* ───────── what every plan includes ───────── */

const FACTS = [
  ['columns-3', '5 views on every board'],
  ['users', 'Free for up to 10 members'],
  ['lock', 'Two-step sign-in'],
  ['plug', 'Slack, GitHub and MCP'],
  ['download', 'Export any time'],
];

function Facts() {
  return (
    <section className="lp-facts" data-field="page" aria-label="Included on every plan">
      <div className="lp-wrap lp-facts-row">
        <p className="lp-facts-label">On every plan,<br />Free included</p>
        {FACTS.map(([icon, label], i) => (
          <span key={label} className="lp-fact" data-rise="" style={{ '--i': i }}><Icon name={icon} size={18} color="#4A514D" />{label}</span>
        ))}
      </div>
    </section>
  );
}

/* ───────── showcase: quick add first, then the rest ───────── */

const PEOPLE = [
  { id: 'u_priya', name: 'Priya Raman' },
  { id: 'u_marco', name: 'Marco Ruiz' },
  { id: 'u_dana', name: 'Dana Fisk' },
  { id: 'u_amara', name: 'Amara Cole' },
];
const LABELS = [{ id: 'l_design', name: 'design' }, { id: 'l_launch', name: 'launch' }, { id: 'l_finance', name: 'finance' }, { id: 'l_bug', name: 'bug' }];
const EXAMPLES = ['Call the venue tomorrow 10am @marco', 'Pay invoices every month on the 1st #finance', 'Fix the sign-up redirect !urgent #bug @dana'];
const FIRST_LINE = 'Write brief fri 3pm !high @priya';
const KIND = { date: 'Due', time: 'At', priority: 'Priority', label: 'Label', assignee: 'For', repeat: 'Repeats' };
const KIND_TINT = { date: 'melon', time: 'melon', priority: 'amber', label: 'blue', assignee: 'leaf', repeat: 'sage' };

const noSubscribe = () => () => {};
const localToday = () => {
  const d = new Date();
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
};

function QuickAdd() {
  const [line, setLine] = useState(FIRST_LINE);
  // Today comes from the visitor's clock after hydration; the server renders without dates.
  const today = useSyncExternalStore(noSubscribe, localToday, () => null);
  const parsed = useMemo(() => (today ? parseQuickAdd(line, { today, members: PEOPLE, labels: LABELS }) : null), [line, today]);
  const who = parsed && parsed.assigneeIds.length ? PEOPLE.find((p) => p.id === parsed.assigneeIds[0]) : null;
  const title = parsed ? parsed.title || 'Untitled task' : line;
  return (
    <div className="lp-qa-demo" data-ui="">
      <div className="lp-qa-bar">
        <Icon name="plus" size={16} color="#4F5652" />
        <label htmlFor="lp-line" className="lp-sr">Write a task the way you’d say it</label>
        <input id="lp-line" className="lp-qa-input" value={line} onChange={(e) => setLine(e.target.value.slice(0, 140))} autoComplete="off" spellCheck="false" />
        <kbd>Enter</kbd>
      </div>
      <div className="lp-column">
        <div className="lp-column-head"><i aria-hidden="true" />To do <span>2</span></div>
        <div className="lp-task lp-task-new" aria-live="polite">
          <div className="lp-task-title">{title}</div>
          <div className="lp-chips">
            {parsed && parsed.tokens.length ? parsed.tokens.map((t, i) => (
              <Chip key={t.kind + t.start + i} tint={KIND_TINT[t.kind]}><span className="lp-sr">{KIND[t.kind]} </span>{t.display}</Chip>
            )) : <span className="lp-muted">{parsed ? 'Try “tomorrow”, “3pm”, “!high”, “#design” or “@priya”.' : ' '}</span>}
          </div>
          <div className="lp-task-foot">
            <span>TSK-58</span>
            {who ? <span className="lp-av" style={{ background: AV.PR }} aria-label={`Assigned to ${who.name}`}>{who.name.split(' ').map((n) => n[0]).join('')}</span> : null}
          </div>
        </div>
        <div className="lp-task"><div className="lp-task-title">Agree on the launch goal</div><div className="lp-task-foot"><span>TSK-41</span></div></div>
      </div>
      <div className="lp-qa-try">
        <span>Try</span>
        {EXAMPLES.map((x) => <button key={x} type="button" className="lp-pill" onClick={() => setLine(x)}>{x}</button>)}
      </div>
    </div>
  );
}

const SHOW = [
  { title: 'Quick add in plain words', view: null, body: 'Write a task the way you’d say it. Dates, times, priority, labels and people are picked out as you type, and the rest becomes the title. Type your own in the box.' },
  { title: 'Five views of every board', view: 'table', body: 'Board, List, Table, Calendar and Timeline on every board and every plan. Switch views without losing your place, filters included.' },
  { title: 'Subtasks and blockers', view: 'task', body: 'Break work down, link what’s waiting on what, and cap how much can be in progress at once, so the board shows what’s really stuck.' },
  { title: 'Timelines and time tracking', view: 'timeline', body: 'See overlaps weeks ahead on the timeline, and track time against an estimate with the built-in timer. Table view adds up the hours.' },
  { title: 'Recurring work and reminders', view: 'mytasks', body: 'Weekly posts and monthly invoices come back on their own, with a reminder before each deadline. My tasks gathers everything due.' },
  { title: 'Keni AI waits for your OK', view: 'home', body: 'Ask Keni AI what’s late or who’s overloaded, turn notes into tasks, or draft a status update. Keni AI is off until an owner turns it on, and nothing changes until you click Apply.' },
];

function Showcase() {
  const [open, setOpen] = useState(0);
  const item = SHOW[open];
  return (
    <section className="lp-sec" data-field="page" aria-labelledby="lp-show-h">
      <div className="lp-wrap">
        <h2 id="lp-show-h" className="lp-h2" data-rise="">Everything a team needs,<br />built in from day one</h2>
        <div className="lp-show">
          <div className="lp-show-pic" data-rise="">
            {item.view ? <div className="lp-window" data-ui=""><AppMock key={item.view} view={item.view} /></div> : <QuickAdd />}
          </div>
          <div className="lp-acc" data-rise="" style={{ '--i': 1 }}>
            {SHOW.map((s, i) => (
              <div key={s.title} className="lp-acc-item" data-open={open === i ? '' : undefined}>
                <h3 className="lp-acc-h">
                  <button type="button" className="lp-acc-btn" aria-expanded={open === i} aria-controls={`lp-acc-${i}`} onClick={() => setOpen(i)}>
                    {s.title}
                    <Icon name="chevron-down" size={18} color="#4F5652" style={{ transition: 'transform 200ms', transform: open === i ? 'rotate(180deg)' : 'none' }} />
                  </button>
                </h3>
                <div id={`lp-acc-${i}`} className="lp-acc-body" hidden={open !== i}><p className="lp-body">{s.body}</p></div>
              </div>
            ))}
          </div>
        </div>
      </div>
    </section>
  );
}

/* ───────── team analytics ───────── */

const ANA_POINTS = [
  ['Board health, with the reasons', 'Every board is On track, Needs attention or At risk, and says why.'],
  ['Pace and backlog', 'Tasks finished per week, days from created to done, and whether the backlog is growing.'],
  ['Where work waits', 'The stages where tasks sit longest, across every board.'],
  ['On-time rate', 'How much lands by its due date, by board or by person.'],
  ['Person scorecards', 'Each person against the team average. Admins see everyone; members see their own.'],
  ['Early warnings', 'People juggling too much, mentions with no reply, boards growing faster than they finish.'],
  ['Filter by board', 'Look at one team’s boards, or the whole workspace.'],
  ['From 3 people to 1,000', 'Short lists with View all, search and sort, so big teams stay readable.'],
];

function Analytics() {
  return (
    <section className="lp-sec" data-field="page" aria-labelledby="lp-ana-h">
      <div className="lp-wrap">
        <div className="lp-ana-head">
          <div data-rise="">
            <p className="lp-label">Team analytics</p>
            <h2 id="lp-ana-h" className="lp-h2">See how the team is really doing</h2>
          </div>
          <p className="lp-lead" data-rise="" style={{ '--i': 1 }}>Home turns the tasks you already track into answers: which boards are slipping and why, how fast work moves, where it waits, and who could use a hand. Every number opens the tasks behind it.</p>
        </div>
        <div className="lp-ana-pic" aria-hidden="true" data-ui="" data-rise="" style={{ '--i': 2 }}>
          <AnalyticsPicture />
        </div>
        <div className="lp-ana-points">
          {ANA_POINTS.map(([title, body], i) => (
            <div key={title} data-rise="" style={{ '--i': (i % 4) + 1 }}>
              <Icon name="circle-check" size={18} color="#4F6A2E" />
              <h3>{title}</h3>
              <p className="lp-body">{body}</p>
            </div>
          ))}
        </div>
      </div>
    </section>
  );
}

/* ───────── templates ───────── */

const TEMPLATES = [
  { team: 'Marketing', icon: 'megaphone', tint: 'melon', title: 'Launch plan', body: 'Every launch task on one timeline, from the brief to the announcement.', lists: ['Planning', 'In progress', 'Review', 'Launched'], uses: ['Timeline', 'Reminders', 'Recurring'] },
  { team: 'Development', icon: 'code', tint: 'blue', title: 'Sprint board', body: 'Two-week sprints with estimates, blockers you can see, and a cap on work in progress.', lists: ['Backlog', 'This sprint', 'In review', 'Done'], uses: ['Table', 'Dependencies', 'Time tracking'] },
  { team: 'Design', icon: 'palette', tint: 'lilac', title: 'Design reviews', body: 'Files, feedback and approvals live on the task, not scattered across chat.', lists: ['Exploring', 'In review', 'Changes', 'Approved'], uses: ['Attachments', 'Mentions', 'Guests'] },
  { team: 'Agencies', icon: 'briefcase', tint: 'leaf', title: 'Client projects', body: 'A board per client. Guests see only their board, and share links keep everyone else up to date.', lists: ['Brief', 'In progress', 'Client review', 'Delivered'], uses: ['Guests', 'Share links', 'Reports'] },
  { team: 'Marketing', icon: 'calendar-days', tint: 'amber', title: 'Content calendar', body: 'Posts and articles laid out by publish date, each with an owner and a due time.', lists: ['Ideas', 'Drafting', 'Editing', 'Scheduled'], uses: ['Calendar', 'Labels', 'Recurring'] },
  { team: 'Operations', icon: 'users', tint: 'sage', title: 'Hiring pipeline', body: 'Candidates move from applied to offer on a private board only the panel can open.', lists: ['Applied', 'Screen', 'Interview', 'Offer'], uses: ['Private boards', 'Custom fields', 'Forms'] },
];

function Templates() {
  const rail = useRef(null);
  const [edge, setEdge] = useState({ start: true, end: false });
  useEffect(() => {
    const el = rail.current;
    if (!el) return undefined;
    const update = () => setEdge({ start: el.scrollLeft < 8, end: el.scrollLeft + el.clientWidth > el.scrollWidth - 8 });
    update();
    el.addEventListener('scroll', update, { passive: true });
    window.addEventListener('resize', update);
    return () => { el.removeEventListener('scroll', update); window.removeEventListener('resize', update); };
  }, []);
  const by = (dir) => rail.current && rail.current.scrollBy({ left: dir * 320, behavior: 'smooth' });
  return (
    <section className="lp-sec lp-sec-tight" data-field="page" aria-labelledby="lp-tpl-h">
      <div className="lp-wrap">
        <div className="lp-head">
          <div data-rise="">
            <p className="lp-label">Templates</p>
            <h2 id="lp-tpl-h" className="lp-h2">Start from a board that already works</h2>
            <p className="lp-body lp-head-body">Pick a template when you create a board. Its lists and labels are ready, so your team can start the same day.</p>
            <a className="lp-btn lp-btn-line lp-btn-sm" href={SIGNUP}>Try a template</a>
          </div>
          <div className="lp-arrows">
            <button type="button" className="lp-icon-btn" aria-label="Previous templates" disabled={edge.start} onClick={() => by(-1)}><Icon name="arrow-left" size={16} /></button>
            <button type="button" className="lp-icon-btn lp-icon-btn-ink" aria-label="More templates" disabled={edge.end} onClick={() => by(1)}><Icon name="arrow-right" size={16} /></button>
          </div>
        </div>
        <div className="lp-rail" ref={rail}>
          {TEMPLATES.map((t, i) => (
            <a key={t.title} className="lp-tpl" href={SIGNUP} data-rise="" style={{ '--i': i }}>
              <Tile icon={t.icon} tint={t.tint} size={44} />
              <div>
                <h3>{t.title}</h3>
                <p className="lp-tpl-team">{t.team}</p>
              </div>
              <p className="lp-body">{t.body}</p>
              <div className="lp-tpl-part">
                <p className="lp-label">Lists</p>
                <div className="lp-chips">{t.lists.map((l) => <Chip key={l}>{l}</Chip>)}</div>
              </div>
              <div className="lp-tpl-part">
                <p className="lp-label">Built with</p>
                <ul className="lp-tpl-uses">{t.uses.map((l) => <li key={l}><Icon name="check" size={14} color="#4F6A2E" />{l}</li>)}</ul>
              </div>
            </a>
          ))}
        </div>
      </div>
    </section>
  );
}

/* ───────── security ───────── */

const SECURITY = [
  ['lock', 'Two-step verification', 'Authenticator codes with single-use backups', 'On', 'leaf'],
  ['eye', 'Private boards', 'Only the people on the board can open it', 'On', 'leaf'],
  ['users', 'Guest access', 'Outside people see one board, nothing else', 'Scoped', 'blue'],
  ['link', 'Invite links', 'Expire after 7 days', 'On', 'leaf'],
  ['download', 'Export', 'Your workspace and personal data, any time', 'Ready', 'sage'],
];

function Security() {
  return (
    <section className="lp-sec" data-field="page" aria-labelledby="lp-sec-h">
      <div className="lp-wrap lp-split">
        <div className="lp-panel" aria-hidden="true" data-ui="" data-rise="">
          <div className="lp-panel-head">
            <span className="lp-label">Workspace security</span>
            <Chip tint="leaf">All on</Chip>
          </div>
          {SECURITY.map(([icon, title, body, state, tint]) => (
            <div key={title} className="lp-sec-row">
              <Tile icon={icon} tint="sage" size={32} />
              <span className="lp-sec-text"><b>{title}</b><small>{body}</small></span>
              <Chip tint={tint}>{state}</Chip>
            </div>
          ))}
        </div>
        <div data-rise="" style={{ '--i': 1 }}>
          <p className="lp-label">Security and control</p>
          <h2 id="lp-sec-h" className="lp-h2">Built for teams that answer to clients</h2>
          <p className="lp-lead lp-lead-left">Decide exactly who sees what, and take your data with you whenever you like.</p>
          <ul className="lp-checks">
            {['Two-step verification with backup codes', 'Private boards, and guests limited to one board', 'Invite and reset links that expire', 'Sign-in protection against repeated wrong passwords', 'Payments through Polar, our merchant of record'].map((x) => (
              <li key={x}><Icon name="circle-check" size={18} color="#4F6A2E" style={{ marginTop: 2 }} />{x}</li>
            ))}
          </ul>
          <a className="lp-link" href="/security">How we keep your data safe <Icon name="arrow-right" size={14} /></a>
        </div>
      </div>
    </section>
  );
}

/* ───────── questions ───────── */

function Questions({ faq }) {
  return (
    <section className="lp-sec" data-field="page" aria-labelledby="lp-faq-h">
      <div className="lp-wrap lp-faq">
        <div data-rise="">
          <h2 id="lp-faq-h" className="lp-h2">Questions teams ask</h2>
          <p className="lp-body lp-head-body">Something else? <a className="lp-inline" href="/contact">Write to us</a> and a person replies.</p>
        </div>
        <div className="lp-faq-list" data-rise="" style={{ '--i': 1 }}>
          {faq.map(([q, a], i) => (
            <details key={q} className="lp-faq-item" open={i === 0}>
              <summary>{q}</summary>
              <p className="lp-body">{a}</p>
            </details>
          ))}
        </div>
      </div>
    </section>
  );
}

/* ───────── closing band ───────── */

/* ───────── page ───────── */

/** Reveals parts below the fold as they arrive; content is visible without script. */
function useEntrances() {
  useEffect(() => {
    const root = document.documentElement;
    root.classList.add('lp-js');
    const parts = [...document.querySelectorAll('.lp [data-rise]')].filter((el) => el.getBoundingClientRect().top > window.innerHeight * 0.92);
    parts.forEach((el) => el.setAttribute('data-wait', ''));
    let io = null;
    if ('IntersectionObserver' in window) {
      io = new IntersectionObserver((entries) => entries.forEach((e) => {
        if (!e.isIntersecting) return;
        e.target.removeAttribute('data-wait');
        io.unobserve(e.target);
      }), { rootMargin: '0px 0px -8% 0px', threshold: 0.05 });
      parts.forEach((el) => io.observe(el));
    } else parts.forEach((el) => el.removeAttribute('data-wait'));
    return () => { if (io) io.disconnect(); root.classList.remove('lp-js'); };
  }, []);
}

export default function Landing({ prices, faq }) {
  useEntrances();
  const pro = prices.plans.pro;
  return (
    <div className="lp">
      <Hero pro={pro} />
      <HeroShot />
      <Facts />
      <Problem />
      <BuiltIn />
      <Showcase />
      <KeniBand />
      <Solutions />
      <Analytics />
      <Numbers pro={pro} />
      <Templates />
      <Security />
      <PricingTeaser prices={prices} />
      <Questions faq={faq} />
      <CloseShot />
    </div>
  );
}
