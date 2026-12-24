/* Who else is looking at this board or task right now: small avatars, live (heartbeats every 10 s;
   a closed tab drops out within ~30 s, or at once when the browser sends its goodbye). */
import usePresence from '@convex-dev/presence/react';
import { api } from '../../../convex/_generated/api';
import { DS } from '@/ds';

function Faces({ app, room }) {
  const me = app.S.session.userId;
  const state = usePresence(api.presence, room, me);
  const others = (state || []).filter((p) => p.online && p.userId !== me).map((p) => app.S.users[p.userId]).filter(Boolean);
  if (!others.length) return null;
  const names = others.map((u) => u.name.split(' ')[0]);
  const label = (names.length > 2 ? names.slice(0, 2).join(', ') + ' and ' + (names.length - 2) + ' more' : names.join(' and ')) + (others.length === 1 ? ' is' : ' are') + ' here now';
  return (
    <span title={label} aria-label={label} role="status" style={{ display: 'inline-flex', alignItems: 'center', gap: 8 }}>
      <span aria-hidden="true" style={{ width: 7, height: 7, borderRadius: '50%', background: 'var(--state-success, var(--accent-green, currentColor))' }} />
      <DS.AvatarGroup members={others.map((u) => ({ id: u.id, name: u.name, color: u.color, src: u.avatar || null }))} size="sm" max={3} />
    </span>
  );
}

/** A board or task made a moment ago isn't on the server until its first save lands; joining its room before that fails. */
function saved(app, room) {
  const [kind, id] = room.split(':');
  const known = app._shadow && app._shadow[kind + 's'];
  if (known && !known[id]) return false;
  // A new record is sent whole, its name or title with it and where it belongs; an edit sends only what changed.
  return !(app._pendingOps || []).some((batch) => batch.ops.some((op) => op.id === id && op.f && (op.c === 'boards' ? 'wsId' in op.f : 'title' in op.f && 'listId' in op.f)));
}

export function PresenceFaces({ v, app: appProp, room }) {
  const app = appProp || (v && v.ctrl);
  if (!app || !app.S || !room || /undefined$/.test(room) || !saved(app, room)) return null;
  return <Faces key={room} app={app} room={room} />;
}
