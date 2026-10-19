'use client';

/*
 * The landing page's newer sections, after a "product first" layout: a big app window under the
 * hero with a tab per view, a picture of how work gets lost between tools, a clickable map of
 * everything built in, a dark Keni AI band with a working review-then-Apply demo, solutions by
 * team, numbers that are plain product facts, a pricing teaser, and a closing band with the app.
 * Pictures of the app are drawn in code with sample data; nothing here is a customer claim.
 */
import { useEffect, useRef, useState } from 'react';
import { AppMock } from '@/site/AppMock';
import { Icon, SIGNUP } from '@/site/ui';
import { PLANS } from '@/shared/plans';
import { TINT, Tile, Chip, Avatars, Scaled, money, useReducedMotion } from './bits';

/* ───────── team analytics picture (sample data) ───────── */

const HEALTH = [
  ['Product launch', 'At risk', 'melon', ['3 of 6 open are overdue', '1 done in 14 days'], 22],
  ['Customer support', 'Needs attention', 'amber', ['1 of 5 open is overdue', '4 done in 14 days'], 48],
  ['Design studio', 'On track', 'leaf', ['5 done in 14 days', 'nothing overdue'], 71],
];
const WEEKS = [3, 5, 4, 6, 5, 7, 6, 9];
const SCORE = [['12', 'Open now', '9.5'], ['1', 'Overdue', '3'], ['4', 'In progress', '5'], ['18', 'Done', '12'], ['92%', 'On time', '71%'], ['2.4', 'Days to done', '3.8']];
const SIGNALS = [['Work in progress', '2 juggling 6+', 'amber'], ['Unanswered mentions', '3 waiting', 'amber'], ['Scope growth', 'Under control', 'leaf'], ['When work lands', 'Busiest: Thu', 'sage']];

/** Home's team analytics as a picture: board health, velocity, a scorecard and team signals. */
export function AnalyticsPicture() {
  const peak = Math.max(...WEEKS);
  return (
    <div className="lp-ana-grid">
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
          {SCORE.map(([n, label, avg]) => <span key={label}><b>{n}</b><small>{label}</small><em>Team avg {avg}</em></span>)}
        </div>
      </div>
      <div className="lp-ana-panel lp-ana-wide lp-ana-signals">
        {SIGNALS.map(([title, state, tint]) => <span key={title}><b>{title}</b><Chip tint={tint}>{state}</Chip></span>)}
      </div>
    </div>
  );
}

/** The analytics picture inside the app's frame (sidebar and top bar), on a 1120 × 660 canvas. */
function AnalyticsCanvas() {
  const nav = [['house', 'Home', true], ['circle-check', 'My tasks'], ['bell', 'Notifications'], ['message-square', 'Team activity'], ['chart-column', 'Reports']];
  const boards = ['Content calendar', 'Customer support', 'Design studio', 'Product launch', 'Hiring pipeline'];
  return (
    <div className="lp-canvas" aria-hidden="true">
      <aside className="lp-canvas-side">
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img src="/brand/taskeni-logo.svg" alt="" style={{ display: 'block', height: 24, width: 'auto', margin: '4px 6px 14px' }} />
        <span className="lp-canvas-ws"><span>T</span>Taskeni Team</span>
        <small>Taskeni Team</small>
        {nav.map(([icon, label, on]) => <span key={label} className="lp-canvas-nav" data-on={on ? '' : undefined}><Icon name={icon} size={15} />{label}</span>)}
        <small>Boards</small>
        {boards.map((b) => <span key={b} className="lp-canvas-nav"><Icon name="columns-3" size={15} />{b}</span>)}
      </aside>
      <div className="lp-canvas-main">
        <div className="lp-canvas-top">
          <span className="lp-canvas-search"><Icon name="search" size={14} />Search boards and tasks</span>
          <span className="lp-canvas-keni"><span /><b>Ask Keni AI</b></span>
          <span className="lp-canvas-add"><Icon name="plus" size={14} color="#fff" />Add a task</span>
        </div>
        <p className="lp-canvas-label">Team analytics <span>for</span> <span className="lp-canvas-pill"><Icon name="columns-3" size={12} />All boards</span></p>
        <AnalyticsPicture />
      </div>
    </div>
  );
}

/* ───────── hero: the app, view by view ───────── */

