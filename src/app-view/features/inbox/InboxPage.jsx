/*
 * Inbox (/inbox), like Asana's: what people did that concerns you, one card per task.
 *
 *   - Tabs: Activity (everything not archived), Bookmarks, @Mentioned, Assigned to me, Archive.
 *   - Filters: unread only, kind, person, board, and search (tasks, people, comment text).
 *   - A card gathers the task's updates (newest first) with each person's photo, and shows comment
 *     text. From the card: reply (with @mentions), like a comment, mark the task done, bookmark,
 *     remind me later, mark read or unread (U), archive (E). Opening a card marks it read; on a wide screen the task opens
 *     beside the list (TaskOpen, docked) so you can work down the inbox.
 *   - Archive all archives everything in view, with Undo. A new update on an archived task comes
 *     in unarchived, so the task returns to Activity by itself.
 *   - Remind me keeps the card where it is; at the chosen time a reminder notification for the task
 *     arrives (convex/inbox.ts), which moves the card to the top.
 *
 * Read, archived and bookmarked are fields on the notifications, saved through the normal sync.
 */
import { useMemo, useState } from 'react';
import { useMutation, useQuery } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { DS } from '@/ds';
import { errorText } from '../ui';
import { dueInfo } from '../home/HomeExtras';
import { keyOrParent } from '../subtasks';

const TABS = [
  { value: 'activity', label: 'Activity' },
  { value: 'bookmarks', label: 'Bookmarks' },
  { value: 'mentions', label: '@Mentioned' },
  { value: 'assigned', label: 'Assigned to me' },
  { value: 'archive', label: 'Archive' },
];
const IN_TAB = {
  activity: (n) => !n.archived,
  bookmarks: (n) => !!n.bookmarked,
  mentions: (n) => !n.archived && n.kind === 'mention',
  assigned: (n) => !n.archived && n.kind === 'assigned',
  archive: (n) => !!n.archived,
};
const KINDS = [
  { value: 'comment', label: 'Comments', icon: 'message-square', match: ['comment'] },
  { value: 'mention', label: 'Mentions', icon: 'at-sign', match: ['mention'] },
  { value: 'assigned', label: 'Assigned', icon: 'user-plus', match: ['assigned'] },
  { value: 'deadline', label: 'Due dates', icon: 'clock', match: ['deadline'] },
  { value: 'nudge', label: 'Nudges', icon: 'bell', match: ['nudge'] },
  { value: 'reminder', label: 'Reminders', icon: 'alarm-clock', match: ['reminder', 'snooze'] },
  { value: 'alert', label: 'Alerts', icon: 'triangle-alert', match: ['team', 'system', 'automation', 'form'] },
];
const KIND_OF = Object.fromEntries(KINDS.flatMap((k) => k.match.map((m) => [m, k])));
// "commented on" reads as "commented" when the task is the card's title.
const VERB = { comment: 'commented', mention: 'mentioned you', assigned: 'assigned you', nudge: 'nudged you about this', deadline: null, reminder: null, snooze: null };

