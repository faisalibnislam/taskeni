/*
 * Reports (Pro and Business): cycle time, throughput, the overdue trend, and time in each column for the boards you can
 * see, over the last 4, 12, or 26 weeks, filtered by board, assignee, and label. The numbers come
 * from one Convex query (convex/reports.ts) that's subscribed only while this page is open.
 * Charts are plain SVG in the design system's colors; each downloads as CSV.
 * The Timesheet tab (./Timesheet.jsx) is hours per person per day for one week.
 */
import { useEffect, useRef, useState } from 'react';
import { useQuery } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { DS } from '@/ds';
import { planOf } from '@/shared/plans';
import { toCsv } from '@/shared/csv';
import { columnCsvRows, reportCsvRows } from '@/shared/reports';
import { Note } from '../ui';
import { Timesheet } from './Timesheet';

const TABS = [{ value: 'overview', label: 'Overview' }, { value: 'timesheet', label: 'Timesheet' }];
const PERIODS = [{ value: '4', label: '4 weeks' }, { value: '12', label: '12 weeks' }, { value: '26', label: '26 weeks' }];
const H = 210;
const PAD = { l: 36, r: 12, t: 12, b: 28 };

/** A rounded-up axis maximum with 3–5 even steps. */
/** A scale of whole steps (1, 2 or 5 times a power of ten), so the axis never reads 6.3 or 18.8. */
function axis(top) {
  const rough = Math.max(1, top) / 4;
  const pow = 10 ** Math.floor(Math.log10(rough));
  const step = Math.max(1, [1, 2, 5, 10].find((m) => m * pow >= rough) * pow);
  const n = Math.max(2, Math.ceil(Math.max(1, top) / step));
  return { max: step * n, ticks: Array.from({ length: n + 1 }, (_, i) => i * step) };
}

/** Draws at the width it's given (measured), so a wide card gets a longer chart, not bigger text. */
function Chart({ weeks, series, fmtShort, ariaLabel, unit }) {
  const box = useRef(null);
  const [W, setW] = useState(640);
  useEffect(() => {
    const el = box.current;
    if (!el || typeof ResizeObserver === 'undefined') return undefined;
    const ro = new ResizeObserver(([e]) => setW(Math.max(280, Math.round(e.contentRect.width))));
    ro.observe(el);
    return () => ro.disconnect();
  }, []);
  const n = weeks.length;
  const all = series.flatMap((s) => s.values).filter((x) => typeof x === 'number');
  const { max, ticks } = axis(Math.max(0, ...all));
  const iw = W - PAD.l - PAD.r;
  const ih = H - PAD.t - PAD.b;
  const slot = iw / n;
  const y = (v) => PAD.t + ih - (v / max) * ih;
  const every = n > 13 ? 4 : n > 6 ? 2 : 1;
  const bars = series.filter((s) => s.kind === 'bar');
  const barW = Math.min(28, (slot * 0.62) / Math.max(1, bars.length));
  return (
    <div ref={box}>
    <svg viewBox={`0 0 ${W} ${H}`} width="100%" role="img" aria-label={ariaLabel} style={{ display: 'block', overflow: 'visible' }}>
      {ticks.map((t) => (
        <g key={t}>
          <line x1={PAD.l} x2={W - PAD.r} y1={y(t)} y2={y(t)} stroke="var(--border-subtle)" strokeWidth="1" />
          <text x={PAD.l - 8} y={y(t) + 4} textAnchor="end" style={{ font: 'var(--type-meta)', fill: 'var(--text-tertiary)' }}>{t}</text>
        </g>
      ))}
      {/* Every `every`th week, plus the last; a regular label too close to the last one is dropped. */}
      {weeks.map((w, i) => ((i % every === 0 && (i === n - 1 || n - 1 - i >= every)) || i === n - 1 ? (
        <text key={w.start} x={PAD.l + slot * i + slot / 2} y={H - 8} textAnchor="middle" style={{ font: 'var(--type-meta)', fill: 'var(--text-tertiary)' }}>{fmtShort(w.start)}</text>
      ) : null))}
      {bars.map((s, si) => s.values.map((v, i) => {
        if (typeof v !== 'number') return null;
        const x = PAD.l + slot * i + slot / 2 - (barW * bars.length) / 2 + si * barW;
        const h = Math.max(v > 0 ? 2 : 0, PAD.t + ih - y(v));
        return (
          <rect key={s.name + i} x={x + 1} y={PAD.t + ih - h} width={Math.max(2, barW - 2)} height={h} rx="3" fill={s.color}>
            <title>{`${s.name}, week of ${fmtShort(weeks[i].start)}: ${v}${unit ? ' ' + unit : ''}`}</title>
          </rect>
        );
      }))}
      {series.filter((s) => s.kind === 'line').map((s) => {
        const pts = s.values.map((v, i) => (typeof v === 'number' ? [PAD.l + slot * i + slot / 2, y(v), v, i] : null)).filter(Boolean);
        return (
          <g key={s.name}>
            {pts.length > 1 ? <polyline points={pts.map((p) => p[0] + ',' + p[1]).join(' ')} fill="none" stroke={s.color} strokeWidth="2" strokeLinejoin="round" strokeLinecap="round" /> : null}
            {pts.map((p) => (
              <circle key={p[3]} cx={p[0]} cy={p[1]} r="4" fill="var(--surface-default)" stroke={s.color} strokeWidth="2">
                <title>{`${s.name}, week of ${fmtShort(weeks[p[3]].start)}: ${p[2]}${unit ? ' ' + unit : ''}`}</title>
              </circle>
            ))}
          </g>
        );
      })}
    </svg>
    </div>
  );
}

