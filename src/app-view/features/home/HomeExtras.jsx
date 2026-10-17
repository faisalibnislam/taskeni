/*
 * Home additions:
 *   - "Catch me up" (in the At a glance header): a Keni AI briefing of what changed on my boards since I was last here (only when
 *     Keni AI is on for the workspace); every line links to the tasks it's about.
 *   - "Every board at a glance" with the week's review folded in: done, overdue, started, and next
 *     week's due work, overall and per board, beside each board's last 14 days. Every number opens
 *     the tasks behind it. Keni AI can add a one-paragraph summary.
 */
import { useState } from 'react';
import { useQuery } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { DS } from '@/ds';
import { weeklyReview } from '@/shared/weekly';
import { errorText } from '../ui';

const card = { padding: '18px 20px', borderRadius: 'var(--radius-3xl)', background: 'var(--surface-default)', border: '1px solid var(--border-subtle)', boxShadow: 'var(--shadow-xs)' };
const h2 = { margin: 0, font: 'var(--type-section)', textTransform: 'uppercase', letterSpacing: 'var(--tracking-section)' };

/* The task list behind any number on Home. Each row reads like a task card in a line: its title
   (opens the task), its key and board, then when it's due (in words, coloured
   by urgency), its priority and who has it. Sorted by what needs attention first; search appears
   for longer lists, and the list can be grouped by board. */
const PRIO_RANK = { urgent: 0, high: 1, medium: 2, low: 3, none: 4 };

function dueInfo(T, today, t) {
  if (!t.dueDate) return null;
  if (t.done) return { status: 'done', label: T.fmtShort(t.dueDate) };
  const days = Math.round((new Date(t.dueDate + 'T12:00:00') - new Date(today + 'T12:00:00')) / 86400e3);
  if (days < 0) return { status: 'overdue', label: -days === 1 ? '1 day late' : -days + ' days late' };
  if (days === 0) return { status: 'today', label: 'Today' };
  if (days === 1) return { status: 'soon', label: 'Tomorrow' };
  if (days <= 7) return { status: 'soon', label: 'In ' + days + ' days' };
  return { status: 'later', label: T.fmtShort(t.dueDate) };
}