const SHOTS = [
  { id: 'board', label: 'Board', icon: 'columns-3', view: 'board', caption: 'Board view: lists as columns, cards that carry the whole task.' },
  { id: 'timeline', label: 'Timeline', icon: 'calendar-days', view: 'timeline', caption: 'Timeline: see overlaps weeks ahead and drag dates into place.' },
  { id: 'table', label: 'Table', icon: 'table-2', view: 'table', caption: 'Table: sort and edit every field, with hours that add up.' },
  { id: 'analytics', label: 'Team analytics', icon: 'chart-column', caption: 'Team analytics on Home: which boards slip and why, pace, and who needs a hand.' },
  { id: 'home', label: 'Home', icon: 'house', view: 'home', caption: 'Home: what’s yours, what’s late and what’s next, the moment you sign in.' },
  { id: 'my', label: 'My tasks', icon: 'circle-check', view: 'mytasks', caption: 'My tasks: everything assigned to you, grouped by when it’s due.' },
];

export function HeroShot() {
  const [tab, setTab] = useState(0);
  const [auto, setAuto] = useState(true);
  const [hover, setHover] = useState(false);
  const reduce = useReducedMotion();
  const running = auto && !hover && !reduce;
  const tabsRef = useRef(null);
  // Keep the active tab visible when the row scrolls sideways (phones), without moving the page.
  useEffect(() => {
    const row = tabsRef.current;
    const btn = row && row.children[tab];
    if (row && btn && row.scrollWidth > row.clientWidth) row.scrollTo({ left: btn.offsetLeft - (row.clientWidth - btn.offsetWidth) / 2, behavior: reduce ? 'auto' : 'smooth' });
  }, [tab, reduce]);
  useEffect(() => {
    if (!running) return undefined;
    const t = setTimeout(() => setTab((i) => (i + 1) % SHOTS.length), 6500);
    return () => clearTimeout(t);
  }, [running, tab]);
  const pick = (i) => { setAuto(false); setTab(i); };
  const onKey = (e) => {
    if (e.key !== 'ArrowRight' && e.key !== 'ArrowLeft') return;
    e.preventDefault();
    const next = (tab + (e.key === 'ArrowRight' ? 1 : SHOTS.length - 1)) % SHOTS.length;
    pick(next);
    document.getElementById(`lp-shot-${next}`)?.focus();
  };
  const s = SHOTS[tab];
  return (
    <section className="lp-shot lp-dark-top" data-field="ink" aria-label="Taskeni, view by view" onMouseEnter={() => setHover(true)} onMouseLeave={() => setHover(false)}>
      <div className="lp-wrap">
        <div className="lp-shot-tabs" role="tablist" aria-label="Views" onKeyDown={onKey} ref={tabsRef} data-rise="">
          {SHOTS.map((x, i) => (
            <button key={x.id} id={`lp-shot-${i}`} type="button" role="tab" className="lp-shot-tab" aria-selected={tab === i} aria-controls="lp-shot-panel" tabIndex={tab === i ? 0 : -1} onClick={() => pick(i)}>
              <Icon name={x.icon} size={15} />{x.label}
              {tab === i && running ? <i className="lp-shot-progress" key={'p' + tab} /> : null}
            </button>
          ))}
        </div>
        <div id="lp-shot-panel" role="tabpanel" aria-labelledby={`lp-shot-${tab}`} className="lp-shot-frame" data-rise="" style={{ '--i': 1 }}>
          <div className="lp-window lp-shot-window" data-ui="" key={s.id}>
            {s.view ? <AppMock view={s.view} /> : <Scaled><AnalyticsCanvas /></Scaled>}
          </div>
        </div>
        <p className="lp-shot-caption" aria-live="polite">{s.caption}</p>
      </div>
    </section>
  );
}

/* ───────── the problem: work lost between tools ───────── */

