'use client';

/*
 * The landing page (taskeni.app/). Layout after Asana's home page; look and feel from the app
 * itself: the sage page, white panels with 8px corners, light Geist titles, ink buttons, the
 * view switcher, soft tinted chips and the app mock (src/site/AppMock.jsx, sample data).
 *
 * Order: a centred hero with work flowing in from both sides, what every plan includes, a
 * feature showcase (its first item is quick add, parsed live by the app's own parser), board
 * templates, a dark band of team views, security, ways to start, why work slips, questions,
 * and a dark closing band. Each section says which field it is (data-field) for the site nav.
 */
import { useEffect, useMemo, useRef, useState, useSyncExternalStore } from 'react';
import { AppMock } from '@/site/AppMock';
import { parseQuickAdd } from '@/shared/quickAdd';
import { Icon, SIGNUP } from '@/site/ui';
import './landing.css';

const money = (n) => '$' + (Number.isInteger(n) ? n : n.toFixed(2));

/* ───────── shared bits ───────── */

// App tints: a soft fill with the deep ink of the same hue (both from skin.css).
const TINT = {
  melon: ['#F7E6DE', '#96391F'],
  blue: ['#EAF3F4', '#36707A'],
  leaf: ['#EEF4E6', '#4F6A2E'],
  amber: ['#F8F1DF', '#7A5A12'],
  sage: ['#E3E7E4', '#4A514D'],
  lilac: ['#ECE9F5', '#4E4582'],
};
const AV = { DF: '#E3A58C', PR: '#A9D0D4', MR: '#C9C3E3', AC: '#B4D18E', JW: '#E2C680' };
const Avatars = ({ who }) => (
  <span className="lp-avs" aria-hidden="true">{who.map((w) => <span key={w} className="lp-av" style={{ background: AV[w] }}>{w}</span>)}</span>
);
const Tile = ({ icon, tint, size = 28 }) => (
  <span className="lp-tile" style={{ width: size, height: size, background: TINT[tint][0] }}><Icon name={icon} size={Math.round(size * 0.55)} color={TINT[tint][1]} /></span>
);
const Chip = ({ tint = 'sage', children }) => (
  <span className="lp-chip" style={{ background: TINT[tint][0], color: TINT[tint][1] }}>{children}</span>
);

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

function HeroFlow() {
  return (
    <div className="lp-flow" aria-hidden="true">
      <svg viewBox="0 0 1000 600" preserveAspectRatio="none">
        {LINES.map((d) => <path key={d} d={d} pathLength="1" className="lp-flow-line" />)}
      </svg>
      {DOTS.map(([x, y]) => <span key={`${x}-${y}`} className="lp-dot" style={{ left: `${x / 10}%`, top: `${y / 6}%` }} />)}

      <div className="lp-node" style={{ left: '1%', top: '9%', '--i': 0 }}>
        <Tile icon="rocket" tint="melon" />
        <span>Q4 launch plan<small>Due in 4 weeks · 18 tasks</small></span>
      </div>
      <div className="lp-node" style={{ left: '3%', top: '45%', '--i': 1 }}>
        <Chip tint="blue">Onboarding</Chip>
        <span>New client kickoff</span>
      </div>
      <div className="lp-node" style={{ left: '5%', top: '79%', '--i': 2 }}>
        <Tile icon="repeat" tint="sage" />
        <span>Weekly report<small>Repeats every Friday</small></span>
      </div>
      <div className="lp-node" style={{ right: '1%', top: '9%', '--i': 3 }}>
        <span>Design review<small>Homepage hero · due Fri</small></span>
        <Avatars who={['PR', 'MR', 'DF']} />
      </div>
      <div className="lp-node" style={{ right: '3%', top: '45%', '--i': 4 }}>
        <Tile icon="circle-check" tint="leaf" />
        <span>Product launched</span>
      </div>
      <div className="lp-node" style={{ right: '5%', top: '79%', '--i': 5 }}>
        <Avatars who={['AC']} />
        <span>Approve launch copy</span>
        <Chip tint="amber">Today</Chip>
      </div>
    </div>
  );
}

