/*
 * The web app's side of the native shells (apple/, android/, desktop/). Only active inside a shell,
 * which injects `window.TaskeniNative = { platform, version, deviceId, deviceName, linkedWorkspaceId,
 * features }` before any page script runs. platform: 'macos' | 'ios' | 'android' | 'windows' | 'linux'.
 * postNative() (src/shared/nativeShell.ts) picks the transport: Apple webkit.messageHandlers.taskeni,
 * Android window.taskeniAndroid.postMessage(JSON string), Tauri invoke('taskeni_message', { msg }).
 * The full contract, with every field, is in docs/CROSS_PLATFORM.md › The bridge.
 *
 * Messages to the app (all shells unless noted):
 *   { type: 'link', token, apiBase, workspaceId, workspaceName, userName }  as soon as someone is
 *        signed in inside the app (signing in there is the consent; the device is listed, and can be
 *        disconnected, in Settings → API & agents), then whenever the open workspace changes
 *        (convex/devices.ts mints the token)
 *   { type: 'unlinked' }                     on sign-out (AppRoot)
 *   { type: 'timer', state: 'started' | 'stopped', taskKey, taskTitle, boardName, startedAt }
 *   { type: 'badge', count }
 *   { type: 'boards', workspaceId, boards: [{ id, name, color: '#RRGGBB', section }] }   desktop shells
 *        (macos, windows, linux): the open workspace's boards in sidebar order, under their section
 *        (Starred, a category, Boards), whenever they change (Go menu, Dock/tray menu)
 *   Mac window chrome, from features/MacShell: { type: 'shell', version } once per page load,
 *        { type: 'windowDrag' } and { type: 'titlebarDoubleClick' } from the empty top areas
 *   Sign-in page (auth-view/AuthScreen): { type: 'appleSignIn', nonce } and { type: 'authError', message }
 * Events from the app (window 'taskeni-native'): { type: 'requestLink' }, { type: 'stopTimer', taskKey },
 * { type: 'navigate', path } (menus, Dock, tray, notifications, deep links: route in-app with go()),
 * { type: 'newTask' } (quick add), { type: 'toggleSidebar' }, plus on the Mac { type: 'fullscreen', on }
 * and { type: 'titlebar', inset } (MacShell). A listener that acts on an event sets
 * event.detail.handled = true, so the app can fall back (e.g. load the page).
 */
import { useCallback, useEffect, useRef } from 'react';
import { api } from '../../../convex/_generated/api';
import { uid } from '@/shared/core';
import { sidebarModel } from './sidebar';
import { COMPACT_MAX, EXPANDED_MIN } from '@/shared/layout';

import { nativeShell, postNative, isDesktopShell } from '@/shared/nativeShell';

export { nativeShell, postNative };

/** The sidebar's boards in order, each with the section it's under (a starred board twice). */
function macBoards(app, S, me) {
  const side = sidebarModel(S, me);
  const row = (section) => (b) => ({ id: b.id, name: b.name, color: app.T.boardColorOf(b).hex, section });
  return side.starred.map(row('Starred'))
    .concat(...side.categories.map((c) => c.boards.map(row(c.category.name))))
    .concat(side.boards.map(row('Boards')));
}

