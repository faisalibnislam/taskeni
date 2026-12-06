'use client';

/*
 * The home page (variant B, made the default 2026-12-06): the home page's content laid out after
 * teamtailor.com's section rhythm, in Taskeni's own palette, type and product mocks. Nothing of
 * Teamtailor's is reused: no text, logos, photos or illustrations. Where their page shows customer
 * logos, testimonials, ratings and certifications, this one shows things that are true of Taskeni
 * (the tools it works with, a statement about the product, the real security points
 * from src/site/content/legal/security.md, the team pages).
 *
 * Order: full-bleed hero card → "works with" strip → centred intro with four stage tabs over a
 * product window → large statement → sticky feature list beside stacked cards → Requests →
 * security card → horizontal team cards → Everything else, Pricing, Common questions → closing card.
 * The top bar and footer are the site's own (src/site/SiteNav.tsx, SiteFooter.tsx, frame.css).
 *
 * Requests, "Everything else", Pricing and Common questions come from ../home/Home.jsx;
 * tailor.css (.tl-home) sets their spacing and type to match this page.
 */
import { useEffect, useRef, useState } from 'react';
import { Icon, SIGNUP } from '@/site/ui';
import { Scaled, useReducedMotion } from '../bits';
import { BrandIcon } from '@/app-view/features/settings/BrandIcon';
import { AccountCard, BoardScreen, Cropped, DesktopWindow, HomeScreen, IPadScreen, KeniOffCard, PhoneScreen, RolesCard, SecurityScreen, TaskScreen, ViewScreen } from '../home/AppScreens';
import { TeamScreen } from '../home/TeamScreen';
import { PEOPLE } from '../home/data';
import { Inflow, More, Pricing, Questions } from '../home/Home';
import '@/styles/keni.css';
import './tailor.css';

/* ───────── hero: one large dark card, the product as the picture, the words bottom left ───────── */

function Hero() {
  return (
    <section className="tl-hero" aria-labelledby="tl-h1">
      <div className="tl-hero-card">
        <div className="tl-hero-media" aria-hidden="true">
          <div className="tl-hero-win">
            <div className="tl-shot"><Scaled width={1440} height={900}><BoardScreen /></Scaled></div>
            <div className="tl-hero-phone"><Scaled width={300} height={620}><PhoneScreen /></Scaled></div>
          </div>
        </div>
        <div className="tl-hero-copy">
          <h1 id="tl-h1" className="tl-h1 tl-h1-hero"><span>For teams that get</span> <span>things done.</span></h1>
          <p className="tl-hero-side">Boards, five views and Keni AI, on every screen. Free for up to 10 members.</p>
        </div>
      </div>
    </section>
  );
}

/* ───────── works with: a row of the tools Taskeni connects to (in place of customer logos) ───────── */

const WORKS_WITH = [
  ['brand', 'slack', 'Slack'], ['brand', 'github', 'GitHub'], ['brand', 'claude', 'Claude'], ['brand', 'chatgpt', 'ChatGPT'],
  ['brand', 'cursor', 'Cursor'], ['icon', 'mail', 'Email to task'], ['icon', 'calendar-days', 'Calendar feeds'], ['brand', 'webhooks', 'Webhooks'],
];
/** Colour tiles for the two entries that are Taskeni features rather than another company's logo. */
const TILE = { mail: '#2F6FEB', 'calendar-days': '#E5484D' };

function Logos() {
  return (
    <section className="tl-logos" aria-label="Works with">
      <ul>
        {WORKS_WITH.map(([kind, id, name]) => (
          <li key={name}>{kind === 'brand' ? <BrandIcon kind={id} size={26} /> : <span className="tl-logo-tile" style={{ background: TILE[id] }}><Icon name={id} size={15} /></span>}<span>{name}</span></li>
        ))}
      </ul>
    </section>
  );
}

/* ───────── intro: centred heading, two buttons, four stage tabs over the product ───────── */

const STAGES = [
  { tint: 'yellow', label: 'Plan', line: 'Lay the work out on a board', view: 'Board' },
  { tint: 'blue', label: 'Track', line: 'Sort it all in a table', view: 'Table' },
  { tint: 'green', label: 'Schedule', line: 'See the month at a glance', view: 'Calendar' },
  { tint: 'peach', label: 'Deliver', line: 'Line up what ships when', view: 'Timeline' },
];
const STAGE_MS = 6000;

