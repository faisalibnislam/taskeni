/*
 * Reports → Timesheet (Pro and Business): hours logged per person per day for one week, Monday to
 * Sunday in the workspace's time zone, with row and column totals and the billable share. Click a
 * cell (or a total) to see the tasks and entries behind it; below, each task's estimate against
 * what was logged. The numbers come from convex/reports.ts timesheet (math in
 * src/shared/timesheet.ts), subscribed only while this tab is open. Both tables download as CSV.
 */
import { useState } from 'react';
import { useQuery } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { DS } from '@/ds';
import { addDays, todayInZone } from '@/shared/core';
import { toCsv } from '@/shared/csv';
import { fmtMinutes } from '@/shared/numbers';
import { hours, timesheetCsvRows, timesheetEntryCsvRows, weekStart } from '@/shared/timesheet';
import { Note } from '../ui';

const WD = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

function download(name, rows) {
  const blob = new Blob([toCsv(rows)], { type: 'text/csv;charset=utf-8' });
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob);
  a.download = name.replace(/[^\w.-]+/g, '-') + '.csv';
  document.body.appendChild(a);
  a.click();
  setTimeout(() => { URL.revokeObjectURL(a.href); a.remove(); }, 0);
}

const cellStyle = { padding: '0 8px', height: 40, textAlign: 'right', font: 'var(--type-body-sm)', fontVariantNumeric: 'tabular-nums', whiteSpace: 'nowrap', borderBottom: '1px solid var(--border-subtle)' };
const headStyle = { ...cellStyle, font: 'var(--type-label-sm)', color: 'var(--text-tertiary)', height: 36 };

/** A number of minutes as hours ("1.5"); empty cells show a quiet dash. Clickable when there's time behind it. */
function Cell({ minutes, billable, onPick, active, strong, label }) {
  const style = { ...cellStyle, color: minutes ? 'var(--text-primary)' : 'var(--text-tertiary)', fontWeight: strong ? 'var(--weight-medium)' : undefined, background: active ? 'var(--surface-muted)' : undefined };
  if (!minutes) return <td style={style}>–</td>;
  const tip = fmtMinutes(minutes) + (billable ? ', ' + fmtMinutes(billable) + ' billable' : '');
  return (
    <td style={style}>
      <button type="button" onClick={onPick} aria-pressed={!!active} aria-label={label + ': ' + tip} title={tip} style={{ border: 'none', background: 'none', padding: '4px 6px', margin: '0 -6px', borderRadius: 'var(--radius-md)', cursor: 'pointer', font: 'inherit', color: 'inherit', textDecoration: 'underline', textDecorationColor: 'var(--border-default)', textUnderlineOffset: 3 }}>
        {hours(minutes)}
      </button>
    </td>
  );
}