const SCATTER = [
  { icon: 'message-square', tint: 'blue', from: 'Chat', text: 'Can someone send the latest brief?', x: 2, y: 4 },
  { icon: 'table-2', tint: 'leaf', from: 'Spreadsheet', text: 'Q4 plan v7 FINAL (2).xlsx', x: 14, y: 30 },
  { icon: 'mail', tint: 'amber', from: 'Email', text: 'Re: Re: Fwd: launch date?', x: 0, y: 56 },
  { icon: 'message-square', tint: 'blue', from: 'Chat', text: '@Dana is this still blocked?', x: 12, y: 80 },
  { icon: 'file-text', tint: 'lilac', from: 'Docs', text: 'Meeting notes: action items', x: 30, y: 14 },
  { icon: 'folder', tint: 'sage', from: 'Drive', text: 'Hours tracker (copy)', x: 28, y: 66 },
];
const WHY = [
  ['layout-grid', 'Tasks live in five different tools', 'Requests arrive in chat, plans sit in a spreadsheet and files in a drive. Nobody is sure which list is the real one.'],
  ['calendar', 'No one sees the deadlines', 'Dates live in people’s heads and calendars, so overlaps and late work show up when it’s too late to move them.'],
  ['message-square', 'Status updates eat the week', 'Every Friday someone chases the team for updates and pastes them into a report that’s out of date by Monday.'],
];

export function Problem() {
  return (
    <section className="lp-sec" data-field="page" aria-labelledby="lp-why-h">
      <div className="lp-wrap">
        <div className="lp-center-head" data-rise="">
          <p className="lp-label">Why projects slip</p>
          <h2 id="lp-why-h" className="lp-h2">Work gets lost between tools</h2>
          <p className="lp-lead">Requests in chat, plans in a spreadsheet, files in a drive. Taskeni pulls them onto one board, so the plan, the work and the status live together.</p>
        </div>
        <div className="lp-gather" aria-hidden="true" data-rise="" style={{ '--i': 1 }}>
          <svg className="lp-gather-lines" viewBox="0 0 1000 420" preserveAspectRatio="none">
            {SCATTER.map((c) => <path key={c.text} pathLength="1" className="lp-flow-line" d={`M ${c.x * 10 + 250} ${c.y * 4.2 + 26} C 560 ${c.y * 4.2 + 26}, 560 210, 640 210`} />)}
          </svg>
          {SCATTER.map((c, i) => (
            <div key={c.text} className="lp-scrap" style={{ left: c.x + '%', top: c.y + '%', '--i': i }}>
              <Tile icon={c.icon} tint={c.tint} size={26} />
              <span><small>{c.from}</small>{c.text}</span>
            </div>
          ))}
          <div className="lp-gather-board">
            <div className="lp-gather-head">
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img src="/brand/taskeni-mark.svg" alt="" width={22} height={22} />
              <b>Q4 launch</b><Chip tint="leaf">One board</Chip>
            </div>
            {[['Send the latest brief', 'MR', 'Today', 'amber'], ['Confirm the launch date', 'DF', 'Fri', 'sage'], ['Unblock pricing page', 'PR', 'Overdue', 'melon'], ['Action items from Monday', 'AC', 'Next week', 'sage']].map(([t, who, due, tint]) => (
              <div key={t} className="lp-gather-task"><span>{t}</span><Chip tint={tint}>{due}</Chip><Avatars who={[who]} /></div>
            ))}
          </div>
        </div>
        <div className="lp-why-grid lp-why-left">
          {WHY.map(([icon, title, body], i) => (
            <div key={title} data-rise="" style={{ '--i': i + 2 }}>
              <Tile icon={icon} tint="sage" size={36} />
              <h3>{title}</h3>
              <p className="lp-body">{body}</p>
            </div>
          ))}
        </div>
      </div>
    </section>
  );
}

/* ───────── everything built in: a clickable map ───────── */

