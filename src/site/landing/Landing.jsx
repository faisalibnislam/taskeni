'use client';

/*
 * The landing page (taskeni.app/): a centred hero with the work flowing around it, a product
 * shot, the facts that come with every plan, AI, board templates, a dark band of team views,
 * security, ways to start, and why work slips. Product pictures are the static app mock
 * (src/site/AppMock.jsx) with sample data. The page's FAQ and closing band are rendered by
 * app/(site)/site/page.tsx after this component.
 */
import { useEffect, useRef, useState } from 'react';
import { AppMock } from '@/site/AppMock';
import { Icon, SIGNUP } from '@/site/ui';
import './landing.css';

/* ───────── content ───────── */

const FACTS = [
  ['columns-3', '5 views on every board'],
  ['users', 'Free for up to 10 members'],
  ['lock', 'Two-step sign-in'],
  ['plug', 'Slack, GitHub and MCP'],
  ['download', 'Export any time'],
];

const AI = [
  { title: 'Ask Taskeni', view: 'task', body: 'Ask about the work you can see, in plain language: what’s late, who’s overloaded, what changed this week. When it suggests changes, nothing happens until you review the list and click Apply, and one Undo reverts the whole batch.' },
  { title: 'Smart search', view: 'list', body: 'Search finds tasks and comments by what they mean as well as the words in them, so “the pricing thing Priya mentioned” turns up the right card.' },
  { title: 'Helpers in the flow of work', view: 'activity', body: 'Turn meeting notes into tasks, catch up on a long thread, or draft a status update from what actually moved. You review every suggestion before it touches a board.' },
  { title: 'Off until you turn it on', view: 'home', body: 'AI is off for every workspace until an owner or admin switches it on, and nothing leaves your workspace before that. Each plan includes a monthly allowance of AI credits, and you can see exactly what’s been used.' },
];

const TEMPLATES = [
  { team: 'Marketing', icon: 'megaphone', bg: '#FDE7DF', fg: '#9A3F2A', title: 'Launch plan', body: 'Every launch task on one timeline, from the brief to the announcement.', lists: ['Planning', 'In progress', 'Review', 'Launched'], uses: ['Timeline', 'Reminders', 'Recurring tasks'] },
  { team: 'Development', icon: 'code', bg: '#E4EEF0', fg: '#2F6B71', title: 'Sprint board', body: 'Two-week sprints with estimates, blockers you can see, and a cap on work in progress.', lists: ['Backlog', 'This sprint', 'In review', 'Done'], uses: ['Table', 'Dependencies', 'Time tracking'] },
  { team: 'Design', icon: 'palette', bg: '#ECE9F7', fg: '#4E4582', title: 'Design reviews', body: 'Files, feedback and approvals live on the task, not scattered across chat.', lists: ['Exploring', 'In review', 'Changes', 'Approved'], uses: ['Attachments', 'Mentions', 'Guests'] },
  { team: 'Agencies', icon: 'briefcase', bg: '#EAF2DE', fg: '#4E6630', title: 'Client projects', body: 'A board per client. Guests see only their board, and share links keep everyone else up to date.', lists: ['Brief', 'In progress', 'Client review', 'Delivered'], uses: ['Guests', 'Share links', 'Reports'] },
  { team: 'Marketing', icon: 'calendar-days', bg: '#FBF0D6', fg: '#7A5A00', title: 'Content calendar', body: 'Posts and articles laid out by publish date, each with an owner and a due time.', lists: ['Ideas', 'Drafting', 'Editing', 'Scheduled'], uses: ['Calendar', 'Labels', 'Recurring tasks'] },
  { team: 'Operations', icon: 'users', bg: '#F0EFEC', fg: '#3D3D39', title: 'Hiring pipeline', body: 'Candidates move from applied to offer on a private board only the panel can open.', lists: ['Applied', 'Screen', 'Interview', 'Offer'], uses: ['Private boards', 'Custom fields', 'Request forms'] },
];

