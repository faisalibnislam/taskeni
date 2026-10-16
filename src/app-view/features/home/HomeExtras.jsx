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

function TaskListDialog({ app, title, tasks, onClose }) {
  const S = app.S;
  return (
    <DS.Dialog open title={title} width={560} onClose={onClose}>
      {!tasks.length ? <p style={{ margin: 0, font: 'var(--type-body-sm)', color: 'var(--text-secondary)' }}>No tasks.</p> : (
        <div style={{ display: 'flex', flexDirection: 'column', maxHeight: '60vh', overflowY: 'auto' }}>
          {tasks.map((t) => (
            <button key={t.id} type="button" onClick={() => { onClose(); app.openTask(t); }} className="tkhr" style={{ display: 'flex', gap: 10, alignItems: 'baseline', padding: '9px 6px', border: 'none', borderTop: '1px solid var(--border-subtle)', background: 'transparent', textAlign: 'left', cursor: 'pointer' }}>
              <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)', minWidth: 56 }}>{t.key}</span>
              <span style={{ flex: 1, font: 'var(--type-body-sm)', color: 'var(--text-primary)', textDecoration: t.done ? 'line-through' : 'none' }}>{t.title}</span>
              <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{S.boards[t.boardId] ? S.boards[t.boardId].name : ''}</span>
            </button>
          ))}
        </div>
      )}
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

/* Team overview breakdown: three plain questions about the team's work, each answered with
   labelled bars and counts (no legend to decode). When is open work due? How urgent is it? Is the
   team keeping up (created vs completed in the last 14 days)? Every row opens the tasks behind it. */
const PRIORITY_ROWS = [
  ['urgent', 'Urgent', 'var(--state-danger)'],
  ['high', 'High', 'var(--state-warning)'],
  ['medium', 'Medium', 'var(--state-info)'],
  ['low', 'Low', 'var(--sage-400)'],
  ['none', 'No priority', 'var(--sage-300)'],
];

function BreakdownColumn({ title, note, rows, onOpen }) {
  const max = Math.max(1, ...rows.map((r) => r.tasks.length));
  return (
    <div style={{ minWidth: 0 }}>
      <div style={{ display: 'flex', alignItems: 'baseline', gap: 8, marginBottom: 10 }}>
        <span style={{ font: 'var(--type-label)', color: 'var(--text-primary)' }}>{title}</span>
        {note ? <span style={{ marginLeft: 'auto', font: 'var(--type-meta)', color: 'var(--text-tertiary)', whiteSpace: 'nowrap' }}>{note}</span> : null}
      </div>
      <div style={{ display: 'flex', flexDirection: 'column', gap: 2 }}>
        {rows.map((r) => (
          <button key={r.label} type="button" disabled={!r.tasks.length} onClick={() => onOpen(r.dialog || r.label, r.tasks)} title={r.tasks.length + ' · ' + r.label}
            className={r.tasks.length ? 'tkhr' : undefined}
            style={{ display: 'grid', gridTemplateColumns: 'minmax(0, 1.3fr) minmax(40px, 1fr) 28px', alignItems: 'center', gap: 10, margin: '0 -6px', padding: '4px 6px', border: 'none', borderRadius: 'var(--radius-sm)', background: 'transparent', textAlign: 'left', cursor: r.tasks.length ? 'pointer' : 'default' }}>
            <span style={{ font: 'var(--type-body-sm)', color: 'var(--text-secondary)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{r.label}</span>
            <span aria-hidden="true" style={{ height: 8, borderRadius: 4, background: 'var(--surface-page)', overflow: 'hidden' }}>
              {r.tasks.length ? <span style={{ display: 'block', width: Math.max(4, (r.tasks.length / max) * 100) + '%', height: '100%', borderRadius: 4, background: r.color }} /> : null}
            </span>
            <span style={{ font: 'var(--weight-medium) var(--text-sm)/1 var(--font-core)', color: r.tasks.length ? (r.ink || 'var(--text-primary)') : 'var(--text-tertiary)', textAlign: 'right', fontVariantNumeric: 'tabular-nums' }}>{r.tasks.length}</span>
          </button>
        ))}
      </div>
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
  const created = all.filter((t) => (t.createdAt || 0) >= since);
  const completed = all.filter((t) => t.done && (t.completedAt || 0) >= since);
  const net = created.length - completed.length;
  const show = (title, tasks) => setOpen({ title, tasks });
  const due = [
    { label: 'Overdue', tasks: live.filter((t) => t.dueDate && t.dueDate < today), color: 'var(--state-danger)', ink: 'var(--text-danger)', dialog: 'Overdue' },
    { label: 'Due in 7 days', tasks: live.filter((t) => t.dueDate && t.dueDate >= today && t.dueDate <= in7), color: 'var(--state-warning)', dialog: 'Due in the next 7 days' },
    { label: 'Due later', tasks: live.filter((t) => t.dueDate && t.dueDate > in7), color: 'var(--state-info)', dialog: 'Due later' },
    { label: 'No due date', tasks: live.filter((t) => !t.dueDate), color: 'var(--sage-300)', dialog: 'Open, no due date' },
  ];
  const prio = PRIORITY_ROWS.map(([k, label, color]) => ({ label, color, tasks: live.filter((t) => (t.priority || 'none') === k), dialog: label + ' priority, open' }));
  const flow = [
    { label: 'Created', tasks: created, color: 'var(--state-info)', dialog: 'Created in the last 14 days' },
    { label: 'Completed', tasks: completed, color: 'var(--state-success)', ink: 'var(--text-success)', dialog: 'Completed in the last 14 days' },
    { label: 'Unassigned, open', tasks: live.filter((t) => !(t.assigneeIds || []).length), color: 'var(--sage-300)', dialog: 'Open with no one assigned' },
  ];
  const flowNote = !created.length && !completed.length ? 'No change' : net > 0 ? 'Backlog +' + net : net < 0 ? 'Backlog −' + -net : 'Even';
  return (
    <>
      <div style={{ display: 'grid', gap: '22px 40px', gridTemplateColumns: 'repeat(auto-fit, minmax(220px, 1fr))', paddingTop: 16, borderTop: '1px solid var(--border-subtle)' }}>
        <BreakdownColumn title="When open work is due" note={live.length + ' open'} rows={due} onOpen={show} />
        <BreakdownColumn title="How urgent it is" note="Open, by priority" rows={prio} onOpen={show} />
        <BreakdownColumn title="Keeping up" note={'Last 14 days · ' + flowNote} rows={flow} onOpen={show} />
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