const BUILT = [
  { icon: 'columns-3', name: 'Five views', body: 'Board, List, Table, Calendar and Timeline on every board and every plan. Switch views without losing your place, filters included.', href: '/features/views', module: 'blue' },
  { icon: 'keni-ai', name: 'Keni AI', body: 'Ask about your work, catch up on what changed, summarise the week, or turn notes into tasks. Nothing changes until you review it and click Apply.', href: '/features/ai', module: 'amber' },
  { icon: 'chart-column', name: 'Team analytics', body: 'Board health with the reasons, pace and backlog, where work waits, on-time rate, and a scorecard for every person, right on Home.', href: '#lp-ana-h', module: 'leaf' },
  { icon: 'clock', name: 'Time tracking', body: 'A timer on every task, estimates next to the hours, and totals that add up in Table view.', href: '/features/time-tracking', module: 'melon' },
  { icon: 'circle-check', name: 'Subtasks & blockers', body: 'Break work down and link what’s waiting on what, so the board shows what’s really stuck.', href: '/features/tasks' },
  { icon: 'repeat', name: 'Recurring tasks', body: 'Weekly posts and monthly invoices come back on their own schedule.', href: '/features/planning' },
  { icon: 'bell', name: 'Reminders', body: 'A nudge before each deadline, and notifications that stay quiet until they matter.', href: '/features/notifications' },
  { icon: 'zap', name: 'Automations', body: 'Simple rules for a board: when something happens to a task, do up to three things. On Pro and Business.', href: '/features/automations' },
  { icon: 'file-text', name: 'Reports', body: 'Cycle time, throughput and the overdue trend, with CSV download. On Pro and Business.', href: '/features/reports' },
  { icon: 'link', name: 'Share links', body: 'A read-only link to a board for clients, no sign-in needed. On Pro and Business.', href: '/features/client-sharing' },
  { icon: 'users', name: 'Guests', body: 'Invite clients and freelancers to one board. They see nothing else.', href: '/features/client-sharing' },
  { icon: 'sliders-horizontal', name: 'Custom fields', body: 'Add the fields your work needs, then sort and filter by them in Table view.', href: '/features/tasks' },
  { icon: 'plug', name: 'Slack & GitHub', body: 'Create tasks from Slack and link pull requests that close tasks when they merge.', href: '/features/integrations' },
  { icon: 'bot', name: 'MCP server', body: 'Let your own AI tools read and update Taskeni through the Model Context Protocol.', href: '/features/mcp' },
  { icon: 'search', name: 'Search', body: '⌘K across boards, tasks and comments. With Keni AI on, it finds things by meaning too.', href: '/features/ai' },
  { icon: 'smartphone', name: 'iPhone & Mac apps', body: 'Built and coming soon to the App Store, with widgets, Siri and offline quick add.', href: '/features/apps' },
];

export function BuiltIn() {
  const [pick, setPick] = useState(0);
  const item = BUILT[pick];
  return (
    <section className="lp-sec lp-sec-tight" data-field="page" aria-labelledby="lp-built-h">
      <div className="lp-wrap">
        <div className="lp-center-head" data-rise="">
          <p className="lp-label">All in one place</p>
          <h2 id="lp-built-h" className="lp-h2">Everything your team needs, already built in</h2>
          <p className="lp-lead">No add-ons to buy and no extra apps to connect. Pick anything below to see what it does.</p>
        </div>
        <div className="lp-built" data-rise="" style={{ '--i': 1 }}>
          {BUILT.map((b, i) => (
            <button key={b.name} type="button" className="lp-built-item" data-module={b.module ? '' : undefined} aria-pressed={pick === i} onClick={() => setPick(i)}
              style={b.module ? { '--tint': TINT[b.module][0], '--ink-t': TINT[b.module][1] } : undefined}>
              <span className="lp-built-ic">{b.icon === 'keni-ai' ? <img src="/brand/keni-ai-mark.svg" alt="" width={22} height={22} /> : <Icon name={b.icon} size={b.module ? 22 : 18} />}</span>
              <span className="lp-built-name">{b.name}</span>
              {b.module ? <span className="lp-built-blurb">{b.body}</span> : null}
            </button>
          ))}
        </div>
        <div className="lp-built-detail" aria-live="polite" data-rise="" style={{ '--i': 2 }}>
          <span className="lp-built-ic lp-built-ic-ink">{item.icon === 'keni-ai' ? <img src="/brand/keni-ai-mark.svg" alt="" width={22} height={22} /> : <Icon name={item.icon} size={20} color="#fff" />}</span>
          <span className="lp-built-text"><b>{item.name}</b><span>{item.body}</span></span>
          <a className="lp-link" href={item.href}>Learn more <Icon name="arrow-right" size={14} /></a>
        </div>
      </div>
    </section>
  );
}

/* ───────── Keni AI band, with a working review-then-Apply demo ───────── */