const TEAMS = [
  { id: 'pm', label: 'Project management', icon: 'columns-3', view: 'board', href: '/features', title: 'Every project on one board', body: 'Lists as columns, cards that carry the whole task, and a completion list that closes work for you.', points: ['Board, List, Table, Calendar and Timeline on every board', 'Subtasks, blocked-by links and task limits', 'Reports on cycle time, throughput and overdue work'] },
  { id: 'mkt', label: 'Marketing', icon: 'megaphone', view: 'timeline', href: '/teams/marketing', title: 'Campaigns that land on time', body: 'Plan launches on a timeline and let the routine work schedule itself.', points: ['Timeline view shows overlaps weeks ahead', 'Recurring posts and reports', 'Reminders before every deadline'] },
  { id: 'dev', label: 'Development', icon: 'code', view: 'table', href: '/teams/development', title: 'Sprints without the spreadsheet', body: 'Estimates, time tracked and blockers in one table the whole team reads.', points: ['Built-in timer against each estimate', 'Dependencies visible before standup', 'GitHub links close tasks when PRs merge'] },
  { id: 'design', label: 'Design', icon: 'palette', view: 'task', href: '/teams/design', title: 'Reviews that actually close', body: 'Feedback, files and approvals stay on the task, with reviewers tagged by name.', points: ['Attachments and previews on every task', 'Mentions and reactions instead of threads', 'Clients as guests on one board'] },
  { id: 'agency', label: 'Agencies', icon: 'briefcase', view: 'list', href: '/teams/agencies', title: 'Client work, kept separate', body: 'One workspace for the studio, one board per client, nothing seen that shouldn’t be.', points: ['Guests limited to their own board', 'Read-only share links for status', 'Time tracking for billable hours'] },
];

const SECURITY = [
  ['lock', 'Two-step verification', 'Authenticator codes with single-use backups', 'On'],
  ['eye', 'Private boards', 'Only the people on the board can open it', 'On'],
  ['users', 'Guest access', 'Outside people see one board, nothing else', 'Scoped'],
  ['download', 'Export', 'Your workspace and personal data, any time', 'Ready'],
];

const START = [
  { href: SIGNUP, title: 'Create your free workspace', body: 'Free for up to 10 members. No card needed.' },
  { href: '/pricing', title: 'See plans and pricing', body: 'Pro starts with a 14-day trial. Guests are always free.' },
  { href: '/compare', title: 'Compare Taskeni with your current tool', body: 'Side by side with Trello, Asana, ClickUp, monday.com and more.' },
  { href: '/help', title: 'Read the help center', body: 'Short guides for setting up boards, people and integrations.' },
];

const WHY = [
  ['layout-grid', 'Tasks live in five different tools', 'Requests arrive in chat, plans sit in a spreadsheet and files in a drive. Nobody is sure which list is the real one.'],
  ['calendar', 'No one sees the deadlines', 'Dates only exist in people’s heads and calendars, so overlaps and late work show up when it’s too late to move them.'],
  ['message-square', 'Status updates eat the week', 'Every Friday someone chases the team for updates and pastes them into a report that’s out of date by Monday.'],
];

/* ───────── hero flow ───────── */

const AV = { DF: '#F8C59C', PR: '#AED8DC', MR: '#D2CBEA', AC: '#BEDC8C', JW: '#FBE77C' };
const Avatars = ({ who }) => (
  <span className="lp-avs" aria-hidden="true">{who.map((w) => <span key={w} className="lp-av" style={{ background: AV[w] }}>{w}</span>)}</span>
);

// Node anchors in a 1000 × 600 box; the lines run from each node to the edge of the headline.
const LINES = [
  'M 165 70 C 230 70, 240 150, 285 180',
  'M 140 290 C 200 290, 230 290, 280 290',
  'M 215 500 C 260 500, 270 420, 285 400',
  'M 835 70 C 770 70, 760 150, 715 180',
  'M 860 290 C 800 290, 770 290, 720 290',
  'M 785 500 C 740 500, 730 420, 715 400',
];
const DOTS = [[285, 180], [280, 290], [285, 400], [715, 180], [720, 290], [715, 400]];

