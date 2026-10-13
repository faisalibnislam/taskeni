'use client';

/* A quiet notice while the live connection is down. Convex queues edits made offline and sends
   them once it reconnects, so the copy can promise that. Waits a moment so brief blips don't flash. */
import { useConvexConnectionState } from 'convex/react';
import { useEffect, useState } from 'react';
import { DS } from '@/ds';

export default function ConnectionBanner() {
  const state = useConvexConnectionState();
  const down = state.hasEverConnected && !state.isWebSocketConnected;
  const [show, setShow] = useState(false);
  useEffect(() => {
    if (!down) { setShow(false); return undefined; }
    const t = setTimeout(() => setShow(true), 1500);
    return () => clearTimeout(t);
  }, [down]);
  if (!show) return null;
  return (
    <div role="status" aria-live="polite" style={{
      position: 'fixed', left: '50%', bottom: 'calc(env(safe-area-inset-bottom, 0px) + 96px)', transform: 'translateX(-50%)',
      zIndex: 'var(--z-toast)', display: 'flex', alignItems: 'center', gap: 8, maxWidth: 'calc(100vw - 32px)',
      padding: '8px 14px', borderRadius: 'var(--radius-pill)', background: 'var(--surface-inverse)', color: 'var(--text-inverse)',
      boxShadow: 'var(--shadow-popover)', font: 'var(--type-body-sm)',
    }}>
      <DS.Spinner size={14} />
      <span>Reconnecting… Changes you make now sync when you're back online.</span>
    </div>
  );
}
