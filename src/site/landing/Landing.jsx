'use client';

/*
 * The landing page (taskeni.app/). Idea: Taskeni's quick-add sentence ("Write brief fri 3pm !high
 * @priya") is the page — the hero says it in two words, and the first section is a line you can
 * type into, parsed live by the app's own parser (src/shared/quickAdd.ts) into the task card it
 * becomes. Every later section is a short statement with its proof beside it. Product pictures
 * are crops of the static app mock (src/site/AppMock.jsx) with sample data.
 *
 * Each section is one flat field and says which (data-field); the site nav reads that to take
 * the field's colours as it scrolls past (SiteNav.tsx).
 */
import { useEffect, useMemo, useState, useSyncExternalStore } from 'react';
import { AppMock } from '@/site/AppMock';
import { parseQuickAdd } from '@/shared/quickAdd';
import { SIGNUP } from '@/site/ui';
import './landing.css';

const TRIAL_HREF = `${SIGNUP}?next=${encodeURIComponent('/settings/billing')}`;

/* ───────── live quick add ───────── */

const PEOPLE = [
  { id: 'u_priya', name: 'Priya Raman' },
  { id: 'u_marco', name: 'Marco Ruiz' },
  { id: 'u_dana', name: 'Dana Fisk' },
  { id: 'u_amara', name: 'Amara Cole' },
];
const LABELS = [{ id: 'l_design', name: 'design' }, { id: 'l_launch', name: 'launch' }, { id: 'l_finance', name: 'finance' }, { id: 'l_bug', name: 'bug' }];
const EXAMPLES = ['Call the venue tomorrow 10am @marco', 'Pay invoices every month on the 1st #finance', 'Fix the sign-up redirect !urgent #bug @dana'];
const START = 'Write brief fri 3pm !high @priya';

const noSubscribe = () => () => {};
const localToday = () => {
  const d = new Date();
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
};
const KIND = { date: 'Due', time: 'At', priority: 'Priority', label: 'Label', assignee: 'For', repeat: 'Repeats' };

function TypeIt() {
  const [line, setLine] = useState(START);
  // Today comes from the visitor's clock after hydration; the server renders without dates.
  const today = useSyncExternalStore(noSubscribe, localToday, () => null);
  const parsed = useMemo(() => (today ? parseQuickAdd(line, { today, members: PEOPLE, labels: LABELS }) : null), [line, today]);
  const who = parsed && parsed.assigneeIds.length ? PEOPLE.find((p) => p.id === parsed.assigneeIds[0]) : null;
  const title = parsed ? parsed.title || 'Untitled task' : line;

  return (
    <section className="lp-type" data-field="page" aria-labelledby="lp-type-h">
      <div className="lp-grid">
        <h2 id="lp-type-h" className="lp-sr">Try quick add</h2>
        <div className="lp-type-row" data-ui="" data-rise="">
          <label htmlFor="lp-line" className="lp-sr">Write a task the way you’d say it</label>
          <input id="lp-line" className="lp-type-input" value={line} onChange={(e) => setLine(e.target.value.slice(0, 140))} autoComplete="off" spellCheck="false" />
        </div>
        <div className="lp-type-out">
          <div className="lp-card" data-ui="" data-rise="" style={{ '--i': 1 }} aria-live="polite">
            <div className="lp-card-where"><i aria-hidden="true" />Launch week · To do</div>
            <div className="lp-card-title"><span className="lp-card-check" aria-hidden="true" />{title}</div>
            <div className="lp-chips">
              {parsed && parsed.tokens.length ? parsed.tokens.map((t, i) => (
                <span key={t.kind + t.start + i} className="lp-chip" data-kind={t.kind}><span className="lp-sr">{KIND[t.kind]} </span>{t.display}</span>
              )) : <span className="lp-chip-none">{parsed ? 'Add “tomorrow”, “3pm”, “!high”, “#design” or “@priya”.' : ' '}</span>}
            </div>
            <div className="lp-card-foot">
              <span>{parsed ? (parsed.dueDate ? 'Scheduled' : 'No date yet') : ' '}</span>
              {who ? <span className="lp-av" aria-label={`Assigned to ${who.name}`}>{who.name.split(' ').map((n) => n[0]).join('')}</span> : null}
            </div>
          </div>
          <div className="lp-type-help" data-rise="" style={{ '--i': 2 }}>
            <p className="lp-text">Type your own. Dates, times, priority, labels and people are picked out as you write, and the rest becomes the title.</p>
            {EXAMPLES.map((x) => (
              <button key={x} type="button" className="lp-example" onClick={() => setLine(x)}>{x}</button>
            ))}
          </div>
        </div>
      </div>
    </section>
  );
}