function Intro() {
  const ref = useRef(null);
  const reduce = useReducedMotion();
  const [i, setI] = useState(0);
  const [hold, setHold] = useState(false);
  const [on, setOn] = useState(false);
  useEffect(() => {
    const el = ref.current;
    if (!el || typeof IntersectionObserver === 'undefined') return undefined;
    const io = new IntersectionObserver(([e]) => setOn(e.isIntersecting));
    io.observe(el);
    return () => io.disconnect();
  }, []);
  const playing = on && !reduce && !hold;
  useEffect(() => {
    if (!playing) return undefined;
    const id = setTimeout(() => setI((x) => (x + 1) % STAGES.length), STAGE_MS);
    return () => clearTimeout(id);
  }, [playing, i]);
  const s = STAGES[i];
  return (
    <section className="tl-pad" aria-labelledby="tl-intro-h" ref={ref}>
      <div className="tl-panel tl-intro">
        <div className="tl-intro-head">
          <h2 id="tl-intro-h" className="tl-h2">The task manager behind work that ships</h2>
          <p className="tl-lead">Plan on a board, then switch to a list, table, calendar or timeline. The same tasks in every view.</p>
          <div className="tl-ctas">
            <a href={SIGNUP} className="tl-btn tl-btn-sun">Start free</a>
            <a href="/features" className="tl-btn tl-btn-plain">See all features</a>
          </div>
        </div>
        <div className="tl-stages" role="tablist" aria-label="Views" onPointerEnter={() => setHold(true)} onPointerLeave={() => setHold(false)}>
          {STAGES.map((st, k) => (
            <button key={st.label} type="button" role="tab" aria-selected={k === i} aria-controls="tl-stage-shot" className="tl-stage" onClick={() => setI(k)}>
              <span className="tl-chip" style={{ background: `var(--tint-${st.tint}-bg)`, color: `var(--tint-${st.tint}-fg)` }}>{st.label}</span>
              <span className="tl-stage-line">{st.line}</span>
              <i className="tl-stage-bar" aria-hidden="true">{k === i && playing ? <b style={{ animationDuration: STAGE_MS + 'ms' }} /> : null}</i>
            </button>
          ))}
        </div>
        <div className="tl-intro-shot" id="tl-stage-shot" role="tabpanel">
          <div key={s.view} className="tl-fade">
            <DesktopWindow label={`Taskeni's ${s.view} view of a board`}>{s.view === 'Board' ? <BoardScreen /> : <ViewScreen view={s.view} />}</DesktopWindow>
          </div>
        </div>
      </div>
    </section>
  );
}

/* ───────── statement: one large paragraph, the end lit in the brand tints ───────── */

function Statement() {
  return (
    <section className="tl-statement" aria-label="What Taskeni is for">
      <p className="tl-big">
        Most teams don’t need another tool to manage. They need one place where the work is clear:{' '}
        <span className="tl-w1">who’s on it,</span> <span className="tl-w2">what’s next,</span> <span className="tl-w3">and when it ships.</span>
      </p>
      <div className="tl-demo">
        <div className="tl-demo-shot" aria-hidden="true"><Scaled width={1440} height={900}><HomeScreen /></Scaled></div>
        <a href="/demo" className="tl-demo-btn"><span className="tl-demo-play" aria-hidden="true"><svg width="14" height="14" viewBox="0 0 24 24"><path d="M7 4v16l13-8z" fill="currentColor" /></svg></span>Try the live demo</a>
      </div>
    </section>
  );
}

/* ───────── features: a sticky list on the left, a tall card per feature on the right ───────── */

function KeniChat() {
  return (
    <div className="tl-keni" aria-hidden="true">
      <div className="tl-keni-head">
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img src="/brand/keni-ai-mark.svg" alt="" width={20} height={20} />Keni AI
      </div>
      <div className="tl-keni-me">What changed on Website relaunch since Monday?</div>
      <div className="tl-keni-ai">
        <p>Three things moved:</p>
        <ul>
          <li><b>Hero animation</b> went to Review. Priya asked for a slower ease.</li>
          <li><b>Pricing page table</b> is blocked by the plan copy.</li>
          <li><b>App Store screenshots</b> slipped to Monday.</li>
        </ul>
        <div className="tl-keni-acts"><span>Move due date to Fri</span><span>Ping Marco</span></div>
      </div>
      <div className="tl-keni-input">Ask about your boards…<Icon name="arrow-up" size={14} /></div>
    </div>
  );
}