const ellipsis = { whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis', maxWidth: '100%' };
const meta = { font: 'var(--type-meta)', color: 'var(--text-tertiary)' };

/** My notifications the Inbox shows: kinds I haven't turned off, on tasks I can still see. */
export function myNotifications(app) {
  const S = app.S, T = app.T, me = S.session.userId;
  const prefs = S.prefs.notify || {};
  const off = { assigned: prefs.assigned === false, mention: prefs.mentions === false, comment: prefs.comments === false, deadline: prefs.deadlines === false };
  return S.notifications.filter((n) => {
    if (n.userId !== me || off[n.kind]) return false;
    if (!n.taskId) return n.kind === 'system' || n.kind === 'team';
    const t = S.tasks[n.taskId];
    return t && !t.archived && T.canSeeBoard(S, S.boards[t.boardId], me);
  });
}

/** Where in the task a notification points: its comment, Assignees, or Due date (see openTask). */
export function focusFor(t, n) {
  const c = commentFor(t, n);
  if (c) return 'c-' + c.id;
  if (n.kind === 'assigned') return 'tf-assignees';
  if (n.kind === 'deadline') return 'tf-due';
  return null;
}

/** Opens what a notification is about: its task (at the comment or field), or the Team page or Members for the others. */
export function openNotification(app, n) {
  const S = app.S;
  const t = n.taskId ? S.tasks[n.taskId] : null;
  if (t) app.openTask(t, focusFor(t, n));
  else if (n.kind === 'team') app.go(n.actorId ? '/team/' + n.actorId : n.boardId && S.boards[n.boardId] ? '/b/' + n.boardId : '/team');
  else app.go('/members');
}

/** The comment a comment or mention notification is about: the actor's comment on the task closest in time. */
function commentFor(t, n) {
  if (!t || (n.kind !== 'comment' && n.kind !== 'mention')) return null;
  let best = null;
  for (const c of t.comments || []) {
    if (c.authorId !== n.actorId) continue;
    // A mention is in the comment's text, so prefer comments that name me.
    if (n.kind === 'mention' && best && /@/.test(best.body) && !/@/.test(c.body)) continue;
    if (!best || Math.abs(c.createdAt - n.at) < Math.abs(best.createdAt - n.at) || (n.kind === 'mention' && /@/.test(c.body) && !/@/.test(best.body))) best = c;
  }
  return best;
}

/** Read marks every update on the card read; unread marks only the newest, as Asana does. */
function markRead(app, g, read) {
  g.items.forEach((n, i) => { if (read) n.read = true; else if (i === 0) n.read = false; });
  app.touch();
}

/** Times for Remind me, in the viewer's own time zone. */
function remindTimes(now) {
  const at = (d, h) => { const x = new Date(d); x.setHours(h, 0, 0, 0); return x.getTime(); };
  const later = Math.ceil((now + 3 * 3600e3) / 900e3) * 900e3;
  const tomorrow = at(now + 86400e3, 9);
  const d = new Date(now);
  const monday = at(now + (((8 - d.getDay()) % 7) || 7) * 86400e3, 9);
  return [
    ...(new Date(later).getDate() === d.getDate() ? [{ id: 'later', label: 'Later today', at: later }] : []),
    { id: 'tomorrow', label: 'Tomorrow', at: tomorrow },
    { id: 'monday', label: 'Next Monday', at: monday },
  ];
}
const fmtWhen = (ms) => new Date(ms).toLocaleString([], { weekday: 'short', month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' });
const toLocalInput = (ms) => { const d = new Date(ms - new Date(ms).getTimezoneOffset() * 60e3); return d.toISOString().slice(0, 16); };

function PickTime({ onPick, onClose }) {
  const [now] = useState(() => Date.now());
  const [val, setVal] = useState(() => toLocalInput(now + 86400e3));
  const ms = val ? new Date(val).getTime() : NaN;
  const ok = ms > now;
  return (
    <DS.Dialog open title="Remind me" width={400} onClose={onClose}
      footer={<><DS.Button variant="subtle" onClick={onClose}>Cancel</DS.Button><DS.Button variant="primary" disabled={!ok} onClick={() => onPick(ms)}>Set reminder</DS.Button></>}>
      <label style={{ display: 'flex', flexDirection: 'column', gap: 8, font: 'var(--type-label)' }}>
        Date and time
        <input type="datetime-local" value={val} min={toLocalInput(now)} onChange={(e) => setVal(e.target.value)}
          style={{ height: 'var(--control-height-md)', padding: '0 12px', border: '1px solid var(--border-default)', borderRadius: 'var(--radius-lg)', background: 'var(--surface-default)', color: 'var(--text-primary)', font: 'var(--type-body-sm)' }} />
      </label>
      {!ok && val ? <p style={{ ...meta, color: 'var(--text-danger)', margin: '8px 0 0' }}>Pick a time in the future.</p> : null}
    </DS.Dialog>
  );
}

function ActionButton({ icon, label, onClick, on, disabled, title, bubble }) {
  return (
    <button type="button" onClick={(e) => { if (bubble) return; e.stopPropagation(); onClick(e); }} disabled={disabled} aria-pressed={on === undefined ? undefined : on} title={title || label} className="tkhb"
      style={{ display: 'inline-flex', alignItems: 'center', gap: 8, height: 28, padding: '0 8px', border: '1px solid var(--border-subtle)', borderRadius: 'var(--radius-md)', background: on ? 'var(--tk-hero)' : 'var(--surface-default)', color: 'var(--text-primary)', cursor: disabled ? 'default' : 'pointer', font: 'var(--type-label-sm)', opacity: disabled ? 0.5 : 1, whiteSpace: 'nowrap' }}>
      <DS.Icon name={icon} size={13} color="currentColor" />{label}
    </button>
  );
}

export function Update({ app, n, t, compact, onOpen }) {
  const S = app.S, me = S.session.userId;
  const who = n.actorId ? S.users[n.actorId] : null;
  const c = commentFor(t, n);
  const liked = c ? ((c.reactions || {}).like || []).filter((id) => S.users[id]) : [];
  const verb = t ? VERB[n.kind] : null;
  const line = !t ? (who ? who.name + ' ' : '') + n.text
    : n.kind === 'reminder' ? 'Reminder for you'
    : n.kind === 'snooze' ? 'Back from snooze'
    : n.kind === 'deadline' ? n.text.charAt(0).toUpperCase() + n.text.slice(1)
    : (who ? who.name : 'Someone') + ' ' + (verb || n.text);
  return (
    <div onClick={onOpen ? (e) => { if (!e.target.closest('button')) { e.stopPropagation(); onOpen(n); } } : undefined} style={{ display: 'flex', gap: 12, alignItems: 'flex-start' }}>
      {who ? <DS.Avatar name={who.name} src={who.avatar || null} color={who.color} size="sm" />
        : <span style={{ width: 28, height: 28, flex: '0 0 auto', borderRadius: '50%', display: 'inline-flex', alignItems: 'center', justifyContent: 'center', background: 'var(--surface-muted)' }}><DS.Icon name={(KIND_OF[n.kind] || {}).icon || 'bell'} size={14} /></span>}
      <div style={{ flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 4 }}>
        <span style={{ display: 'flex', alignItems: 'baseline', gap: 8 }}>
          <span style={{ flex: 1, minWidth: 0, font: (n.read ? 'var(--weight-regular)' : 'var(--weight-medium)') + ' var(--text-sm)/1.35 var(--font-core)', color: 'var(--text-primary)' }}>{line}</span>
          <span style={{ ...meta, whiteSpace: 'nowrap' }}>{app.T.relTime(n.at, app.nowMs())}</span>
          {!n.read ? <span aria-label="Unread" style={{ width: 8, height: 8, borderRadius: '50%', background: 'var(--text-danger)', flex: '0 0 auto', alignSelf: 'center' }} /> : null}
        </span>
        {c && compact ? (
          <span style={{ padding: '4px 8px', borderRadius: 'var(--radius-md)', background: 'var(--surface-page)', font: 'var(--type-meta)', color: 'var(--text-secondary)', display: '-webkit-box', WebkitLineClamp: 2, WebkitBoxOrient: 'vertical', overflow: 'hidden' }}>{c.body}</span>
        ) : null}
        {c && !compact ? (
          <span style={{ display: 'flex', alignItems: 'flex-end', gap: 8 }}>
            <span style={{ flex: 1, minWidth: 0, padding: '8px 12px', borderRadius: 'var(--radius-lg)', background: 'var(--surface-page)', font: 'var(--type-body-sm)', color: 'var(--text-primary)', whiteSpace: 'pre-wrap', display: '-webkit-box', WebkitLineClamp: 4, WebkitBoxOrient: 'vertical', overflow: 'hidden' }}>{c.body}</span>
            <ActionButton icon="thumbs-up" label={liked.length ? String(liked.length) : 'Like'} on={liked.includes(me)}
              title={liked.length ? 'Liked by ' + liked.map((id) => S.users[id].name.split(' ')[0]).join(', ') : 'Like this comment'}
              onClick={() => app.toggleReaction(c, 'like')} />
          </span>
        ) : null}
      </div>
    </div>
  );
}

function Card({ app, g, tab, reminder, onRemind, onArchive, selected }) {
  const S = app.S, T = app.T, me = S.session.userId;
  const [more, setMore] = useState(false);
  const [replying, setReplying] = useState(false);
  const [draft, setDraft] = useState('');
  const t = g.t;
  const board = t ? S.boards[t.boardId] : null;
  const list = t ? S.lists[t.listId] : null;
  const shown = more ? g.items : g.items.slice(0, 3);
  const unread = g.items.some((n) => !n.read);
  const bookmarked = g.items.some((n) => n.bookmarked);
  const due = t ? dueInfo(T, S.demoDate, t) : null;
  const people = t ? (t.assigneeIds || []).map((id) => S.users[id]).filter(Boolean) : [];
  const mine = t && (t.assigneeIds || []).includes(me);
  // The card opens at its newest update; an older update opens at that one.
  const open = (n = g.items[0]) => {
    g.items.forEach((x) => { x.read = true; });
    app.touch();
    openNotification(app, n);
  };
  // Unread again: the newest update shows as new (and counts on the bell) until the card is opened.
  const toggleRead = () => markRead(app, g, unread);
  const toggleBookmark = () => { const next = !bookmarked; g.items.forEach((n) => { n.bookmarked = next; }); app.touch(); };
  const post = () => {
    const body = draft.trim();
    if (!body) return;
    app.addComment(t, body);
    g.items.forEach((n) => { n.read = true; });
    setDraft(''); setReplying(false);
  };
  const times = remindTimes(app.nowMs());
  return (
    <article data-ctx={t ? 'task:' + t.id : undefined} tabIndex={0} aria-label={(t ? t.title : 'Update') + (unread ? ', unread' : '')}
      className="tkhcard" data-selected={selected ? '' : undefined}
      // The whole card opens the task; its own buttons, menus and the reply box do their own thing.
      onClick={(e) => { if (!e.target.closest('button, a, input, textarea, select, [role="menu"], [role="menuitem"]')) open(); }}
      onKeyDown={(e) => {
        if (e.target !== e.currentTarget) return;
        if (e.key === 'Enter') { e.preventDefault(); open(); }
        if (e.key === 'e' || e.key === 'E') { e.preventDefault(); onArchive(g); }
        if (e.key === 'u' || e.key === 'U') { e.preventDefault(); toggleRead(); }
      }}
      // Read cards: the same white at 75% opacity, so the page shows through a little (the text stays solid).
      style={{ display: 'flex', flexDirection: 'column', gap: 12, padding: '16px 16px', borderRadius: 'var(--radius-3xl)', background: unread ? 'var(--surface-default)' : 'color-mix(in srgb, var(--surface-default) 75%, transparent)', border: '1px solid ' + (selected ? 'var(--text-primary)' : 'var(--border-subtle)'), boxShadow: 'var(--shadow-xs)', outlineOffset: 2, cursor: 'pointer' }}>
      {t ? (
        <div style={{ display: 'flex', alignItems: 'flex-start', gap: 12 }}>
          {board ? <DS.BoardIcon board={board} size="sm" /> : null}
          <span style={{ flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 3 }}>
            <span style={{ font: (unread ? 'var(--weight-semibold, 600)' : 'var(--weight-medium)') + ' var(--text-md)/1.3 var(--font-core)', color: t.done ? 'var(--text-tertiary)' : 'var(--text-primary)', textDecoration: t.done ? 'line-through' : 'none', ...ellipsis }}>{t.title}</span>
            <span style={{ ...meta, ...ellipsis }}>{keyOrParent(S, t)}{board ? ' · ' + board.name : ''}{list ? ' · ' + list.name : ''}</span>
          </span>
          <span style={{ display: 'flex', alignItems: 'center', gap: 8, flex: '0 0 auto' }}>
            {t.done ? <span style={{ padding: '2px 8px', borderRadius: 'var(--radius-md)', background: 'var(--surface-success-subtle)', color: 'var(--text-success)', font: 'var(--type-label-sm)' }}>Done</span>
              : due ? <DS.DueDateBadge size="sm" status={due.status} date={due.label} /> : null}
            {people.length ? <DS.AvatarGroup members={people.map((u) => ({ id: u.id, name: u.name, src: u.avatar || null, color: u.color }))} size="xs" max={3} /> : null}
          </span>
        </div>
      ) : null}
      <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
        {shown.map((n) => <Update key={n.id} app={app} n={n} t={t} onOpen={open} />)}
        {g.items.length > 3 ? (
          <button type="button" onClick={() => setMore((x) => !x)} style={{ alignSelf: 'flex-start', border: 'none', background: 'none', padding: '0 0 0 40px', cursor: 'pointer', color: 'var(--text-secondary)', font: 'var(--type-meta)' }}>
            {more ? 'Show fewer' : 'Show ' + (g.items.length - 3) + ' earlier ' + (g.items.length - 3 === 1 ? 'update' : 'updates')}
          </button>
        ) : null}
      </div>
      {reminder ? (
        <span style={{ display: 'inline-flex', alignSelf: 'flex-start', alignItems: 'center', gap: 8, padding: '3px 4px 3px 8px', borderRadius: 'var(--radius-md)', background: 'var(--surface-warning-subtle)', color: 'var(--text-warning)', font: 'var(--type-label-sm)' }}>
          <DS.Icon name="alarm-clock" size={13} color="currentColor" /> Reminder {fmtWhen(reminder.at)}
          <DS.IconButton icon="x" size="sm" variant="subtle" label="Cancel the reminder" onClick={() => onRemind(g, null, reminder)} style={{ width: 20, height: 20 }} />
        </span>
      ) : null}
      {replying ? (
        <div style={{ display: 'flex', flexDirection: 'column', gap: 8, cursor: 'default' }}>
          <DS.Textarea value={draft} rows={3} placeholder={'Reply on “' + t.title + '”. Type @ and a first name to mention someone.'} autoFocus
            onChange={(e) => setDraft(e.target.value)} onKeyDown={(e) => { if ((e.metaKey || e.ctrlKey) && e.key === 'Enter') { e.preventDefault(); post(); } if (e.key === 'Escape') setReplying(false); }} />
          <span style={{ display: 'flex', gap: 8, justifyContent: 'flex-end' }}>
            <DS.Button size="sm" variant="subtle" onClick={() => setReplying(false)}>Cancel</DS.Button>
            <DS.Button size="sm" variant="primary" disabled={!draft.trim()} onClick={post}>Post reply</DS.Button>
          </span>
        </div>
      ) : null}
      <div style={{ display: 'flex', alignItems: 'center', gap: 8, flexWrap: 'wrap' }}>
        {t ? <ActionButton icon="message-square" label="Reply" onClick={() => setReplying((x) => !x)} on={replying} /> : null}
        {mine && !t.done ? <ActionButton icon="check" label="Mark done" onClick={() => app.toggleDone(t.id)} /> : null}
        <ActionButton icon="bookmark" label={bookmarked ? 'Bookmarked' : 'Bookmark'} on={bookmarked} onClick={toggleBookmark} />
        {t ? (
          <DS.DropdownMenu align="left" width={260}
            trigger={<ActionButton icon="alarm-clock" label="Remind me" on={!!reminder} bubble />}
            items={times.map((x) => ({ id: x.id, label: x.label + ', ' + new Date(x.at).toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' }), icon: 'clock', at: x.at })).concat([{ separator: true }, { id: 'pick', label: 'Pick a date and time…', icon: 'calendar' }])}
            onSelect={(it) => onRemind(g, it.id === 'pick' ? 'pick' : it.at)} />
        ) : null}
        <span style={{ flex: 1 }} />
        <ActionButton icon={unread ? 'check' : 'circle'} label={unread ? 'Mark read' : 'Mark unread'} title={(unread ? 'Mark read' : 'Mark unread') + ' (U)'} onClick={toggleRead} />
        <ActionButton icon={tab === 'archive' ? 'archive-restore' : 'archive'} label={tab === 'archive' ? 'Move to inbox' : 'Archive'} title={tab === 'archive' ? 'Move back to the inbox' : 'Archive (E)'} onClick={() => onArchive(g)} />
      </div>
    </article>
  );
}

export function InboxPage({ v }) {
  const app = v && v.ctrl;
  const reminders = useQuery(api.inbox.reminders, {});
  const setReminder = useMutation(api.inbox.setReminder);
  const clearReminder = useMutation(api.inbox.clearReminder);
  const [picking, setPicking] = useState(null);
  const ui = app ? app.state.ui : {};
  const rev = app && app.state.rev;
  const mine = useMemo(() => (app ? myNotifications(app) : []), [app, rev]); // eslint-disable-line react-hooks/exhaustive-deps
  if (!app) return null;
  const S = app.S;
  const tab = ui.inboxTab || 'activity';
  const q = ui.inboxQ || '', unreadOnly = !!ui.inboxUnread, kinds = ui.inboxKinds || [], person = ui.inboxPerson || 'all', board = ui.inboxBoard || 'all';
  const limit = ui.inboxLimit || 40;
  const set = (patch) => app.setUI({ inboxLimit: 40, ...patch });
  const words = q.trim().toLowerCase().split(/\s+/).filter(Boolean);

  const tabCount = (k) => {
    const rows = mine.filter(IN_TAB[k]);
    const ids = new Set(rows.filter((n) => k === 'archive' || k === 'bookmarks' || !n.read).map((n) => n.taskId || n.id));
    return ids.size;
  };
  const pass = (n) => {
    if (!IN_TAB[tab](n)) return false;
    if (kinds.length && !kinds.includes((KIND_OF[n.kind] || {}).value)) return false;
    if (person !== 'all' && n.actorId !== person) return false;
    if (board !== 'all' && (n.taskId ? (S.tasks[n.taskId] || {}).boardId : n.boardId) !== board) return false;
    if (words.length) {
      const t = n.taskId ? S.tasks[n.taskId] : null;
      const c = commentFor(t, n);
      const hay = [t && t.title, t && t.key, t && (S.boards[t.boardId] || {}).name, (S.users[n.actorId] || {}).name, n.text, c && c.body].filter(Boolean).join(' ').toLowerCase();
      if (!words.every((w) => hay.includes(w))) return false;
    }
    return true;
  };
  const groupsMap = new Map();
  for (const n of mine) {
    if (!pass(n)) continue;
    const key = n.taskId || n.id;
    const g = groupsMap.get(key) || groupsMap.set(key, { key, t: n.taskId ? S.tasks[n.taskId] : null, items: [] }).get(key);
    g.items.push(n);
  }
  let groups = [...groupsMap.values()];
  groups.forEach((g) => g.items.sort((a, b) => b.at - a.at));
  if (unreadOnly) groups = groups.filter((g) => g.items.some((n) => !n.read));
  groups.sort((a, b) => b.items[0].at - a.items[0].at);
  const shown = groups.slice(0, limit);
  const remindOf = new Map((reminders || []).map((r) => [r.taskId, r]));

  const archive = (gs) => {
    const back = tab === 'archive';
    const before = gs.flatMap((g) => g.items.map((n) => [n, n.archived, n.read]));
    gs.forEach((g) => g.items.forEach((n) => { n.archived = !back; if (!back) n.read = true; }));
    app.touch();
    app.pushToast({
      title: back ? (gs.length === 1 ? 'Moved back to your inbox' : gs.length + ' moved back to your inbox') : (gs.length === 1 ? 'Archived' : gs.length + ' archived'),
      undo: true, undoAction: () => { before.forEach(([n, a, r]) => { n.archived = a; n.read = r; }); app.touch(); },
    });
  };
  const remind = async (g, at, existing) => {
    if (at === 'pick') { setPicking(g); return; }
    try {
      if (at === null) { await clearReminder({ id: existing.id }); app.pushToast({ title: 'Reminder cancelled' }); return; }
      await setReminder({ taskId: g.t.id, at });
      app.pushToast({ tone: 'success', title: 'Reminder set for ' + fmtWhen(at) });
    } catch (err) { app.pushToast({ tone: 'error', title: 'Couldn’t set the reminder', description: errorText(err) }); }
  };
  const markAll = () => { const rows = groups.flatMap((g) => g.items).filter((n) => !n.read); rows.forEach((n) => { n.read = true; }); app.touch(); app.pushToast({ title: rows.length + ' marked read', undo: true, undoAction: () => { rows.forEach((n) => { n.read = false; }); app.touch(); } }); };

  const unreadCount = groups.reduce((n, g) => n + g.items.filter((x) => !x.read).length, 0);
  const confirm = ({ title, description, confirmLabel, onConfirm }) => app.openDialog({ kind: 'confirm', title, description, confirmLabel, onConfirm: () => { app.closeDialog(); onConfirm(); } });
  const people = [{ value: 'all', label: 'From anyone' }].concat([...new Set(mine.map((n) => n.actorId).filter((id) => id && S.users[id]))].map((id) => ({ value: id, label: S.users[id].name })).sort((a, b) => a.label.localeCompare(b.label)));
  const boards = [{ value: 'all', label: 'All boards' }].concat([...new Set(mine.map((n) => n.taskId && (S.tasks[n.taskId] || {}).boardId).filter((id) => id && S.boards[id]))].map((id) => ({ value: id, label: S.boards[id].name, board: app.boardLook(S.boards[id]) })));
  const filtered = unreadOnly || kinds.length || person !== 'all' || board !== 'all' || words.length;
  const EMPTY = {
    activity: ['You’re all caught up', 'Assignments, mentions, comments on tasks you follow, and reminders land here.'],
    bookmarks: ['No bookmarks yet', 'Bookmark a card to keep it here, whatever else you archive.'],
    mentions: ['No mentions', 'When someone tags you with @, it shows here.'],
    assigned: ['Nothing newly assigned', 'Tasks people assign to you show here.'],
    archive: ['Nothing archived', 'Archive cards you’ve dealt with (E on a card). New updates bring them back.'],
  };

  return (
    <div className="tkpage" style={{ paddingTop: 92, paddingLeft: 'var(--pad-page-x)', paddingRight: 'var(--pad-page-x)' }}>
      <div style={{ display: 'flex', alignItems: 'flex-end', gap: 12, flexWrap: 'wrap', marginBottom: 16 }}>
        <h1 style={{ flex: '1 1 200px', minWidth: 0, font: 'var(--type-title-lg)', letterSpacing: 'var(--tracking-display)', margin: 0 }}>Inbox</h1>
        <DS.Button variant="subtle" size="sm" iconLeft="check" disabled={!unreadCount} onClick={() => confirm({
          title: 'Mark ' + unreadCount + ' unread ' + (unreadCount === 1 ? 'update' : 'updates') + ' as read?',
          description: filtered || tab !== 'activity' ? 'Only the ones in this tab and filter.' : 'Everything unread in your inbox.',
          confirmLabel: 'Mark all read', onConfirm: markAll,
        })}>Mark all read</DS.Button>
        <DS.Button variant="secondary" size="sm" iconLeft={tab === 'archive' ? 'archive-restore' : 'archive'} disabled={!groups.length} onClick={() => confirm({
          title: tab === 'archive' ? 'Move ' + groups.length + (groups.length === 1 ? ' task' : ' tasks') + ' back to your inbox?' : 'Archive ' + groups.length + (groups.length === 1 ? ' task' : ' tasks') + '?',
          description: tab === 'archive' ? 'They return to Activity.' : 'New updates bring them back.',
          confirmLabel: tab === 'archive' ? 'Move all to inbox' : 'Archive all', onConfirm: () => archive(groups),
        })}>
          {tab === 'archive' ? 'Move all to inbox' : 'Archive all'}{groups.length ? ' (' + groups.length + ')' : ''}
        </DS.Button>
      </div>
      <DS.Tabs items={TABS.map((x) => { const n = tabCount(x.value); return { ...x, count: n || null }; })} value={tab} onChange={(x) => set({ inboxTab: x })} style={{ marginBottom: 16 }} />
      <div style={{ display: 'flex', alignItems: 'center', gap: 8, flexWrap: 'wrap', marginBottom: 12 }}>
        <div style={{ flex: '1 1 240px', minWidth: 0 }}>
          <DS.SearchField value={q} placeholder="Search tasks, people, comments" onChange={(e) => set({ inboxQ: e.target.value })} onClear={() => set({ inboxQ: '' })} style={{ maxWidth: 'none' }} />
        </div>
        <DS.Switch size="sm" label="Unread only" checked={unreadOnly} onChange={(x) => set({ inboxUnread: typeof x === 'boolean' ? x : !unreadOnly })} />
        <div style={{ width: 170 }}><DS.Select value={person} options={people} size="sm" searchable searchPlaceholder="Search people" onChange={(x) => set({ inboxPerson: x })} /></div>
        <div style={{ width: 180 }}><DS.Select value={board} options={boards} size="sm" onChange={(x) => set({ inboxBoard: x })} /></div>
      </div>
      {/* The kinds share the row, each chip stretching evenly (wrapping on narrow screens). */}
      <div role="group" aria-label="Kinds of update" style={{ display: 'flex', gap: 8, flexWrap: 'wrap', marginBottom: 20 }}>
        {KINDS.map((k) => {
          const on = kinds.includes(k.value);
          return (
            <button key={k.value} type="button" aria-pressed={on} className="tkhb" onClick={() => set({ inboxKinds: on ? kinds.filter((x) => x !== k.value) : kinds.concat([k.value]) })}
              style={{ flex: '1 1 auto', display: 'inline-flex', alignItems: 'center', justifyContent: 'center', gap: 8, height: 28, padding: '0 12px', borderRadius: 999, border: '1px solid ' + (on ? 'var(--text-primary)' : 'var(--border-default)'), background: on ? 'var(--text-primary)' : 'var(--surface-default)', color: on ? 'var(--surface-default)' : 'var(--text-primary)', cursor: 'pointer', font: 'var(--type-label-sm)' }}>
              <DS.Icon name={k.icon} size={13} color="currentColor" />{k.label}
            </button>
          );
        })}
        {filtered ? <DS.Button size="sm" variant="subtle" onClick={() => set({ inboxQ: '', inboxUnread: false, inboxKinds: [], inboxPerson: 'all', inboxBoard: 'all' })}>Clear filters</DS.Button> : null}
      </div>

      {!groups.length ? (
        <div style={{ padding: '40px 20px', borderRadius: 'var(--radius-3xl)', background: 'var(--surface-default)', border: '1px dashed var(--border-default)' }}>
          <DS.EmptyState icon="inbox" title={filtered ? 'Nothing matches' : EMPTY[tab][0]} description={filtered ? 'Try fewer filters or another search.' : EMPTY[tab][1]} size="lg" />
        </div>
      ) : (
        <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
          {shown.map((g) => (
            <Card key={g.key} app={app} g={g} tab={tab} reminder={g.t ? remindOf.get(g.t.id) : null} onRemind={remind} onArchive={(x) => archive([x])}
              selected={!!(g.t && ui.openTaskId === g.t.id)} />
          ))}
          {groups.length > limit ? <DS.Button variant="secondary" size="sm" onClick={() => app.setUI({ inboxLimit: limit + 40 })} style={{ alignSelf: 'center', marginTop: 8 }}>Show more</DS.Button> : null}
        </div>
      )}
      {picking ? <PickTime onClose={() => setPicking(null)} onPick={(ms) => { const g = picking; setPicking(null); remind(g, ms); }} /> : null}
    </div>
  );
}