const ASKS = [
  {
    q: 'What’s overdue on the Q4 launch?',
    a: 'Three tasks on Q4 launch are past their date. The pricing page is the oldest, four days late, and it’s blocking the launch email.',
    changes: [],
    cites: ['TSK-278 Pricing page FAQ', 'TSK-273 Permissions guide', 'TSK-274 Launch email'],
  },
  {
    q: 'Move my overdue tasks to Friday',
    a: 'Here’s what I’d change. Nothing happens until you click Apply.',
    changes: ['Pricing page FAQ: due date → Fri', 'Permissions guide rewrite: due date → Fri', 'Onboarding checklist copy: due date → Fri'],
    cites: [],
  },
  {
    q: 'Turn these notes into tasks',
    a: 'From your meeting notes, I’d add these to Content calendar.',
    changes: ['Add “Draft the October newsletter” for Marco, due Tue', 'Add “Collect launch screenshots” for Priya, due Wed', 'Add “Book the venue” for Dana, due Thu 10:00'],
    cites: [],
  },
];
const KENI_CARDS = [
  ['Ask Keni AI', 'Press ⌘J and ask in plain words about any work you can see.'],
  ['Catch me up', 'What changed on your boards since you were last here, with links to each task.'],
  ['Summarise', 'A one-paragraph summary of the week, ready for the Friday update.'],
  ['Quick add in plain words', 'Dates, people, priority and labels picked out as you type.'],
  ['Search by meaning', 'Find the task you meant, even when you don’t remember its words.'],
  ['Off until you turn it on', 'Owners decide. Nothing from your workspace is sent before that.'],
];

export function KeniBand() {
  const [ask, setAsk] = useState(1);
  const [state, setState] = useState('review'); // review | applied
  const x = ASKS[ask];
  const choose = (i) => { setAsk(i); setState('review'); };
  return (
    <section className="lp-keni" data-field="ink" aria-labelledby="lp-keni-h">
      <div className="lp-wrap">
        <div className="lp-center-head lp-keni-head" data-rise="">
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src="/brand/keni-ai-mark.svg" alt="" width={56} height={56} className="lp-keni-mark" />
          <h2 id="lp-keni-h" className="lp-h2">Keni AI knows your work, and waits for your OK</h2>
          <p className="lp-lead">Ask in plain words. Keni AI reads only what you can see, proposes changes, and changes nothing until you click Apply. One Undo reverts the whole batch.</p>
        </div>
        <div className="lp-keni-demo" data-rise="" style={{ '--i': 1 }}>
          <div className="lp-keni-asks" role="group" aria-label="Try a question">
            <span className="lp-keni-label">Try asking</span>
            {ASKS.map((a, i) => (
              <button key={a.q} type="button" className="lp-keni-ask" aria-pressed={ask === i} onClick={() => choose(i)}>
                <Icon name="sparkles" size={15} />{a.q}
              </button>
            ))}
          </div>
          <div className="lp-keni-panel" aria-live="polite">
            <div className="lp-keni-q"><Avatars who={['DF']} /><span>{x.q}</span></div>
            <div className="lp-keni-a">
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img src="/brand/keni-ai-mark.svg" alt="" width={26} height={26} />
              <div>
                <p>{x.a}</p>
                {x.cites.length ? <div className="lp-chips lp-keni-cites">{x.cites.map((c) => <span key={c} className="lp-keni-cite">{c}</span>)}</div> : null}
                {x.changes.length ? (
                  <div className="lp-keni-changes">
                    {x.changes.map((c) => (
                      <span key={c} className="lp-keni-change" data-done={state === 'applied' ? '' : undefined}>
                        <Icon name={state === 'applied' ? 'circle-check' : 'pencil'} size={15} />{c}
                      </span>
                    ))}
                    <span className="lp-keni-actions">
                      {state === 'review'
                        ? <button type="button" className="lp-btn lp-btn-keni lp-btn-sm" onClick={() => setState('applied')}>Apply {x.changes.length} changes</button>
                        : <><span className="lp-keni-done"><Icon name="check" size={15} />Applied</span><button type="button" className="lp-btn lp-btn-ghost lp-btn-sm" onClick={() => setState('review')}>Undo</button></>}
                    </span>
                  </div>
                ) : null}
              </div>
            </div>
          </div>
        </div>
        <div className="lp-keni-cards">
          {KENI_CARDS.map(([t, b], i) => (
            <div key={t} className="lp-keni-card" data-rise="" style={{ '--i': i % 3 }}>
              <b>{t}</b><span>{b}</span>
            </div>
          ))}
        </div>
        <a className="lp-link lp-keni-link" href="/features/ai">How Keni AI works <Icon name="arrow-right" size={14} /></a>
      </div>
    </section>
  );
}