const FEATURES = [
  { id: 'keni', title: 'Keni AI', line: 'Catches you up, suggests changes, waits for your OK.', href: '/features/ai',
    media: <div className="tl-card tl-card-sun"><KeniChat /></div> },
  { id: 'apps', title: 'Native apps', line: 'Mac, iPhone and iPad, synced with the web.', href: '/download',
    media: <div className="tl-card tl-card-ink"><div className="tl-apps"><div className="tl-apps-ipad"><Scaled width={1440} height={1000}><IPadScreen /></Scaled></div><div className="tl-apps-phone"><Scaled width={300} height={620}><PhoneScreen /></Scaled></div></div></div> },
  { id: 'team', title: 'Team monitoring', line: 'See who’s stretched and what’s slipping, without asking.', href: '/features/team-monitoring',
    media: <div className="tl-card tl-card-blue"><div className="tl-team"><TeamScreen initial={{ tab: 'people' }} label="Taskeni's Team monitoring page, with sample people and numbers" /></div></div> },
];

function Features() {
  const [active, setActive] = useState(0);
  const refs = useRef([]);
  useEffect(() => {
    if (typeof IntersectionObserver === 'undefined') return undefined;
    const io = new IntersectionObserver((entries) => {
      for (const e of entries) if (e.isIntersecting) setActive(Number(e.target.dataset.i));
    }, { rootMargin: '-45% 0px -45% 0px' });
    refs.current.forEach((el) => el && io.observe(el));
    return () => io.disconnect();
  }, []);
  return (
    <section className="tl-features" aria-label="Features">
      <div className="tl-feat-list">
        <ul>
          {FEATURES.map((f, k) => (
            <li key={f.id} data-on={k === active ? '' : undefined}>
              <a href={f.href}><h3 className="tl-h3">{f.title}</h3><p className="tl-h3 tl-h3-sub">{f.line}</p></a>
            </li>
          ))}
        </ul>
      </div>
      <div className="tl-feat-cards">
        {FEATURES.map((f, k) => (
          <div key={f.id} className="tl-feat" data-i={k} ref={(el) => { refs.current[k] = el; }}>
            <a href={f.href} className="tl-feat-m"><h3 className="tl-h3">{f.title}</h3><p className="tl-h3 tl-h3-sub">{f.line}</p></a>
            {f.media}
          </div>
        ))}
      </div>
    </section>
  );
}

/* ───────── security: a dark card, heading top left, three points along the bottom ───────── */

const SECURITY = [
  { chips: ['2-step'], body: 'Two-step verification with an authenticator app, and sessions that end after 30 days.' },
  { chips: ['Off by default'], body: 'Keni AI stays off until an owner turns it on. Nothing reaches the model before that.' },
  { chips: ['Export', 'Delete'], body: 'Export a whole workspace as JSON, or delete your account, whenever you like.' },
];

/** Drawn heights of the side cards (AppScreens RolesCard, KeniOffCard, AccountCard) at 340px wide. */
const ROLES_H = 255;
const KENI_H = 124;
const ACCOUNT_H = 180;

function Security() {
  return (
    <section className="tl-pad" aria-labelledby="tl-sec-h">
      <div className="tl-secure">
        <div className="tl-secure-media" aria-hidden="true">
          <div className="tl-secure-shot"><Scaled width={1440} height={900}><SecurityScreen /></Scaled></div>
          {/* Phones: just the Security panel, large enough to read. */}
          <div className="tl-secure-crop"><Cropped x={548} y={70} width={892} height={470}><SecurityScreen /></Cropped></div>
          <div className="tl-secure-roles"><Scaled width={340} height={ROLES_H}><RolesCard /></Scaled></div>
          <div className="tl-secure-keni"><Scaled width={340} height={KENI_H}><KeniOffCard /></Scaled></div>
          <div className="tl-secure-account"><Scaled width={340} height={ACCOUNT_H}><AccountCard /></Scaled></div>
        </div>
        <div className="tl-secure-top">
          <h2 id="tl-sec-h" className="tl-h2">Careful with your work, and clear about how</h2>
          <p>Every change is checked against the person’s role and board access before it’s saved.</p>
        </div>
        <div className="tl-secure-cols">
          {SECURITY.map((s) => (
            <div key={s.body}>
              <p className="tl-secure-chips">{s.chips.map((c) => <span key={c} className="tl-chip tl-chip-sun">{c}</span>)}</p>
              <p>{s.body}</p>
            </div>
          ))}
        </div>
        <a className="tl-secure-link" href="/security">How we keep it safe<Icon name="arrow-right" size={15} /></a>
      </div>
    </section>
  );
}

