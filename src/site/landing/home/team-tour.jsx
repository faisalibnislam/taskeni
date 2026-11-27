'use client';

/*
 * The home page's Team monitoring band: the copy's points are the mock's tabs. While the band is on
 * screen it tours the page by itself (the alert on People, Marco's 1:1 page, Today, Boards,
 * Insights), pausing while the pointer or focus is inside, and stops for good once the visitor
 * picks a tab or touches the mock. Reduced motion: no tour, the People tab with its alert.
 * Styles: ./home.css (.hm-team*), the mock's in ./team.css.
 */
import { useEffect, useRef, useState } from 'react';
import { Icon } from '@/site/ui';
import { useReducedMotion } from '../bits';
import { useInView } from './motion';
import { TeamScreen } from './TeamScreen';

const SCENES = [
  { tab: 'people', alert: true },
  { tab: 'people', person: 'MR' },
  { tab: 'today' },
  { tab: 'boards' },
  { tab: 'insights' },
];
const SCENE_MS = 5000;
const BASE = { days: 30, person: null, brief: false, alert: false };
const sceneView = (i) => ({ ...BASE, ...SCENES[i] });

export function TeamTour({ points, children, footer }) {
  const ref = useRef(null);
  const reduce = useReducedMotion();
  const visible = useInView(ref);
  const [i, setI] = useState(0);
  const [t, setT] = useState(0);
  const elapsed = useRef(0);
  const [paused, setPaused] = useState(false);
  const [user, setUser] = useState(null);
  const touring = !reduce && !user;
  const running = touring && visible && !paused;

  useEffect(() => {
    if (!running) return undefined;
    let last = performance.now();
    const id = setInterval(() => {
      const now = performance.now();
      const dt = now - last;
      last = now;
      elapsed.current += dt;
      if (elapsed.current >= SCENE_MS) {
        elapsed.current = 0;
        setI((k) => (k + 1) % SCENES.length);
      }
      setT(elapsed.current);
    }, 100);
    return () => clearInterval(id);
  }, [running]);

  const view = user ?? sceneView(i);
  const onView = (patch) => setUser((u) => ({ ...(u ?? sceneView(i)), ...patch }));

  // Progress across the scenes that belong to the active tab (People has two).
  const tabScenes = SCENES.map((s, k) => (s.tab === view.tab ? k : -1)).filter((k) => k >= 0);
  const progress = touring ? (tabScenes.indexOf(i) * SCENE_MS + t) / (tabScenes.length * SCENE_MS) : 0;

  return (
    <div className="hm-wrap hm-team-grid" ref={ref}
      onPointerEnter={() => setPaused(true)} onPointerLeave={() => setPaused(false)}
      onFocus={() => setPaused(true)} onBlur={(e) => { if (!e.currentTarget.contains(e.relatedTarget)) setPaused(false); }}>
      <div className="hm-team-top">{children}</div>
      <div className="hm-team-copy">
        <div className="hm-team-points" role="tablist" aria-label="What Team monitoring shows">
          {points.map((p) => {
            const on = view.tab === p.tab;
            return (
              <button key={p.tab} type="button" role="tab" aria-selected={on} className="hm-team-point" onClick={() => onView({ tab: p.tab, person: null })}>
                <span className="hm-team-point-ic"><Icon name={p.icon} size={16} /></span>
                <span className="hm-team-point-t"><b>{p.title}</b><span>{p.body}</span></span>
                {on && touring ? <span className="hm-team-point-bar" style={{ transform: `scaleX(${progress})` }} /> : null}
              </button>
            );
          })}
        </div>
        {footer}
      </div>
      <div className="hm-team-shot">
        <TeamScreen view={view} onView={onView} />
      </div>
    </div>
  );
}