function HeroFlow() {
  return (
    <div className="lp-flow" aria-hidden="true">
      <svg viewBox="0 0 1000 600" preserveAspectRatio="none">
        {LINES.map((d) => <path key={d} d={d} fill="none" stroke="#D6D6D1" strokeWidth="1.2" vectorEffect="non-scaling-stroke" />)}
      </svg>
      {DOTS.map(([x, y]) => <span key={`${x}-${y}`} className="lp-dot" style={{ left: `${x / 10}%`, top: `${y / 6}%` }} />)}

      <div className="lp-node" style={{ left: '2%', top: '6%' }}>
        <span className="lp-node-tile" style={{ background: '#FDE7DF' }}><Icon name="rocket" size={16} color="#9A3F2A" /></span>
        <span>Q4 launch plan<small>Due in 4 weeks · 18 tasks</small></span>
      </div>
      <div className="lp-node lp-node-pill" style={{ left: '4%', top: '44%' }}>
        <span className="lp-node-tile" style={{ background: '#E4EEF0', width: 24, height: 24, borderRadius: 999 }}><Icon name="users" size={13} color="#2F6B71" /></span>
        Client onboarding
      </div>
      <div className="lp-node" style={{ left: '7%', top: '78%' }}>
        <span className="lp-node-tile" style={{ background: '#F0EFEC' }}><Icon name="repeat" size={15} color="#3D3D39" /></span>
        <span>Weekly report<small>Repeats every Friday</small></span>
      </div>
      <div className="lp-node" style={{ right: '2%', top: '6%' }}>
        <span>Design review<small>Homepage hero · due Fri</small></span>
        <Avatars who={['PR', 'MR', 'DF']} />
      </div>
      <div className="lp-node" style={{ right: '4%', top: '44%' }}>
        <span className="lp-node-tile" style={{ background: '#EAF2DE' }}><Icon name="circle-check" size={16} color="#4E6630" /></span>
        Product launched
      </div>
      <div className="lp-node lp-node-pill" style={{ right: '7%', top: '78%' }}>
        <Avatars who={['AC']} />
        Approve launch copy
        <Icon name="check" size={14} color="#4E6630" />
      </div>
    </div>
  );
}

function Hero() {
  const [email, setEmail] = useState('');
  const start = (e) => {
    e.preventDefault();
    const v = email.trim();
    window.location.assign(SIGNUP + (v ? '?email=' + encodeURIComponent(v) : ''));
  };
  return (
    <header className="lp-hero">
      <HeroFlow />
      <div className="lp-hero-inner">
        <a className="lp-badge" href="/pricing"><b>New</b> Pro and Business, with a 14-day trial <Icon name="arrow-right" size={14} /></a>
        <h1 className="lp-h1">
          Your team’s work,
          <span className="lp-grad">planned, tracked, delivered.</span>
        </h1>
        <p className="lp-lead">Boards, tables and timelines in one workspace, with time tracking, reports and AI that never acts without your OK. Built for teams of 3 to 50.</p>
        <form className="lp-signup" onSubmit={start}>
          <label htmlFor="lp-email" style={{ position: 'absolute', width: 1, height: 1, overflow: 'hidden', clip: 'rect(0 0 0 0)' }}>Work email</label>
          <input id="lp-email" type="email" autoComplete="email" placeholder="name@company.com" value={email} onChange={(e) => setEmail(e.target.value)} />
          <button type="submit" className="site-btn site-btn-dark" style={{ height: 44 }}>Get started free</button>
        </form>
        <p className="lp-fine">Free for up to 10 members · No card needed · <a href="/contact">Talk to us</a></p>
      </div>
      <div className="lp-shot">
        <div className="lp-shot-frame"><AppMock view="board" /></div>
      </div>
    </header>
  );
}

/* ───────── sections ───────── */

function Facts() {
  return (
    <section className="lp-facts" aria-label="Included on every plan">
      <div className="lp-wrap lp-facts-row">
        <p className="lp-facts-label">On every plan, Free included</p>
        {FACTS.map(([icon, label]) => (
          <span key={label} className="lp-fact"><Icon name={icon} size={18} color="#55554F" />{label}</span>
        ))}
      </div>
    </section>
  );
}

