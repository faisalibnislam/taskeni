/*
 * The web app's side of the iOS/Mac apps (apple/). Only active inside the native shell, which
 * injects `window.TaskeniNative = { platform, version, deviceId, deviceName, linkedWorkspaceId }`
 * and listens on `window.webkit.messageHandlers.taskeni`.
 *
 * Messages to the app:
 *   { type: 'link', token, apiBase, workspaceId, workspaceName, userName }  after "Allow" once,
 *        then silently whenever the open workspace changes (convex/devices.ts mints the token)
 *   { type: 'unlinked' }                     on sign-out (AppRoot)
 *   { type: 'timer', state: 'started' | 'stopped', taskKey, taskTitle, boardName, startedAt }
 *   { type: 'badge', count }
 *   { type: 'boards', workspaceId, boards: [{ id, name, color: '#RRGGBB', section }] }   Mac: the open workspace's
 *        boards in sidebar order, under their section (Starred, a category, Boards), whenever they change (Go menu, Dock menu)
 *   Mac window chrome, from features/MacShell: { type: 'shell', version } once per page load,
 *        { type: 'windowDrag' } and { type: 'titlebarDoubleClick' } from the empty top areas
 * Events from the app (window 'taskeni-native'): { type: 'requestLink' }, { type: 'stopTimer', taskKey },
 * and on the Mac { type: 'navigate', path } (menus, Dock, notifications: route in-app with go()),
 * { type: 'newTask' } (File › New Task: the quick add dialog), { type: 'toggleSidebar' },
 * plus { type: 'fullscreen', on } and { type: 'titlebar', inset } (MacShell). A listener that acts
 * on an event sets event.detail.handled = true, so the app can fall back (e.g. load the page).
 */
import { useCallback, useEffect, useRef, useState } from 'react';
import { api } from '../../../convex/_generated/api';
import { DS } from '@/ds';
import { uid } from '@/shared/core';
import { sidebarModel } from './sidebar';

export const nativeShell = () => (typeof window !== 'undefined' && window.TaskeniNative && window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.taskeni ? window.TaskeniNative : null);

/** The sidebar's boards in order, each with the section it's under (a starred board twice). */
function macBoards(app, S, me) {
  const side = sidebarModel(S, me);
  const row = (section) => (b) => ({ id: b.id, name: b.name, color: app.T.boardColorOf(b).hex, section });
  return side.starred.map(row('Starred'))
    .concat(...side.categories.map((c) => c.boards.map(row(c.category.name))))
    .concat(side.boards.map(row('Boards')));
}

export function postNative(msg) {
  const shell = nativeShell();
  if (!shell) return;
  try { window.webkit.messageHandlers.taskeni.postMessage(msg); } catch { /* the app went away */ }
}

const DEVICE_WORDS = { ios: 'this iPhone or iPad', macos: 'this Mac' };
const DECLINED_KEY = 'taskeni.native.declinedAt';
const ASK_AGAIN_MS = 7 * 86400e3;

function declinedRecently() {
  try { return Date.now() - Number(localStorage.getItem(DECLINED_KEY) || 0) < ASK_AGAIN_MS; } catch { return false; }
}

export function NativeBridge({ app }) {
  const shell = nativeShell();
  const S = app.S;
  const me = S.session.userId;
  const wsId = S.currentWorkspaceId;
  const ws = wsId ? S.workspaces[wsId] : null;
  const [busy, setBusy] = useState(false);
  // The workspace this device's token points at (the app tells us on load); null = never approved here.
  const [linkedWs, setLinkedWs] = useState(() => (shell ? shell.linkedWorkspaceId || null : null));
  const [declined, setDeclined] = useState(declinedRecently);
  const [forceAsk, setForceAsk] = useState(false);
  const linkedTo = useRef(linkedWs);

  const link = useCallback(async () => {
    if (!shell || !wsId || !app.props.api || !app.props.api.convex) return;
    setBusy(true);
    try {
      const r = await app.props.api.convex.mutation(api.devices.link, { wsId, deviceId: shell.deviceId, deviceName: shell.deviceName || '', platform: shell.platform === 'macos' ? 'macos' : 'ios' });
      postNative({
        type: 'link', token: r.token, apiBase: process.env.NEXT_PUBLIC_CONVEX_SITE_URL || '',
        workspaceId: wsId, workspaceName: r.workspaceName, userName: (app.me && app.me.name) || '',
      });
      linkedTo.current = wsId;
      setLinkedWs(wsId);
      setForceAsk(false);
    } catch (err) {
      app.pushToast({ tone: 'error', title: 'Couldn’t connect the app', description: (err && err.data) || (err && err.message) || '' });
    } finally {
      setBusy(false);
    }
  }, [shell, wsId, app]);

  // Already approved on this device: follow the open workspace silently.
  useEffect(() => {
    if (!shell || !ws || ws.invitedOnly || !linkedTo.current || linkedTo.current === wsId) return;
    linkedTo.current = wsId;
    link();
  }, [shell, ws, wsId, link]);
  // First time on this device: ask (not again for a week after "Not now", unless the app asks).
  const asking = !!(shell && ws && !ws.invitedOnly && !linkedWs && (forceAsk || !declined));
  const notNow = () => { try { localStorage.setItem(DECLINED_KEY, String(Date.now())); } catch { /* private mode */ } setDeclined(true); setForceAsk(false); };

  // Requests from the app: link again, or stop the running timer (Live Activity "Stop").
  useEffect(() => {
    if (!shell) return undefined;
    const onEvent = (e) => {
      const d = (e && e.detail) || {};
      if (d.type === 'requestLink') { if (linkedTo.current) link(); else setForceAsk(true); }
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
        const collapsed = prefs.sidebarTouched ? !!prefs.sidebarCollapsed : w >= 768 && w < 1024;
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

  // Mac: the boards for the Go menu and the Dock menu (with their tile colours), grouped like the
  // sidebar (Starred, categories, Boards), when the list, a name, a colour or the grouping changes.
  const boardsJSON = shell && shell.platform === 'macos' && me ? JSON.stringify(macBoards(app, S, me)) : '';
  useEffect(() => {
    if (boardsJSON) postNative({ type: 'boards', workspaceId: wsId || null, boards: JSON.parse(boardsJSON) });
  }, [boardsJSON, wsId]);

  if (!asking) return null;
  const where = DEVICE_WORDS[shell.platform] || 'this device';
  return (
    <DS.Dialog
      open
      title={'Connect ' + where + '?'}
      description={'The app’s own screens, widgets, Siri, the Share sheet and notifications need access to ' + ws.name + '. You can disconnect it any time in Settings → API and agents.'}
      width={460}
      onClose={notNow}
      footer={(
        <div style={{ display: 'flex', gap: 8, justifyContent: 'flex-end' }}>
          <DS.Button variant="subtle" onClick={notNow}>Not now</DS.Button>
          <DS.Button variant="primary" disabled={busy} onClick={link}>{busy ? 'Connecting…' : 'Allow'}</DS.Button>
        </div>
      )}
    />
  );
}