/* ───────── interface crops ───────── */

const ROWS = [
  { title: 'Five views of every board', body: 'Board, List, Table, Calendar and Timeline on every board and every plan. Switch views without losing your place.', pic: { view: 'table', width: 560, ratio: '3 / 2', zoom: 1000, x: 196, y: 36, label: 'Table view of a board' } },
  { title: 'Subtasks and blockers', body: 'Break work down, link what’s waiting on what, and cap how much can be in progress at once.', pic: { view: 'task', width: 380, ratio: '4 / 5', zoom: 940, x: 196, y: 30, label: 'A task with subtasks and a blocked-by link' } },
  { title: 'A timer on every task', body: 'Track time against an estimate. Table view adds up the hours per task and per person.', pic: { view: 'timeline', width: 340, ratio: '1 / 1', zoom: 900, x: 176, y: 118, label: 'Timeline view' } },
  { title: 'Work that comes back on schedule', body: 'Weekly posts and monthly invoices return on their own, with a reminder before each deadline.', pic: { view: 'mytasks', width: 480, ratio: '3 / 2', zoom: 920, x: 180, y: 30, label: 'My tasks, split into overdue, today and upcoming' } },
  { title: 'Guests who see one board', body: 'Clients and freelancers join a single board and nothing else. Private boards stay private.', pic: { view: 'list', width: 380, ratio: '4 / 5', zoom: 880, x: 170, y: 36, label: 'List view of a board' } },
];

function Built() {
  return (
    <section className="lp-built" data-field="sage" aria-labelledby="lp-built-h">
      <div className="lp-grid">
        <div className="lp-built-intro">
          <h2 id="lp-built-h" className="lp-h lp-axis" data-rise="">Built in, not bolted on.</h2>
        </div>
        <div className="lp-rows">
          {ROWS.map((r) => (
            <div key={r.title} className="lp-row">
              <div className="lp-row-text" data-rise="">
                <h3>{r.title}</h3>
                <p className="lp-text">{r.body}</p>
              </div>
              <div className="lp-row-pic" data-rise="" style={{ '--i': 1 }}><Crop {...r.pic} /></div>
            </div>
          ))}
        </div>
      </div>
    </section>
  );
}

/** A window onto the app mock: the mock is drawn `zoom` px wide and shifted by x, y. */
function Crop({ view, width, ratio, zoom, x, y, label }) {
  return (
    <div className="lp-frag" data-ui="" role="img" aria-label={label} style={{ width, aspectRatio: ratio, maxWidth: '100%' }}>
      <div className="lp-frag-inner" style={{ width: zoom, left: -x, top: -y }}>
        <AppMock view={view} />
      </div>
    </div>
  );
}

/* ───────── from sign-up to shipped ───────── */

const STAGES = [
  { time: 'One minute', grow: 1, bg: 'var(--terra)', ink: 'var(--ink)', text: 'First, create a workspace with your email.' },
  { time: 'Two minutes', grow: 2, bg: 'var(--sage)', ink: 'var(--ink)', text: 'Then pick a template. Its lists and labels are ready.' },
  { time: 'Five minutes', grow: 5, bg: 'var(--well-2)', ink: 'var(--ink)', text: 'Next, invite your team by email.' },
  { time: 'Every day after', grow: 40, bg: 'var(--ink)', ink: 'var(--panel)', text: 'After that, add work in plain sentences and watch it move.' },
];

function How() {
  return (
    <section className="lp-how" data-field="page" aria-labelledby="lp-how-h">
      <div className="lp-grid">
        <h2 id="lp-how-h" className="lp-h" data-rise="">From sign-up to shipped</h2>
        <div className="lp-bar" data-ui="" role="list">
          {STAGES.map((s, i) => (
            <div key={s.time} className="lp-seg" role="listitem" data-rise="" style={{ flexGrow: s.grow, flexBasis: 0, background: s.bg, color: s.ink, '--i': i }}>
              <b>{s.time}</b>
              <p>{s.text}</p>
            </div>
          ))}
        </div>
        <div className="lp-steps" aria-hidden="true">
          {STAGES.map((s) => <p key={s.time} style={{ flexGrow: s.grow, flexBasis: 0 }}>{s.text}</p>)}
        </div>
      </div>
    </section>
  );
}

/* ───────── pricing as a sentence ───────── */

const money = (n) => '$' + (Number.isInteger(n) ? n : n.toFixed(2));

