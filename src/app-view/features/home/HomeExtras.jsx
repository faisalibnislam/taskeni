/*
 * Home additions:
 *   - "Catch me up" (in the This week header): a Keni AI briefing of what changed on my boards since I was last here (only when
 *     Keni AI is on for the workspace); every line links to the tasks it's about.
 *   - "This week" (Friday review): done, overdue, started, and next week's due work, per board and
 *     per person, built from the store. Every number opens the tasks behind it. Copy as Markdown,
 *     or add a one-paragraph Keni AI summary.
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

/* This week, by board: one stacked bar per board (done, overdue, due next week), scaled to the
   busiest board and sorted so the boards that need attention come first. Every segment, pill and
   name opens its tasks. The counts sit beside the bar as text, so nothing depends on colour alone. */
const PARTS = [
  ['done', 'done', 'var(--state-success)', 'success'],
  ['slipped', 'overdue', 'var(--state-danger)', 'danger'],
  ['next', 'due next week', 'var(--state-warning)', 'warning'],
];

function CountPill({ n, tone, label, onOpen }) {
  const t = n ? TONES[tone] : null;
  return (
    <button type="button" disabled={!n} onClick={onOpen} aria-label={n + ' ' + label} title={n + ' ' + label}
      style={{ minWidth: 26, height: 22, padding: '0 7px', borderRadius: 'var(--radius-md)', border: 'none', background: t ? t[1] : 'var(--surface-page)', color: t ? t[0] : 'var(--text-tertiary)', font: 'var(--weight-medium) var(--text-xs)/1 var(--font-core)', fontVariantNumeric: 'tabular-nums', cursor: n ? 'pointer' : 'default' }}>{n}</button>
  );
}

