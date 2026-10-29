/*
 * Side effects that follow the app's state rather than any one screen:
 *   - service worker (installable app, offline shell) and the Web Push API for Settings;
 *   - the dock/tab badge with my unread count;
 *   - a system notification for new mentions, assignments, and reminders while the tab is in
 *     the background (respecting my notification settings);
 *   - the theme preference; recent boards and tasks for the command palette.
 */
import { useEffect, useRef } from 'react';
import { api } from '../../../convex/_generated/api';
import { installPushApi, registerServiceWorker, setBadge, showLocalNotification } from './pwa';
import { applyTheme } from './theme';
import { installCutLines } from './cutLines';

const NOTIFY_KIND = { mention: 'mentions', assigned: 'assigned', deadline: 'deadlines', comment: 'comments' };

export function AppEffects({ app }) {
  const S = app.S;
  const me = S.session.userId;
  const seen = useRef(null);

  useEffect(() => {
    // The landing page's live demo runs on the site's host: no worker, no push there.
    if (app.props.demo) return;
    registerServiceWorker({ onNavigate: (path) => app.go(path) });
    if (app.props.api && app.props.api.convex) installPushApi(app.props.api.convex, api);
  }, [app]);

  // Very light lines where a scrolling area cuts its content off (see cutLines.js).
  useEffect(() => installCutLines(), []);

  const unread = S.notifications.filter((n) => n.userId === me && !n.read).length;
  useEffect(() => { setBadge(unread); }, [unread]);

  // New notifications while the tab is hidden → one system notification each (if allowed).
  useEffect(() => {
    const mine = S.notifications.filter((n) => n.userId === me);
    if (seen.current === null) { seen.current = new Set(mine.map((n) => n.id)); return; }
    const fresh = mine.filter((n) => !seen.current.has(n.id));
    fresh.forEach((n) => seen.current.add(n.id));
    // System messages (an invitation email bounced, …) also show as a toast right away.
    for (const n of fresh) if (n.kind === 'system' && !n.read) app.pushToast({ tone: 'error', title: 'Email not delivered', description: n.text });
    if (!fresh.length || typeof document === 'undefined' || document.visibilityState === 'visible') return;
    if (S.prefs.push === false || typeof Notification === 'undefined' || Notification.permission !== 'granted') return;
    // With Web Push on, the service worker already shows these.
    if (S.prefs.pushSubscribed) return;
    for (const n of fresh.slice(0, 3)) {
      if (n.read) continue;
      const key = NOTIFY_KIND[n.kind];
      if (key && S.prefs.notify && S.prefs.notify[key] === false) continue;
      const t = n.taskId && S.tasks[n.taskId];
      const actor = n.actorId && S.users[n.actorId];
      showLocalNotification({
        title: t ? t.title : 'Taskeni',
        body: (actor ? actor.name : 'Taskeni') + ' ' + n.text,
        url: t ? '/b/' + t.boardId + '/t/' + t.id : '/inbox',
        tag: n.id,
      });
    }
  });

  useEffect(() => { applyTheme(S.prefs.theme || 'system'); }, [S.prefs.theme]);

  // Recent boards and tasks (palette "Recent"), kept to ten, stored with my preferences.
  const r = app.state.route || {};
  const openTask = (r.name === 'board' && r.taskId) || (app.state.ui && app.state.ui.openTaskId) || null;
  const recentKey = openTask ? 'task:' + openTask : r.name === 'board' && r.boardId ? 'board:' + r.boardId : null;
  useEffect(() => {
    if (!recentKey) return;
    const [kind, id] = recentKey.split(':');
    app.rememberRecent(kind, id);
  }, [recentKey, app]);

  // Remembered views: each board reopens with my last view, filters, and sort.
  const boardId = r.name === 'board' ? r.boardId : null;
  const ui = app.state.ui || {};
  const restored = useRef(null);
  useEffect(() => {
    if (!boardId || restored.current === boardId) return;
    restored.current = boardId;
    const saved = (S.prefs.boardViews || {})[boardId];
    const hasView = typeof location !== 'undefined' && new URLSearchParams(location.search).has('view');
    app.setUI({ filters: saved && saved.filters ? JSON.parse(JSON.stringify(saved.filters)) : {}, boardSort: saved && saved.sort ? saved.sort : 'manual' });
    if (saved && saved.view && saved.view !== 'board' && !hasView && !r.taskId) app.go('/b/' + boardId + '?view=' + saved.view);
  }, [boardId, S, app, r.taskId]);
  useEffect(() => {
    if (!boardId || restored.current !== boardId) return undefined;
    const t = setTimeout(() => {
      const next = { view: r.view || 'board', filters: ui.filters || {}, sort: ui.boardSort || 'manual' };
      const cur = (S.prefs.boardViews || {})[boardId];
      if (JSON.stringify(cur) === JSON.stringify(next)) return;
      const all = Object.assign({}, S.prefs.boardViews || {});
      all[boardId] = next;
      app.setPref('boardViews', all);
    }, 600);
    return () => clearTimeout(t);
  }, [boardId, r.view, ui.filters, ui.boardSort, S, app]);

  // Leaving Home marks "last looked" for its Catch me up card.
  const prevRoute = useRef(r.name);
  useEffect(() => {
    if (prevRoute.current === 'home' && r.name !== 'home') app.setPref('lastHomeAt', Date.now());
    prevRoute.current = r.name;
  }, [r.name, app]);

  // A different page starts at the top (opening a task over a page doesn't count).
  const page = r.name === 'board' ? 'b:' + r.boardId : r.name + ':' + (r.personId || '') + ':' + (r.tab || '');
  const prevPage = useRef(page);
  useEffect(() => {
    if (prevPage.current === page) return;
    prevPage.current = page;
    const el = document.querySelector('.tkpage');
    let box = el && el.parentElement;
    while (box && !(box.scrollHeight > box.clientHeight && /(auto|scroll)/.test(getComputedStyle(box).overflowY))) box = box.parentElement;
    if (box) box.scrollTop = 0;
  }, [page]);

  return null;
}
