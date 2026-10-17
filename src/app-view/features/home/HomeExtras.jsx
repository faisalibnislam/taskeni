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
import * as ops from '../ops';

const card = { padding: '18px 20px', borderRadius: 'var(--radius-3xl)', background: 'var(--surface-default)', border: '1px solid var(--border-subtle)', boxShadow: 'var(--shadow-xs)' };
const h2 = { margin: 0, font: 'var(--type-section)', textTransform: 'uppercase', letterSpacing: 'var(--tracking-section)' };

/* The task list behind any number on Home. Each row reads like a task card in a line: tick it done
   in place, its title (opens the task), its key and board, then when it's due (in words, coloured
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

function TaskLine({ app, t, onOpen, onToggle }) {
  const S = app.S;
  const due = dueInfo(app.T, S.demoDate, t);
  const people = (t.assigneeIds || []).map((id) => S.users[id]).filter(Boolean);
  const board = S.boards[t.boardId];
  return (
    <div data-ctx={'task:' + t.id} className="tkhr" style={{ display: 'grid', gridTemplateColumns: 'auto minmax(0, 1fr) auto', alignItems: 'center', gap: 12, padding: '10px 10px', borderRadius: 'var(--radius-lg)' }}>
      <DS.Checkbox size="sm" checked={!!t.done} onChange={() => onToggle(t)} aria-label={(t.done ? 'Reopen ' : 'Mark done: ') + t.title} />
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
  const [, bump] = useState(0);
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
  const toggle = (t) => { ops.setDone(app, [t.id], !t.done); bump((n) => n + 1); };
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
            {g.items.map((t) => <TaskLine key={t.id} app={app} t={t} onOpen={open} onToggle={toggle} />)}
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
  ['overdue', 'var(--state-danger)', 'Overdue'],
  ['onTrack', 'var(--state-info)', 'Open'],
  ['done', 'var(--state-success)', 'Done'],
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
  const scrolls = list.length > 7;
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
      <div style={{ display: 'flex', gap: 14, marginBottom: 8, font: '400 11.5px/1 var(--font-core)', color: 'var(--text-secondary)' }}>
        {SEG.map(([k, color, label]) => (
          <span key={k} style={{ display: 'inline-flex', alignItems: 'center', gap: 6 }}>
            <span style={{ width: 8, height: 8, borderRadius: 2, background: color }} />{label}
          </span>
        ))}
        <span style={{ marginLeft: 'auto', color: 'var(--text-tertiary)' }}>{needle ? list.length + ' of ' + all.length : all.length + (all.length === 1 ? ' person' : ' people')}</span>
      </div>
      <div className="tkscroll" tabIndex={scrolls ? 0 : undefined} aria-label={scrolls ? 'People, ' + list.length + ' in all' : undefined}
        style={{ display: 'flex', flexDirection: 'column', maxHeight: scrolls ? 7 * 44 + 20 : undefined, overflowY: scrolls ? 'auto' : undefined, paddingBottom: scrolls ? 20 : 0 }}>
        {list.map((p) => {
          const parts = { overdue: p.overdue, onTrack: Math.max(0, p.open - p.overdue), done: p.done };
          const total = p.open + p.done;
          return (
            <div key={p.id || p.name} title={p.name + ' · ' + p.overdue + ' overdue · ' + p.open + ' open · ' + p.done + ' done'}
              style={{ display: 'grid', gridTemplateColumns: 'minmax(120px, 190px) minmax(60px, 1fr) auto', alignItems: 'center', gap: 12, minHeight: 44, borderTop: '1px solid var(--border-subtle)' }}>
              <span style={{ display: 'flex', alignItems: 'center', gap: 9, minWidth: 0 }}>
                <DS.Avatar name={p.name} src={p.src} color={p.color} size="sm" />
                <span style={{ minWidth: 0, display: 'flex', flexDirection: 'column', gap: 2 }}>
                  <span style={{ font: 'var(--weight-medium) var(--text-sm)/1.2 var(--font-core)', color: 'var(--text-primary)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{p.name}</span>
                  {p.role ? <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{p.role}</span> : null}
                </span>
              </span>
              <span aria-hidden="true" style={{ display: 'flex', gap: 2, height: 10, borderRadius: 3, overflow: 'hidden', background: 'var(--surface-page)' }}>
                {total ? SEG.map(([k, color]) => (parts[k] ? <span key={k} style={{ width: (parts[k] / max) * 100 + '%', background: color, borderRadius: 2 }} /> : null)) : null}
              </span>
              <span style={{ display: 'flex', gap: 10, justifyContent: 'flex-end', font: 'var(--type-meta)', fontVariantNumeric: 'tabular-nums', whiteSpace: 'nowrap', minWidth: 132 }}>
                <span style={{ color: p.overdue ? 'var(--text-danger)' : 'var(--text-tertiary)' }}><b style={{ fontWeight: 'var(--weight-medium)' }}>{p.overdue}</b> overdue</span>
                <span style={{ color: 'var(--text-secondary)' }}><b style={{ fontWeight: 'var(--weight-medium)', color: 'var(--text-primary)' }}>{p.open}</b> open</span>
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
   Going well and Needs help show four boards each; "Show all" lists every board, worst first. */