/* ───────── teams: a heading row and a sideways row of cards (in place of customer stories) ───────── */

const TEAM_CARDS = [
  { href: '/teams/development', tag: 'Development', title: 'Sprints without the spreadsheet: subtasks, blocked-by links and pull requests on the task', tint: 'blue', icon: 'code', who: ['PR', 'JW'] },
  { href: '/teams/design', tag: 'Design', title: 'Image feedback pinned to the pixel, and reviews that don’t get lost in chat', tint: 'peach', icon: 'palette', who: ['MR', 'AC'] },
  { href: '/teams/marketing', tag: 'Marketing', title: 'A content calendar the whole team can see, from first idea to live', tint: 'yellow', icon: 'megaphone', who: ['DF', 'PR'] },
  { href: '/teams/agencies', tag: 'Agencies', title: 'A board per client, guests who only see their work, and hours against estimates', tint: 'green', icon: 'briefcase', who: ['AC', 'MR', 'JW'] },
  { href: '/compare', tag: 'Compare', title: 'How Taskeni stacks up against Trello, Asana, ClickUp, monday.com and Notion', tint: 'pink', icon: 'columns-3', who: ['JW', 'DF'] },
];

function Teams() {
  return (
    <section className="tl-teams" aria-labelledby="tl-teams-h">
      <div className="tl-teams-head">
        <h2 id="tl-teams-h" className="tl-h2 tl-h2-s">Made for every kind of team</h2>
        <a href="/teams" className="tl-btn tl-btn-plain">See all teams</a>
      </div>
      <ul className="tl-row">
        {TEAM_CARDS.map((c) => (
          <li key={c.href}>
            <a href={c.href} className="tl-story">
              <span className="tl-story-media" style={{ background: `var(--tint-${c.tint}-bg)`, color: `var(--tint-${c.tint}-fg)` }}>
                <span className="tl-story-tag">{c.tag}</span>
                <Icon name={c.icon} size={64} strokeWidth={1.1} />
                <span className="tl-story-avs" aria-hidden="true">
                  {c.who.map((w) => (
                    // eslint-disable-next-line @next/next/no-img-element
                    <img key={w} src={PEOPLE[w].photo} alt="" width={36} height={36} loading="lazy" style={{ background: PEOPLE[w].bg }} />
                  ))}
                </span>
              </span>
              <span className="tl-story-t">{c.title}</span>
            </a>
          </li>
        ))}
      </ul>
    </section>
  );
}

/* ───────── closing card ───────── */

function Closing() {
  return (
    <section className="tl-pad" aria-labelledby="tl-close-h">
      <div className="tl-close">
        <div className="tl-close-media" aria-hidden="true"><div className="tl-close-win"><DesktopWindow label=""><TaskScreen /></DesktopWindow></div></div>
        <div className="tl-close-copy">
          <h2 id="tl-close-h" className="tl-h1 tl-h1-close">A clear board can<br />change how a team works</h2>
          <p>Every task, view and conversation stays together, so the team spends its time on the work and not on chasing it.</p>
          <a href={SIGNUP} className="tl-btn tl-btn-sun">Start free</a>
        </div>
      </div>
    </section>
  );
}

/** Live home page sections, inside the .hm .hm-cards scope their styles need (cards; Requests and Pricing on ink). */
function FromHome({ children }) {
  return <div className="hm hm-cards tl-home">{children}</div>;
}

export default function TailorHome({ prices, faq }) {
  return (
    <div className="tl-page">
      <Hero />
      <Logos />
      <Intro />
      <Statement />
      <Features />
      <FromHome><Inflow /></FromHome>
      <Security />
      <Teams />
      <FromHome><More /><Pricing prices={prices} /><Questions faq={faq} /></FromHome>
      <Closing />
    </div>
  );
}