function BoardBars({ app, rows, people, person, show }) {
  const S = app.S;
  const total = (b) => b.done.length + b.slipped.length + b.next.length;
  const sorted = rows.slice().sort((a, b) => b.slipped.length - a.slipped.length || b.next.length - a.next.length || b.done.length - a.done.length);
  const max = Math.max(1, ...rows.map(total));
  const name = (b) => (S.boards[b.boardId] ? S.boards[b.boardId].name : 'Board');
  // Five boards show at once (5 rows of 32px, 4px apart); the rest scroll, with a fade until the end.
  const scrolls = sorted.length > 5;
  const [atEnd, setAtEnd] = useState(false);
  const onScroll = (e) => { const el = e.currentTarget; setAtEnd(el.scrollTop + el.clientHeight >= el.scrollHeight - 2); };
  const fade = scrolls && !atEnd ? 'linear-gradient(to bottom, #000 calc(100% - 28px), transparent)' : undefined;
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
      <div className="tkscroll" onScroll={scrolls ? onScroll : undefined} tabIndex={scrolls ? 0 : undefined} aria-label={scrolls ? 'Boards this week, ' + sorted.length + ' in all' : undefined}
        style={{ display: 'flex', flexDirection: 'column', gap: 4, maxHeight: scrolls ? 176 : undefined, overflowY: scrolls ? 'auto' : undefined, scrollbarWidth: 'none', WebkitMaskImage: fade, maskImage: fade }}>
      {sorted.map((b) => (
        <div key={b.boardId} style={{ display: 'grid', gridTemplateColumns: 'minmax(120px, 220px) minmax(0, 1fr) auto', alignItems: 'center', gap: 14, padding: '5px 0' }}>
          <button type="button" onClick={() => show(name(b) + ' this week', b.done.concat(b.slipped, b.next))} style={{ border: 'none', background: 'none', padding: 0, textAlign: 'left', font: 'var(--type-body-sm)', color: 'var(--text-primary)', cursor: 'pointer', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{name(b)}</button>
          <div style={{ display: 'flex', height: 10, borderRadius: 3, overflow: 'hidden', background: 'var(--surface-page)' }} aria-hidden="true">
            {PARTS.map(([k, label, fill]) => (b[k].length ? (
              <span key={k} onClick={() => show(name(b) + ' · ' + label, b[k])} title={b[k].length + ' ' + label} style={{ width: (b[k].length / max) * 100 + '%', background: fill, cursor: 'pointer' }} />
            ) : null))}
          </div>
          <div style={{ display: 'flex', gap: 4 }}>
            {PARTS.map(([k, label, , tone]) => <CountPill key={k} n={b[k].length} tone={tone} label={label + ' on ' + name(b)} onOpen={() => show(name(b) + ' · ' + label, b[k])} />)}
          </div>
        </div>
      ))}
      </div>
      <div style={{ display: 'flex', flexWrap: 'wrap', alignItems: 'center', gap: '8px 16px', marginTop: 8, paddingTop: 12, borderTop: '1px solid var(--border-subtle)' }}>
        {PARTS.map(([k, label, fill]) => (
          <span key={k} style={{ display: 'inline-flex', alignItems: 'center', gap: 6, font: 'var(--type-meta)', color: 'var(--text-secondary)' }}>
            <i aria-hidden="true" style={{ width: 8, height: 8, borderRadius: 2, background: fill }} />{label[0].toUpperCase() + label.slice(1)}
          </span>
        ))}
        <span style={{ flex: 1 }} />
        {people.map((p) => (
          <span key={p.userId} style={{ display: 'inline-flex', alignItems: 'center', gap: 6 }}>
            <button type="button" onClick={() => show(person(p.userId) + ' this week', p.done.concat(p.slipped, p.next))} style={{ display: 'inline-flex', alignItems: 'center', gap: 6, border: 'none', background: 'none', padding: 0, cursor: 'pointer', font: 'var(--type-label-sm)', color: 'var(--text-primary)' }}>
              <DS.Avatar name={person(p.userId)} color={S.users[p.userId] ? S.users[p.userId].color : 'gray'} src={S.users[p.userId] ? S.users[p.userId].avatar : null} size="xs" />
              {person(p.userId).split(' ')[0]}
            </button>
            <CountPill n={p.done.length} tone="success" label={'done by ' + person(p.userId)} onOpen={() => show(person(p.userId) + ' · done', p.done)} />
            <CountPill n={p.slipped.length} tone="danger" label={'overdue for ' + person(p.userId)} onOpen={() => show(person(p.userId) + ' · overdue', p.slipped)} />
          </span>
        ))}
      </div>
    </div>
  );
}

function WeekCard({ app, ai }) {
  const S = app.S;
  const cu = useCatchUp(app);
  const me = S.session.userId;
  const [open, setOpen] = useState(null);
  const [prose, setProse] = useState(null);
  const [busy, setBusy] = useState(false);
  const dow = new Date(S.demoDate + 'T12:00:00').getDay();
  const [expanded, setExpanded] = useState(dow === 5 || dow === 6 || dow === 0 || dow === 1);
  const tasks = app.T.visibleTasks(S, me);
  const firstListIds = new Set(Object.values(S.boards).map((b) => b.listOrder[0]).filter(Boolean));
  const r = weeklyReview(tasks, { today: S.demoDate, firstListIds });
  const fmt = (iso) => app.T.fmtShort(iso);
  const show = (title, list) => setOpen({ title, tasks: list });
  const facts = () => {
    const lines = [`Week ${fmt(r.from)}–${fmt(r.to)}. Done: ${r.done.length}. Overdue: ${r.slipped.length}. Started: ${r.started.length}. Created: ${r.created.length}. Due next week: ${r.next.length}.`];
    for (const b of r.byBoard) {
      const name = S.boards[b.boardId] ? S.boards[b.boardId].name : 'Board';
      lines.push(`${name}: done ${b.done.length} (${b.done.slice(0, 5).map((t) => t.title).join('; ')}), overdue ${b.slipped.length} (${b.slipped.slice(0, 5).map((t) => t.title).join('; ')}), next week ${b.next.length}.`);
    }
    return lines.join('\n');
  };
  const markdown = () => {
    const out = [`## This week (${fmt(r.from)} – ${fmt(r.to)})`, '', `- Done: ${r.done.length}`, `- Overdue: ${r.slipped.length}`, `- Started: ${r.started.length}`, `- Due next week: ${r.next.length}`];
    if (prose) out.push('', prose);
    for (const b of r.byBoard) {
      out.push('', `### ${S.boards[b.boardId] ? S.boards[b.boardId].name : 'Board'}`);
      for (const t of b.done) out.push(`- [x] ${t.key} ${t.title}`);
      for (const t of b.slipped) out.push(`- [ ] ${t.key} ${t.title} (was due ${fmt(t.dueDate)})`);
      for (const t of b.next) out.push(`- ${t.key} ${t.title} — due ${fmt(t.dueDate)}`);
    }
    return out.join('\n') + '\n';
  };
  const summarise = async () => {
    setBusy(true);
    try { setProse((await app.props.api.convex.action(api.ai.weeklyProse, { wsId: S.currentWorkspaceId, facts: facts() })).text); }
    catch (err) { app.pushToast({ tone: 'error', title: "Couldn't write the summary", description: errorText(err) }); }
    finally { setBusy(false); }
  };
  const person = (id) => (id === 'unassigned' ? 'Unassigned' : S.users[id] ? S.users[id].name : 'Someone');
  return (
    <section style={card} aria-label="This week">
      <div style={{ display: 'flex', alignItems: 'center', gap: 10, flexWrap: 'wrap' }}>
        <h2 style={h2}>This week</h2>
        <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{fmt(r.from)} – {fmt(r.to)}</span>
        <span style={{ flex: 1 }} />
        {expanded ? <DS.Button variant="subtle" size="sm" iconLeft="copy" onClick={() => { navigator.clipboard?.writeText(markdown()); app.pushToast({ title: 'Copied as Markdown' }); }}>Copy</DS.Button> : null}
        {expanded && ai ? <DS.Button variant="secondary" size="sm" iconLeft="keni-ai" disabled={busy} onClick={summarise}>{busy ? 'Keni AI is writing…' : prose ? 'Rewrite summary' : 'Summarise'}</DS.Button> : null}
        {ai ? <DS.Button variant="secondary" size="sm" iconLeft="keni-ai" disabled={cu.busy} title={'What changed on your boards since ' + cu.sinceText} onClick={cu.run}>{cu.busy ? 'Keni AI is reading…' : cu.res ? 'Refresh catch-up' : 'Catch me up'}</DS.Button> : null}
        <DS.Button variant="subtle" size="sm" iconRight={expanded ? 'chevron-up' : 'chevron-down'} onClick={() => setExpanded(!expanded)}>{expanded ? 'Hide' : 'Show review'}</DS.Button>
      </div>
      {ai ? <CatchUpResult app={app} cu={cu} /> : null}
      {expanded ? (
        <div style={{ marginTop: 14, display: 'flex', flexDirection: 'column', gap: 14 }}>
          <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(120px, 1fr))', gap: 8 }}>
            <Num n={r.done.length} label="Done" tone="success" onOpen={() => show('Done this week', r.done)} />
            <Num n={r.slipped.length} label="Overdue" hint="Due this week and not done in time" tone="danger" onOpen={() => show('Overdue this week', r.slipped)} />
            <Num n={r.started.length} label="Started" tone="info" onOpen={() => show('Started this week', r.started)} />
            <Num n={r.created.length} label="New" onOpen={() => show('Created this week', r.created)} />
            <Num n={r.next.length} label="Due next week" tone="warning" onOpen={() => show('Due next week', r.next)} />
          </div>
          {prose ? <p style={{ margin: 0, font: 'var(--type-body-sm)', color: 'var(--text-primary)', textWrap: 'pretty' }}>{prose} <span style={{ color: 'var(--text-tertiary)' }}>(by Keni AI)</span></p> : null}
          {r.byBoard.length ? <BoardBars app={app} rows={r.byBoard} people={r.byPerson} person={person} show={show} /> : null}
        </div>
      ) : null}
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
    <div style={{ marginTop: 14, padding: '12px 14px', borderRadius: 'var(--radius-2xl)', background: 'var(--surface-page)' }} aria-live="polite">
      <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
        <DS.Icon name="keni-ai" size={14} />
        <span style={{ font: 'var(--type-label-sm)', color: 'var(--text-secondary)' }}>What changed since {cu.sinceText}</span>
        <span style={{ flex: 1 }} />
        <DS.IconButton icon="x" size="sm" label="Close catch-up" variant="subtle" onClick={cu.clear} />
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
    <div style={{ display: 'flex', flexDirection: 'column', gap: 14, marginBottom: 16 }}>
      <WeekCard app={app} ai={aiOn} />
    </div>
  );
}
