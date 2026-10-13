'use client';

/* Connects the ported app controller to Convex: live queries in, mutations out. */
import { useAuthActions } from '@convex-dev/auth/react';
import { useAction, useConvexAuth, useMutation, useQuery } from 'convex/react';
import { useEffect, useMemo, useState } from 'react';
import { api } from '../../convex/_generated/api';
import AuthScreen from '@/auth-view/AuthScreen';
import TaskeniApp from './controller';
import Booting from './generated/Booting';
import ConnectionBanner from './ConnectionBanner';

export default function AppRoot() {
  const { isLoading, isAuthenticated } = useConvexAuth();
  const { signOut } = useAuthActions();
  const boot = useQuery(api.app.bootstrap, isAuthenticated ? {} : 'skip');
  const [wsOverride, setWsOverride] = useState(null);
  const signedIn = !!(boot && boot.signedIn && !boot.mfaRequired);
  const wsId = signedIn ? (wsOverride ?? boot.currentWorkspaceId ?? null) : null;
  const wsArgs = wsId ? { wsId } : 'skip';
  const core = useQuery(api.app.workspaceCore, wsArgs);
  const tasks = useQuery(api.app.workspaceTasks, wsArgs);
  const threads = useQuery(api.app.workspaceThreads, wsArgs);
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

  const apiProps = useMemo(() => ({
    apply, generateUploadUrl, acceptInvitation, declineInvitation, startTotpSetup, confirmTotpSetup,
    disableTotp, regenerateBackupCodes, deleteAccount, changePassword, signOutOtherSessions, signOut,
  }), [apply, generateUploadUrl, acceptInvitation, declineInvitation, startTotpSetup, confirmTotpSetup, disableTotp, regenerateBackupCodes, deleteAccount, changePassword, signOutOtherSessions, signOut]);

  // A workspace that disappears (deleted, or you were removed) falls back to the server's choice.
  // Adjusting state during render is React's pattern for resets derived from new data.
  if (wsOverride && core === null) setWsOverride(null);

  const data = useMemo(() => ({ boot, core, tasks, threads, notes, wsId }), [boot, core, tasks, threads, notes, wsId]);

  useEffect(() => {
    if (!isLoading && !isAuthenticated) window.location.replace('/signin');
  }, [isLoading, isAuthenticated]);

  if (isLoading || !isAuthenticated || !boot) return <Booting v={{ skeletonColumns: [1, 2, 3, 4] }} />;
  if (boot.mfaRequired) return <AuthScreen initialStep="twofa" />;
  if (!boot.signedIn) return <Booting v={{ skeletonColumns: [1, 2, 3, 4] }} />;
  return (
    <>
      <TaskeniApp data={data} api={apiProps} onWorkspace={setWsOverride} />
      <ConnectionBanner />
    </>
  );
}
