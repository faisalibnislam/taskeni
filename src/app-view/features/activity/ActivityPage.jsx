/*
 * Activities (/activity): every update on the boards you can open, newest first, for This month
 * (the default), This year or a custom range. The app holds the last 60 days; a longer range loads
 * from the server (app.activityRange), and an older task opens once its board's older tasks load.
 *
 *   - Each line leads with the task and says what changed in words: "Requests → In progress",
 *     "Due Nov 8", "Finished". Comments show their first lines and a Reply button.
 *   - Filters: person, board, All / My tasks / Following, kinds of update (with counts), and search
 *     over tasks, people, boards and comment text.
 *   - Several changes by one person on one task within an hour fold into one line you can open.
 *   - Each day's header says what happened that day (finished, moved, comments, new).
 *   - Keni AI can recap the updates in view (convex/ai.ts → activityRecap).
 *
 * Filters live in the controller's UI state, so they're kept when you come back to the page.
 */
import { useMemo, useState } from 'react';
import { useQuery } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { DS } from '@/ds';
import { errorText } from '../ui';
import { keniRun } from '../assistant/motion';
import { keyOrParent } from '../subtasks';

const HOUR = 3600e3;
const KINDS = [
  { id: 'done', label: 'Finished', icon: 'circle-check' },
  { id: 'moved', label: 'Moved', icon: 'arrow-right' },
  { id: 'comment', label: 'Comments', icon: 'message-square' },
  { id: 'assigned', label: 'Assigned', icon: 'user' },
  { id: 'due', label: 'Due dates', icon: 'calendar' },
  { id: 'created', label: 'Created', icon: 'plus' },
  { id: 'other', label: 'Other', icon: 'pencil' },
];
const KIND = Object.fromEntries(KINDS.map((k) => [k.id, k]));
// The day header's summary, in this order.
const SUMMARY = [['done', 'finished'], ['moved', 'moved'], ['comment', 'comment', 'comments'], ['created', 'new'], ['assigned', 'reassigned'], ['due', 'due date', 'due dates']];