export function NativeBridge({ app }) {
  const shell = nativeShell();
  const S = app.S;
  const me = S.session.userId;
  const wsId = S.currentWorkspaceId;
  const ws = wsId ? S.workspaces[wsId] : null;
  // The workspace this device's token points at (the app tells us on load); null = not linked yet.
  const linkedTo = useRef(shell ? shell.linkedWorkspaceId || null : null);
  // One automatic attempt per workspace, so a failure doesn't retry on every render.
  const tried = useRef(null);

  const link = useCallback(async () => {
    if (!shell || !wsId || !app.props.api || !app.props.api.convex) return;
    try {
      const r = await app.props.api.convex.mutation(api.devices.link, { wsId, deviceId: shell.deviceId, deviceName: shell.deviceName || '', platform: shell.platform });
      postNative({
        type: 'link', token: r.token, apiBase: process.env.NEXT_PUBLIC_CONVEX_SITE_URL || '',
        workspaceId: wsId, workspaceName: r.workspaceName, userName: (app.me && app.me.name) || '',
      });
      linkedTo.current = wsId;
    } catch (err) {
      app.pushToast({ tone: 'error', title: 'Couldn’t connect the app', description: (err && err.data) || (err && err.message) || '' });
    }
  }, [shell, wsId, app]);

  // Signed in inside the app: connect it (and follow the open workspace) without asking.
  useEffect(() => {
    if (!shell || !ws || ws.invitedOnly || linkedTo.current === wsId || tried.current === wsId) return;
    tried.current = wsId;
    link();
  }, [shell, ws, wsId, link]);

  // Requests from the app: link again, or stop the running timer (Live Activity "Stop").
  useEffect(() => {
    if (!shell) return undefined;
    const onEvent = (e) => {
      const d = (e && e.detail) || {};
      if (d.type === 'requestLink') link();
      if (d.type === 'navigate' && typeof d.path === 'string' && d.path.startsWith('/') && !d.path.startsWith('//')) {
        app.go(d.path);
        d.handled = true;
      }
      if (d.type === 'newTask') {
        const r = app.state.route || {};
        app.openQuickAdd(r.name === 'board' && r.boardId ? { boardId: r.boardId } : undefined);
        d.handled = true;
      }
      if (d.type === 'toggleSidebar') {
        const prefs = app.S.prefs;
        const w = app.state.w;
        const collapsed = prefs.sidebarTouched ? !!prefs.sidebarCollapsed : w >= COMPACT_MAX && w < EXPANDED_MIN;
        prefs.sidebarCollapsed = !collapsed;
        prefs.sidebarTouched = true;
        app.touch();
        d.handled = true;
      }
      if (d.type === 'stopTimer') {
        const t = Object.values(app.S.tasks).find((x) => x.timer && x.timer.userId === me && (!d.taskKey || x.key === d.taskKey));
        if (!t) return;
        const mins = Math.max(1, Math.round((Date.now() - t.timer.startedAt) / 60000));
        t.timeLogs = (t.timeLogs || []).concat([{ id: uid('tl'), userId: me, minutes: mins, at: Date.now() }]);
        t.timer = null;
        app.patchTask(t.id, {}, 'logged ' + app.fmtMins(mins));
      }
    };
    window.addEventListener('taskeni-native', onEvent);
    return () => window.removeEventListener('taskeni-native', onEvent);
  }, [shell, app, me, link]);

  // My running timer → Live Activity (iOS) / menu bar timer (Mac).
  const running = shell ? Object.values(S.tasks).find((x) => x.timer && x.timer.userId === me) : null;
  const runKey = running ? running.key + ':' + running.timer.startedAt : '';
  const lastRun = useRef('');
  useEffect(() => {
    if (!shell || runKey === lastRun.current) return;
    const prev = lastRun.current;
    lastRun.current = runKey;
    if (prev) postNative({ type: 'timer', state: 'stopped', taskKey: prev.split(':')[0] });
    if (running) {
      const board = S.boards[running.boardId];
      postNative({ type: 'timer', state: 'started', taskKey: running.key, taskTitle: running.title, boardName: board ? board.name : '', startedAt: running.timer.startedAt });
    }
  }, [shell, runKey, running, S.boards]);

  const unread = shell ? S.notifications.filter((n) => n.userId === me && !n.read).length : 0;
  useEffect(() => { if (shell) postNative({ type: 'badge', count: unread }); }, [shell, unread]);

  // Desktop shells: the boards for the Go menu and the Dock/tray menu (with their tile colours), grouped
  // like the sidebar (Starred, categories, Boards), when the list, a name, a colour or the grouping changes.
  const boardsJSON = shell && isDesktopShell(shell.platform) && me ? JSON.stringify(macBoards(app, S, me)) : '';
  useEffect(() => {
    if (boardsJSON) postNative({ type: 'boards', workspaceId: wsId || null, boards: JSON.parse(boardsJSON) });
  }, [boardsJSON, wsId]);

  return null;
}
