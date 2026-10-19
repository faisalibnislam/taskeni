'use client';

/*
 * The landing page (taskeni.app/). A product-first layout (the app shown big and early, then
 * one idea per section); look and feel from the app itself: the sage page, white panels with
 * 8px corners, light Geist titles, ink buttons, soft tinted chips, and the app drawn in code
 * with sample data (src/site/AppMock.jsx and sections.jsx). No customer claims anywhere.
 *
 * Order: a dark hero split in two (words left, the app view by view on the right, running off
 * the edge), what
 * every plan includes, how work gets lost between tools, a clickable map of everything built in,
 * the feature showcase (quick add parsed live by the app's own parser), a dark Keni AI band with
 * a working review-then-Apply demo, solutions by team, team analytics, plain-number facts, board
 * templates, security, a pricing teaser, questions, and a dark closing band with the app.
 * Each section says which field it is (data-field) for the site nav.
 */
import { useEffect, useMemo, useRef, useState, useSyncExternalStore } from 'react';
import Image from 'next/image';
import { parseQuickAdd } from '@/shared/quickAdd';
import { Icon, SIGNUP, SIGNIN } from '@/site/ui';
import { AV, Tile, Chip } from './bits';
import { ProblemStory } from './problem/ProblemStory';
import { KeniStory } from './keni/KeniStory';
import { SolutionsStory } from './solutions/SolutionsStory';
import { AnalyticsStory } from './analytics/AnalyticsStory';
import { HeroShot, BuiltIn, Numbers, CloseShot } from './sections';
import './landing.css';

/* ───────── hero ───────── */

function Hero() {
  return (
    <header className="lp-hero lp-dark-top" data-field="split" data-field-narrow="ink" aria-labelledby="lp-hero-h">
      <div className="lp-hero-split">
      <div className="lp-hero-inner">
        <h1 id="lp-hero-h" className="lp-h1" data-rise="" style={{ '--i': 1 }}>
          Your team’s work,<br /><span className="lp-hi">planned and <span className="lp-mark">done.<svg viewBox="0 0 200 24" preserveAspectRatio="none" aria-hidden="true"><path pathLength="1" d="M4 17 C 46 9, 118 5, 196 11" /></svg></span></span>
        </h1>
        <p className="lp-lead" data-rise="" style={{ '--i': 2 }}>One home for every board, deadline and teammate.</p>
        <div className="lp-hero-cta" data-rise="" style={{ '--i': 3 }}>
          <a className="lp-btn lp-btn-sun lp-btn-lg" href={SIGNUP}>Get started free</a>
          <a className="lp-hero-link" href={SIGNIN}>Sign in <Icon name="arrow-right" size={16} /></a>
        </div>
        <ul className="lp-hero-views" aria-label="Views on every board" data-rise="" style={{ '--i': 4 }}>
          {[['columns-3', 'Board'], ['list', 'List'], ['table-2', 'Table'], ['calendar', 'Calendar'], ['calendar-days', 'Timeline']].map(([icon, label]) => (
            <li key={label}><Icon name={icon} size={18} />{label}</li>
          ))}
        </ul>
      </div>
      <div className="lp-hero-shot" data-rise="" style={{ '--i': 5 }}><HeroShot /></div>
      </div>
    </header>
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
  { title: 'Five views of every board', shot: { src: '/brand/showcase/views.png', w: 1800, h: 611, alt: 'The Content calendar board in Board view, with the List, Table, Calendar and Timeline tabs above its columns.' }, zoom: '190%', body: 'Board, List, Table, Calendar and Timeline on every board and every plan. Switch views without losing your place, filters included.' },
  { title: 'Subtasks and blockers', shot: { src: '/brand/showcase/subtasks.png', w: 1720, h: 905, alt: 'A task with two of three subtasks done, blocked by the permissions guide, and 2h 15m tracked of a 4h estimate.' }, zoom: '150%', body: 'Break work down, link what’s waiting on what, and cap how much can be in progress at once, so the board shows what’s really stuck.' },
  { title: 'Timelines and time tracking', shot: { src: '/brand/showcase/timeline.png', w: 1800, h: 721, alt: 'Timeline view: each task a bar across the days, with today marked.' }, zoom: '175%', body: 'See overlaps weeks ahead on the timeline, and track time against an estimate with the built-in timer. Table view adds up the hours.' },
  { title: 'Recurring work and reminders', shot: { src: '/brand/showcase/recurring.png', w: 1120, h: 1229, alt: 'Make this task recurring: weekly on Tuesday at 9:00, with the next five dates listed.' }, fit: 'center', body: 'Weekly posts and monthly invoices come back on their own, with a reminder before each deadline. My tasks gathers everything due.' },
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
            {item.shot ? (
              <div className="lp-show-shot" data-fit={item.fit || 'bleed'} key={item.shot.src} style={item.zoom ? { '--zoom': item.zoom } : undefined}>
                <Image src={item.shot.src} width={item.shot.w} height={item.shot.h} alt={item.shot.alt} sizes="(max-width: 960px) 150vw, 1300px" />
              </div>
            ) : <QuickAdd />}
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

/* ───────── questions ───────── */

function Questions({ faq }) {
  return (
    <section className="lp-sec" data-field="mist" aria-labelledby="lp-faq-h">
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
      <Hero />
      <ProblemStory />
      <BuiltIn />
      <Showcase />
      <KeniStory />
      <SolutionsStory />
      <AnalyticsStory />
      <Numbers pro={pro} />
      <Templates />
      <Questions faq={faq} />
      <CloseShot />
    </div>
  );
}