const HEALTH = {
  risk: { label: 'At risk', ink: 'var(--text-danger)', bg: 'var(--surface-danger-subtle)', rank: 0 },
  attention: { label: 'Needs attention', ink: 'var(--text-warning)', bg: 'var(--surface-warning-subtle)', rank: 1 },
  good: { label: 'On track', ink: 'var(--text-success)', bg: 'var(--surface-success-subtle)', rank: 2 },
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

function HealthRow({ h, onOpen, show }) {
  const st = HEALTH[h.status];
  return (
    <div style={{ display: 'grid', gridTemplateColumns: 'minmax(0, 1fr) auto', alignItems: 'center', gap: 10, padding: '9px 0', borderTop: '1px solid var(--border-subtle)' }}>
      <span style={{ minWidth: 0, display: 'flex', flexDirection: 'column', gap: 3 }}>
        <span style={{ display: 'flex', alignItems: 'center', gap: 8, minWidth: 0 }}>
          <button type="button" data-ctx={'board:' + h.b.id} onClick={() => onOpen(h.b.id)} style={{ minWidth: 0, padding: 0, border: 'none', background: 'none', font: 'var(--weight-medium) var(--text-sm)/1.3 var(--font-core)', color: 'var(--text-primary)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis', cursor: 'pointer', textAlign: 'left' }}>{h.b.name}</button>
          <span style={{ flex: '0 0 auto', padding: '2px 7px', borderRadius: 'var(--radius-md)', background: st.bg, color: st.ink, font: 'var(--type-label-sm)', whiteSpace: 'nowrap' }}>{h.open ? st.label : 'All done'}</span>
        </span>
        <span style={{ font: 'var(--type-meta)', color: 'var(--text-secondary)' }}>
          {h.why.map((w, i) => (
            <span key={i}>{i ? ' · ' : ''}{/ (is|are) overdue$/.test(w) ? <button type="button" onClick={() => show(h.b.name + ' · overdue', h.overdue)} style={{ padding: 0, border: 'none', background: 'none', font: 'inherit', color: 'var(--text-danger)', textDecoration: 'underline', textUnderlineOffset: 3, cursor: 'pointer' }}>{w}</button> : w}</span>
          ))}
        </span>
      </span>
      <span title={h.pct + '% of its tasks are done'} style={{ display: 'flex', alignItems: 'center', gap: 8, font: 'var(--type-meta)', color: 'var(--text-tertiary)', fontVariantNumeric: 'tabular-nums' }}>
        <span aria-hidden="true" style={{ width: 54, height: 6, borderRadius: 3, background: 'var(--surface-page)', overflow: 'hidden' }}>
          <span style={{ display: 'block', width: h.pct + '%', height: '100%', borderRadius: 3, background: 'var(--state-success)' }} />
        </span>
        <span style={{ minWidth: 58, textAlign: 'right' }}>{h.pct}% done</span>
      </span>
    </div>
  );
}

export function BoardHealth({ v }) {
  const app = v && v.ctrl;
  const [all, setAll] = useState(false);
  const [open, setOpen] = useState(null);
  if (!app) return null;
  const rows = boardHealth(app);
  if (!rows.length) return null;
  const go = (id) => app.go('/b/' + id);
  const show = (title, tasks) => setOpen({ title, tasks });
  const worstFirst = rows.slice().sort((a, b) => HEALTH[a.status].rank - HEALTH[b.status].rank || a.score - b.score);
  const good = rows.filter((h) => h.status === 'good').sort((a, b) => b.score - a.score);
  const bad = worstFirst.filter((h) => h.status !== 'good');
  const count = (k) => rows.filter((h) => h.status === k).length;
  const col = (title, list, empty) => (
    <div style={{ minWidth: 0 }}>
      <div style={{ display: 'flex', alignItems: 'baseline', gap: 8, marginBottom: 4 }}>
        <span style={{ font: 'var(--type-label)', color: 'var(--text-primary)' }}>{title}</span>
        <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{list.length}</span>
      </div>
      {list.length ? list.slice(0, 4).map((h) => <HealthRow key={h.b.id} h={h} onOpen={go} show={show} />)
        : <p style={{ margin: 0, padding: '9px 0', borderTop: '1px solid var(--border-subtle)', font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' }}>{empty}</p>}
    </div>
  );
  return (
    <div style={{ marginTop: 22, paddingTop: 16, borderTop: '1px solid var(--border-subtle)' }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 8, flexWrap: 'wrap', marginBottom: 12 }}>
        <span style={{ font: 'var(--type-label)', color: 'var(--text-primary)' }}>Board health</span>
        {['good', 'attention', 'risk'].map((k) => (
          <span key={k} style={{ padding: '2px 8px', borderRadius: 'var(--radius-md)', background: HEALTH[k].bg, color: HEALTH[k].ink, font: 'var(--type-label-sm)' }}>{count(k)} {HEALTH[k].label.toLowerCase()}</span>
        ))}
        <span style={{ flex: 1 }} />
        <DS.Button variant="subtle" size="sm" iconRight={all ? 'chevron-up' : 'chevron-down'} onClick={() => setAll(!all)}>{all ? 'Show less' : 'Show all ' + rows.length}</DS.Button>
      </div>
      {all ? (
        <div>{worstFirst.map((h) => <HealthRow key={h.b.id} h={h} onOpen={go} show={show} />)}</div>
      ) : (
        <div style={{ display: 'grid', gap: '18px 40px', gridTemplateColumns: 'repeat(auto-fit, minmax(300px, 1fr))' }}>
          {col('Going well', good, 'No board is fully on track yet.')}
          {col('Needs help', bad, 'Every board is on track.')}
        </div>
      )}
      <p style={{ margin: '10px 0 0', font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>
        At risk: 40% or more of open work is overdue, or 3+ overdue with nothing done in 14 days. Needs attention: anything overdue, no progress in 14 days, or most open work unassigned.
      </p>
      {open ? <TaskListDialog app={app} title={open.title} tasks={open.tasks} onClose={() => setOpen(null)} /> : null}
    </div>
  );
}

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
