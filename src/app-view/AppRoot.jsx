'use client';

/* Connects the ported app controller to Convex: live queries in, mutations out. With no
   connection it starts from the copy of the last workspace saved on this device (./offline). */
import { useAuthActions } from '@convex-dev/auth/react';
import { useAction, useConvex, useConvexAuth, useConvexConnectionState, useMutation, useQuery } from 'convex/react';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import * as Sentry from '@sentry/nextjs';
import { api } from '../../convex/_generated/api';
import AuthScreen from '@/auth-view/AuthScreen';
import TaskeniApp from './controller';
import Booting from './generated/Booting';
import ConnectionBanner from './ConnectionBanner';
import AnnouncementBanner from './features/AnnouncementBanner';
import { nativeShell, postNative } from './features/NativeBridge';
import { preloadScreens } from './features/lazyScreen';
import { offline } from './offline';

// Online but nothing from the server after this long: open the saved copy instead of waiting.
const SAVED_AFTER_MS = 2500;
const NO_COLD = { counts: {}, loaded: [], loading: false };

export default function AppRoot() {
  const { isLoading, isAuthenticated } = useConvexAuth();
  const { signOut: authSignOut } = useAuthActions();
  const connection = useConvexConnectionState();
  const userRef = useRef(null);
  // Signing out inside a native app also disconnects the app's own screens and widgets, and the
  // copy of the workspaces and any unsent edits leave this device.
  const signOut = useMemo(() => async (...args) => {
    const waiting = offline.pendingCount();
    if (waiting > 0 && !window.confirm(waiting === 1 ? "1 change hasn't synced yet. Sign out anyway and discard it?" : waiting + " changes haven't synced yet. Sign out anyway and discard them?")) return undefined;
    postNative({ type: 'unlinked' });
    if (userRef.current) await offline.clearUser(userRef.current);
    return authSignOut(...args);
  }, [authSignOut]);
  const bootRaw = useQuery(api.app.bootstrap, isAuthenticated ? {} : 'skip');
  // Preferences are their own subscription (convex/lib/prefs.ts): opening a task records it as
  // seen, and that shouldn't re-send every teammate's profile.
  const myPrefs = useQuery(api.app.myPrefs, isAuthenticated ? {} : 'skip');
  const boot = useMemo(() => {
    if (!bootRaw || !bootRaw.signedIn || bootRaw.mfaRequired) return bootRaw;
    if (myPrefs === undefined) return undefined;
    return { ...bootRaw, prefs: myPrefs || {} };
  }, [bootRaw, myPrefs]);
  const [wsOverride, setWsOverride] = useState(null);
  const signedIn = !!(boot && boot.signedIn && !boot.mfaRequired);
  const wsId = signedIn ? (wsOverride ?? boot.currentWorkspaceId ?? null) : null;
  const wsArgs = wsId ? { wsId } : 'skip';
  // Tasks finished or archived more than 60 days ago are "cold": loaded per board on request.
  const [cutoff] = useState(() => { const d = new Date(); d.setHours(0, 0, 0, 0); return d.getTime() - 60 * 86400e3; });
  const [coldBoards, setColdBoards] = useState([]);
  const core = useQuery(api.app.workspaceCore, wsArgs);
  const hotTasks = useQuery(api.app.workspaceTasks, wsId ? { wsId, cutoff } : 'skip');
  // Comments and history are separate subscriptions: logging a change doesn't re-send every comment.
  const hotComments = useQuery(api.app.workspaceComments, wsArgs);
  const hotActivity = useQuery(api.app.workspaceActivity, wsId ? { wsId, since: cutoff } : 'skip');
  // Votes on boards with Votes on: their own subscription, so a vote doesn't re-send every task.
  const votes = useQuery(api.app.workspaceVotes, wsArgs);
  // Where tasks also show ("Also show on…"): its own subscription, so moving a placed card doesn't re-send every task.
  const placements = useQuery(api.app.workspacePlacements, wsArgs);
  const coldCounts = useQuery(api.app.coldCounts, wsId ? { wsId, cutoff } : 'skip');
  const cold = useQuery(api.app.coldTasks, wsId && coldBoards.length ? { wsId, boardIds: coldBoards, cutoff } : 'skip');
  const tasks = useMemo(() => {
    if (!hotTasks || !cold || !cold.tasks.length) return hotTasks;
    const seen = new Set(hotTasks.map((t) => t.id));
    return hotTasks.concat(cold.tasks.filter((t) => !seen.has(t.id)));
  }, [hotTasks, cold]);
  const threads = useMemo(() => {
    if (!hotComments || !hotActivity) return undefined;
    if (!cold || (!cold.comments.length && !cold.activity.length)) return { comments: hotComments, activity: hotActivity };
    // Older boards bring their full history, which overlaps the recent window.
    const extra = (rows, have) => { const seen = new Set(have.map((r) => r.id)); return rows.filter((r) => !seen.has(r.id)); };
    return { comments: hotComments.concat(extra(cold.comments, hotComments)), activity: hotActivity.concat(extra(cold.activity, hotActivity)) };
  }, [hotComments, hotActivity, cold]);
  const notes = useQuery(api.app.myNotifications, signedIn ? {} : 'skip');

  const apply = useMutation(api.sync.apply);
  const generateUploadUrl = useMutation(api.account.generateUploadUrl);
  const acceptInvitation = useMutation(api.account.acceptInvitation);
  const declineInvitation = useMutation(api.account.declineInvitation);
  const startTotpSetup = useMutation(api.account.startTotpSetup);
  const confirmTotpSetup = useMutation(api.account.confirmTotpSetup);
  const disableTotp = useMutation(api.account.disableTotp);
  const regenerateBackupCodes = useMutation(api.account.regenerateBackupCodes);
  const deleteAccount = useMutation(api.account.deleteAccount);
  const changePasswordAction = useAction(api.account.changePassword);
  // Inside a native app's window, this device stays linked; every other one is disconnected.
  const changePassword = useCallback((args) => {
    const shell = nativeShell();
    return changePasswordAction(shell && shell.deviceId ? { ...args, deviceId: shell.deviceId } : args);
  }, [changePasswordAction]);
  const signOutOtherSessions = useAction(api.account.signOutOtherSessions);
  const requestVerification = useMutation(api.emails.requestVerification);
  // Feature code calls any other function through the client: convex.query/mutation/action(api.x.y, args).
  const convex = useConvex();

  const apiProps = useMemo(() => ({
    apply, generateUploadUrl, acceptInvitation, declineInvitation, startTotpSetup, confirmTotpSetup,
    disableTotp, regenerateBackupCodes, deleteAccount, changePassword, signOutOtherSessions, signOut,
    requestVerification, convex,
  }), [apply, generateUploadUrl, acceptInvitation, declineInvitation, startTotpSetup, confirmTotpSetup, disableTotp, regenerateBackupCodes, deleteAccount, changePassword, signOutOtherSessions, signOut, requestVerification, convex]);

  // A workspace that disappears (deleted, or you were removed) falls back to the server's choice.
  // Adjusting state during render is React's pattern for resets derived from new data.
  if (wsOverride && core === null) setWsOverride(null);

  const coldInfo = useMemo(() => ({ counts: coldCounts || {}, loaded: coldBoards, loading: coldBoards.length > 0 && cold === undefined }), [coldCounts, coldBoards, cold]);
  const data = useMemo(() => ({ boot, core, tasks, threads, notes, votes, placements, wsId, cold: coldInfo }), [boot, core, tasks, threads, notes, votes, placements, wsId, coldInfo]);

  // Keep a copy of the open workspace on this device, a moment after it settles.
  useEffect(() => {
    if (!signedIn || !notes || (wsId && !(core && hotTasks && threads && votes !== undefined && placements !== undefined))) return undefined;
    const t = setTimeout(() => { offline.saveSnapshot(boot.userId, wsId, { boot, core, tasks: hotTasks, threads, notes, votes, placements, wsId }); }, 2000);
    return () => clearTimeout(t);
  }, [signedIn, boot, wsId, core, hotTasks, threads, notes, votes, placements]);

  // Sentry (src/sentry/options.ts): errors carry the internal user and workspace ids, nothing else.
  const sentryUser = signedIn && boot ? boot.userId : null;
  useEffect(() => {
    Sentry.setUser(sentryUser ? { id: sentryUser } : null);
    Sentry.setTag('workspaceId', wsId || undefined);
  }, [sentryUser, wsId]);

  // The saved copy, read once at start: undefined while reading, null when there is none.
  const [saved, setSaved] = useState(undefined);
  useEffect(() => {
    let on = true;
    offline.lastUser().then((u) => (u ? offline.loadSnapshot(u) : null)).then((snap) => { if (on) setSaved(snap || null); });
    return () => { on = false; };
  }, []);
  // Once the app is up, fetch the screens that load on their own (Settings, Team, …) in idle time.
  const ready = !!(boot || saved);
  useEffect(() => { if (ready) preloadScreens(); }, [ready]);
  const [slow, setSlow] = useState(false);
  useEffect(() => {
    if (boot) return undefined;
    const t = setTimeout(() => setSlow(true), SAVED_AFTER_MS);
    return () => clearTimeout(t);
  }, [boot]);
  // No server: the browser knows it's offline, or nothing connected for a while. Never for a
  // signed-out visitor (auth settled and not signed in) or once the live data is here.
  const browserOffline = typeof navigator !== 'undefined' && navigator.onLine === false;
  const fromSaved = !!saved && !boot && (isLoading || isAuthenticated) && (browserOffline || (slow && !connection.isWebSocketConnected));
  // Switching workspace offline opens that workspace's copy, if it was opened here before.
  useEffect(() => {
    if (!fromSaved || !wsOverride || !saved || saved.wsId === wsOverride) return undefined;
    let on = true;
    offline.loadSnapshot(saved.boot.userId, wsOverride).then((snap) => { if (on && snap) setSaved(snap); });
    return () => { on = false; };
  }, [fromSaved, wsOverride, saved]);
  // Whose copy and unsent edits a sign-out clears (the saved copy's person while offline).
  useEffect(() => {
    const id = (boot && boot.userId) || (saved && saved.boot && saved.boot.userId) || null;
    if (id) userRef.current = id;
  }, [boot, saved]);
  const savedData = useMemo(() => (saved ? {
    boot: saved.boot, core: saved.core, tasks: saved.tasks, threads: saved.threads, notes: saved.notes,
    votes: saved.votes, placements: saved.placements, wsId: saved.wsId, cold: NO_COLD, offline: true,
  } : null), [saved]);

  useEffect(() => {
    // Signed out: sign in, then come back here (e.g. /settings/billing from the pricing page).
    if (!isLoading && !isAuthenticated) {
      const here = window.location.pathname + window.location.search;
      window.location.replace(here && here !== '/' ? '/signin?next=' + encodeURIComponent(here) : '/signin');
    }
  }, [isLoading, isAuthenticated]);

  if (!fromSaved) {
    if (isLoading || !isAuthenticated || !boot) return <Booting v={{ skeletonColumns: [1, 2, 3, 4] }} />;
    if (boot.mfaRequired) return <AuthScreen initialStep="twofa" />;
    if (!boot.signedIn) return <Booting v={{ skeletonColumns: [1, 2, 3, 4] }} />;
  }
  // The same tree either way, so the app keeps running (and sends what waited) when the live data arrives.
  const who = fromSaved ? saved.boot.userId : boot.userId;
  return (
    <>
      <TaskeniApp key={who} data={fromSaved ? savedData : data} api={apiProps} onWorkspace={(id) => { setColdBoards([]); setWsOverride(id); }} onColdBoard={(boardId, on) => setColdBoards((cur) => (on ? (cur.includes(boardId) ? cur : cur.concat([boardId])) : cur.filter((b) => b !== boardId)))} />
      <ConnectionBanner fromSaved={fromSaved} />
      <AnnouncementBanner />
    </>
  );
}