function Price({ prices }) {
  const pro = prices.plans.pro;
  return (
    <section className="lp-price" data-field="blush" aria-labelledby="lp-price-h">
      <div className="lp-grid">
        <h2 id="lp-price-h" className="lp-price-line" data-rise="">Pro is <span className="lp-price-fig">{money(pro.priceYearly)}</span> a member, a month.</h2>
        <div className="lp-price-foot">
          <p className="lp-support" data-rise="" style={{ '--i': 1 }}>
            Billed yearly, or {money(pro.priceMonthly)} month to month{pro.trialDays ? `, after a ${pro.trialDays}-day trial` : ''}. Unlimited members and guests, automations, reports, client share links and 300 AI credits per member. Teams of up to 10 can stay on Free.
          </p>
          <div className="lp-price-act" data-rise="" style={{ '--i': 2 }}>
            <a className="lp-btn lp-btn-ink" href={TRIAL_HREF}>{pro.trialDays ? `Start the ${pro.trialDays}-day trial` : 'Choose Pro'}</a>
            <a className="lp-textlink" href="/pricing">Compare Free, Pro and Business</a>
          </div>
        </div>
      </div>
    </section>
  );
}

/* ───────── questions ───────── */

function Questions({ faq }) {
  return (
    <section className="lp-faq" data-field="page" aria-labelledby="lp-faq-h">
      <div className="lp-grid">
        <div className="lp-qa"><h2 id="lp-faq-h" className="lp-faq-h" data-rise="">Before you switch</h2></div>
        {faq.map(([q, a]) => (
          <div key={q} className="lp-qa" data-rise="">
            <h3>{q}</h3>
            <div><p className="lp-text">{a}</p></div>
          </div>
        ))}
      </div>
    </section>
  );
}

/* ───────── page ───────── */

/** Reveals parts below the fold as they arrive; the hero rises once on load. Content is visible without script. */
function useEntrances() {
  useEffect(() => {
    const root = document.documentElement;
    root.classList.add('lp-js');
    const parts = [...document.querySelectorAll('.lp [data-rise]')].filter((el) => el.getBoundingClientRect().top > window.innerHeight * 0.92);
    const hero = [...document.querySelectorAll('.lp-hero-copy')];
    parts.concat(hero).forEach((el) => el.setAttribute('data-wait', ''));
    const raf = requestAnimationFrame(() => requestAnimationFrame(() => hero.forEach((el) => el.removeAttribute('data-wait'))));
    let io = null;
    if ('IntersectionObserver' in window) {
      io = new IntersectionObserver((entries) => entries.forEach((e) => {
        if (!e.isIntersecting) return;
        e.target.removeAttribute('data-wait');
        io.unobserve(e.target);
      }), { rootMargin: '0px 0px -8% 0px', threshold: 0.05 });
      parts.forEach((el) => io.observe(el));
    } else parts.forEach((el) => el.removeAttribute('data-wait'));
    return () => { cancelAnimationFrame(raf); if (io) io.disconnect(); root.classList.remove('lp-js'); };
  }, []);
}

export default function Landing({ prices, faq }) {
  useEntrances();
  return (
    <div className="lp">
      <header className="lp-hero" aria-labelledby="lp-hero-h">
        <div className="lp-hero-field" data-part="top" data-field="page" />
        <div className="lp-hero-field" data-part="bottom" data-field="ink" />
        <div className="lp-hero-copy" data-ink="top">
          <h1 id="lp-hero-h" className="lp-hero-head"><span>Type it.</span><span>Done.</span></h1>
        </div>
        <div className="lp-hero-copy" data-ink="bottom" aria-hidden="true">
          <p className="lp-hero-head"><span>Type it.</span><span>Done.</span></p>
        </div>
        <div className="lp-hero-sub">
          <p className="lp-support">Write a task the way you’d say it. Taskeni sets the date, the owner and the priority, and puts it on your team’s board.</p>
          <a className="lp-btn lp-btn-light" href={SIGNUP}>Get started free</a>
        </div>
      </header>
      <div className="lp-hero-tail" data-field="ink" aria-hidden="true" />
      <TypeIt />
      <Built />
      <How />
      <Price prices={prices} />
      <Questions faq={faq} />
      <section className="lp-close" data-field="sage" aria-labelledby="lp-close-h">
        <div className="lp-grid">
          <h2 id="lp-close-h" className="lp-close-h" data-rise="">Start with<br />one line.</h2>
        </div>
        <div className="lp-grid lp-close-foot">
          <p className="lp-support" data-rise="">Free for up to 10 members, no card needed. Your first board takes about a minute.</p>
          <a className="lp-btn lp-btn-ink" href={SIGNUP} data-rise="" style={{ '--i': 1 }}>Get started free</a>
        </div>
      </section>
    </div>
  );
}
