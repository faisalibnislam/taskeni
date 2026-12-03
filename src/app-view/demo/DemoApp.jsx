'use client';

/*
 * The landing page's live demo: the real app (controller, screens, design system) running on a
 * snapshot of a sample workspace, with no backend. Edits stay in this tab and are gone on reload.
 *
 * - Dates in the snapshot are moved forward so "today" in the sample is always today.
 * - Convex hooks get a stand-in client: a few queries have sample answers, everything else is
 *   empty, and server-only actions (Keni AI, sharing, billing) explain that this is a demo.
 * - A short tour loops through Home, a board, its timeline, a task and My tasks until the
 *   visitor clicks; it picks up again after they've left it alone for a while.
 * - Until the visitor clicks in, the wheel scrolls the landing page instead of the app.
 */
import React, { useEffect, useMemo, useRef } from 'react';
import { ConvexProvider } from 'convex/react';
import TaskeniApp from '../controller';
import SNAPSHOT from './snapshot.json';

const DAY = 86400e3;
const FN = Symbol.for('functionName');
const DEMO_NOTE = 'This is a live demo with sample data. Sign up free to use this in your own workspace.';

/** Moves every date and timestamp in the snapshot forward by whole days, so it reads as today. */
function rebase(snap) {
  const start = (ms) => { const d = new Date(ms); d.setHours(0, 0, 0, 0); return d.getTime(); };
  const days = Math.round((start(Date.now()) - start(snap.capturedAt)) / DAY);
  if (!days) return snap;
  const iso = /^\d{4}-\d{2}-\d{2}$/;
  const shiftIso = (s) => { const d = new Date(s + 'T12:00:00Z'); d.setUTCDate(d.getUTCDate() + days); return d.toISOString().slice(0, 10); };
  const walk = (v) => {
    if (typeof v === 'string') return iso.test(v) ? shiftIso(v) : v;
    if (typeof v === 'number') return v > 1.5e12 && v < 2.2e12 ? v + days * DAY : v;
    if (Array.isArray(v)) return v.map(walk);
    if (v && typeof v === 'object') { const o = {}; for (const k of Object.keys(v)) o[k] = walk(v[k]); return o; }
    return v;
  };
  return walk(snap);
}

const EMPTY_PAGE = { page: [], isDone: true, continueCursor: '', splitCursor: null, pageStatus: null };

const demoError = () => Promise.reject({ data: DEMO_NOTE });

/** Sample answers for the few queries the screens ask the server directly. */
function cannedQuery(name) {
  if (name === 'ai:status') return { configured: true, enabled: true, plan: 'business', planName: 'Business', exhausted: false, allowance: 8000, used: 124, topup: 0, canManage: true };
  if (name === 'smartSearch:enabled') return false;
  // One pretend nightly backup; Download and Restore build it from the sample (features/dataTransfer).
  if (name === 'dataExport:backups') return { business: true, canManage: true, rows: [{ id: 'demo', createdAt: Date.now() - 6 * 3600e3, size: 182000, counts: { boards: 6, tasks: 87, comments: 30 }, boards: [] }] };
  return null;
}

const fakeConvex = {
  watchQuery(query, args) {
    const name = (query && query[FN]) || '';
    // Paginated lists (Keni's chats, the audit log) are one empty, finished page.
    const result = args && args.paginationOpts ? EMPTY_PAGE : cannedQuery(name);
    return { onUpdate: () => () => {}, localQueryResult: () => result, localQueryLogs: () => undefined, journal: () => undefined };
  },
  query: (query) => Promise.resolve(cannedQuery((query && query[FN]) || '')),
  // Background writes (presence, read markers) quietly succeed; actions are user-started, so they explain.
  mutation: (m) => Promise.resolve(((m && m[FN]) || '') === 'presence:heartbeat' ? { roomToken: 'demo', sessionToken: 'demo' } : null),
  action: demoError,
  connectionState: () => ({ hasInflightRequests: false, isWebSocketConnected: true, timeOfOldestInflightRequest: null, hasEverConnected: true, connectionCount: 1, connectionRetries: 0, inflightMutations: 0, inflightActions: 0 }),
  subscribeToConnectionState: () => () => {},
  prewarmQuery: () => {},
  logger: { log() {}, warn() {}, error() {}, logVerbose() {} },
};