/* ───────── solutions by team ───────── */

const TEAMS = [
  { id: 'pm', label: 'Project management', icon: 'columns-3', view: 'board', href: '/features', link: 'See every feature', title: 'Every project on one board', body: 'Lists as columns, cards that carry the whole task, and a completion list that closes work for you.', points: ['A done list that closes tasks for you', 'Limits on how much is in progress', 'Subtasks and blocked-by links'] },
  { id: 'mkt', label: 'Marketing', icon: 'megaphone', view: 'timeline', href: '/teams/marketing', link: 'Taskeni for marketing', title: 'Campaigns that land on time', body: 'Plan launches on a timeline and let the routine work schedule itself, with reminders before every deadline.', points: ['Launch timeline that shows overlaps', 'Recurring posts with reminders', 'A content calendar by publish date'] },
  { id: 'dev', label: 'Development', icon: 'code', view: 'table', href: '/teams/development', link: 'Taskeni for development', title: 'Sprints without the spreadsheet', body: 'Estimates, time tracked and blockers in one table, and GitHub links that close tasks when pull requests merge.', points: ['Estimates and hours side by side', 'Pull requests linked to the task', 'A ready-made sprint board'] },
  { id: 'design', label: 'Design', icon: 'palette', view: 'task', href: '/teams/design', link: 'Taskeni for design', title: 'Reviews that actually close', body: 'Feedback, files and approvals stay on the task, with reviewers tagged by name and clients as guests.', points: ['Files and feedback on the task', 'Reviewers tagged by name', 'Clients invited as guests'] },
  { id: 'agency', label: 'Agencies', icon: 'briefcase', view: 'list', href: '/teams/agencies', link: 'Taskeni for agencies', title: 'Client work, kept separate', body: 'One board per client, guests limited to their own board, and time tracking for billable hours.', points: ['A board per client', 'Guests see only their board', 'Share links and billable hours'] },
];

export function Solutions() {
  const [tab, setTab] = useState(0);
  const t = TEAMS[tab];
  const onKey = (e) => {
    if (e.key !== 'ArrowRight' && e.key !== 'ArrowLeft') return;
    e.preventDefault();
    const next = (tab + (e.key === 'ArrowRight' ? 1 : TEAMS.length - 1)) % TEAMS.length;
    setTab(next);
    document.getElementById(`lp-team-${next}`)?.focus();
  };
  return (
    <section className="lp-sec" data-field="page" aria-labelledby="lp-teams-h">
      <div className="lp-wrap">
        <div className="lp-center-head" data-rise="">
          <p className="lp-label">Solutions</p>
          <h2 id="lp-teams-h" className="lp-h2">One workspace for every team</h2>
        </div>
        <div className="lp-pills" role="tablist" aria-label="Teams" onKeyDown={onKey} data-rise="" style={{ '--i': 1 }}>
          {TEAMS.map((x, i) => (
            <button key={x.id} id={`lp-team-${i}`} type="button" role="tab" className="lp-pill-tab" aria-selected={tab === i} aria-controls="lp-team-panel" tabIndex={tab === i ? 0 : -1} onClick={() => setTab(i)}>
              <Icon name={x.icon} size={15} />{x.label}
            </button>
          ))}
        </div>
        <div id="lp-team-panel" role="tabpanel" aria-labelledby={`lp-team-${tab}`} className="lp-sol" data-rise="" style={{ '--i': 2 }}>
          <div className="lp-sol-text" key={t.id}>
            <span className="lp-tile lp-tile-ink"><Icon name={t.icon} size={18} color="#FFFFFF" /></span>
            <h3>{t.title}</h3>
            <p className="lp-body">{t.body}</p>
            <ul className="lp-checks">{t.points.map((p) => <li key={p}><Icon name="circle-check" size={18} color="#4F6A2E" style={{ marginTop: 2 }} />{p}</li>)}</ul>
            <a className="lp-link" href={t.href}>{t.link} <Icon name="arrow-right" size={14} /></a>
          </div>
          <div className="lp-sol-shot"><div className="lp-window" data-ui="" key={t.view}><AppMock view={t.view} /></div></div>
        </div>
      </div>
    </section>
  );
}

