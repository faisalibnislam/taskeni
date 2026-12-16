/* Save status in the top bar: "Saving…" while changes are on their way, "Saved" once the server
   has them, "Offline. Changes will sync later" while the connection is down. */
import { useConvexConnectionState } from 'convex/react';
import { DS } from '@/ds';

export function SyncStatus({ v }) {
  const app = v && v.ctrl;
  const conn = useConvexConnectionState();
  if (!app || !app.state) return null;
  const offline = conn.hasEverConnected && !conn.isWebSocketConnected;
  const saving = (app.state.saving || 0) > 0 || conn.hasInflightRequests;
  const label = offline ? 'Offline. Changes will sync later' : saving ? 'Saving…' : app.state.savedAt ? 'Saved' : '';
  if (!label) return null;
  const icon = offline ? 'cloud-off' : saving ? null : 'check';
  return (
    <span role="status" aria-live="polite" className="tk-hide-sm" style={{ display: 'inline-flex', alignItems: 'center', gap: 8, marginRight: 4, font: 'var(--type-meta)', color: offline ? 'var(--text-warning)' : 'var(--text-tertiary)', whiteSpace: 'nowrap' }}>
      {saving && !offline ? <DS.Spinner size={12} /> : icon ? <DS.Icon name={icon} size={13} /> : null}
      {label}
    </span>
  );
}