function Hero({ pro }) {
  const [email, setEmail] = useState('');
  const start = (e) => {
    e.preventDefault();
    const v = email.trim();
    window.location.assign(SIGNUP + (v ? '?email=' + encodeURIComponent(v) : ''));
  };
  return (
    <header className="lp-hero" data-field="page" aria-labelledby="lp-hero-h">
      <HeroFlow />
      <div className="lp-hero-inner">
        <a className="lp-badge" href="/pricing" data-rise="">
          <Icon name="sparkles" size={14} color="#4F6A2E" />
          {pro.trialDays ? `Pro and Business, with a ${pro.trialDays}-day trial` : 'Pro and Business plans'}
          <Icon name="arrow-right" size={14} color="#4F6A2E" />
        </a>
        <h1 id="lp-hero-h" className="lp-h1" data-rise="" style={{ '--i': 1 }}>
          Your team’s work,<br /><span className="lp-hi">planned and done.</span>
        </h1>
        <p className="lp-lead" data-rise="" style={{ '--i': 2 }}>Boards, lists, tables, calendars and timelines in one workspace, with time tracking, team analytics and Keni AI, which never acts without your OK.</p>
        <form className="lp-signup" onSubmit={start} data-rise="" style={{ '--i': 3 }}>
          <label htmlFor="lp-email" className="lp-sr">Work email</label>
          <input id="lp-email" className="lp-input" type="email" autoComplete="email" placeholder="name@company.com" value={email} onChange={(e) => setEmail(e.target.value)} />
          <button type="submit" className="lp-btn lp-btn-ink">Get started free</button>
        </form>
        <p className="lp-fine" data-rise="" style={{ '--i': 4 }}>Free for up to 10 members · No card needed · <a href="/contact">Talk to us</a></p>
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

// Sample data only: a picture of Home's team analytics, drawn in the app's own colours.
const HEALTH = [
  ['Product launch', 'At risk', 'melon', ['3 of 6 open are overdue', '1 done in 14 days'], 22],
  ['Customer support', 'Needs attention', 'amber', ['1 of 5 open is overdue', '4 done in 14 days'], 48],
  ['Design studio', 'On track', 'leaf', ['5 done in 14 days', 'nothing overdue'], 71],
];
const WEEKS = [3, 5, 4, 6, 5, 7, 6, 9];
const SCORE = [['12', 'Open now', '9.5'], ['1', 'Overdue', '3'], ['4', 'In progress', '5'], ['18', 'Done', '12'], ['92%', 'On time', '71%'], ['2.4', 'Days to done', '3.8']];
const SIGNALS = [['Work in progress', '2 juggling 6+', 'amber'], ['Unanswered mentions', '3 waiting', 'amber'], ['Scope growth', 'Under control', 'leaf'], ['When work lands', 'Busiest: Thu', 'sage']];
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
  const peak = Math.max(...WEEKS);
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
          <div className="lp-ana-panel lp-ana-wide">
            <div className="lp-ana-top"><b>Board health</b><span className="lp-chips"><Chip tint="melon">1 at risk</Chip><Chip tint="amber">1 needs attention</Chip><Chip tint="leaf">1 on track</Chip></span></div>
            <div className="lp-ana-health">
              {HEALTH.map(([name, status, tint, why, pct]) => (
                <div key={name} className="lp-ana-card" style={{ background: TINT[tint][0] }}>
                  <span className="lp-ana-row"><b>{name}</b><span className="lp-chip" style={{ background: '#fff', color: TINT[tint][1] }}>{status}</span></span>
                  {why.map((w, i) => <small key={w} style={i === 0 && tint !== 'leaf' ? { color: '#A23F28', textDecoration: 'underline', textUnderlineOffset: 3 } : undefined}>{w}</small>)}
                  <span className="lp-ana-row lp-ana-pct"><span className="lp-ana-track"><i style={{ width: pct + '%' }} /></span>{pct}% done</span>
                </div>
              ))}
            </div>
          </div>
          <div className="lp-ana-panel">
            <div className="lp-ana-top"><b>Velocity</b><span className="lp-chip" style={{ background: '#fff', boxShadow: '0 0 0 1px var(--line)' }}>Completed per week</span></div>
            <div className="lp-ana-big">9 <small>this week · 4 above the 8-week average</small></div>
            <div className="lp-ana-bars">
              {WEEKS.map((n, i) => <span key={i}><small>{n}</small><i style={{ height: (n / peak) * 72, background: i === 7 ? '#B4D18E' : 'rgba(180, 209, 142, .5)' }} /></span>)}
            </div>
            <p className="lp-ana-foot">Median <b>2.6 days</b> from created to done · Backlog <b style={{ color: '#4F6A2E' }}>−3</b> in 14 days</p>
          </div>
          <div className="lp-ana-panel">
            <div className="lp-ana-top"><span className="lp-ana-row"><Avatars who={['PR']} /><b>Priya Raman</b></span><small className="lp-muted">Last 30 days</small></div>
            <div className="lp-ana-score">
              {SCORE.map(([n, label, avg]) => (
                <span key={label}><b>{n}</b><small>{label}</small><em>Team avg {avg}</em></span>
              ))}
            </div>
          </div>
          <div className="lp-ana-panel lp-ana-wide lp-ana-signals">
            {SIGNALS.map(([title, state, tint]) => (
              <span key={title}><b>{title}</b><Chip tint={tint}>{state}</Chip></span>
            ))}
          </div>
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

/* ───────── dark band: one workspace, every team ───────── */

const TEAMS = [
  { id: 'pm', label: 'Project management', icon: 'columns-3', view: 'board', href: '/features', link: 'See every feature', title: 'Every project on one board', body: 'Lists as columns, cards that carry the whole task, and a completion list that closes work for you.' },
  { id: 'mkt', label: 'Marketing', icon: 'megaphone', view: 'timeline', href: '/teams/marketing', link: 'Taskeni for marketing', title: 'Campaigns that land on time', body: 'Plan launches on a timeline and let the routine work schedule itself, with reminders before every deadline.' },
  { id: 'dev', label: 'Development', icon: 'code', view: 'table', href: '/teams/development', link: 'Taskeni for development', title: 'Sprints without the spreadsheet', body: 'Estimates, time tracked and blockers in one table, and GitHub links that close tasks when pull requests merge.' },
  { id: 'design', label: 'Design', icon: 'palette', view: 'task', href: '/teams/design', link: 'Taskeni for design', title: 'Reviews that actually close', body: 'Feedback, files and approvals stay on the task, with reviewers tagged by name and clients as guests.' },
  { id: 'agency', label: 'Agencies', icon: 'briefcase', view: 'list', href: '/teams/agencies', link: 'Taskeni for agencies', title: 'Client work, kept separate', body: 'One board per client, guests limited to their own board, and time tracking for billable hours.' },
];

function TeamsBand() {
  const [tab, setTab] = useState(0);
  const t = TEAMS[tab];
  const onKey = (e) => {
    if (e.key !== 'ArrowRight' && e.key !== 'ArrowLeft') return;
    e.preventDefault();
    const next = (tab + (e.key === 'ArrowRight' ? 1 : TEAMS.length - 1)) % TEAMS.length;
    setTab(next);
    document.getElementById(`lp-tab-${next}`)?.focus();
  };
  return (
    <section className="lp-dark" data-field="ink" aria-labelledby="lp-teams-h">
      <div className="lp-wrap">
        <h2 id="lp-teams-h" className="lp-h2" data-rise="">One workspace for every team</h2>
        <div className="lp-switch" role="tablist" aria-label="Teams" onKeyDown={onKey} data-rise="" style={{ '--i': 1 }}>
          {TEAMS.map((x, i) => (
            <button key={x.id} id={`lp-tab-${i}`} type="button" role="tab" className="lp-switch-btn" aria-selected={tab === i} aria-controls="lp-team-panel" tabIndex={tab === i ? 0 : -1} onClick={() => setTab(i)}>{x.label}</button>
          ))}
        </div>
        <div id="lp-team-panel" role="tabpanel" aria-labelledby={`lp-tab-${tab}`} className="lp-team" data-rise="" style={{ '--i': 2 }}>
          <div className="lp-team-shot" data-ui=""><AppMock key={t.view} view={t.view} /></div>
          <div className="lp-team-card" key={t.id}>
            <span className="lp-tile lp-tile-ink"><Icon name={t.icon} size={18} color="#FFFFFF" /></span>
            <h3>{t.title}</h3>
            <p className="lp-body">{t.body}</p>
            <a className="lp-link" href={t.href}>{t.link} <Icon name="arrow-right" size={14} /></a>
          </div>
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

/* ───────── get started ───────── */

function GetStarted({ pro }) {
  const rows = [
    { href: SIGNUP, title: 'Create your free workspace', body: 'Free for up to 10 members. No card needed.' },
    { href: '/pricing', title: 'See plans and pricing', body: `Pro is ${money(pro.priceYearly)} a member a month, billed yearly${pro.trialDays ? `, after a ${pro.trialDays}-day trial` : ''}.` },
    { href: '/compare', title: 'Compare with your current tool', body: 'Side by side with Trello, Asana, ClickUp, monday.com and Notion.' },
    { href: '/help', title: 'Read the help center', body: 'Short guides for boards, people and integrations.' },
  ];
  return (
    <section className="lp-sec" data-field="page" aria-labelledby="lp-start-h">
      <div className="lp-wrap lp-start">
        <div data-rise="">
          <h2 id="lp-start-h" className="lp-h2">Get started easily</h2>
          <p className="lp-body lp-head-body">Most teams set up their first board in about a minute, then bring the rest across as they finish what’s in flight.</p>
        </div>
        <div className="lp-rows">
          {rows.map((s, i) => (
            <a key={s.title} className="lp-row" href={s.href} data-rise="" style={{ '--i': i }}>
              <span className="lp-row-text"><b>{s.title}</b><small>{s.body}</small></span>
              <span className="lp-row-go"><Icon name="arrow-right" size={16} color="#FFFFFF" /></span>
            </a>
          ))}
        </div>
      </div>
    </section>
  );
}

/* ───────── why work slips ───────── */

const WHY = [
  ['layout-grid', 'Tasks live in five different tools', 'Requests arrive in chat, plans sit in a spreadsheet and files in a drive. Nobody is sure which list is the real one.'],
  ['calendar', 'No one sees the deadlines', 'Dates live in people’s heads and calendars, so overlaps and late work show up when it’s too late to move them.'],
  ['message-square', 'Status updates eat the week', 'Every Friday someone chases the team for updates and pastes them into a report that’s out of date by Monday.'],
];

function Why() {
  return (
    <section className="lp-sec lp-why" data-field="page" aria-labelledby="lp-why-h">
      <div className="lp-wrap">
        <div className="lp-why-mark" aria-hidden="true" data-rise="">
          <i /><Avatars who={['DF', 'PR']} /><Tile icon="calendar" tint="melon" /><Tile icon="message-square" tint="blue" /><Avatars who={['MR']} /><i />
        </div>
        <h2 id="lp-why-h" className="lp-h2" data-rise="" style={{ '--i': 1 }}>Why projects slip when<br />work is scattered</h2>
        <div className="lp-why-grid">
          {WHY.map(([icon, title, body], i) => (
            <div key={title} data-rise="" style={{ '--i': i + 2 }}>
              <Tile icon={icon} tint="sage" size={36} />
              <h3>{title}</h3>
              <p className="lp-body">{body}</p>
            </div>
          ))}
        </div>
        <p className="lp-why-close" data-rise="">Taskeni puts the plan, the work and the status in one place, so the update writes itself.</p>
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

function Close() {
  return (
    <section className="lp-close" data-field="ink" aria-labelledby="lp-close-h">
      <div className="lp-wrap lp-close-row">
        <h2 id="lp-close-h" className="lp-h2" data-rise="">One place for your team to plan, track and ship</h2>
        <div className="lp-close-act" data-rise="" style={{ '--i': 1 }}>
          <a className="lp-btn lp-btn-light" href={SIGNUP}>Get started free</a>
          <a className="lp-btn lp-btn-ghost" href="/contact">Talk to us</a>
        </div>
      </div>
      <p className="lp-wrap lp-close-note">Free for up to 10 members, no card needed. Paid plans are billed through Polar.</p>
    </section>
  );
}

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
      <Facts />
      <Showcase />
      <Analytics />
      <Templates />
      <TeamsBand />
      <Security />
      <GetStarted pro={pro} />
      <Why />
      <Questions faq={faq} />
      <Close />
    </div>
  );
}