const ellipsis = { whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis', maxWidth: '100%' };
const meta = { font: 'var(--type-meta)', color: 'var(--text-tertiary)' };
const chip = { display: 'inline-flex', alignItems: 'center', padding: '1px 8px', borderRadius: 'var(--radius-sm)', background: 'var(--surface-muted)', color: 'var(--text-primary)', font: 'var(--type-label-sm)', whiteSpace: 'nowrap', maxWidth: 180, overflow: 'hidden', textOverflow: 'ellipsis' };

/** What an activity line means: its kind and the parts worth showing. */
function parse(T, text) {
  const s = text || '';
  let m;
  if ((m = s.match(/^moved this from (.+) to (.+)$/))) return { kind: 'moved', from: m[1], to: m[2] };
  if ((m = s.match(/^completed this task by moving it to (.+)$/))) return { kind: 'done', to: m[1] };
  if (/^marked this complete/.test(s)) return { kind: 'done' };
  if ((m = s.match(/^reopened this task(?: by moving it to (.+))?$/))) return { kind: 'moved', label: 'Reopened', to: m[1] || null };
  if ((m = s.match(/^moved this to (.+)$/))) return { kind: 'moved', to: m[1] };
  if ((m = s.match(/^moved the due date to (.+)$/))) return { kind: 'due', due: /^\d{4}-\d\d-\d\d$/.test(m[1]) ? T.fmtShort(m[1]) : m[1] };
  if (/^cleared the due date/.test(s)) return { kind: 'due', label: 'Cleared the due date' };
  if (/assignee|assigned/.test(s)) return { kind: 'assigned', label: 'Changed who has it' };
  if (/^created this task/.test(s)) return { kind: 'created', label: 'Created' };
  return { kind: 'other', label: s.charAt(0).toUpperCase() + s.slice(1).replace(/ this task\b/, ' the task').replace(/ this\b/, '') };
}

/** The change in words, for search and for Keni. */
function changeText(e) {
  if (e.kind === 'comment') return 'commented: ' + e.body;
  if (e.kind === 'moved') return (e.label ? e.label + ' ' : 'Moved ') + (e.from ? e.from + ' → ' : '') + (e.to ? (e.label ? 'to ' : '') + e.to : '');
  if (e.kind === 'done') return 'Finished' + (e.to ? ' (moved to ' + e.to + ')' : '');
  if (e.kind === 'due') return e.label || 'Due ' + e.due;
  return e.label;
}

function Change({ e }) {
  if (e.kind === 'comment') return <span>commented</span>;
  if (e.kind === 'moved') {
    return (
      <span style={{ display: 'inline-flex', alignItems: 'center', gap: 4, flexWrap: 'wrap', verticalAlign: 'middle' }}>
        {e.label ? <span>{e.label}</span> : null}
        {e.from ? <><span style={chip}>{e.from}</span><DS.Icon name="arrow-right" size={12} color="var(--text-tertiary)" /></> : null}
        {e.to ? <span style={chip}>{e.to}</span> : null}
      </span>
    );
  }
  if (e.kind === 'done') return <span style={{ color: 'var(--text-success)', fontWeight: 500 }}>Finished</span>;
  if (e.kind === 'due') return e.due ? <span>Due <span style={chip}>{e.due}</span></span> : <span>{e.label}</span>;
  return <span>{e.label}</span>;
}

/** Every update on the tasks in scope in [from, to), newest first. From the app's own tasks, or —
    for a range reaching past the 60 days the app holds — from the server (`remote`, activityRange). */
function entries(app, { board, person, scope, from, to, remote }) {
  const S = app.S, T = app.T, me = S.session.userId;
  const end = Math.min(to, app.nowMs() + 10 * 60e3); // ignore anything dated in the future (a device's clock ahead)
  const keep = (t) => (board === 'all' || t.boardId === board)
    && (scope !== 'mine' || (t.assigneeIds || []).includes(me))
    && (scope !== 'following' || (t.followers || []).includes(me));
  const inRange = (at) => at >= from && at < end;
  const out = [];
  const add = (t, a) => {
    if (!inRange(a.at) || /^commented on/.test(a.text || '') || (person !== 'all' && a.userId !== person)) return;
    out.push({ id: a.id, at: a.at, userId: a.userId, t, ...parse(T, a.text) });
  };
  const addComment = (t, c) => {
    if (!inRange(c.createdAt) || (person !== 'all' && c.authorId !== person)) return;
    out.push({ id: c.id, at: c.createdAt, userId: c.authorId, t, kind: 'comment', body: c.body || '' });
  };
  if (remote) {
    // The live task when the app has it, else the few fields the server sent.
    const stub = new Map(remote.tasks.map((t) => [t.id, t]));
    const task = (id) => (S.tasks[id] && !S.tasks[id].archived ? S.tasks[id] : stub.get(id));
    for (const a of remote.activity) { const t = task(a.taskId); if (t && !t.archived && keep(t)) add(t, a); }
    for (const c of remote.comments) { const t = task(c.taskId); if (t && !t.archived && keep(t)) addComment(t, c); }
  } else {
    for (const t of T.visibleTasks(S, me)) {
      if (!keep(t)) continue;
      for (const a of t.activity || []) add(t, a);
      for (const c of t.comments || []) addComment(t, c);
    }
  }
  return out.sort((x, y) => y.at - x.at);
}

/** Opens a task; an older finished one isn't in the app yet, so its board's older tasks load first. */
function openAny(app, t, focus) {
  if (app.S.tasks[t.id]) { app.openTask(app.S.tasks[t.id], focus); return; }
  if (!app.props.onColdBoard) return;
  app.props.onColdBoard(t.boardId, true);
  app.pushToast({ title: 'Opening an older task…' });
  let n = 0;
  const wait = () => { if (app.S.tasks[t.id]) app.openTask(app.S.tasks[t.id], focus); else if (++n < 40) setTimeout(wait, 200); };
  setTimeout(wait, 200);
}

const DAY = 86400e3;
const startOfDay = (iso) => new Date(iso + 'T00:00:00').getTime();
/** The range picked: This month (default), This year, or Custom (both days included). */
function rangeOf(T, ui) {
  const today = T.todayISO();
  const d = new Date(today + 'T12:00:00');
  const kind = ui.actRange || 'month';
  if (kind === 'year') return { kind, from: new Date(d.getFullYear(), 0, 1).getTime(), to: startOfDay(today) + DAY };
  if (kind === 'custom') {
    const a = ui.actFrom || T.addDays(today, -29), b = ui.actTo || today;
    const [lo, hi] = a <= b ? [a, b] : [b, a];
    return { kind, fromISO: lo, toISO: hi, from: startOfDay(lo), to: startOfDay(hi) + DAY };
  }
  return { kind: 'month', from: new Date(d.getFullYear(), d.getMonth(), 1).getTime(), to: startOfDay(today) + DAY };
}

/** Days of rows; a row is one update or a burst (one person, one task, within an hour). */
function daysOf(T, list) {
  const days = [];
  for (const e of list) {
    const iso = T.toISO(new Date(e.at));
    let d = days[days.length - 1];
    if (!d || d.iso !== iso) { d = { iso, rows: [], counts: {}, open: new Map() }; days.push(d); }
    d.counts[e.kind] = (d.counts[e.kind] || 0) + 1;
    const key = e.userId + '|' + e.t.id;
    const g = e.kind !== 'comment' ? d.open.get(key) : null;
    if (g && g.items[0].at - e.at <= HOUR) { g.items.push(e); continue; }
    const row = { id: e.id, items: [e] };
    d.rows.push(row);
    if (e.kind !== 'comment') d.open.set(key, row);
  }
  return days;
}

function dayLabel(T, iso) {
  const today = T.todayISO();
  return iso === today ? 'Today' : iso === T.addDays(today, -1) ? 'Yesterday' : T.fmtWeekdayLong(iso);
}

/** Where in the task an update is: its comment, Due date, Assignees, or the Activity tab entry. */
const focusOf = (e) => (e.kind === 'comment' ? 'c-' + e.id : e.kind === 'due' ? 'tf-due' : e.kind === 'assigned' ? 'tf-assignees' : 'a-' + e.id);

function Row({ app, row }) {
  const go = (t, focus) => openAny(app, t, focus);
  const [open, setOpen] = useState(false);
  const S = app.S;
  const e = row.items[0];
  const t = e.t;
  const u = S.users[e.userId] || { name: 'Someone', color: 'gray' };
  const board = S.boards[t.boardId];
  const time = (at) => new Date(at).toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' });
  const burst = row.items.length > 1;
  const reply = () => {
    app.openTask(t);
    app.setUI({ taskTab: 'overview' });
    // The task panel draws first; then put the cursor in its comment box.
    setTimeout(() => {
      const el = [...document.querySelectorAll('textarea')].find((x) => /comment/i.test(x.placeholder || x.getAttribute('aria-label') || ''));
      if (el) { el.scrollIntoView({ block: 'center' }); el.focus(); }
    }, 350);
  };
  return (
    <div data-ctx={'task:' + t.id} className="tkhcard" data-selected={app.state.ui.openTaskId === t.id ? '' : undefined}
      // The whole line opens the task at this update; its own buttons do their own thing.
      onClick={(ev) => { if (!ev.target.closest('button, a, input, textarea')) go(t, focusOf(e)); }}
      style={{ display: 'flex', alignItems: 'flex-start', gap: 12, padding: '12px 16px', border: '1px solid ' + (app.state.ui.openTaskId === t.id ? 'var(--text-primary)' : 'var(--border-subtle)'), borderRadius: 'var(--radius-2xl)', background: 'var(--surface-default)', cursor: 'pointer' }}>
      <DS.Avatar name={u.name} src={u.avatar || null} color={u.color} size="sm" />
      <div style={{ flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 4 }}>
        <span style={{ display: 'flex', alignItems: 'baseline', columnGap: 8, rowGap: 2, flexWrap: 'wrap', minWidth: 0 }}>
          <button type="button" onClick={() => go(t, focusOf(e))} style={{ flex: '0 1 auto', minWidth: 'min(100%, 200px)', border: 'none', background: 'none', padding: 0, cursor: 'pointer', textAlign: 'left', color: 'var(--text-primary)', font: 'var(--weight-medium) var(--text-sm)/1.35 var(--font-core)', ...ellipsis }}>{t.title}</button>
          <span style={{ ...meta, flex: '0 1 auto', minWidth: 0, ...ellipsis }}>{keyOrParent(app.S, t)}{board ? ' · ' + board.name : ''}</span>
        </span>
        <span style={{ font: 'var(--type-body-sm)', color: 'var(--text-secondary)', display: 'flex', alignItems: 'center', gap: 8, flexWrap: 'wrap' }}>
          <strong style={{ fontWeight: 500, color: 'var(--text-primary)' }}>{u.name}</strong>
          {burst ? (
            <button type="button" onClick={() => setOpen((x) => !x)} aria-expanded={open} style={{ display: 'inline-flex', alignItems: 'center', gap: 4, border: 'none', background: 'none', padding: 0, cursor: 'pointer', color: 'var(--text-secondary)', font: 'var(--type-body-sm)' }}>
              made {row.items.length} changes <DS.Icon name={open ? 'chevron-up' : 'chevron-down'} size={13} />
            </button>
          ) : <Change e={e} />}
        </span>
        {burst && open ? (
          <ul style={{ listStyle: 'none', margin: '2px 0 0', padding: '0 0 0 12px', borderLeft: '2px solid var(--border-subtle)', display: 'flex', flexDirection: 'column', gap: 4 }}>
            {row.items.map((x) => (
              <li key={x.id} onClick={(ev) => { ev.stopPropagation(); go(t, focusOf(x)); }} style={{ display: 'flex', alignItems: 'center', gap: 8, font: 'var(--type-body-sm)', color: 'var(--text-secondary)' }}>
                <span style={{ ...meta, width: 62, flex: '0 0 auto' }}>{time(x.at)}</span>
                <Change e={x} />
              </li>
            ))}
          </ul>
        ) : null}
        {e.kind === 'comment' ? (
          <span style={{ display: 'flex', alignItems: 'flex-end', gap: 12 }}>
            <span style={{ flex: 1, minWidth: 0, padding: '8px 12px', borderRadius: 'var(--radius-lg)', background: 'var(--surface-page)', font: 'var(--type-body-sm)', color: 'var(--text-primary)', display: '-webkit-box', WebkitLineClamp: 2, WebkitBoxOrient: 'vertical', overflow: 'hidden', whiteSpace: 'pre-wrap' }}>{e.body}</span>
            <DS.Button size="sm" variant="subtle" iconLeft="message-square" onClick={reply}>Reply</DS.Button>
          </span>
        ) : null}
      </div>
      <span style={{ ...meta, whiteSpace: 'nowrap' }}>{time(e.at)}</span>
    </div>
  );
}

function useRecap(app) {
  const S = app.S;
  const [hour] = useState(() => Math.floor(Date.now() / HOUR) * HOUR);
  const ai = useQuery(api.ai.status, { wsId: S.currentWorkspaceId, now: hour });
  const [busy, setBusy] = useState(false);
  const [res, setRes] = useState(null);
  const run = async (list, scope) => {
    setBusy(true);
    try {
      const recent = list.slice(0, 200);
      const lines = recent.map((e) => {
        const u = S.users[e.userId];
        return '[' + e.t.id + '] ' + new Date(e.at).toISOString() + ' ' + (u ? u.name : 'Someone') + ': ' + changeText(e).slice(0, 240) + ' — ' + e.t.key + ' ' + e.t.title + ' (' + ((S.boards[e.t.boardId] || {}).name || '') + ')';
      });
      const ids = [...new Set(recent.map((e) => e.t.id))];
      setRes(await keniRun(() => app.props.api.convex.action(api.ai.activityRecap, { wsId: S.currentWorkspaceId, scope, lines, ids })));
    } catch (err) { app.pushToast({ tone: 'error', title: 'Couldn’t write the recap', description: errorText(err) }); }
    finally { setBusy(false); }
  };
  return { on: !!(ai && ai.configured && ai.enabled), busy, res, run, clear: () => setRes(null) };
}

export function ActivityPage({ v }) {
  const app = v && v.ctrl;
  const ui = app ? app.state.ui : {};
  const recap = useRecap(app);
  const person = ui.actPerson || 'all', board = ui.actBoard || 'all', scope = ui.actScope || 'all';
  const kinds = ui.actKinds || [];
  const q = ui.actQ || '';
  const limit = ui.actLimit || 60;
  const rev = app && app.state.rev;
  const range = app ? rangeOf(app.T, ui) : { from: 0, to: 0 };
  // The app holds the last 60 days (AppRoot's cutoff); anything older comes from the server.
  const [held] = useState(() => { const d = new Date(); d.setHours(0, 0, 0, 0); return d.getTime() - 60 * DAY; });
  const remote = useQuery(api.app.activityRange, app && range.from < held ? { wsId: app.S.currentWorkspaceId, from: range.from, to: range.to } : 'skip');
  const loading = !!app && range.from < held && remote === undefined;
  // Recomputed when the data, the range or the person, board or scope changes; kinds and search filter it after.
  const base = useMemo(() => (app ? entries(app, { board, person, scope, from: range.from, to: range.to, remote: range.from < held ? remote || { activity: [], comments: [], tasks: [] } : null }) : []),
    [app, rev, board, person, scope, range.from, range.to, held, remote]); // eslint-disable-line react-hooks/exhaustive-deps
  if (!app) return null;
  const S = app.S, T = app.T;
  const ws = S.workspaces[S.currentWorkspaceId];
  const words = q.trim().toLowerCase().split(/\s+/).filter(Boolean);
  const hay = (e) => [e.t.title, e.t.key, (S.boards[e.t.boardId] || {}).name, (S.users[e.userId] || {}).name, changeText(e)].join(' ').toLowerCase();
  const searched = words.length ? base.filter((e) => { const h = hay(e); return words.every((w) => h.includes(w)); }) : base;
  const counts = searched.reduce((m, e) => { m[e.kind] = (m[e.kind] || 0) + 1; return m; }, {});
  const list = kinds.length ? searched.filter((e) => kinds.includes(e.kind)) : searched;
  const days = daysOf(T, list);
  // Show rows up to the limit, keeping whole days' summaries.
  let left = limit;
  const shown = [];
  for (const d of days) {
    if (left <= 0) break;
    shown.push({ ...d, rows: d.rows.slice(0, left) });
    left -= d.rows.length;
  }
  const rowsTotal = days.reduce((n, d) => n + d.rows.length, 0);
  const set = (patch) => app.setUI({ actLimit: 60, ...patch });
  const toggleKind = (k) => set({ actKinds: kinds.includes(k) ? kinds.filter((x) => x !== k) : kinds.concat([k]) });
  const people = [{ value: 'all', label: 'Everyone' }].concat(ws.memberIds.filter((id) => S.users[id]).map((id) => ({ value: id, label: S.users[id].name })).sort((a, b) => a.label.localeCompare(b.label)));
  const boards = [{ value: 'all', label: 'All boards' }].concat(T.visibleBoards(S, S.session.userId).filter((b) => !b.archived).map((b) => ({ value: b.id, label: b.name, board: app.boardLook(b) })));
  const scopeText = [people.find((p) => p.value === person).label, (boards.find((b) => b.value === board) || boards[0]).label, { all: 'all tasks', mine: 'only my tasks', following: 'only tasks I follow' }[scope], kinds.length ? 'kinds: ' + kinds.map((k) => KIND[k].label).join(', ') : '', words.length ? 'search: ' + q.trim() : ''].filter(Boolean).join(' · ');
  const filtered = person !== 'all' || board !== 'all' || scope !== 'all' || kinds.length || words.length;
  const rangeLabel = range.kind === 'year' ? 'this year' : range.kind === 'custom' ? 'from ' + T.fmtShort(range.fromISO) + ' to ' + T.fmtShort(range.toISO) : 'this month';
  const dateInput = { height: 'var(--control-height-sm)', padding: '0 8px', border: '1px solid var(--border-default)', borderRadius: 'var(--radius-md)', background: 'var(--surface-default)', color: 'var(--text-primary)', font: 'var(--type-body-sm)' };

  return (
    <div style={{ paddingTop: 92, paddingLeft: 'var(--pad-page-x)', paddingRight: 'var(--pad-page-x)' }} className="tkpage">
      <div style={{ marginBottom: 16 }}>
        {/* Summarise sits right after the title, centred against it; the count goes underneath. */}
        <div style={{ display: 'flex', alignItems: 'center', gap: 16, flexWrap: 'wrap' }}>
          <h1 style={{ minWidth: 0, font: 'var(--type-title-lg)', letterSpacing: 'var(--tracking-display)', margin: 0 }}>Activities</h1>
          {recap.on ? <DS.Button size="sm" variant="keni" iconLeft="keni-ai" loading={recap.busy} disabled={!list.length} onClick={() => recap.run(list, scopeText)}>Summarise</DS.Button> : null}
        </div>
        <p style={{ font: 'var(--type-body-sm)', color: 'var(--text-secondary)', margin: '8px 0 0' }}>
          {loading ? 'Loading older updates…' : list.length + ' ' + (list.length === 1 ? 'update' : 'updates') + ' ' + rangeLabel}
        </p>
      </div>

      <div role="group" aria-label="Date range" style={{ display: 'flex', alignItems: 'center', gap: 8, flexWrap: 'wrap', marginBottom: 12 }}>
        <DS.SegmentedControl size="sm" value={range.kind} onChange={(x) => set({ actRange: x })} options={[{ value: 'month', label: 'This month' }, { value: 'year', label: 'This year' }, { value: 'custom', label: 'Custom' }]} />
        {range.kind === 'custom' ? (
          <span style={{ display: 'inline-flex', alignItems: 'center', gap: 8, font: 'var(--type-body-sm)', color: 'var(--text-secondary)' }}>
            <input type="date" aria-label="From" value={range.fromISO} max={T.todayISO()} onChange={(e) => e.target.value && set({ actFrom: e.target.value })} style={dateInput} />
            to
            <input type="date" aria-label="To" value={range.toISO} max={T.todayISO()} onChange={(e) => e.target.value && set({ actTo: e.target.value })} style={dateInput} />
          </span>
        ) : null}
        {loading ? <DS.Spinner size={14} /> : null}
        {remote && remote.truncated ? <span style={meta}>Showing the newest {remote.activity.length} updates in this range.</span> : null}
      </div>
      <div style={{ display: 'flex', alignItems: 'center', gap: 8, flexWrap: 'wrap', marginBottom: 12 }}>
        <div style={{ flex: '1 1 240px', minWidth: 0 }}>
          <DS.SearchField value={q} placeholder="Search tasks, people, boards, comments" onChange={(e) => set({ actQ: e.target.value })} onClear={() => set({ actQ: '' })} style={{ maxWidth: 'none' }} />
        </div>
        <DS.SegmentedControl size="sm" value={scope} onChange={(x) => set({ actScope: x })} options={[{ value: 'all', label: 'All' }, { value: 'mine', label: 'My tasks' }, { value: 'following', label: 'Following' }]} />
        <div style={{ width: 170 }}><DS.Select value={person} options={people} size="sm" searchable searchPlaceholder="Search people" onChange={(x) => set({ actPerson: x })} /></div>
        <div style={{ width: 190 }}><DS.Select value={board} options={boards} size="sm" onChange={(x) => set({ actBoard: x })} /></div>
      </div>
      <div role="group" aria-label="Kinds of update" style={{ display: 'flex', gap: 8, flexWrap: 'wrap', marginBottom: 20 }}>
        {KINDS.filter((k) => counts[k.id] || kinds.includes(k.id)).map((k) => {
          const on = kinds.includes(k.id);
          return (
            <button key={k.id} type="button" aria-pressed={on} onClick={() => toggleKind(k.id)} className="tkhb"
              style={{ flex: '1 1 auto', display: 'inline-flex', alignItems: 'center', justifyContent: 'center', gap: 8, height: 28, padding: '0 12px', borderRadius: 'var(--radius-pill, 999px)', border: '1px solid ' + (on ? 'var(--text-primary)' : 'var(--border-default)'), background: on ? 'var(--text-primary)' : 'var(--surface-default)', color: on ? 'var(--surface-default)' : 'var(--text-primary)', cursor: 'pointer', font: 'var(--type-label-sm)' }}>
              <DS.Icon name={k.icon} size={13} color="currentColor" />
              {k.label}
              <span style={{ fontVariantNumeric: 'tabular-nums', opacity: 0.75 }}>{counts[k.id] || 0}</span>
            </button>
          );
        })}
        {filtered ? <DS.Button size="sm" variant="subtle" onClick={() => app.setUI({ actPerson: 'all', actBoard: 'all', actScope: 'all', actKinds: [], actQ: '', actLimit: 60 })}>Clear filters</DS.Button> : null}
      </div>

      {recap.res ? (
        <section aria-live="polite" style={{ padding: '16px 20px', borderRadius: 'var(--radius-3xl)', background: 'var(--tk-hero)', marginBottom: 20 }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 8 }}>
            <DS.Icon name="keni-ai" size={15} />
            <h2 style={{ flex: 1, margin: 0, font: 'var(--type-section)', textTransform: 'uppercase', letterSpacing: 'var(--tracking-section)' }}>Keni’s recap</h2>
            <DS.IconButton icon="x" label="Close the recap" variant="subtle" size="sm" onClick={recap.clear} />
          </div>
          {recap.res.points.length ? (
            <ul style={{ margin: 0, paddingLeft: 20, display: 'flex', flexDirection: 'column', gap: 8, font: 'var(--type-body-sm)' }}>
              {recap.res.points.map((p, i) => (
                <li key={i}>{p.text} {p.refs.slice(0, 4).map((id) => S.tasks[id] ? (
                  <button key={id} type="button" onClick={() => app.openTask(S.tasks[id])} style={{ border: 'none', background: 'none', padding: 0, margin: '0 8px 0 0', color: 'var(--text-secondary)', textDecoration: 'underline', textUnderlineOffset: 3, cursor: 'pointer', font: 'var(--type-meta)' }}>{S.tasks[id].key}</button>
                ) : null)}</li>
              ))}
            </ul>
          ) : <p style={{ margin: 0, font: 'var(--type-body-sm)' }}>Nothing stands out in these updates.</p>}
          <p style={{ ...meta, margin: '12px 0 0', color: 'var(--text-secondary)' }}>Written by Keni AI from the {Math.min(200, list.length)} most recent updates in view ({scopeText}). Check before acting on it.</p>
        </section>
      ) : null}

      {!list.length ? (
        <div style={{ padding: '40px 20px', borderRadius: 'var(--radius-3xl)', background: 'var(--surface-default)', border: '1px dashed var(--border-default)' }}>
          <DS.EmptyState icon="inbox" title={filtered ? 'No updates match' : 'No activity here'} description={filtered ? 'Try fewer filters or another search.' : 'Comments, moves, and edits show up here as your team works.'} size="lg" />
        </div>
      ) : null}

      <div style={{ display: 'flex', flexDirection: 'column', gap: 24 }}>
        {shown.map((d) => {
          const total = SUMMARY.map(([k, one, many]) => (d.counts[k] ? d.counts[k] + ' ' + (d.counts[k] === 1 || !many ? one : many) : null)).filter(Boolean);
          return (
            <section key={d.iso}>
              <div style={{ display: 'flex', alignItems: 'baseline', gap: 12, flexWrap: 'wrap', marginBottom: 12 }}>
                <h2 style={{ font: 'var(--type-label)', color: 'var(--text-primary)', margin: 0 }}>{dayLabel(T, d.iso)}</h2>
                <span style={{ font: 'var(--type-meta)', color: 'var(--text-secondary)' }}>{total.join(' · ') || Object.values(d.counts).reduce((n, x) => n + x, 0) + ' updates'}</span>
              </div>
              <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
                {d.rows.map((row) => <Row key={row.id} app={app} row={row} />)}
              </div>
            </section>
          );
        })}
      </div>
      {rowsTotal > limit ? (
        <div style={{ display: 'flex', justifyContent: 'center', marginTop: 20 }}>
          <DS.Button variant="secondary" size="sm" onClick={() => app.setUI({ actLimit: limit + 60 })}>Show more</DS.Button>
        </div>
      ) : null}
    </div>
  );
}