/** Time in each column: one horizontal bar per list, in board order. */
function ColumnBars({ columns, color }) {
  const max = Math.max(...columns.map((c) => c.avgDays), 0.1);
  return (
    <div role="list" aria-label="Average days in each column" style={{ display: 'grid', gridTemplateColumns: 'fit-content(140px) minmax(0, 1fr) auto', gap: 12 }}>
      {columns.map((c) => (
        <div role="listitem" key={c.name} style={{ display: 'grid', gridTemplateColumns: 'subgrid', gridColumn: '1 / -1', alignItems: 'center' }}>
          <span style={{ font: 'var(--type-body-sm)', color: 'var(--text-primary)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }} title={c.name}>{c.name}</span>
          <span aria-hidden="true" style={{ height: 12, borderRadius: 4, background: 'var(--surface-muted)', overflow: 'hidden' }}>
            <span style={{ display: 'block', height: '100%', width: Math.max(2, (c.avgDays / max) * 100) + '%', borderRadius: 4, background: color }} />
          </span>
          <span style={{ font: 'var(--type-meta)', color: 'var(--text-secondary)', whiteSpace: 'nowrap' }}>{c.avgDays} {c.avgDays === 1 ? 'day' : 'days'} · {c.tasks} {c.tasks === 1 ? 'task' : 'tasks'}</span>
        </div>
      ))}
    </div>
  );
}

function Legend({ items }) {
  return (
    <div style={{ display: 'flex', gap: 16, flexWrap: 'wrap', font: 'var(--type-meta)', color: 'var(--text-secondary)' }}>
      {items.map((it) => (
        <span key={it.name} style={{ display: 'inline-flex', alignItems: 'center', gap: 8 }}>
          <span aria-hidden="true" style={{ width: 10, height: 10, borderRadius: it.round ? '50%' : 3, background: it.round ? 'var(--surface-default)' : it.color, border: it.round ? '2px solid ' + it.color : 'none' }} />
          {it.name}
        </span>
      ))}
    </div>
  );
}

/** One chart in a card. `wide`: spans the whole grid row (the last chart, alone on its row). */
function ChartCard({ title, description, summary, onCsv, empty, wide, children }) {
  return (
    <section style={{ padding: 24, borderRadius: 'var(--radius-3xl)', background: 'var(--surface-default)', border: '1px solid var(--border-subtle)', boxShadow: 'var(--shadow-xs)', minWidth: 0, gridColumn: wide ? '1 / -1' : undefined }}>
      <div style={{ display: 'flex', alignItems: 'flex-start', gap: 12, flexWrap: 'wrap', marginBottom: 16 }}>
        <div style={{ flex: '1 1 240px', minWidth: 0 }}>
          <h2 style={{ font: 'var(--type-section)', textTransform: 'uppercase', letterSpacing: 'var(--tracking-section)', margin: 0 }}>{title}</h2>
          {description ? <p style={{ font: 'var(--type-body-sm)', color: 'var(--text-secondary)', margin: '8px 0 0', textWrap: 'pretty' }}>{description}</p> : null}
        </div>
        <DS.Button size="sm" variant="secondary" iconLeft="download" onClick={onCsv}>Download CSV</DS.Button>
      </div>
      {summary ? <div style={{ display: 'flex', gap: 24, flexWrap: 'wrap', marginBottom: 12 }}>{summary}</div> : null}
      {empty ? <p style={{ margin: 0, padding: '28px 0', textAlign: 'center', font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' }}>{empty}</p> : children}
    </section>
  );
}

function Stat({ label, value }) {
  return (
    <div>
      <div style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{label}</div>
      <div style={{ font: 'var(--weight-medium) var(--text-xl, 20px)/1.2 var(--font-core)', color: 'var(--text-primary)', marginTop: 2 }}>{value}</div>
    </div>
  );
}

function download(name, rows) {
  const blob = new Blob([toCsv(rows)], { type: 'text/csv;charset=utf-8' });
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob);
  a.download = name.replace(/[^\w.-]+/g, '-') + '.csv';
  document.body.appendChild(a);
  a.click();
  setTimeout(() => { URL.revokeObjectURL(a.href); a.remove(); }, 0);
}

export function Reports({ v }) {
  const app = v && v.ctrl;
  const [weeks, setWeeks] = useState('12');
  const [boardId, setBoardId] = useState('all');
  const [assigneeId, setAssigneeId] = useState('any');
  const [label, setLabel] = useState('any');
  const [tab, setTab] = useState('overview');
  // Queries don't read the clock: the page passes "now" (refreshed on demand).
  const [now, setNow] = useState(() => Date.now());
  const S = app && app.S;
  const wsId = S && S.currentWorkspaceId;
  const ws = S && S.workspaces[wsId];
  const plan = planOf(ws && ws.plan);
  const allowed = plan.features.reports;
  const data = useQuery(api.reports.data, app && wsId && allowed && tab === 'overview' ? {
    wsId, weeks: Number(weeks), now, boardId: boardId === 'all' ? null : boardId, assigneeId: assigneeId === 'any' ? null : assigneeId, label: label === 'any' ? null : label,
  } : 'skip');
  if (!app) return null;
  const me = S.session.userId;
  const boards = app.T.visibleBoards(S, me).filter((b) => !b.archived);
  const people = (ws ? ws.memberIds : []).map((id) => S.users[id]).filter((u) => u && !u.deleted);
  const labelNames = Array.from(new Set((boardId === 'all' ? boards : boards.filter((b) => b.id === boardId)).flatMap((b) => (b.labels || []).map((l) => l.name.trim())).filter(Boolean))).sort((a, b) => a.localeCompare(b));
  const fmtShort = (iso) => app.T.fmtShort(iso);
  const scope = boardId === 'all' ? 'All boards' : (S.boards[boardId] || {}).name || 'Board';
  const csvName = (chart) => `${chart} ${scope} ${weeks} weeks`;

  const header = (
    <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 12, flexWrap: 'wrap', minHeight: 36, marginBottom: 20 }}>
      <div>
        <h1 style={{ font: 'var(--type-title-lg)', letterSpacing: 'var(--tracking-display)', margin: 0 }}>Reports</h1>
      </div>
      {allowed ? <DS.SegmentedControl options={TABS} value={tab} onChange={setTab} /> : null}
    </div>
  );

  if (allowed && tab === 'timesheet') {
    return (
      <div style={{ paddingTop: '92px', paddingLeft: 'var(--pad-page-x)', paddingRight: 'var(--pad-page-x)' }} className="tkpage">
        {header}
        <Timesheet app={app} boards={boards} />
      </div>
    );
  }

  if (!allowed) {
    return (
      <div style={{ paddingTop: '92px', paddingLeft: 'var(--pad-page-x)', paddingRight: 'var(--pad-page-x)' }} className="tkpage">
        {header}
        <div style={{ padding: '40px 20px', borderRadius: 'var(--radius-3xl)', background: 'var(--surface-default)', border: '1px dashed var(--border-default)' }}>
          <DS.EmptyState icon="chart-column" title="Reports are part of Pro and Business" description={`Cycle time, throughput, and the overdue trend for any board or the whole workspace. This workspace is on ${plan.name}. For a quick weekly snapshot on any plan, use This week on Home.`} action={<DS.Button variant="primary" size="sm" onClick={() => app.go('/settings/billing')}>See plans</DS.Button>} size="lg" />
        </div>
      </div>
    );
  }

  const filters = (
    // The row is filled: the period switch and the three filters share it; Refresh sits at the end.
    <div className="tk-filters" style={{ marginBottom: 20 }}><div className="tk-filters-row">
      <div className="tk-filters-search"><DS.SegmentedControl options={PERIODS} value={weeks} onChange={setWeeks} fullWidth /></div>
      <div style={{ flex: '1 1 150px', minWidth: 0 }}><DS.Select style={{ maxWidth: 'none' }} value={boardId} options={[{ value: 'all', label: 'All boards' }].concat(boards.map((b) => ({ value: b.id, label: b.name, board: b })))} onChange={(x) => { setBoardId(x); setLabel('any'); }} /></div>
      <div style={{ flex: '1 1 150px', minWidth: 0 }}><DS.Select style={{ maxWidth: 'none' }} value={assigneeId} options={[{ value: 'any', label: 'Anyone' }].concat(people.map((u) => ({ value: u.id, label: u.name })))} onChange={setAssigneeId} /></div>
      <div style={{ flex: '1 1 150px', minWidth: 0 }}><DS.Select style={{ maxWidth: 'none' }} value={label} options={[{ value: 'any', label: 'Any label' }].concat(labelNames.map((n) => ({ value: n, label: n })))} onChange={setLabel} /></div>
      <DS.Button size="bar" variant="secondary" iconLeft="repeat" onClick={() => setNow(Date.now())}>Refresh</DS.Button>
    </div></div>
  );

  let content;
  if (data === undefined) {
    content = <div role="status" style={{ display: 'flex', alignItems: 'center', gap: 8, font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' }}><DS.Spinner size={16} /> Working out the numbers…</div>;
  } else if (!data || !data.tasks) {
    content = (
      <div style={{ padding: '40px 20px', borderRadius: 'var(--radius-3xl)', background: 'var(--surface-default)', border: '1px dashed var(--border-default)' }}>
        <DS.EmptyState icon="chart-column" title="Nothing to report yet" description="No tasks match these filters in this period. Try a longer period, or clear the filters." size="lg" />
      </div>
    );
  } else {
    const completed = data.throughput.reduce((a, b) => a + b, 0);
    const lastCycle = [...data.cycle].reverse().find((c) => c.count) || null;
    const C = { median: 'var(--data-2)', p85: 'var(--data-4)', done: 'var(--data-3)', overdue: 'var(--data-5)' };
    content = (
      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(max(calc(50% - 8px), min(100%, 440px)), 1fr))', gap: 16 }}>
        <ChartCard
          title="Cycle time"
          description="Start to done, median days"
          onCsv={() => download(csvName('Cycle time'), reportCsvRows(data, 'cycle'))}
          summary={lastCycle ? <><Stat label="Median, latest week with completions" value={lastCycle.median + ' days'} /><Stat label="85th percentile" value={lastCycle.p85 + ' days'} /></> : null}
          empty={completed ? null : 'No tasks were completed in this period.'}
        >
          <Legend items={[{ name: 'Median', color: C.median }, { name: '85th percentile', color: C.p85, round: true }]} />
          <div style={{ marginTop: 12 }}>
            <Chart weeks={data.weeks} fmtShort={fmtShort} unit="days" ariaLabel={'Cycle time per week. ' + data.cycle.map((c, i) => fmtShort(data.weeks[i].start) + ': median ' + (c.median ?? 'none')).join(', ')}
              series={[{ name: 'Median', kind: 'bar', color: C.median, values: data.cycle.map((c) => c.median) }, { name: '85th percentile', kind: 'line', color: C.p85, values: data.cycle.map((c) => c.p85) }]} />
          </div>
        </ChartCard>
        <ChartCard
          title="Throughput"
          onCsv={() => download(csvName('Throughput'), reportCsvRows(data, 'throughput'))}
          summary={<><Stat label="Completed in this period" value={completed} /><Stat label="Weekly average" value={Math.round((completed / data.weeks.length) * 10) / 10} /></>}
          empty={completed ? null : 'No tasks were completed in this period.'}
        >
          <Chart weeks={data.weeks} fmtShort={fmtShort} unit="tasks" ariaLabel={'Tasks completed per week. ' + data.throughput.map((n, i) => fmtShort(data.weeks[i].start) + ': ' + n).join(', ')}
            series={[{ name: 'Completed', kind: 'bar', color: C.done, values: data.throughput }]} />
        </ChartCard>
        <ChartCard
          title="Time in each column"
          description="Average days completed tasks spent in each list"
          onCsv={() => download(csvName('Time in each column'), columnCsvRows(data.columns || []))}
          summary={(data.columns || []).length ? <Stat label="Longest wait" value={[...data.columns].sort((a, b) => b.avgDays - a.avgDays)[0].name} /> : null}
          empty={(data.columns || []).length ? null : completed ? 'Time in each column is recorded as tasks move between lists. Tasks completed from now on will show here.' : 'No tasks were completed in this period.'}
        >
          <ColumnBars columns={data.columns || []} color={C.median} />
        </ChartCard>
        <ChartCard
          title="Overdue trend"
          onCsv={() => download(csvName('Overdue trend'), reportCsvRows(data, 'overdue'))}
          summary={<><Stat label="Overdue now" value={data.overdue[data.overdue.length - 1]} /><Stat label={'At the start of the period'} value={data.overdue[0]} /></>}
          empty={data.overdue.some((n) => n) ? null : 'Nothing was overdue at the end of any week.'}
        >
          <Chart weeks={data.weeks} fmtShort={fmtShort} unit="tasks" ariaLabel={'Open overdue tasks at the end of each week. ' + data.overdue.map((n, i) => fmtShort(data.weeks[i].end) + ': ' + n).join(', ')}
            series={[{ name: 'Overdue', kind: 'bar', color: C.overdue, values: data.overdue }]} />
        </ChartCard>
      </div>
    );
  }

  return (
    <div style={{ paddingTop: '92px', paddingLeft: 'var(--pad-page-x)', paddingRight: 'var(--pad-page-x)' }} className="tkpage">
      {header}
      {filters}
      {content}
      {data && data.truncated ? <div style={{ marginTop: 16 }}><Note>This workspace has more tasks than one report reads, so the oldest ones may be missing. Filter by board for exact numbers.</Note></div> : null}
      <p style={{ margin: '16px 0 0', font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>Weeks end on {data ? fmtShort(data.weeks[data.weeks.length - 1].end) : 'today'} in the workspace’s time zone. Private boards you aren’t on are never counted.</p>
    </div>
  );
}
