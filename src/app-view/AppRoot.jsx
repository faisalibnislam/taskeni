'use client';

/* Connects the ported app controller to Convex: live queries in, mutations out. */
import { useAuthActions } from '@convex-dev/auth/react';
import { useAction, useConvex, useConvexAuth, useMutation, useQuery } from 'convex/react';
import { useEffect, useMemo, useState } from 'react';
import { api } from '../../convex/_generated/api';
import AuthScreen from '@/auth-view/AuthScreen';
import TaskeniApp from './controller';
import Booting from './generated/Booting';
import ConnectionBanner from './ConnectionBanner';
import AnnouncementBanner from './features/AnnouncementBanner';
import { postNative } from './features/NativeBridge';

export default function AppRoot() {
  const { isLoading, isAuthenticated } = useConvexAuth();
  const { signOut: authSignOut } = useAuthActions();
  // Signing out inside the iOS/Mac app also disconnects the app's own screens and widgets.
  const signOut = useMemo(() => async (...args) => { postNative({ type: 'unlinked' }); return authSignOut(...args); }, [authSignOut]);
  const boot = useQuery(api.app.bootstrap, isAuthenticated ? {} : 'skip');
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
  const changePassword = useAction(api.account.changePassword);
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

  useEffect(() => {
    // Signed out: sign in, then come back here (e.g. /settings/billing from the pricing page).
    if (!isLoading && !isAuthenticated) {
      const here = window.location.pathname + window.location.search;
      window.location.replace(here && here !== '/' ? '/signin?next=' + encodeURIComponent(here) : '/signin');
    }
  }, [isLoading, isAuthenticated]);

  if (isLoading || !isAuthenticated || !boot) return <Booting v={{ skeletonColumns: [1, 2, 3, 4] }} />;
  if (boot.mfaRequired) return <AuthScreen initialStep="twofa" />;
  if (!boot.signedIn) return <Booting v={{ skeletonColumns: [1, 2, 3, 4] }} />;
  return (
    <>
      <TaskeniApp key={boot.userId} data={data} api={apiProps} onWorkspace={(id) => { setColdBoards([]); setWsOverride(id); }} onColdBoard={(boardId, on) => setColdBoards((cur) => (on ? (cur.includes(boardId) ? cur : cur.concat([boardId])) : cur.filter((b) => b !== boardId)))} />
      <ConnectionBanner />
      <AnnouncementBanner />
    </>
  );
}