function Card({ title, description, actions, children }) {
  return (
    <section style={{ padding: 24, borderRadius: 'var(--radius-3xl)', background: 'var(--surface-default)', border: '1px solid var(--border-subtle)', boxShadow: 'var(--shadow-xs)', minWidth: 0 }}>
      <div style={{ display: 'flex', alignItems: 'flex-start', gap: 12, flexWrap: 'wrap', marginBottom: 16 }}>
        <div style={{ flex: '1 1 240px', minWidth: 0 }}>
          <h2 style={{ font: 'var(--type-section)', textTransform: 'uppercase', letterSpacing: 'var(--tracking-section)', margin: 0 }}>{title}</h2>
          {description ? <p style={{ font: 'var(--type-body-sm)', color: 'var(--text-secondary)', margin: '8px 0 0', textWrap: 'pretty' }}>{description}</p> : null}
        </div>
        {actions}
      </div>
      {children}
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

export function Timesheet({ app, boards }) {
  const S = app.S;
  const wsId = S.currentWorkspaceId;
  const ws = S.workspaces[wsId] || {};
  // This week's Monday in the workspace's time zone, worked out once when the tab opens.
  const [thisWeek] = useState(() => weekStart(todayInZone(ws.timezone, Date.now())));
  const [start, setStart] = useState(thisWeek);
  const [boardId, setBoardId] = useState('all');
  // The drill-down: a person, a day, or one cell ({ userId?, day? }).
  const [pick, setPick] = useState(null);
  const sheet = useQuery(api.reports.timesheet, { wsId, start, boardId: boardId === 'all' ? null : boardId });
  const nameOf = (id) => (S.users[id] || {}).name || 'Former member';
  const fmtShort = (iso) => app.T.fmtShort(iso);
  const scope = boardId === 'all' ? 'All boards' : (S.boards[boardId] || {}).name || 'Board';
  const move = (n) => { setStart(addDays(start, n * 7)); setPick(null); };

  const controls = (
    <div style={{ display: 'flex', gap: 12, flexWrap: 'wrap', alignItems: 'center', marginBottom: 20 }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
        <DS.IconButton icon="chevron-left" label="Previous week" variant="secondary" size="sm" onClick={() => move(-1)} />
        <DS.Button variant="secondary" size="sm" disabled={start === thisWeek} onClick={() => { setStart(thisWeek); setPick(null); }}>This week</DS.Button>
        <DS.IconButton icon="chevron-right" label="Next week" variant="secondary" size="sm" onClick={() => move(1)} />
        <span style={{ font: 'var(--type-label)', color: 'var(--text-primary)', marginLeft: 4 }}>{fmtShort(start)} – {fmtShort(addDays(start, 6))}</span>
      </div>
      <div style={{ flex: '1 1 170px', maxWidth: 280, marginLeft: 'auto' }}>
        <DS.Select size="sm" style={{ maxWidth: 'none' }} value={boardId} options={[{ value: 'all', label: 'All boards' }].concat(boards.map((b) => ({ value: b.id, label: b.name, board: b })))} onChange={(x) => { setBoardId(x); setPick(null); }} />
      </div>
    </div>
  );

  if (sheet === undefined) {
    return <>{controls}<div role="status" style={{ display: 'flex', alignItems: 'center', gap: 8, font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' }}><DS.Spinner size={16} /> Adding up the hours…</div></>;
  }

  if (!sheet) {
    return (
      <>
        {controls}
        <div style={{ padding: '40px 20px', borderRadius: 'var(--radius-3xl)', background: 'var(--surface-default)', border: '1px dashed var(--border-default)' }}>
          <DS.EmptyState icon="clock" title="No timesheet yet" description="Time logged on tasks shows here, per person and day. Start a timer or use Log time on a task." size="lg" />
        </div>
      </>
    );
  }

  const csvName = (what) => `${what} ${scope} week of ${start}`;
  const taskInfo = new Map(sheet.tasks.map((t) => [t.id, t]));
  const people = sheet.people;
  const isPicked = (userId, day) => !!pick && (pick.userId || null) === (userId || null) && (pick.day || null) === (day || null);
  const shown = pick ? sheet.entries.filter((e) => (!pick.userId || e.userId === pick.userId) && (!pick.day || e.day === pick.day)) : [];
  const pickTitle = pick ? [pick.userId ? nameOf(pick.userId) : 'Everyone', pick.day ? app.T.fmtLong(pick.day) : 'the whole week'].join(', ') : '';
  const open = (taskId) => { const t = S.tasks[taskId]; if (t) app.openTask(t); else app.pushToast({ title: 'That task isn’t loaded here', description: 'It may be finished and archived. Find it by its key in search.' }); };

  const grid = (
    <Card
      title="Timesheet"
      description={'Hours logged each day, in the workspace’s time zone (' + (ws.timezone || 'UTC') + '). Click a number to see the entries behind it.'}
      actions={<div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
        <DS.Button size="sm" variant="secondary" iconLeft="download" onClick={() => download(csvName('Timesheet'), timesheetCsvRows(sheet, nameOf))}>Download CSV</DS.Button>
        <DS.Button size="sm" variant="subtle" iconLeft="download" disabled={!sheet.entries.length} onClick={() => download(csvName('Time entries'), timesheetEntryCsvRows(sheet, nameOf, (id) => taskInfo.get(id)))}>Entries CSV</DS.Button>
      </div>}
    >
      <div style={{ display: 'flex', gap: 24, flexWrap: 'wrap', marginBottom: 16 }}>
        <Stat label="Logged this week" value={fmtMinutes(sheet.total) || '0m'} />
        <Stat label="Billable" value={(fmtMinutes(sheet.billable) || '0m') + (sheet.total ? ' · ' + Math.round((sheet.billable / sheet.total) * 100) + '%' : '')} />
        <Stat label="Tasks with time" value={sheet.tasks.length} />
      </div>
      {!people.length ? (
        <p style={{ margin: 0, padding: '28px 0', textAlign: 'center', font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' }}>No time logged this week. Start a timer or use Log time on a task.</p>
      ) : (
        <div style={{ overflowX: 'auto' }} className="tkscroll">
          <table style={{ width: '100%', minWidth: 720, borderCollapse: 'collapse' }}>
            <caption style={{ position: 'absolute', width: 1, height: 1, overflow: 'hidden', clip: 'rect(0 0 0 0)' }}>Hours logged per person per day</caption>
            <thead>
              <tr>
                <th scope="col" style={{ ...headStyle, textAlign: 'left', paddingLeft: 0 }}>Person</th>
                {sheet.days.map((d, i) => <th key={d} scope="col" style={headStyle}>{WD[i]} {Number(d.slice(8))}</th>)}
                <th scope="col" style={headStyle}>Total</th>
                <th scope="col" style={headStyle}>Billable</th>
              </tr>
            </thead>
            <tbody>
              {people.map((p) => (
                <tr key={p.userId}>
                  <th scope="row" style={{ ...cellStyle, textAlign: 'left', paddingLeft: 0, fontWeight: 'var(--weight-regular)', color: 'var(--text-primary)', maxWidth: 200, overflow: 'hidden', textOverflow: 'ellipsis' }}>{nameOf(p.userId)}</th>
                  {p.minutes.map((m, i) => {
                    const bill = sheet.entries.filter((e) => e.userId === p.userId && e.day === sheet.days[i] && e.billable).reduce((n, e) => n + e.minutes, 0);
                    return <Cell key={i} minutes={m} billable={bill} label={nameOf(p.userId) + ', ' + WD[i]} active={isPicked(p.userId, sheet.days[i])} onPick={() => setPick(isPicked(p.userId, sheet.days[i]) ? null : { userId: p.userId, day: sheet.days[i] })} />;
                  })}
                  <Cell minutes={p.total} billable={p.billable} strong label={nameOf(p.userId) + ', week'} active={isPicked(p.userId, null)} onPick={() => setPick(isPicked(p.userId, null) ? null : { userId: p.userId })} />
                  <td style={{ ...cellStyle, color: p.billable ? 'var(--text-secondary)' : 'var(--text-tertiary)' }}>{p.billable ? hours(p.billable) : '–'}</td>
                </tr>
              ))}
              <tr>
                <th scope="row" style={{ ...cellStyle, textAlign: 'left', paddingLeft: 0, borderBottom: 'none', font: 'var(--type-label)', color: 'var(--text-primary)' }}>Total</th>
                {sheet.dayTotals.map((m, i) => <Cell key={i} minutes={m} strong label={'Everyone, ' + WD[i]} active={isPicked(null, sheet.days[i])} onPick={() => setPick(isPicked(null, sheet.days[i]) ? null : { day: sheet.days[i] })} />)}
                <Cell minutes={sheet.total} billable={sheet.billable} strong label="Everyone, week" active={isPicked(null, null)} onPick={() => setPick(isPicked(null, null) ? null : {})} />
                <td style={{ ...cellStyle, fontWeight: 'var(--weight-medium)', color: sheet.billable ? 'var(--text-primary)' : 'var(--text-tertiary)' }}>{sheet.billable ? hours(sheet.billable) : '–'}</td>
              </tr>
            </tbody>
          </table>
        </div>
      )}
      {pick ? (
        <div style={{ marginTop: 20, padding: 16, borderRadius: 'var(--radius-xl)', background: 'var(--surface-subtle)', border: '1px solid var(--border-subtle)' }} aria-live="polite">
          <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 8 }}>
            <span style={{ flex: 1, minWidth: 0, font: 'var(--type-label)', color: 'var(--text-primary)' }}>{pickTitle} · {fmtMinutes(shown.reduce((n, e) => n + e.minutes, 0)) || '0m'}</span>
            <DS.IconButton icon="x" label="Close the entries" variant="subtle" size="sm" onClick={() => setPick(null)} />
          </div>
          {shown.length ? shown.map((e) => {
            const t = taskInfo.get(e.taskId);
            return (
              <div key={e.id} style={{ display: 'flex', alignItems: 'center', gap: 12, minHeight: 36, font: 'var(--type-body-sm)', color: 'var(--text-secondary)' }}>
                <span style={{ minWidth: 56, color: 'var(--text-primary)', fontWeight: 'var(--weight-medium)', fontVariantNumeric: 'tabular-nums' }}>{fmtMinutes(e.minutes)}</span>
                <button type="button" onClick={() => open(e.taskId)} style={{ flex: 1, minWidth: 0, border: 'none', background: 'none', padding: 0, textAlign: 'left', cursor: 'pointer', font: 'inherit', color: 'var(--text-primary)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
                  <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)', marginRight: 8 }}>{t ? t.key : ''}</span>{t ? t.title : 'Task'}
                </button>
                <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)', whiteSpace: 'nowrap' }}>{[pick.userId ? '' : nameOf(e.userId), pick.day ? '' : app.T.fmtShort(e.day), e.billable ? 'Billable' : ''].filter(Boolean).join(' · ')}</span>
              </div>
            );
          }) : <p style={{ margin: 0, font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' }}>No entries.</p>}
        </div>
      ) : null}
    </Card>
  );

  const estimates = (
    <Card title="Estimate against actual" description="Tasks with time this week: logged this week, logged in all, and the estimate.">
      {sheet.tasks.length ? (
        <div style={{ overflowX: 'auto' }} className="tkscroll">
          <table style={{ width: '100%', minWidth: 560, borderCollapse: 'collapse' }}>
            <thead>
              <tr>
                <th scope="col" style={{ ...headStyle, textAlign: 'left', paddingLeft: 0 }}>Task</th>
                <th scope="col" style={headStyle}>This week</th>
                <th scope="col" style={headStyle}>Logged in all</th>
                <th scope="col" style={headStyle}>Estimate</th>
                <th scope="col" style={headStyle}>Used</th>
              </tr>
            </thead>
            <tbody>
              {sheet.tasks.map((t) => {
                const pct = t.estimate ? Math.round((t.logged / t.estimate) * 100) : null;
                return (
                  <tr key={t.id}>
                    <td style={{ ...cellStyle, textAlign: 'left', paddingLeft: 0, maxWidth: 320, overflow: 'hidden', textOverflow: 'ellipsis' }}>
                      <button type="button" onClick={() => open(t.id)} style={{ border: 'none', background: 'none', padding: 0, cursor: 'pointer', font: 'inherit', color: 'var(--text-primary)', textAlign: 'left' }}>
                        <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)', marginRight: 8 }}>{t.key}</span>{t.title}
                      </button>
                    </td>
                    <td style={cellStyle}>{fmtMinutes(t.week)}</td>
                    <td style={cellStyle}>{fmtMinutes(t.logged)}</td>
                    <td style={{ ...cellStyle, color: t.estimate ? 'var(--text-primary)' : 'var(--text-tertiary)' }}>{t.estimate ? fmtMinutes(t.estimate) : '–'}</td>
                    <td style={{ ...cellStyle, color: pct === null ? 'var(--text-tertiary)' : pct > 100 ? 'var(--text-danger)' : 'var(--text-secondary)' }} title={pct !== null && pct > 100 ? 'Over the estimate by ' + fmtMinutes(t.logged - t.estimate) : undefined}>{pct === null ? '–' : pct + '%'}</td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      ) : <p style={{ margin: 0, padding: '20px 0', textAlign: 'center', font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' }}>No tasks have time this week.</p>}
    </Card>
  );

  return (
    <>
      {controls}
      <div style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
        {grid}
        {estimates}
      </div>
      {sheet.truncated ? <div style={{ marginTop: 16 }}><Note>This workspace has more tasks than one timesheet reads, so some time may be missing. Filter by board for exact numbers.</Note></div> : null}
      <p style={{ margin: '16px 0 0', font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>Each entry counts on the day it was logged. Mark entries billable in a task’s Time section. Private boards you aren’t on are never counted.</p>
    </>
  );
}