function AiShowcase() {
  const [open, setOpen] = useState(0);
  return (
    <section className="lp-sec" aria-labelledby="lp-ai-h">
      <div className="lp-wrap">
        <div className="lp-head">
          <div>
            <div className="lp-eyebrow">AI in Taskeni</div>
            <h2 id="lp-ai-h" className="lp-h2" style={{ marginTop: 12 }}>AI that does the busywork, and waits for your OK</h2>
          </div>
        </div>
        <div className="lp-ai">
          <div className="lp-ai-pic">
            <div className="lp-shot-frame"><AppMock key={AI[open].view} view={AI[open].view} /></div>
          </div>
          <div className="lp-acc">
            {AI.map((a, i) => (
              <div key={a.title} className="lp-acc-item" data-open={open === i ? '' : undefined}>
                <button type="button" className="lp-acc-btn" aria-expanded={open === i} aria-controls={`lp-acc-${i}`} onClick={() => setOpen(i)}>
                  {a.title}
                  <Icon name="chevron-down" size={18} color="#85857F" style={{ transition: 'transform 200ms', transform: open === i ? 'rotate(180deg)' : 'none' }} />
                </button>
                {open === i ? <div id={`lp-acc-${i}`} className="lp-acc-body"><p className="lp-body">{a.body}</p></div> : null}
              </div>
            ))}
          </div>
        </div>
      </div>
    </section>
  );
}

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
  const by = (dir) => rail.current && rail.current.scrollBy({ left: dir * 316, behavior: 'smooth' });
  return (
    <section className="lp-sec" aria-labelledby="lp-tpl-h">
      <div className="lp-wrap">
        <div className="lp-head">
          <div>
            <div className="lp-eyebrow">Templates</div>
            <h2 id="lp-tpl-h" className="lp-h2" style={{ marginTop: 12 }}>Start from a board that already works</h2>
            <p className="lp-body">Pick a template when you create a board. Its lists and labels are set up for you, so your team can start the same day.</p>
          </div>
          <div className="lp-arrows">
            <button type="button" className="lp-arrow" aria-label="Previous templates" disabled={edge.start} onClick={() => by(-1)}><Icon name="arrow-left" size={16} /></button>
            <button type="button" className="lp-arrow" aria-label="More templates" disabled={edge.end} onClick={() => by(1)}><Icon name="arrow-right" size={16} /></button>
          </div>
        </div>
        <div className="lp-rail" ref={rail}>
          {TEMPLATES.map((t) => (
            <a key={t.title} className="lp-tpl" href={SIGNUP}>
              <span className="lp-tpl-tile" style={{ background: t.bg }}><Icon name={t.icon} size={20} color={t.fg} /></span>
              <div>
                <div className="lp-tpl-label">{t.team}</div>
                <h3>{t.title}</h3>
              </div>
              <p className="lp-body">{t.body}</p>
              <div>
                <div className="lp-tpl-label">Lists</div>
                <div className="lp-chips">{t.lists.map((l) => <span key={l} className="lp-chip">{l}</span>)}</div>
              </div>
              <div>
                <div className="lp-tpl-label">Built with</div>
                <div className="lp-chips">{t.uses.map((l) => <span key={l} className="lp-chip">{l}</span>)}</div>
              </div>
            </a>
          ))}
        </div>
      </div>
    </section>
  );
}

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
    <section className="lp-dark" aria-labelledby="lp-teams-h">
      <div className="lp-wrap">
        <div className="lp-eyebrow" style={{ color: '#9A9A93' }}>For every team</div>
        <h2 id="lp-teams-h" className="lp-h2" style={{ marginTop: 12, maxWidth: '20ch' }}>One workspace, shaped to how each team works</h2>
        <div className="lp-tabs" role="tablist" aria-label="Teams" onKeyDown={onKey}>
          {TEAMS.map((x, i) => (
            <button key={x.id} id={`lp-tab-${i}`} type="button" role="tab" className="lp-tab" aria-selected={tab === i} aria-controls="lp-team-panel" tabIndex={tab === i ? 0 : -1} onClick={() => setTab(i)}>{x.label}</button>
          ))}
        </div>
        <div id="lp-team-panel" role="tabpanel" aria-labelledby={`lp-tab-${tab}`} className="lp-team">
          <div className="lp-team-card">
            <span className="lp-node-tile" style={{ background: '#2A2A27', width: 40, height: 40, borderRadius: 12 }}><Icon name={t.icon} size={18} color="#FFFFFF" /></span>
            <h3>{t.title}</h3>
            <p className="lp-body" style={{ marginTop: 8 }}>{t.body}</p>
            <ul>{t.points.map((p) => <li key={p}><Icon name="check" size={16} color="#BEDC8C" style={{ marginTop: 2 }} />{p}</li>)}</ul>
            <a href={t.href}>Learn more <Icon name="arrow-right" size={14} color="#FFFFFF" /></a>
          </div>
          <div className="lp-team-shot"><AppMock key={t.view} view={t.view} /></div>
        </div>
      </div>
    </section>
  );
}