function TaskLine({ app, t, onOpen }) {
  const S = app.S;
  const due = dueInfo(app.T, S.demoDate, t);
  const people = (t.assigneeIds || []).map((id) => S.users[id]).filter(Boolean);
  const board = S.boards[t.boardId];
  return (
    <div data-ctx={'task:' + t.id} className="tkhr" style={{ display: 'grid', gridTemplateColumns: 'minmax(0, 1fr) auto', alignItems: 'center', gap: 12, padding: '10px 10px', borderRadius: 'var(--radius-lg)' }}>
      <button type="button" onClick={() => onOpen(t)} style={{ minWidth: 0, display: 'flex', flexDirection: 'column', gap: 3, padding: 0, border: 'none', background: 'none', textAlign: 'left', cursor: 'pointer' }}>
        <span style={{ font: 'var(--weight-medium) var(--text-sm)/1.35 var(--font-core)', color: t.done ? 'var(--text-tertiary)' : 'var(--text-primary)', textDecoration: t.done ? 'line-through' : 'none', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{t.title}</span>
        <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{t.key}{board ? ' · ' + board.name : ''}</span>
      </button>
      <span style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
        {due ? <DS.DueDateBadge size="sm" status={due.status} date={due.label} /> : <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>No date</span>}
        {t.priority && t.priority !== 'none' ? <DS.PriorityBadge level={t.priority} variant="dot" showLabel={false} /> : <span style={{ width: 7 }} />}
        <span style={{ display: 'flex', width: 44, justifyContent: 'flex-end' }}>
          {people.length ? people.slice(0, 2).map((u, i) => (
            <span key={u.id || i} style={{ marginLeft: i ? -6 : 0, borderRadius: '50%', boxShadow: '0 0 0 2px var(--surface-default)' }}>
              <DS.Avatar name={u.name} src={u.avatar} color={u.color} size="xs" />
            </span>
          )) : <span title="No one assigned" style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>—</span>}
        </span>
      </span>
    </div>
  );
}

function TaskListDialog({ app, title, tasks, onClose }) {
  const S = app.S;
  const [q, setQ] = useState('');
  const [group, setGroup] = useState('none');
  const today = S.demoDate;
  const words = q.trim().toLowerCase().split(/\s+/).filter(Boolean);
  const boardName = (t) => (S.boards[t.boardId] ? S.boards[t.boardId].name : '');
  const list = tasks
    .filter((t) => { const hay = (t.title + ' ' + t.key + ' ' + boardName(t)).toLowerCase(); return words.every((w) => hay.includes(w)); })
    .slice()
    .sort((a, b) => (!!a.done - !!b.done)
      || ((a.dueDate || '9999') < (b.dueDate || '9999') ? -1 : (a.dueDate || '9999') > (b.dueDate || '9999') ? 1 : 0)
      || (PRIO_RANK[a.priority || 'none'] - PRIO_RANK[b.priority || 'none']));
  const boards = new Set(tasks.map((t) => t.boardId)).size;
  const overdue = tasks.filter((t) => !t.done && t.dueDate && t.dueDate < today).length;
  const subtitle = tasks.length + (tasks.length === 1 ? ' task' : ' tasks') + ' · ' + boards + (boards === 1 ? ' board' : ' boards') + (overdue ? ' · ' + overdue + ' overdue' : '');
  const open = (t) => { onClose(); app.openTask(t); };
  const groups = group === 'board'
    ? [...new Set(list.map((t) => t.boardId))].map((id) => ({ id, name: S.boards[id] ? S.boards[id].name : 'Board', items: list.filter((t) => t.boardId === id) }))
    : [{ id: 'all', name: null, items: list }];
  return (
    <DS.Dialog open title={title} description={subtitle} width={680} onClose={onClose}>
      {tasks.length > 1 ? (
        <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 10 }}>
          {tasks.length > 6 ? (
            <div style={{ flex: 1, minWidth: 0 }}>
              <DS.SearchField value={q} placeholder={'Search ' + tasks.length + ' tasks'} onChange={(e) => setQ(e.target.value)} onClear={() => setQ('')} style={{ maxWidth: 'none' }} />
            </div>
          ) : <span style={{ flex: 1 }} />}
          {boards > 1 ? <DS.SegmentedControl value={group} onChange={setGroup} options={[{ value: 'none', label: 'All' }, { value: 'board', label: 'By board' }]} /> : null}
        </div>
      ) : null}
      <div className="tkscroll" style={{ display: 'flex', flexDirection: 'column', maxHeight: '58vh', overflowY: 'auto', margin: '0 -10px', padding: '0 10px' }}>
        {!list.length ? (
          <p style={{ margin: 0, padding: '24px 0', textAlign: 'center', font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' }}>{tasks.length ? 'No task matches “' + q.trim() + '”.' : 'No tasks.'}</p>
        ) : groups.map((g) => (
          <div key={g.id} style={{ display: 'flex', flexDirection: 'column' }}>
            {g.name ? (
              <div style={{ display: 'flex', alignItems: 'baseline', gap: 8, padding: '12px 10px 4px', position: 'sticky', top: 0, background: 'var(--surface-default)', zIndex: 1 }}>
                <span style={{ font: 'var(--type-label)', color: 'var(--text-primary)' }}>{g.name}</span>
                <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{g.items.length}</span>
              </div>
            ) : null}
            {g.items.map((t) => <TaskLine key={t.id} app={app} t={t} onOpen={open} />)}
          </div>
        ))}
      </div>
    </DS.Dialog>
  );
}

// Each count's status colour: the number in the deep ink, the tile in the matching light tint (AA in light and dark).
const TONES = {
  success: ['var(--text-success)', 'var(--surface-success-subtle)'],
  danger: ['var(--text-danger)', 'var(--surface-danger-subtle)'],
  info: ['var(--text-info)', 'var(--surface-info-subtle)'],
  warning: ['var(--text-warning)', 'var(--surface-warning-subtle)'],
};

function Num({ n, label, hint, onOpen, tone }) {
  const t = n && TONES[tone] ? TONES[tone] : null;
  return (
    <button type="button" onClick={onOpen} disabled={!n} aria-label={n + ' ' + label} title={hint} className={n ? 'tk-tile' : undefined} style={{ display: 'flex', flexDirection: 'column', alignItems: 'flex-start', gap: 2, padding: '10px 12px', borderRadius: 'var(--radius-2xl)', border: 'none', background: t ? t[1] : 'var(--surface-page)', cursor: n ? 'pointer' : 'default', textAlign: 'left', minWidth: 0 }}>
      <span style={{ font: 'var(--type-metric-sm, 500 22px/1.1 var(--font-core))', letterSpacing: 'var(--tracking-display)', color: t ? t[0] : 'var(--text-primary)' }}>{n}</span>
      <span style={{ font: 'var(--type-label-sm)', color: 'var(--text-secondary)' }}>{label}</span>
    </button>
  );
}

/* What each board did this week, as small tinted chips (only the non-zero ones). Each opens its tasks. */
const PARTS = [
  ['done', 'done', 'success'],
  ['slipped', 'overdue', 'danger'],
  ['next', 'due next week', 'warning'],
];

function WeekChip({ n, tone, label, title, onOpen }) {
  const t = TONES[tone];
  return (
    <button type="button" onClick={(e) => { e.stopPropagation(); onOpen(); }} title={title}
      style={{ display: 'inline-flex', alignItems: 'center', height: 22, padding: '0 8px', borderRadius: 'var(--radius-md)', border: 'none', background: t[1], color: t[0], font: 'var(--type-label-sm)', fontVariantNumeric: 'tabular-nums', whiteSpace: 'nowrap', cursor: 'pointer' }}>
      <span style={{ fontWeight: 'var(--weight-medium)' }}>{n}</span>&nbsp;{label}
    </button>
  );
}

/* One row per board: its name, this week's chips, its size, and its 14-day done / open / overdue lines. */
function BoardRow({ b, week, show }) {
  const parts = week ? PARTS.filter(([k]) => week[k].length) : [];
  return (
    <div data-ctx={b.ctx} onClick={b.onOpen} className="tkhb" style={{ display: 'flex', flexDirection: 'column', gap: 10, flex: '0 0 auto', padding: 12, borderRadius: 7, background: 'var(--tk-row)', cursor: 'pointer' }}>
      <span style={{ display: 'flex', alignItems: 'center', gap: 8, flexWrap: 'wrap', width: '100%' }}>
        <button type="button" onClick={(e) => { e.stopPropagation(); b.onOpen(); }} style={{ flex: '1 1 160px', minWidth: 0, padding: 0, border: 'none', background: 'none', textAlign: 'left', font: 'var(--weight-medium) var(--text-sm)/1.3 var(--font-core)', color: 'var(--text-primary)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis', cursor: 'pointer' }}>{b.name}</button>
        {parts.length ? <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>This week</span> : null}
        {parts.map(([k, label, tone]) => (
          <WeekChip key={k} n={week[k].length} tone={tone} label={label} title={'Show ' + week[k].length + ' ' + label + ' on ' + b.name + ' this week'} onOpen={() => show(b.name + ' · ' + label + ' this week', week[k])} />
        ))}
        <span style={{ flex: '0 0 auto', marginLeft: 6, font: 'var(--type-label-sm)', color: 'var(--text-tertiary)', whiteSpace: 'nowrap' }}>{b.total} · {b.pctLabel} done</span>
      </span>
      <span style={{ display: 'flex', gap: 10, width: '100%' }}>
        {(b.charts || []).map((c, i) => (
          <span key={i} style={{ flex: '1 1 0', minWidth: 0 }}>
            <span style={{ display: 'block', font: 'var(--weight-medium) var(--text-sm)/1 var(--font-core)', color: c.numColor, marginBottom: 5 }}>
              {c.value} <span style={{ fontWeight: 400, color: 'var(--text-secondary)' }}>{c.label}</span>
            </span>
            <svg viewBox="0 0 76 30" preserveAspectRatio="none" aria-hidden="true" style={{ display: 'block', width: '100%', height: 30, overflow: 'visible' }}>
              <line x1="0" y1="29" x2="76" y2="29" style={{ stroke: 'color-mix(in srgb, var(--text-primary) 18%, transparent)' }} vectorEffect="non-scaling-stroke" />
              <path d={c.area} style={{ fill: c.color }} opacity="0.22" />
              <path d={c.line} fill="none" style={{ stroke: c.color }} strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round" vectorEffect="non-scaling-stroke" />
            </svg>
          </span>
        ))}
      </span>
    </div>
  );
}

/* Every board at a glance, with this week's review folded in: the week's totals as tiles, an
   optional Keni AI summary and catch-up, then one row per board carrying both its week and its
   last 14 days. Three rows show at once with the top of the next one peeking out; the rest scroll
   inside the card, to its bottom edge. */
function BoardsCard({ app, ai, bb }) {
  const S = app.S;
  const me = S.session.userId;
  const [open, setOpen] = useState(null);
  const [prose, setProse] = useState(null);
  const [busy, setBusy] = useState(false);
  const tasks = app.T.visibleTasks(S, me);
  const firstListIds = new Set(Object.values(S.boards).map((b) => b.listOrder[0]).filter(Boolean));
  const r = weeklyReview(tasks, { today: S.demoDate, firstListIds });
  const fmt = (iso) => app.T.fmtShort(iso);
  const show = (title, list) => setOpen({ title, tasks: list });
  const byBoard = new Map(r.byBoard.map((w) => [w.boardId, w]));
  const rows = bb.boards || [];
  const facts = () => {
    const lines = [`Week ${fmt(r.from)}–${fmt(r.to)}. Done: ${r.done.length}. Overdue: ${r.slipped.length}. Started: ${r.started.length}. Created: ${r.created.length}. Due next week: ${r.next.length}.`];
    for (const b of r.byBoard) {
      const name = S.boards[b.boardId] ? S.boards[b.boardId].name : 'Board';
      lines.push(`${name}: done ${b.done.length} (${b.done.slice(0, 5).map((t) => t.title).join('; ')}), overdue ${b.slipped.length} (${b.slipped.slice(0, 5).map((t) => t.title).join('; ')}), next week ${b.next.length}.`);
    }
    return lines.join('\n');
  };
  const summarise = async () => {
    setBusy(true);
    try { setProse((await app.props.api.convex.action(api.ai.weeklyProse, { wsId: S.currentWorkspaceId, facts: facts() })).text); }
    catch (err) { app.pushToast({ tone: 'error', title: "Couldn't write the summary", description: errorText(err) }); }
    finally { setBusy(false); }
  };
  const scrolls = rows.length > 3;
  return (
    <section style={card} aria-label="Every board at a glance">
      <div style={{ display: 'flex', alignItems: 'center', gap: 10, flexWrap: 'wrap' }}>
        <span style={{ flex: '1 1 260px', minWidth: 0 }}>
          <h2 style={h2}>Every board at a glance</h2>
          <span style={{ display: 'block', marginTop: 3, font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>This week {fmt(r.from)} – {fmt(r.to)} · lines show the last 14 days</span>
        </span>
        {ai ? <DS.Button variant="secondary" size="sm" iconLeft="keni-ai" disabled={busy} onClick={summarise}>{busy ? 'Keni AI is writing…' : prose ? 'Rewrite summary' : 'Summarise'}</DS.Button> : null}
      </div>
      <div style={{ marginTop: 14, display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(120px, 1fr))', gap: 8 }}>
        <Num n={r.done.length} label="Done" tone="success" onOpen={() => show('Done this week', r.done)} />
        <Num n={r.slipped.length} label="Overdue" hint="Due this week and not done in time" tone="danger" onOpen={() => show('Overdue this week', r.slipped)} />
        <Num n={r.started.length} label="Started" tone="info" onOpen={() => show('Started this week', r.started)} />
        <Num n={r.created.length} label="New" onOpen={() => show('Created this week', r.created)} />
        <Num n={r.next.length} label="Due next week" tone="warning" onOpen={() => show('Due next week', r.next)} />
      </div>
      {prose ? <p style={{ margin: '14px 0 0', font: 'var(--type-body-sm)', color: 'var(--text-primary)', textWrap: 'pretty' }}>{prose} <span style={{ color: 'var(--text-tertiary)' }}>(by Keni AI)</span></p> : null}
      {bb.empty ? (
        <p style={{ margin: '14px 0 0', font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' }}>No boards yet. Create one and its tasks show up here.</p>
      ) : (
        <div className="tkscroll" tabIndex={scrolls ? 0 : undefined} aria-label={scrolls ? 'Boards, ' + rows.length + ' in all' : undefined}
          style={{ display: 'flex', flexDirection: 'column', gap: 12, marginTop: 14, maxHeight: scrolls ? 3 * 104 + 3 * 12 + 30 : undefined, overflowY: scrolls ? 'auto' : undefined, paddingBottom: scrolls ? 18 : 0, marginBottom: scrolls ? -18 : 0 }}>
          {rows.map((b) => <BoardRow key={b.id || b.ctx} b={b} week={byBoard.get(b.id)} show={show} />)}
        </div>
      )}
      {open ? <TaskListDialog app={app} title={open.title} tasks={open.tasks} onClose={() => setOpen(null)} /> : null}
    </section>
  );
}

/** "Catch me up": what changed on my boards since I was last on Home, from Keni AI. */
function useCatchUp(app) {
  const S = app.S;
  const [busy, setBusy] = useState(false);
  const [res, setRes] = useState(null);
  const [since] = useState(() => {
    const last = S.prefs.lastHomeAt;
    return typeof last === 'number' && last > 0 ? last : Date.now() - 3 * 86400e3;
  });
  const run = async () => {
    setBusy(true);
    try { setRes(await app.props.api.convex.action(api.ai.catchUpHome, { wsId: S.currentWorkspaceId, since })); }
    catch (err) { app.pushToast({ tone: 'error', title: "Couldn't catch you up", description: errorText(err) }); }
    finally { setBusy(false); }
  };
  const sinceText = new Date(since).toLocaleString(undefined, { weekday: 'short', hour: 'numeric', minute: '2-digit' });
  return { busy, res, run, sinceText, clear: () => setRes(null) };
}

function CatchUpResult({ app, cu }) {
  const S = app.S;
  if (!cu.res) return null;
  return (
    <div aria-live="polite">
      <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
        <DS.Icon name="keni-ai" size={14} />
        <span style={{ font: 'var(--type-label-sm)', color: 'var(--text-secondary)' }}>What changed since {cu.sinceText}</span>
      </div>
      {cu.res.points.length ? (
        <ul style={{ margin: '8px 0 0', paddingLeft: 18, display: 'flex', flexDirection: 'column', gap: 6, font: 'var(--type-body-sm)' }}>
          {cu.res.points.map((p, i) => (
            <li key={i}>
              {p.text}{' '}
              {p.taskIds.slice(0, 4).map((id) => S.tasks[id] ? (
                <button key={id} type="button" data-ctx={'task:' + id} onClick={() => app.openTask(S.tasks[id])} style={{ border: 'none', background: 'none', padding: 0, margin: '0 4px 0 0', color: 'var(--text-tertiary)', textDecoration: 'underline', textUnderlineOffset: 3, cursor: 'pointer', font: 'var(--type-meta)' }}>{S.tasks[id].key}</button>
              ) : null)}
            </li>
          ))}
        </ul>
      ) : <p style={{ margin: '8px 0 0', font: 'var(--type-body-sm)', color: 'var(--text-secondary)' }}>Nothing new since then.</p>}
    </div>
  );
}

export function HomeExtras({ v }) {
  const app = v && v.ctrl;
  const wsId = app && app.S.currentWorkspaceId;
  const [hour] = useState(() => Math.floor(Date.now() / 3600e3) * 3600e3);
  const ai = useQuery(api.ai.status, wsId ? { wsId, now: hour } : 'skip');
  if (!app) return null;
  const aiOn = !!(ai && ai.configured && ai.enabled);
  return (
    <BoardsCard app={app} ai={aiOn} bb={(v && v.bb) || { boards: [] }} />
  );
}

/* By person, built to scale from 2 people to 200: one row per person (avatar, name, a bar split
   into overdue / open / done against the busiest person, and the counts as text), sorted so the
   people who need help come first, with search and sort above; about seven rows show at once and the rest scroll inside the card, to its bottom edge. */
const LOAD_SORTS = [
  { value: 'overdue', label: 'Most overdue' },
  { value: 'open', label: 'Most open' },
  { value: 'done', label: 'Most done' },
  { value: 'name', label: 'Name' },
];
const SEG = [
  ['overdue', 'var(--state-danger)', 'overdue'],
  ['onTrack', 'var(--state-info)', 'on track'],
  ['done', 'var(--state-success)', 'done'],
];

export function PeopleLoad({ v }) {
  const [q, setQ] = useState('');
  const [sort, setSort] = useState('overdue');
  const all = (v && v.ov && v.ov.people) || [];
  const needle = q.trim().toLowerCase();
  const words = needle.split(/\s+/).filter(Boolean);
  const list = all
    .filter((p) => { const hay = (p.name + ' ' + (p.role || '')).toLowerCase(); return words.every((w) => hay.includes(w)); })
    .slice()
    .sort((a, b) => (sort === 'name' ? a.name.localeCompare(b.name)
      : sort === 'open' ? b.open - a.open || b.overdue - a.overdue
      : sort === 'done' ? b.done - a.done || a.name.localeCompare(b.name)
      : b.overdue - a.overdue || b.open - a.open || a.name.localeCompare(b.name)));
  const max = Math.max(1, ...all.map((p) => p.open + p.done));
  const scrolls = list.length > 4;
  return (
    <div style={{ display: 'flex', flexDirection: 'column', flex: 1, minHeight: 0, paddingBottom: scrolls ? 0 : 20 }}>
      {all.length ? (
        <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 12 }}>
          <div style={{ flex: 1, minWidth: 0 }}>
            <DS.SearchField value={q} placeholder={'Search ' + all.length + ' people'} onChange={(e) => setQ(e.target.value)} onClear={() => setQ('')} style={{ maxWidth: 'none' }} />
          </div>
          <div style={{ width: 160, flex: '0 0 auto' }}>
            <DS.Select value={sort} options={LOAD_SORTS} onChange={setSort} />
          </div>
        </div>
      ) : null}
      {needle ? <span style={{ marginBottom: 8, font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{list.length} of {all.length} people</span> : null}
      <div className="tkscroll" tabIndex={scrolls ? 0 : undefined} aria-label={scrolls ? 'People, ' + list.length + ' in all' : undefined}
        style={{ display: 'flex', flexDirection: 'column', gap: 8, maxHeight: scrolls ? 4 * 92 + 3 * 8 + 30 + 20 : undefined, overflowY: scrolls ? 'auto' : undefined, paddingBottom: scrolls ? 20 : 0 }}>
        {list.map((p) => {
          const parts = { overdue: p.overdue, onTrack: Math.max(0, p.open - p.overdue), done: p.done };
          const total = p.open + p.done;
          return (
            <div key={p.id || p.name} title={p.name + ' · ' + p.overdue + ' overdue · ' + p.open + ' open · ' + p.done + ' done'}
              style={{ display: 'flex', flexDirection: 'column', gap: 10, flex: '0 0 auto', padding: '12px 14px', borderRadius: 'var(--radius-2xl)', background: 'var(--tk-row)' }}>
              <span style={{ display: 'flex', alignItems: 'center', gap: 10, minWidth: 0 }}>
                <DS.Avatar name={p.name} src={p.src} color={p.color} size="md" />
                <span style={{ flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 2 }}>
                  <span style={{ font: 'var(--weight-medium) var(--text-sm)/1.2 var(--font-core)', color: 'var(--text-primary)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{p.name}</span>
                  {p.role ? <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{p.role}</span> : null}
                </span>
                <span style={{ display: 'flex', alignItems: 'baseline', gap: 5, flex: '0 0 auto' }}>
                  <span style={{ font: 'var(--type-metric-sm, 500 22px/1.1 var(--font-core))', letterSpacing: 'var(--tracking-display)', color: 'var(--text-primary)' }}>{p.open}</span>
                  <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>open</span>
                </span>
              </span>
              <span aria-hidden="true" style={{ display: 'flex', gap: 2, height: 8, borderRadius: 4, overflow: 'hidden', background: 'var(--surface-page)' }}>
                {total ? SEG.map(([k, color]) => (parts[k] ? <span key={k} style={{ width: (parts[k] / max) * 100 + '%', background: color, borderRadius: 2 }} /> : null)) : null}
              </span>
              <span style={{ display: 'flex', gap: 14, flexWrap: 'wrap', font: 'var(--type-meta)', color: 'var(--text-secondary)', fontVariantNumeric: 'tabular-nums' }}>
                {SEG.map(([k, color, label]) => (
                  <span key={k} style={{ display: 'inline-flex', alignItems: 'center', gap: 6 }}>
                    <span style={{ width: 8, height: 8, borderRadius: 2, background: color }} />
                    <b style={{ fontWeight: 'var(--weight-medium)', color: k === 'overdue' && parts[k] ? 'var(--text-danger)' : 'var(--text-primary)' }}>{parts[k]}</b>{label}
                  </span>
                ))}
              </span>
            </div>
          );
        })}
        {!list.length ? <p style={{ margin: '10px 0 0', font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' }}>{all.length ? 'No one matches “' + q.trim() + '”.' : 'No one on this workspace yet.'}</p> : null}
      </div>
    </div>
  );
}

/* Team overview breakdown: three matching tiles that answer plain questions about the team's open
   work — when is it due, how urgent is it, is the team keeping up. Every tile has the same shape
   (a headline number, one bar split into its parts, and four labelled rows with counts), so they
   line up exactly. Every row opens the tasks behind it. */
const DAY = 86400e3;

function lastTouched(t) {
  let at = t.createdAt || 0;
  for (const a of t.activity || []) if (a.at > at) at = a.at;
  for (const c of t.comments || []) if (c.createdAt > at) at = c.createdAt;
  return at;
}

function BreakdownTile({ title, value, valueInk, caption, bar, rows, onOpen }) {
  const total = bar.reduce((n, s) => n + s.n, 0);
  return (
    <div style={{ display: 'flex', flexDirection: 'column', minWidth: 0, padding: '14px 14px 8px', borderRadius: 'var(--radius-2xl)', background: 'var(--tk-row)' }}>
      <span style={{ font: 'var(--type-label)', color: 'var(--text-secondary)' }}>{title}</span>
      <span style={{ display: 'flex', alignItems: 'baseline', gap: 8, marginTop: 8 }}>
        <span style={{ font: 'var(--type-metric-sm, 500 22px/1.1 var(--font-core))', letterSpacing: 'var(--tracking-display)', color: valueInk || 'var(--text-primary)' }}>{value}</span>
        <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{caption}</span>
      </span>
      <span aria-hidden="true" style={{ display: 'flex', gap: 2, height: 8, margin: '12px 0 8px', borderRadius: 4, overflow: 'hidden', background: 'var(--surface-page)' }}>
        {total ? bar.map((s, i) => (s.n ? <span key={i} style={{ width: (s.n / total) * 100 + '%', background: s.color, borderRadius: 2 }} /> : null)) : null}
      </span>
      {rows.map((r) => (
        <button key={r.label} type="button" disabled={!r.tasks.length} onClick={() => onOpen(r.dialog || r.label, r.tasks)} title={r.hint || r.tasks.length + ' · ' + r.label}
          className={r.tasks.length ? 'tkhr' : undefined}
          style={{ display: 'flex', alignItems: 'center', gap: 9, margin: '0 -6px', padding: '6px', border: 'none', borderRadius: 'var(--radius-md)', background: 'transparent', textAlign: 'left', cursor: r.tasks.length ? 'pointer' : 'default' }}>
          <span style={{ width: 8, height: 8, borderRadius: 2, flex: '0 0 auto', background: r.color }} />
          <span style={{ flex: 1, minWidth: 0, font: 'var(--type-body-sm)', color: 'var(--text-secondary)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{r.label}</span>
          <span style={{ font: 'var(--weight-medium) var(--text-sm)/1 var(--font-core)', color: r.tasks.length ? (r.ink || 'var(--text-primary)') : 'var(--text-tertiary)', fontVariantNumeric: 'tabular-nums' }}>{r.tasks.length}</span>
        </button>
      ))}
    </div>
  );
}

export function TeamBreakdown({ v }) {
  const app = v && v.ctrl;
  const [open, setOpen] = useState(null);
  if (!app) return null;
  const S = app.S, T = app.T, today = S.demoDate;
  const all = T.visibleTasks(S, S.session.userId).filter((t) => !t.archived);
  const live = all.filter((t) => !t.done);
  const in7 = T.addDays(today, 7);
  const since = new Date(T.addDays(today, -13) + 'T00:00:00').getTime();
  const staleBefore = new Date(today + 'T23:59:59').getTime() - 7 * DAY;
  const show = (title, tasks) => setOpen({ title, tasks });

  const overdue = live.filter((t) => t.dueDate && t.dueDate < today);
  const soon = live.filter((t) => t.dueDate && t.dueDate >= today && t.dueDate <= in7);
  const later = live.filter((t) => t.dueDate && t.dueDate > in7);
  const undated = live.filter((t) => !t.dueDate);
  const dueRows = [
    { label: 'Overdue', tasks: overdue, color: 'var(--state-danger)', ink: 'var(--text-danger)' },
    { label: 'Due in 7 days', tasks: soon, color: 'var(--state-warning)', dialog: 'Due in the next 7 days' },
    { label: 'Due later', tasks: later, color: 'var(--state-info)' },
    { label: 'No due date', tasks: undated, color: 'var(--sage-300)', dialog: 'Open, no due date' },
  ];

  const pr = (k) => live.filter((t) => (t.priority || 'none') === k);
  const urgent = pr('urgent'), high = pr('high'), medium = pr('medium');
  const lowNone = live.filter((t) => ['low', 'none'].includes(t.priority || 'none'));
  const prioRows = [
    { label: 'Urgent', tasks: urgent, color: 'var(--state-danger)', ink: 'var(--text-danger)', dialog: 'Urgent, open' },
    { label: 'High', tasks: high, color: 'var(--state-warning)', dialog: 'High priority, open' },
    { label: 'Medium', tasks: medium, color: 'var(--state-info)', dialog: 'Medium priority, open' },
    { label: 'Low or none', tasks: lowNone, color: 'var(--sage-300)', dialog: 'Low or no priority, open' },
  ];

  const created = all.filter((t) => (t.createdAt || 0) >= since);
  const completed = all.filter((t) => t.done && (t.completedAt || 0) >= since);
  const unassigned = live.filter((t) => !(t.assigneeIds || []).length);
  const stuck = live.filter((t) => lastTouched(t) < staleBefore);
  const net = created.length - completed.length;
  const flowRows = [
    { label: 'Completed', tasks: completed, color: 'var(--state-success)', ink: 'var(--text-success)', dialog: 'Completed in the last 14 days' },
    { label: 'Created', tasks: created, color: 'var(--state-info)', dialog: 'Created in the last 14 days' },
    { label: 'Stuck 7+ days', tasks: stuck, color: 'var(--state-warning)', hint: 'Open tasks with no updates or comments for a week', dialog: 'Open, no updates for 7+ days' },
    { label: 'Unassigned', tasks: unassigned, color: 'var(--sage-300)', dialog: 'Open with no one assigned' },
  ];

  return (
    <>
      <div style={{ display: 'grid', gap: 12, gridTemplateColumns: 'repeat(auto-fit, minmax(230px, 1fr))', alignItems: 'stretch', paddingTop: 16, borderTop: '1px solid var(--border-subtle)' }}>
        <BreakdownTile title="When open work is due" value={live.length} caption="open tasks" onOpen={show}
          bar={dueRows.map((r) => ({ n: r.tasks.length, color: r.color }))} rows={dueRows} />
        <BreakdownTile title="How urgent it is" value={urgent.length + high.length} caption="urgent or high" valueInk={urgent.length ? 'var(--text-danger)' : undefined} onOpen={show}
          bar={prioRows.map((r) => ({ n: r.tasks.length, color: r.color }))} rows={prioRows} />
        <BreakdownTile title="Keeping up" value={(net > 0 ? '+' : net < 0 ? '−' : '') + Math.abs(net)} valueInk={net > 0 ? 'var(--text-danger)' : net < 0 ? 'var(--text-success)' : undefined}
          caption={net > 0 ? 'more created than done, 14 days' : net < 0 ? 'more done than created, 14 days' : 'created and done even, 14 days'} onOpen={show}
          bar={[{ n: completed.length, color: 'var(--state-success)' }, { n: Math.max(0, created.length - completed.length), color: 'var(--state-info)' }]} rows={flowRows} />
      </div>
      {open ? <TaskListDialog app={app} title={open.title} tasks={open.tasks} onClose={() => setOpen(null)} /> : null}
    </>
  );
}

/* Board health, in the open: every board gets a status (On track, Needs attention, At risk) and
   the plain facts that earned it, so anyone can see why a board is doing well or badly. The rules:
     At risk         — 40%+ of its open work is overdue (2+ tasks), or 3+ overdue with nothing done in 14 days
     Needs attention — anything overdue, open work but nothing done in 14 days, or most open work unassigned
     On track        — everything else (a board with no open work reads "All done")
   Boards show as same-size cards tinted by status, worst first: three at once, "Show all" for the rest, and the status
   chips filter to one status. */
const HEALTH = {
  risk: { label: 'At risk', ink: 'var(--text-danger)', bg: 'var(--surface-danger-subtle)', bar: 'var(--state-danger)', rank: 0 },
  attention: { label: 'Needs attention', ink: 'var(--text-warning)', bg: 'var(--surface-warning-subtle)', bar: 'var(--state-warning)', rank: 1 },
  good: { label: 'On track', ink: 'var(--text-success)', bg: 'var(--surface-success-subtle)', bar: 'var(--state-success)', rank: 2 },
};

function boardHealth(app) {
  const S = app.S, T = app.T, today = S.demoDate;
  const me = S.session.userId;
  const since = new Date(T.addDays(today, -13) + 'T00:00:00').getTime();
  const tasks = T.visibleTasks(S, me).filter((t) => !t.archived);
  return T.visibleBoards(S, me).filter((b) => !b.archived).map((b) => {
    const all = tasks.filter((t) => t.boardId === b.id);
    const open = all.filter((t) => !t.done);
    const overdue = open.filter((t) => t.dueDate && t.dueDate < today);
    const doneRecent = all.filter((t) => t.done && (t.completedAt || 0) >= since);
    const unassigned = open.filter((t) => !(t.assigneeIds || []).length);
    const pct = all.length ? Math.round(((all.length - open.length) / all.length) * 100) : 0;
    const share = open.length ? overdue.length / open.length : 0;
    const status = (overdue.length >= 2 && share >= 0.4) || (overdue.length >= 3 && !doneRecent.length) ? 'risk'
      : overdue.length || (open.length && !doneRecent.length) || (open.length >= 3 && unassigned.length / open.length > 0.5) ? 'attention' : 'good';
    const why = [];
    if (overdue.length) why.push(overdue.length + ' of ' + open.length + ' open ' + (overdue.length === 1 ? 'is' : 'are') + ' overdue');
    if (doneRecent.length) why.push(doneRecent.length + ' done in 14 days');
    else if (open.length) why.push('nothing done in 14 days');
    if (unassigned.length && open.length >= 3 && unassigned.length / open.length > 0.5) why.push(unassigned.length + ' open with no one assigned');
    if (!open.length) why.push(all.length ? 'all ' + all.length + ' tasks done' : 'no tasks yet');
    else if (!overdue.length) why.push('nothing overdue');
    const score = doneRecent.length * 2 - overdue.length * 3 - unassigned.length + pct / 25;
    return { b, status, why, pct, open: open.length, overdue, doneRecent, score };
  });
}

function HealthCard({ h, onOpen, show }) {
  const st = HEALTH[h.status];
  return (
    <div data-ctx={'board:' + h.b.id} onClick={() => onOpen(h.b.id)} className="tk-tile"
      style={{ display: 'flex', flexDirection: 'column', gap: 10, minWidth: 0, padding: 14, borderRadius: 'var(--radius-2xl)', background: st.bg, cursor: 'pointer' }}>
      <span style={{ display: 'flex', alignItems: 'center', gap: 8, minWidth: 0 }}>
        <button type="button" onClick={(e) => { e.stopPropagation(); onOpen(h.b.id); }} style={{ flex: 1, minWidth: 0, padding: 0, border: 'none', background: 'none', font: 'var(--weight-medium) var(--text-sm)/1.3 var(--font-core)', color: 'var(--text-primary)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis', cursor: 'pointer', textAlign: 'left' }}>{h.b.name}</button>
        <span style={{ flex: '0 0 auto', padding: '2px 7px', borderRadius: 'var(--radius-md)', background: 'var(--surface-default)', color: st.ink, font: 'var(--type-label-sm)', whiteSpace: 'nowrap' }}>{h.open ? st.label : 'All done'}</span>
      </span>
      <span style={{ display: 'flex', flexDirection: 'column', gap: 4, flex: 1, font: 'var(--type-meta)', color: 'var(--text-secondary)' }}>
        {h.why.slice(0, 2).map((w, i) => (
          /(is|are) overdue$/.test(w)
            ? <button key={i} type="button" onClick={(e) => { e.stopPropagation(); show(h.b.name + ' · overdue', h.overdue); }} style={{ alignSelf: 'flex-start', padding: 0, border: 'none', background: 'none', font: 'inherit', color: 'var(--text-danger)', textDecoration: 'underline', textUnderlineOffset: 3, cursor: 'pointer', textAlign: 'left' }}>{w}</button>
            : <span key={i}>{w}</span>
        ))}
      </span>
      <span title={h.pct + '% of its tasks are done'} style={{ display: 'flex', alignItems: 'center', gap: 10, font: 'var(--type-meta)', color: 'var(--text-tertiary)', fontVariantNumeric: 'tabular-nums' }}>
        <span aria-hidden="true" style={{ flex: 1, height: 6, borderRadius: 3, background: 'color-mix(in srgb, var(--text-primary) 9%, transparent)', overflow: 'hidden' }}>
          <span style={{ display: 'block', width: h.pct + '%', height: '100%', borderRadius: 3, background: 'var(--state-success)' }} />
        </span>
        <span style={{ minWidth: 60, textAlign: 'right' }}>{h.pct}% done</span>
      </span>
    </div>
  );
}

export function BoardHealth({ v }) {
  const app = v && v.ctrl;
  const [all, setAll] = useState(false);
  const [only, setOnly] = useState(null);
  const [open, setOpen] = useState(null);
  if (!app) return null;
  const rows = boardHealth(app);
  if (!rows.length) return null;
  const go = (id) => app.go('/b/' + id);
  const show = (title, tasks) => setOpen({ title, tasks });
  const worstFirst = rows.slice().sort((a, b) => HEALTH[a.status].rank - HEALTH[b.status].rank || a.score - b.score);
  const filtered = only ? worstFirst.filter((h) => h.status === only) : worstFirst;
  const shown = all ? filtered : filtered.slice(0, 3);
  const count = (k) => rows.filter((h) => h.status === k).length;
  return (
    <div style={{ marginTop: 22, paddingTop: 16, borderTop: '1px solid var(--border-subtle)' }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 8, flexWrap: 'wrap', marginBottom: 12 }}>
        <span style={{ font: 'var(--type-label)', color: 'var(--text-primary)', marginRight: 4 }}>Board health</span>
        {['risk', 'attention', 'good'].map((k) => {
          const on = only === k;
          return (
            <button key={k} type="button" aria-pressed={on} onClick={() => setOnly(on ? null : k)} title={on ? 'Show every board' : 'Show only boards ' + HEALTH[k].label.toLowerCase()}
              style={{ display: 'inline-flex', alignItems: 'center', gap: 6, height: 26, padding: '0 9px', borderRadius: 'var(--radius-md)', border: '1px solid ' + (on ? st(k).ink : 'transparent'), background: st(k).bg, color: st(k).ink, font: 'var(--type-label-sm)', cursor: 'pointer' }}>
              <span style={{ width: 7, height: 7, borderRadius: 2, background: st(k).bar }} />{count(k)} {HEALTH[k].label.toLowerCase()}
            </button>
          );
        })}
        <span style={{ flex: 1 }} />
        {filtered.length > 3 ? <DS.Button variant="subtle" size="sm" iconRight={all ? 'chevron-up' : 'chevron-down'} onClick={() => setAll(!all)}>{all ? 'Show less' : 'Show all ' + filtered.length}</DS.Button> : null}
      </div>
      {shown.length ? (
        <div style={{ display: 'grid', gap: 10, gridTemplateColumns: 'repeat(auto-fill, minmax(240px, 1fr))', gridAutoRows: '1fr' }}>
          {shown.map((h) => <HealthCard key={h.b.id} h={h} onOpen={go} show={show} />)}
        </div>
      ) : <p style={{ margin: 0, font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' }}>No boards here.</p>}
      <p style={{ margin: '12px 0 0', font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>
        At risk: 40% or more of open work is overdue, or 3+ overdue with nothing done in 14 days. Needs attention: anything overdue, no progress in 14 days, or most open work unassigned.
      </p>
      {open ? <TaskListDialog app={app} title={open.title} tasks={open.tasks} onClose={() => setOpen(null)} /> : null}
    </div>
  );
}
const st = (k) => HEALTH[k];

/* "Catch me up" in the At a glance header: asks Keni AI what changed on my boards since I was last
   on Home, and shows the answer in a dialog (the card is too small to hold it). Only when Keni AI
   is on for the workspace. */
export function CatchUpButton({ v }) {
  const app = v && v.ctrl;
  const wsId = app && app.S.currentWorkspaceId;
  const [hour] = useState(() => Math.floor(Date.now() / 3600e3) * 3600e3);
  const ai = useQuery(api.ai.status, wsId ? { wsId, now: hour } : 'skip');
  const [shown, setShown] = useState(false);
  if (!app || !(ai && ai.configured && ai.enabled)) return null;
  return <CatchUpInner app={app} shown={shown} setShown={setShown} />;
}

function CatchUpInner({ app, shown, setShown }) {
  const cu = useCatchUp(app);
  const run = async () => { setShown(true); if (!cu.res) await cu.run(); };
  return (
    <>
      <DS.Button variant="secondary" size="sm" iconLeft="keni-ai" disabled={cu.busy} title={'What changed on your boards since ' + cu.sinceText} onClick={run}>{cu.busy ? 'Keni AI is reading…' : 'Catch me up'}</DS.Button>
      {shown && (cu.res || cu.busy) ? (
        <DS.Dialog open title="Catch me up" width={560} onClose={() => setShown(false)}>
          {cu.busy && !cu.res ? <p style={{ margin: 0, font: 'var(--type-body-sm)', color: 'var(--text-secondary)' }}>Keni AI is reading what changed since {cu.sinceText}…</p> : <CatchUpResult app={app} cu={cu} />}
          {cu.res ? (
            <div style={{ display: 'flex', justifyContent: 'flex-end', marginTop: 16 }}>
              <DS.Button variant="subtle" size="sm" iconLeft="keni-ai" disabled={cu.busy} onClick={cu.run}>{cu.busy ? 'Refreshing…' : 'Refresh'}</DS.Button>
            </div>
          ) : null}
        </DS.Dialog>
      ) : null}
    </>
  );
}

/* Team insights, for whoever keeps an eye on the team: four equal tiles.
     Velocity        — tasks completed in each of the last 8 weeks, and the median days from created to done
     Workload        — open work per person against the team average: who is overloaded, who has room
     Aging & stuck   — the oldest open work and what hasn't been touched for 7+ days
     On-time rate    — share of work finished by its due date in the last 30 days, by board or person
   Every list opens the tasks behind it. */
const median = (xs) => {
  if (!xs.length) return null;
  const a = xs.slice().sort((x, y) => x - y);
  const m = Math.floor(a.length / 2);
  return a.length % 2 ? a[m] : (a[m - 1] + a[m]) / 2;
};
const daysTxt = (n) => (n == null ? '—' : n < 1 ? 'under a day' : (n < 10 ? n.toFixed(1).replace(/\.0$/, '') : Math.round(n)) + (Math.round(n) === 1 ? ' day' : ' days'));

function InsightTile({ title, note, children }) {
  return (
    <div style={{ display: 'flex', flexDirection: 'column', minWidth: 0, padding: '14px 14px 10px', borderRadius: 'var(--radius-2xl)', background: 'var(--tk-row)' }}>
      <span style={{ display: 'flex', alignItems: 'baseline', gap: 8, marginBottom: 8 }}>
        <span style={{ font: 'var(--type-label)', color: 'var(--text-secondary)' }}>{title}</span>
        {note ? <span style={{ marginLeft: 'auto', font: 'var(--type-meta)', color: 'var(--text-tertiary)', whiteSpace: 'nowrap' }}>{note}</span> : null}
      </span>
      {children}
    </div>
  );
}

function Headline({ value, ink, caption }) {
  return (
    <span style={{ display: 'flex', alignItems: 'baseline', gap: 8, minWidth: 0 }}>
      <span style={{ font: 'var(--type-metric-sm, 500 22px/1.1 var(--font-core))', letterSpacing: 'var(--tracking-display)', color: ink || 'var(--text-primary)' }}>{value}</span>
      <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)', minWidth: 0 }}>{caption}</span>
    </span>
  );
}

function InsightRow({ left, right, sub, onClick, title }) {
  return (
    <button type="button" onClick={onClick} title={title} disabled={!onClick} className={onClick ? 'tkhr' : undefined}
      style={{ display: 'flex', alignItems: 'center', gap: 10, margin: '0 -6px', padding: '6px', border: 'none', borderRadius: 'var(--radius-md)', background: 'transparent', textAlign: 'left', cursor: onClick ? 'pointer' : 'default', minWidth: 0 }}>
      <span style={{ flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 2 }}>
        <span style={{ font: 'var(--type-body-sm)', color: 'var(--text-primary)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{left}</span>
        {sub ? <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{sub}</span> : null}
      </span>
      {right}
    </button>
  );
}

export function TeamInsights({ v }) {
  const app = v && v.ctrl;
  const [open, setOpen] = useState(null);
  const [onTimeBy, setOnTimeBy] = useState('board');
  if (!app) return null;
  const S = app.S, T = app.T, today = S.demoDate;
  const me = S.session.userId;
  const ws = S.workspaces[S.currentWorkspaceId] || { memberIds: [] };
  const tasks = T.visibleTasks(S, me).filter((t) => !t.archived);
  const live = tasks.filter((t) => !t.done);
  const end = new Date(today + 'T23:59:59').getTime();
  const show = (title, list) => setOpen({ title, tasks: list });
  const boardName = (id) => (S.boards[id] ? S.boards[id].name : 'Board');

  // Velocity: 8 rolling weeks ending today, oldest first.
  const weeks = Array.from({ length: 8 }, (_, i) => {
    const hi = end - (7 - i) * 7 * DAY;
    const lo = hi - 7 * DAY;
    const done = tasks.filter((t) => t.done && t.completedAt > lo && t.completedAt <= hi);
    return { lo, done, label: T.fmtShort(T.toISO(new Date(lo + DAY))) };
  });
  const peak = Math.max(1, ...weeks.map((w) => w.done.length));
  const thisWeek = weeks[7].done.length;
  const avg = weeks.slice(0, 7).reduce((n, w) => n + w.done.length, 0) / 7;
  const diff = Math.round(thisWeek - avg);
  const recent = tasks.filter((t) => t.done && t.completedAt && t.createdAt && t.completedAt > end - 30 * DAY);
  const cycle = median(recent.map((t) => Math.max(0, (t.completedAt - t.createdAt) / DAY)));

  // Workload: open work per member against the team average.
  const people = ws.memberIds.map((id) => S.users[id]).filter(Boolean).map((u) => {
    const mine = live.filter((t) => (t.assigneeIds || []).includes(u.id));
    return { u, mine, n: mine.length };
  });
  const teamAvg = people.length ? people.reduce((n, p) => n + p.n, 0) / people.length : 0;
  const tag = (p) => (p.n >= teamAvg * 1.5 && p.n - teamAvg >= 3 ? 'over' : p.n <= teamAvg * 0.5 && teamAvg - p.n >= 2 ? 'room' : 'ok');
  const over = people.filter((p) => tag(p) === 'over');
  const room = people.filter((p) => tag(p) === 'room');
  const loadMax = Math.max(1, ...people.map((p) => p.n));
  const loadRows = people.slice().sort((a, b) => Math.abs(b.n - teamAvg) - Math.abs(a.n - teamAvg)).slice(0, 4);

  // Aging & stuck: open work by age; stuck = no update or comment for 7+ days.
  const ageOf = (t) => Math.max(0, (end - (t.createdAt || end)) / DAY);
  const idleOf = (t) => Math.max(0, (end - lastTouched(t)) / DAY);
  const stuck = live.filter((t) => idleOf(t) >= 7).sort((a, b) => idleOf(b) - idleOf(a));
  const oldest = live.slice().sort((a, b) => ageOf(b) - ageOf(a));
  const agingRows = (stuck.length ? stuck : oldest).slice(0, 4);
  const medAge = median(live.map(ageOf));

  // On-time rate: finished with a due date in the last 30 days (and the 30 before, for the trend).
  const onTime = (t) => t.completedAt <= new Date(t.dueDate + 'T23:59:59').getTime();
  const finishedIn = (lo, hi) => tasks.filter((t) => t.done && t.dueDate && t.completedAt > lo && t.completedAt <= hi);
  const cur = finishedIn(end - 30 * DAY, end);
  const prev = finishedIn(end - 60 * DAY, end - 30 * DAY);
  const rate = (xs) => (xs.length ? Math.round((xs.filter(onTime).length / xs.length) * 100) : null);
  const curRate = rate(cur), prevRate = rate(prev);
  const groupKey = onTimeBy === 'board' ? (t) => [t.boardId] : (t) => (t.assigneeIds || []);
  const groups = new Map();
  for (const t of cur) for (const k of groupKey(t)) { if (!groups.has(k)) groups.set(k, []); groups.get(k).push(t); }
  const rateRows = [...groups.entries()]
    .map(([k, xs]) => ({ k, xs, r: rate(xs), name: onTimeBy === 'board' ? boardName(k) : (S.users[k] || {}).name || 'Someone' }))
    .sort((a, b) => a.r - b.r || b.xs.length - a.xs.length).slice(0, 4);
  const rateInk = (r) => (r == null ? 'var(--text-tertiary)' : r >= 80 ? 'var(--text-success)' : r >= 60 ? 'var(--text-warning)' : 'var(--text-danger)');

  return (
    <section style={{ ...card, marginBottom: 20 }} aria-label="Team insights">
      <h2 style={h2}>Team insights</h2>
      <span style={{ display: 'block', marginTop: 3, font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>Pace, balance, stalled work and reliability · as of {T.fmtShort(today)}</span>
      <div style={{ display: 'grid', gap: 12, marginTop: 14, gridTemplateColumns: 'repeat(auto-fit, minmax(300px, 1fr))', gridAutoRows: '1fr' }}>

        <InsightTile title="Velocity" note="Completed per week">
          <Headline value={thisWeek} caption={'this week · ' + (diff > 0 ? diff + ' above' : diff < 0 ? -diff + ' below' : 'level with') + ' the 8-week average'} />
          <div role="img" aria-label={'Completed per week: ' + weeks.map((w) => w.done.length).join(', ')} style={{ display: 'flex', alignItems: 'flex-end', gap: 6, height: 92, marginTop: 12 }}>
            {weeks.map((w, i) => (
              <button key={i} type="button" disabled={!w.done.length} onClick={() => show('Completed in the week of ' + w.label, w.done)} title={w.done.length + ' completed, week of ' + w.label}
                style={{ flex: 1, minWidth: 0, height: '100%', display: 'flex', flexDirection: 'column', justifyContent: 'flex-end', alignItems: 'center', gap: 4, padding: 0, border: 'none', background: 'none', cursor: w.done.length ? 'pointer' : 'default' }}>
                <span style={{ font: 'var(--type-meta)', color: i === 7 ? 'var(--text-primary)' : 'var(--text-tertiary)', fontVariantNumeric: 'tabular-nums' }}>{w.done.length}</span>
                <span style={{ width: '100%', height: Math.max(3, (w.done.length / peak) * 60), borderRadius: 3, background: i === 7 ? 'var(--state-success)' : 'color-mix(in srgb, var(--state-success) 45%, transparent)' }} />
              </button>
            ))}
          </div>
          <div style={{ display: 'flex', gap: 6, marginTop: 4 }}>
            {weeks.map((w, i) => <span key={i} style={{ flex: 1, minWidth: 0, textAlign: 'center', font: 'var(--type-meta)', fontSize: 10.5, color: 'var(--text-tertiary)', whiteSpace: 'nowrap', overflow: 'hidden' }}>{i === 7 ? 'Now' : w.label}</span>)}
          </div>
          <span style={{ marginTop: 'auto', paddingTop: 10, font: 'var(--type-body-sm)', color: 'var(--text-secondary)' }}>
            Median <b style={{ fontWeight: 'var(--weight-medium)', color: 'var(--text-primary)' }}>{daysTxt(cycle)}</b> from created to done <span style={{ color: 'var(--text-tertiary)' }}>(last 30 days, {recent.length} tasks)</span>
          </span>
        </InsightTile>

        <InsightTile title="Workload balance" note={'Team average ' + (Math.round(teamAvg * 10) / 10) + ' open'}>
          <Headline value={over.length ? over.length : room.length ? room.length : '✓'} ink={over.length ? 'var(--text-danger)' : undefined}
            caption={over.length ? (over.length === 1 ? 'person is' : 'people are') + ' overloaded' + (room.length ? ' · ' + room.length + ' with room' : '') : room.length ? (room.length === 1 ? 'person has' : 'people have') + ' room to take more' : 'work is evenly spread'} />
          <div style={{ display: 'flex', flexDirection: 'column', marginTop: 8 }}>
            {loadRows.map((p) => {
              const tg = tag(p);
              return (
                <InsightRow key={p.u.id} onClick={p.n ? () => show(p.u.name + ' · open work', p.mine) : null} title={p.u.name + ' · ' + p.n + ' open'}
                  left={<span style={{ display: 'flex', alignItems: 'center', gap: 8 }}><DS.Avatar name={p.u.name} src={p.u.avatar} color={p.u.color} size="xs" />{p.u.name}</span>}
                  right={<span style={{ display: 'flex', alignItems: 'center', gap: 10, flex: '0 0 auto' }}>
                    <span aria-hidden="true" style={{ position: 'relative', width: 90, height: 6, borderRadius: 3, background: 'color-mix(in srgb, var(--text-primary) 9%, transparent)' }}>
                      <span style={{ position: 'absolute', inset: 0, width: (p.n / loadMax) * 100 + '%', borderRadius: 3, background: tg === 'over' ? 'var(--state-danger)' : tg === 'room' ? 'var(--state-success)' : 'var(--state-info)' }} />
                      <span title="Team average" style={{ position: 'absolute', top: -3, bottom: -3, left: (teamAvg / loadMax) * 100 + '%', width: 2, borderRadius: 1, background: 'var(--text-primary)' }} />
                    </span>
                    <span style={{ minWidth: 70, textAlign: 'right', font: 'var(--type-meta)', color: tg === 'over' ? 'var(--text-danger)' : tg === 'room' ? 'var(--text-success)' : 'var(--text-secondary)' }}>{p.n} open{tg === 'over' ? ' · high' : tg === 'room' ? ' · room' : ''}</span>
                  </span>} />
              );
            })}
            {!people.length ? <span style={{ font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' }}>No one on this workspace yet.</span> : null}
          </div>
          <span style={{ marginTop: 'auto', paddingTop: 8, font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>The black tick marks the team average. High: 1.5× the average or more; room: half or less.</span>
        </InsightTile>

        <InsightTile title="Aging & stuck work" note={stuck.length ? stuck.length + ' stuck' : 'Nothing stuck'}>
          <Headline value={daysTxt(medAge)} caption="median age of open work" />
          <div style={{ display: 'flex', flexDirection: 'column', marginTop: 8 }}>
            {agingRows.map((t) => (
              <InsightRow key={t.id} onClick={() => app.openTask(t)} title={'Open ' + t.key}
                left={t.title} sub={t.key + ' · ' + boardName(t.boardId)}
                right={<span style={{ flex: '0 0 auto', textAlign: 'right', font: 'var(--type-meta)', color: idleOf(t) >= 7 ? 'var(--text-warning)' : 'var(--text-tertiary)' }}>{idleOf(t) >= 7 ? 'idle ' + daysTxt(idleOf(t)) : daysTxt(ageOf(t)) + ' old'}</span>} />
            ))}
            {!agingRows.length ? <span style={{ font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' }}>No open work.</span> : null}
          </div>
          {stuck.length > 4 || (!stuck.length && live.length > 4) ? (
            <span style={{ marginTop: 'auto', paddingTop: 6 }}>
              <DS.Button variant="subtle" size="sm" iconRight="arrow-right" onClick={() => show(stuck.length ? 'Stuck for 7+ days' : 'Open work, oldest first', stuck.length ? stuck : oldest)}>{stuck.length ? 'All ' + stuck.length + ' stuck tasks' : 'All open work by age'}</DS.Button>
            </span>
          ) : null}
        </InsightTile>

        <InsightTile title="On-time rate" note="Last 30 days">
          <span style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
            <span style={{ flex: 1, minWidth: 0 }}>
              <Headline value={curRate == null ? '—' : curRate + '%'} ink={rateInk(curRate)}
                caption={curRate == null ? 'nothing with a due date finished yet' : 'finished by the due date' + (prevRate != null ? ' · ' + (curRate - prevRate >= 0 ? 'up ' : 'down ') + Math.abs(curRate - prevRate) + ' pts' : '')} />
            </span>
            <DS.SegmentedControl size="sm" value={onTimeBy} onChange={setOnTimeBy} options={[{ value: 'board', label: 'Boards' }, { value: 'person', label: 'People' }]} />
          </span>
          <div style={{ display: 'flex', flexDirection: 'column', marginTop: 8 }}>
            {rateRows.map((g) => (
              <InsightRow key={g.k} onClick={() => show(g.name + ' · finished in the last 30 days', g.xs)} title={g.xs.filter(onTime).length + ' of ' + g.xs.length + ' on time'}
                left={g.name} sub={g.xs.filter(onTime).length + ' of ' + g.xs.length + ' on time'}
                right={<span style={{ display: 'flex', alignItems: 'center', gap: 10, flex: '0 0 auto' }}>
                  <span aria-hidden="true" style={{ width: 90, height: 6, borderRadius: 3, background: 'color-mix(in srgb, var(--text-primary) 9%, transparent)', overflow: 'hidden' }}>
                    <span style={{ display: 'block', width: g.r + '%', height: '100%', borderRadius: 3, background: g.r >= 80 ? 'var(--state-success)' : g.r >= 60 ? 'var(--state-warning)' : 'var(--state-danger)' }} />
                  </span>
                  <span style={{ minWidth: 36, textAlign: 'right', font: 'var(--weight-medium) var(--text-sm)/1 var(--font-core)', color: rateInk(g.r) }}>{g.r}%</span>
                </span>} />
            ))}
            {!rateRows.length ? <span style={{ font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' }}>Shows up once tasks with due dates get done.</span> : null}
          </div>
          <span style={{ marginTop: 'auto', paddingTop: 8, font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>Lowest first. 80%+ is healthy, under 60% means due dates are slipping.</span>
        </InsightTile>
      </div>
      {open ? <TaskListDialog app={app} title={open.title} tasks={open.tasks} onClose={() => setOpen(null)} /> : null}
    </section>
  );
}
