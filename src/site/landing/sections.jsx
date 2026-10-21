'use client';

/*
 * Smaller landing sections: a clickable map of everything built in, plain
 * product numbers, and the closing band. The bigger stories (problem, Keni AI, solutions, team
 * analytics) live in their own folders. Sample data only; nothing here is a customer claim.
 */
import { useState } from 'react';
import { AppMock } from '@/site/AppMock';
import { Icon, SIGNUP } from '@/site/ui';
import { TINT, money } from './bits';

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
    <section className="lp-sec lp-sec-tight" data-field="mist" aria-labelledby="lp-built-h">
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

/* ───────── numbers: plain product facts ───────── */

export function Numbers({ pro }) {
  const facts = [
    ['$0', 'for up to 10 members on Free, no card needed'],
    ['5', 'views on every board, on every plan'],
    [money(pro.priceYearly), 'a member a month for Pro, billed yearly'],
    [pro.trialDays ? pro.trialDays + ' days' : 'Free', pro.trialDays ? 'of Pro to try, once per workspace' : 'to start, upgrade any time'],
  ];
  return (
    <section className="lp-sec lp-sec-tight" data-field="mist" aria-labelledby="lp-num-h">
      <div className="lp-wrap">
        <div className="lp-num-head" data-rise="">
          <h2 id="lp-num-h" className="lp-h2">Everything above, at a price small teams can say yes to</h2>
          <span className="lp-num-cta">
            <a className="lp-btn lp-btn-ink" href={SIGNUP}>Get started free</a>
            <a className="lp-btn lp-btn-line" href="/pricing">See pricing</a>
          </span>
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