function Security() {
  return (
    <section className="lp-sec" aria-labelledby="lp-sec-h">
      <div className="lp-wrap lp-split">
        <div className="lp-panel" aria-hidden="true">
          <div style={{ font: '500 12px/1 var(--font-core)', letterSpacing: '.08em', textTransform: 'uppercase', color: '#9A9A93', marginBottom: 18 }}>Workspace security</div>
          {SECURITY.map(([icon, title, body, state]) => (
            <div key={title} className="lp-sec-row">
              <span className="lp-node-tile" style={{ background: '#2A2A27' }}><Icon name={icon} size={15} color="#FFFFFF" /></span>
              <span className="lp-sec-text"><b>{title}</b><small>{body}</small></span>
              <span className="lp-on">{state}</span>
            </div>
          ))}
        </div>
        <div>
          <div className="lp-eyebrow">Security and control</div>
          <h2 id="lp-sec-h" className="lp-h2" style={{ marginTop: 12 }}>Built for teams that answer to clients</h2>
          <p className="lp-lead" style={{ marginTop: 16 }}>Decide exactly who sees what, and take your data with you whenever you like.</p>
          <ul className="lp-checks">
            {['Two-step verification with backup codes', 'Private boards, and guests limited to one board', 'Invite and reset links that expire', 'Sign-in protection against repeated wrong passwords', 'Payments through Polar, our merchant of record'].map((x) => (
              <li key={x}><Icon name="circle-check" size={18} color="#4E6630" style={{ marginTop: 2 }} />{x}</li>
            ))}
          </ul>
          <a className="lp-link" href="/security">How we keep your data safe <Icon name="arrow-right" size={14} /></a>
        </div>
      </div>
    </section>
  );
}

function GetStarted() {
  return (
    <section className="lp-sec" aria-labelledby="lp-start-h">
      <div className="lp-wrap">
        <div className="lp-start">
          <div>
            <h2 id="lp-start-h" className="lp-h2">Get started easily</h2>
            <p className="lp-body" style={{ marginTop: 14, fontSize: 16 }}>Most teams set up their first board in about a minute, then bring the rest across as they finish what’s in flight.</p>
          </div>
          <div className="lp-rows">
            {START.map((s) => (
              <a key={s.title} className="lp-row" href={s.href}>
                <span className="lp-row-text"><b>{s.title}</b><small>{s.body}</small></span>
                <span className="lp-row-go"><Icon name="arrow-right" size={16} color="#FFFFFF" /></span>
              </a>
            ))}
          </div>
        </div>
      </div>
    </section>
  );
}

function Why() {
  return (
    <section className="lp-sec lp-why" aria-labelledby="lp-why-h">
      <div className="lp-wrap">
        <h2 id="lp-why-h" className="lp-h2" style={{ maxWidth: '20ch', margin: '0 auto' }}>Why projects slip when work is scattered</h2>
        <div className="lp-why-grid">
          {WHY.map(([icon, title, body]) => (
            <div key={title}>
              <span className="lp-why-icon"><Icon name={icon} size={18} color="#3D3D39" /></span>
              <h3>{title}</h3>
              <p className="lp-body">{body}</p>
            </div>
          ))}
        </div>
        <p className="lp-why-close">Taskeni puts the plan, the work and the status in one place, so the update writes itself.</p>
      </div>
    </section>
  );
}

export default function Landing() {
  return (
    <div className="lp">
      <Hero />
      <Facts />
      <AiShowcase />
      <Templates />
      <TeamsBand />
      <Security />
      <GetStarted />
      <Why />
    </div>
  );
}
