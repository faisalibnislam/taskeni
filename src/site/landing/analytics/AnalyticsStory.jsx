'use client';

/*
 * The team analytics section, for owners, admins and anyone who looks after a team. Three parts,
 * each a working copy of what Home shows (src/app-view/features/home/HomeExtras.jsx), with the
 * showcase team as sample data:
 *   1. The manager's view — By person as a roster, a scorecard against the team average, what is
 *      waiting on them, and how to step in. Walks through who could use a hand while idle.
 *   2. Boards and flow — the board filter, board health and why, on-time rate, where work waits,
 *      stuck work, and early warnings.
 *   3. Scale and permissions — 8 to 1,000 people, who can open whose scorecard, and real screens.
 * Charts animate in with transform only, once the section is on screen; without script they show
 * their values straight away. Reduced motion turns the movement and the walk-through off.
 */
import { useCallback, useEffect, useRef, useState } from 'react';
import { Icon } from '@/site/ui';
import { useReducedMotion } from '../bits';
import { PEOPLE, FLAGGED } from './data';
import { ManagerView, useTour } from './ManagerView';
import { BoardsBand } from './BoardsBand';
import { ScalePrivacy } from './ScalePrivacy';
import './analytics.css';

export function AnalyticsStory() {
  const rootRef = useRef(null);
  const mvRef = useRef(null);
  const tabRefs = useRef({});
  const reduce = useReducedMotion();
  const [selected, setSelected] = useState(FLAGGED[0] || PEOPLE[0].id);
  const [touched, setTouched] = useState(false);
  const [paused, setPaused] = useState(false);
  const [hover, setHover] = useState(false);
  const [say, setSay] = useState('');

  // Arm the entrance (bars start empty) only with script, then fill them once the section shows.
  useEffect(() => {
    const el = rootRef.current;
    if (!el) return undefined;
    if (!('IntersectionObserver' in window)) return undefined;
    el.classList.add('an-armed');
    const io = new IntersectionObserver((entries) => entries.forEach((e) => {
      if (e.isIntersecting) { e.target.classList.add('an-on'); io.unobserve(e.target); }
    }), { threshold: 0.12 });
    el.querySelectorAll('.an-mv, .an-panel').forEach((x) => io.observe(x));
    return () => io.disconnect();
  }, []);

  const select = useCallback((id, byUser) => {
    setSelected(id);
    if (byUser) {
      setTouched(true);
      const p = PEOPLE.find((x) => x.id === id);
      setSay('Showing ' + p.name + '’s scorecard');
    }
  }, []);

  const step = useCallback(() => {
    setSelected((cur) => {
      const i = FLAGGED.indexOf(cur);
      return FLAGGED[(i + 1) % FLAGGED.length];
    });
  }, []);

  const touring = !reduce && !touched && !paused;
  useTour({ rootRef: mvRef, reduce, paused: touched || paused || hover, onStep: step });

  const showPerson = (id) => {
    select(id, true);
    const tab = tabRefs.current[id];
    if (mvRef.current) mvRef.current.scrollIntoView({ block: 'start', behavior: reduce ? 'auto' : 'smooth' });
    if (tab) tab.focus({ preventScroll: true });
  };

  return (
    <section ref={rootRef} className="lp-sec an" data-field="page" aria-labelledby="lp-ana-h">
      <div className="lp-wrap">
        <div className="an-head">
          <div data-rise="">
            <p className="lp-label">Team analytics · for owners and admins</p>
            <h2 id="lp-ana-h" className="lp-h2">See who could use a hand, <span className="an-hl">before work slips</span></h2>
          </div>
          <p className="lp-lead" data-rise="" style={{ '--i': 1 }}>Home reads the tasks you already track, so you can spot it early and step in kindly.</p>
        </div>

        <div className="an-mv-bar" data-rise="" style={{ '--i': 1 }}>
          <span className="an-mv-title"><Icon name="house" size={16} />Home · Team analytics <span>Sample team of 8 · 6 boards</span></span>
          {!reduce && !touched ? (
            <span className="an-tour">
              <span className="an-tour-dot" data-on={touring || undefined} aria-hidden="true" />
              {paused ? 'Walk-through paused' : 'Walking through who could use a hand'}
              <button type="button" className="an-link" onClick={() => setPaused(!paused)}>{paused ? 'Play' : 'Pause'}</button>
            </span>
          ) : null}
        </div>
        <div ref={mvRef} className="an-mv-wrap" onPointerEnter={() => setHover(true)} onPointerLeave={() => setHover(false)} onFocus={() => setHover(true)} onBlur={() => setHover(false)}>
          <ManagerView selected={selected} onSelect={select} tabRefs={tabRefs} />
        </div>
        <p className="lp-sr" aria-live="polite">{say}</p>

        <div className="an-sub" data-rise="">
          <h3 className="an-sub-h">Every board, and where work waits</h3>
          <p className="an-sub-p">Each status says why. Filter to one team’s boards.</p>
        </div>
        <BoardsBand onPerson={showPerson} />

        <div className="an-sub" data-rise="">
          <h3 className="an-sub-h">Ready for big teams, gentle by design</h3>
          <p className="an-sub-p">Admins see everyone. Members see their own scorecard.</p>
        </div>
        <ScalePrivacy />
      </div>
    </section>
  );
}