/* ───────── numbers: plain product facts ───────── */

export function Numbers({ pro }) {
  const facts = [
    ['$0', 'for up to 10 members on Free, no card needed'],
    ['5', 'views on every board, on every plan'],
    [money(pro.priceYearly), 'a member a month for Pro, billed yearly'],
    [pro.trialDays ? pro.trialDays + ' days' : 'Free', pro.trialDays ? 'of Pro to try, once per workspace' : 'to start, upgrade any time'],
  ];
  return (
    <section className="lp-sec lp-sec-tight" data-field="page" aria-labelledby="lp-num-h">
      <div className="lp-wrap">
        <div className="lp-num-head" data-rise="">
          <h2 id="lp-num-h" className="lp-h2">Everything above, at a price small teams can say yes to</h2>
          <a className="lp-btn lp-btn-ink" href={SIGNUP}>Get started free</a>
        </div>
        <div className="lp-num">
          {facts.map(([n, label], i) => (
            <div key={label} data-rise="" style={{ '--i': i }}><b>{n}</b><span>{label}</span></div>
          ))}
        </div>
      </div>
    </section>
  );
}

/* ───────── pricing teaser ───────── */

export function PricingTeaser({ prices }) {
  const plans = ['free', 'pro', 'business'].map((id) => ({ ...PLANS[id], live: id === 'free' ? null : prices.plans[id] }));
  return (
    <section className="lp-sec lp-sec-tight" data-field="page" aria-labelledby="lp-price-h">
      <div className="lp-wrap">
        <div className="lp-center-head" data-rise="">
          <p className="lp-label">Pricing</p>
          <h2 id="lp-price-h" className="lp-h2">Start free. Upgrade when the team grows.</h2>
        </div>
        <div className="lp-plans">
          {plans.map((p, i) => (
            <div key={p.id} className="lp-plan" data-pop={p.id === 'pro' ? '' : undefined} data-rise="" style={{ '--i': i }}>
              <span className="lp-ana-row"><b className="lp-plan-name">{p.name}</b>{p.id === 'pro' && p.live && p.live.trialDays ? <Chip tint="leaf">{p.live.trialDays}-day trial</Chip> : null}</span>
              <span className="lp-plan-price">{p.live ? money(p.live.priceYearly) : '$0'}<small>{p.live ? 'a member a month, billed yearly' : p.memberLimit ? 'for up to ' + p.memberLimit + ' members' : ''}</small></span>
              <p className="lp-body">{p.tagline}</p>
              <ul className="lp-plan-list">{p.highlights.slice(0, 5).map((h) => <li key={h}><Icon name="check" size={15} color="#4F6A2E" />{h}</li>)}</ul>
              <a className={'lp-btn ' + (p.id === 'pro' ? 'lp-btn-ink' : 'lp-btn-line')} href={p.id === 'free' ? SIGNUP : '/pricing'}>{p.id === 'free' ? 'Get started free' : 'See ' + p.name}</a>
            </div>
          ))}
        </div>
        <p className="lp-plans-foot" data-rise=""><a className="lp-link" href="/pricing">Compare every plan <Icon name="arrow-right" size={14} /></a><a className="lp-link" href="/compare">Taskeni vs Trello, Asana, ClickUp and more <Icon name="arrow-right" size={14} /></a></p>
      </div>
    </section>
  );
}

/* ───────── closing band, with the app ───────── */

export function CloseShot() {
  return (
    <section className="lp-close lp-close-shot" data-field="ink" aria-labelledby="lp-close-h">
      <div className="lp-wrap">
        <div className="lp-center-head" data-rise="">
          <h2 id="lp-close-h" className="lp-h2">One place for your team to plan, track and ship</h2>
          <div className="lp-close-act">
            <a className="lp-btn lp-btn-light" href={SIGNUP}>Get started free</a>
            <a className="lp-btn lp-btn-ghost" href="/contact">Talk to us</a>
          </div>
          <p className="lp-close-note">Free for up to 10 members, no card needed. Paid plans are billed through Polar.</p>
        </div>
        <div className="lp-close-frame" data-rise="" style={{ '--i': 1 }}>
          <div className="lp-window" data-ui=""><AppMock view="board" /></div>
        </div>
      </div>
    </section>
  );
}