const api = {
  apply: () => Promise.resolve({}),
  convex: fakeConvex,
  generateUploadUrl: demoError, acceptInvitation: demoError, declineInvitation: demoError, startTotpSetup: demoError,
  confirmTotpSetup: demoError, disableTotp: demoError, regenerateBackupCodes: demoError, deleteAccount: demoError,
  changePassword: demoError, signOutOtherSessions: demoError, requestVerification: demoError,
  signOut: () => Promise.resolve(),
};

// The tour: where the app goes, and for how long it stays.
const TOUR = [
  ['/home', 6500],
  ['/b/b_show_0?view=board', 5000],
  ['/b/b_show_0?view=timeline', 5000],
  ['/b/b_show_0/t/t_show_0_0', 5500],
  ['/my', 5000],
  ['/b/b_show_3?view=table', 5000],
];
const RESUME_AFTER = 25000;

const post = (msg) => { try { window.parent.postMessage(Object.assign({ source: 'taskeni-demo' }, msg), '*'); } catch { /* not framed */ } };

export default function DemoApp() {
  const ref = useRef(null);
  const data = useMemo(() => {
    const s = rebase(SNAPSHOT);
    return { boot: s.boot, core: s.core, tasks: s.tasks, threads: s.threads, notes: s.notes, wsId: s.wsId, cold: { counts: {}, loaded: [], loading: false } };
  }, []);

  useEffect(() => {
    let step = 0;
    let timer = null;
    let idle = null;
    // /demo?at=/b/b_show_0?view=board opens one screen and stays there (used for the site's screenshots).
    const at = new URLSearchParams(window.location.search).get('at');
    let touring = !at && !window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    let engaged = false; // the visitor has clicked in: the wheel scrolls the app
    const app = () => ref.current;
    const next = () => {
      if (!touring || !app() || !app().state.ready) { timer = setTimeout(next, 400); return; }
      const [path, ms] = TOUR[step % TOUR.length];
      app().go(path);
      step++;
      timer = setTimeout(next, ms);
    };
    const stop = () => {
      touring = false;
      clearTimeout(timer);
      clearTimeout(idle);
      idle = setTimeout(() => { touring = true; next(); }, RESUME_AFTER);
    };
    const onPointer = (e) => { if (!e.isTrusted) return; engaged = true; post({ type: 'engaged' }); stop(); };
    const onKey = (e) => { if (e.isTrusted) stop(); };
    const onWheel = (e) => {
      if (engaged) { stop(); return; }
      e.preventDefault();
      post({ type: 'wheel', dx: e.deltaX, dy: e.deltaY, mode: e.deltaMode });
    };
    const onLeave = () => { engaged = false; };
    window.addEventListener('pointerdown', onPointer, true);
    window.addEventListener('keydown', onKey, true);
    window.addEventListener('wheel', onWheel, { capture: true, passive: false });
    document.documentElement.addEventListener('mouseleave', onLeave);
    // Tell the landing page when the app has drawn, so it can swap out the still picture.
    const ready = setInterval(() => { if (app() && app().state.ready) { clearInterval(ready); post({ type: 'ready' }); } }, 150);
    if (at) {
      const open = () => { if (app() && app().state.ready) app().go(at); else timer = setTimeout(open, 150); };
      open();
    } else timer = setTimeout(next, 0);
    return () => {
      clearTimeout(timer); clearTimeout(idle); clearInterval(ready);
      window.removeEventListener('pointerdown', onPointer, true);
      window.removeEventListener('keydown', onKey, true);
      window.removeEventListener('wheel', onWheel, { capture: true });
      document.documentElement.removeEventListener('mouseleave', onLeave);
    };
  }, []);

  return (
    <ConvexProvider client={fakeConvex}>
      <TaskeniApp ref={ref} data={data} api={api} demo onColdBoard={() => {}} />
    </ConvexProvider>
  );
}
