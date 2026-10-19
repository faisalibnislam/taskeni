'use client';

/*
 * "One workspace for every team": one big card per team, each with a cropped screen of the real
 * app (public/brand/solutions/). On wide screens (900px and up, enough height, motion allowed)
 * the section pins below the site nav and vertical scrolling slides the row of cards sideways,
 * one pixel of scroll for one pixel of travel. Everywhere else (phones, reduced motion, no JS)
 * the same row is a native scroll-snap carousel. The team links above the cards jump to a card
 * in either mode, and a bar under them shows how far along the row you are.
 */
import { useCallback, useEffect, useRef, useState, useSyncExternalStore } from 'react';
import Image from 'next/image';
import { Icon } from '@/site/ui';
import { TINT } from '../bits';
import './solutions.css';

const NAV = 64; // the fixed site nav
const PIN_QUERY = '(min-width: 900px) and (min-height: 680px) and (prefers-reduced-motion: no-preference)';

const TEAMS = [
  {
    id: 'pm', short: 'Projects', label: 'Project management', icon: 'columns-3', tint: 'amber',
    title: 'Every project on one board',
    line: 'Lists as columns, and a done list that closes work for you.',
    tags: ['Task limits', 'Subtasks', 'Five views'],
    href: '/features', link: 'See every feature',
    img: { src: '/brand/solutions/pm-board.png', w: 1800, h: 751, alt: 'A Product launch board in Taskeni with Plan, Build, Ready and Shipped lists of task cards.' },
    iw: 168,
  },
  {
    id: 'marketing', short: 'Marketing', label: 'Marketing', icon: 'megaphone', tint: 'melon',
    title: 'Campaigns that land on time',
    line: 'See launch week on a timeline before it arrives.',
    tags: ['Timeline', 'Recurring posts', 'Reminders'],
    href: '/teams/marketing', link: 'Taskeni for marketing',
    img: { src: '/brand/solutions/marketing-timeline.png', w: 1800, h: 563, alt: 'Timeline view of a Marketing campaigns board, with campaign tasks as bars across four weeks.' },
    iw: 176, low: true,
  },
  {
    id: 'development', short: 'Development', label: 'Development', icon: 'code', tint: 'blue',
    title: 'Sprints without the spreadsheet',
    line: 'Subtasks, blockers and time tracked against estimates, on the task.',
    tags: ['Estimates', 'Blocked-by links', 'GitHub PRs'],
    href: '/teams/development', link: 'Taskeni for development',
    img: { src: '/brand/solutions/dev-task.png', w: 1718, h: 908, alt: 'An open task in Taskeni with subtasks, a blocked-by link and 2h 15m tracked of a 4h estimate.' },
    iw: 128,
  },
  {
    id: 'design', short: 'Design', label: 'Design', icon: 'palette', tint: 'lilac',
    title: 'Reviews that actually close',
    line: 'Feedback pinned to the file, and approved work closes itself.',
    tags: ['Feedback pins', 'Approved list', 'Guests'],
    href: '/teams/design', link: 'Taskeni for design',
    img: { src: '/brand/solutions/design-review.png', w: 1800, h: 1134, alt: 'A Design studio board with In progress, Review and a Done list of finished, struck-through tasks.' },
    iw: 132,
  },
  {
    id: 'agencies', short: 'Agencies', label: 'Agencies', icon: 'briefcase', tint: 'leaf',
    title: 'Client work, kept separate',
    line: 'A board per client, and read-only links instead of status emails.',
    tags: ['Request forms', 'Share links', 'Time tracking'],
    href: '/teams/agencies', link: 'Taskeni for agencies',
    img: { src: '/brand/solutions/agency-boards.png', w: 1800, h: 638, alt: 'The All boards page in Taskeni, one card per board with its task and done counts.' },
    iw: 172, low: true,
  },
];

const clamp = (v, lo, hi) => Math.min(hi, Math.max(lo, v));

// Whether the pinned, sideways-scrolling story runs. False on the server and without JS.
const subscribePin = (cb) => {
  const m = window.matchMedia(PIN_QUERY);
  m.addEventListener('change', cb);
  return () => m.removeEventListener('change', cb);
};
const usePinned = () => useSyncExternalStore(subscribePin, () => window.matchMedia(PIN_QUERY).matches, () => false);

