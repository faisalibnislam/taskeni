'use client';

/* A quiet notice while the live connection is down, or while the app shows the copy saved on this
   device (fromSaved), with how many edits wait to sync. Edits are kept on the device
   (src/app-view/offline.js) and sent in order once the connection is back. Waits a moment so
   brief blips don't flash; says "Syncing" while the waiting edits go out. */
import { useConvexConnectionState } from 'convex/react';
import { useEffect, useState, useSyncExternalStore } from 'react';
import { DS } from '@/ds';
import { offline } from './offline';

const GRACE_MS = 1500;

/** The banner's words: null when there's nothing to say. Exported for tests. */
export function bannerText({ down, fromSaved, waiting }) {
  const changes = waiting === 1 ? '1 change' : waiting + ' changes';
  if (fromSaved) {
    return waiting
      ? "You're offline, showing what's saved on this device. " + changes + ' will sync when you’re back online.'
      : "You're offline, showing what's saved on this device. Changes you make sync when you’re back online.";
  }
  if (down) {
    return waiting
      ? 'Reconnecting… ' + changes + ' waiting to sync.'
      : 'Reconnecting… Changes you make now sync when you’re back online.';
  }
  return waiting ? 'Syncing ' + changes + '…' : null;
}

export default function ConnectionBanner({ fromSaved = false }) {
  const state = useConvexConnectionState();
  const waiting = useSyncExternalStore(offline.subscribePending, offline.pendingCount, () => 0);
  const down = state.hasEverConnected && !state.isWebSocketConnected;
  const text = bannerText({ down, fromSaved, waiting });
  const [graceOver, setGraceOver] = useState(false);
  useEffect(() => {
    if (!text) return undefined;
    const t = setTimeout(() => setGraceOver(true), GRACE_MS);
    return () => { clearTimeout(t); setGraceOver(false); };
  }, [text]);
  if (!text || (!graceOver && !fromSaved)) return null;
  return (
    <div role="status" aria-live="polite" style={{
      position: 'fixed', left: '50%', bottom: 'calc(env(safe-area-inset-bottom, 0px) + 96px)', transform: 'translateX(-50%)',
      zIndex: 'var(--z-toast)', display: 'flex', alignItems: 'center', gap: 8, maxWidth: 'calc(100vw - 32px)',
      padding: '8px 16px', borderRadius: 'var(--radius-pill)', background: 'var(--surface-inverse)', color: 'var(--text-inverse)',
      boxShadow: 'var(--shadow-popover)', font: 'var(--type-body-sm)',
    }}>
      {fromSaved ? <DS.Icon name="cloud-off" size={14} /> : <DS.Spinner size={14} />}
      <span>{text}</span>
    </div>
  );
}