export function SolutionsStory() {
  const pinned = usePinned();
  const [active, setActive] = useState(0);
  const pinRef = useRef(null);
  const stageRef = useRef(null);
  const viewRef = useRef(null);
  const trackRef = useRef(null);
  const barRef = useRef(null);
  const geo = useRef({ dist: 0, x: 0 });

  useEffect(() => {
    const pin = pinRef.current;
    const stage = stageRef.current;
    const view = viewRef.current;
    const track = trackRef.current;
    const bar = barRef.current;
    if (!pin || !stage || !view || !track) return undefined;
    const panels = [...track.children];
    let raf = 0;
    let last = -1;

    const measure = () => {
      if (pinned) {
        const dist = Math.max(0, track.offsetWidth - view.clientWidth);
        geo.current.dist = dist;
        pin.style.height = stage.offsetHeight + dist + 'px';
      } else {
        geo.current.dist = Math.max(0, view.scrollWidth - view.clientWidth);
        pin.style.height = '';
        track.style.transform = '';
      }
    };

    const update = () => {
      raf = 0;
      const { dist } = geo.current;
      let x;
      if (pinned) {
        x = clamp(NAV - pin.getBoundingClientRect().top, 0, dist);
        track.style.transform = 'translate3d(' + -x + 'px, 0, 0)';
      } else {
        x = view.scrollLeft;
      }
      geo.current.x = x;
      if (bar) bar.style.transform = 'scaleX(' + (dist ? clamp(x / dist, 0, 1) : 0).toFixed(4) + ')';
      // How close each card is to the middle of the view: 1 when centred, 0 a card away.
      const mid = view.clientWidth / 2;
      let best = 0;
      let bestD = Infinity;
      panels.forEach((p, i) => {
        const d = Math.abs(p.offsetLeft + p.offsetWidth / 2 - x - mid) / (p.offsetWidth || 1);
        if (d < bestD) { bestD = d; best = i; }
        if (pinned) p.style.setProperty('--f', clamp(1 - d, 0, 1).toFixed(3));
        else p.style.removeProperty('--f');
      });
      if (best !== last) { last = best; setActive(best); }
    };

    const schedule = () => { if (!raf) raf = requestAnimationFrame(update); };
    const remeasure = () => { measure(); schedule(); };

    measure();
    schedule();
    const ro = new ResizeObserver(remeasure);
    ro.observe(view);
    ro.observe(track);
    ro.observe(stage);
    const scroller = pinned ? window : view;
    scroller.addEventListener('scroll', schedule, { passive: true });
    window.addEventListener('resize', remeasure, { passive: true });
    return () => {
      ro.disconnect();
      scroller.removeEventListener('scroll', schedule);
      window.removeEventListener('resize', remeasure);
      if (raf) cancelAnimationFrame(raf);
      pin.style.height = '';
      track.style.transform = '';
    };
  }, [pinned]);

  // Where the page (pinned) or the row (carousel) has to be for card i to sit in view.
  const goTo = useCallback((i, smooth = true) => {
    const pin = pinRef.current;
    const view = viewRef.current;
    const panel = trackRef.current?.children[i];
    if (!pin || !view || !panel) return;
    if (pinned) {
      const x = clamp(panel.offsetLeft + panel.offsetWidth / 2 - view.clientWidth / 2, 0, geo.current.dist);
      const top = pin.getBoundingClientRect().top + window.scrollY - NAV + x;
      window.scrollTo({ top: Math.round(top), behavior: smooth ? 'smooth' : 'instant' });
    } else {
      const pad = parseFloat(getComputedStyle(view).scrollPaddingLeft) || 0;
      const reduce = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
      view.scrollTo({ left: panel.offsetLeft - pad, behavior: smooth && !reduce ? 'smooth' : 'instant' });
    }
  }, [pinned]);

  // Tabbing into a card that sits off to the side brings it into view.
  const onFocus = (e) => {
    if (!pinned) return;
    const panel = e.target.closest('.sol-panel');
    const i = panel ? [...trackRef.current.children].indexOf(panel) : -1;
    if (i < 0) return;
    const r = panel.getBoundingClientRect();
    if (r.left < 0 || r.right > window.innerWidth) goTo(i, false);
  };

  return (
    <section className="sol" data-field="mist" data-mode={pinned ? 'pin' : 'swipe'} aria-labelledby="sol-h">
      <div className="sol-pin" ref={pinRef}>
        <div className="sol-stage" ref={stageRef}>
          <div className="sol-head lp-wrap" data-rise="">
            <p className="lp-label">Solutions</p>
            <h2 id="sol-h" className="lp-h2 sol-h2">One workspace for every team</h2>
            <div className="sol-nav">
              <ul className="sol-chips" aria-label="Teams">
                {TEAMS.map((t, i) => (
                  <li key={t.id}>
                    <a
                      className="sol-chip"
                      href={'#sol-' + t.id}
                      aria-current={active === i ? 'true' : undefined}
                      onClick={(e) => { e.preventDefault(); goTo(i); }}
                    >
                      <Icon name={t.icon} size={15} />{t.short}
                    </a>
                  </li>
                ))}
              </ul>
              <span className="sol-bar" aria-hidden="true"><i ref={barRef} /></span>
            </div>
          </div>
          <div
            className="sol-view"
            ref={viewRef}
            role="region"
            aria-label="Teams, one card each"
            tabIndex={pinned ? undefined : 0}
          >
            <ul className="sol-track" ref={trackRef} onFocus={onFocus}>
              {TEAMS.map((t, i) => {
                const [fill, deep] = TINT[t.tint];
                return (
                  <li key={t.id} id={'sol-' + t.id} className="sol-panel" style={{ '--fill': fill, '--deep': deep, '--iw': t.iw + '%' }} aria-labelledby={'sol-' + t.id + '-h'}>
                    <article className="sol-card">
                      <div className="sol-copy">
                        <p className="sol-team">
                          <span className="sol-icon"><Icon name={t.icon} size={18} color={deep} /></span>
                          {t.label}
                          <span className="sol-num" aria-hidden="true">{String(i + 1).padStart(2, '0')}</span>
                        </p>
                        <h3 id={'sol-' + t.id + '-h'} className="sol-title">{t.title}</h3>
                        <p className="sol-line">{t.line}</p>
                        <ul className="sol-tags" aria-label="Built in">
                          {t.tags.map((tag) => <li key={tag}>{tag}</li>)}
                        </ul>
                        <a className="sol-more" href={t.href}>{t.link}<Icon name="arrow-right" size={14} /></a>
                      </div>
                      <div className="sol-shot" data-low={t.low ? '' : undefined}>
                        <div className="sol-frame">
                          <Image src={t.img.src} alt={t.img.alt} width={t.img.w} height={t.img.h} sizes="(min-width: 900px) 1200px, 170vw" loading="eager" />
                        </div>
                      </div>
                    </article>
                  </li>
                );
              })}
            </ul>
          </div>
        </div>
      </div>
    </section>
  );
}
