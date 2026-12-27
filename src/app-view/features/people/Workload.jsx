/*
 * Members → Workload: people as rows, weeks as columns. Each cell shows open tasks due that week
 * and their estimated hours; click a cell to see the tasks. Drag a task chip onto another person
 * to reassign it. Totals match each person's open tasks in My tasks.
 */
import { useState } from 'react';
import { DS } from '@/ds';
import { workload } from '@/shared/weekly';
import { setAssignees } from '../ops';

const hours = (m) => (m ? (m >= 60 ? Math.round((m / 60) * 10) / 10 + ' h' : m + ' min') : '');

export function Workload({ v }) {
  const app = v && v.ctrl;
  const [open, setOpen] = useState(null);
  const [over, setOver] = useState(null);
  if (!app) return null;
  const S = app.S;
  const me = S.session.userId;
  const ws = S.workspaces[S.currentWorkspaceId];
  const people = (ws ? ws.memberIds : []).map((id) => S.users[id]).filter((u) => u && !u.deleted);
  const tasks = app.T.visibleTasks(S, me);
  const { weeks, rows } = workload(tasks, people.map((u) => u.id), { today: S.demoDate, weeks: 6 });
  const fmt = (iso) => app.T.fmtShort(iso);
  const heavy = (c) => c.minutes >= 40 * 60 || c.tasks.length >= 12;

  const onDrop = (e, userId) => {
    e.preventDefault();
    setOver(null);
    const raw = e.dataTransfer.getData('text/tk-workload');
    if (!raw) return;
    const { taskId, from } = JSON.parse(raw);
    const t = S.tasks[taskId];
    if (!t || from === userId) return;
    const next = (t.assigneeIds || []).filter((x) => x !== from).concat((t.assigneeIds || []).includes(userId) ? [] : [userId]);
    setAssignees(app, [taskId], next, 'set');
    setOpen(null);
  };

  const Cell = ({ c, label, userId }) => (
    <td style={{ padding: 4, verticalAlign: 'top' }}>
      <button type="button" className={c.tasks.length ? 'tk-tile' : undefined} disabled={!c.tasks.length} onClick={() => setOpen({ userId, label, tasks: c.tasks })} aria-label={c.tasks.length + (c.tasks.length === 1 ? ' task, ' : ' tasks, ') + label}
        style={{ width: '100%', minHeight: 46, display: 'flex', flexDirection: 'column', alignItems: 'flex-start', justifyContent: 'center', gap: 2, padding: '8px 8px', borderRadius: 'var(--radius-md)', border: '1px solid ' + (heavy(c) ? 'var(--border-warning, var(--border-accent))' : 'var(--border-subtle)'), background: c.tasks.length ? (heavy(c) ? 'var(--surface-warning-subtle)' : 'var(--surface-subtle)') : 'transparent', cursor: c.tasks.length ? 'pointer' : 'default', textAlign: 'left' }}>
        {c.tasks.length ? <span style={{ font: 'var(--weight-medium) var(--text-sm)/1 var(--font-core)', color: 'var(--text-primary)' }}>{c.tasks.length}</span> : <span style={{ color: 'var(--text-disabled)', font: 'var(--type-meta)' }}>—</span>}
        {c.minutes ? <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{hours(c.minutes)}</span> : null}
      </button>
    </td>
  );

  return (
    <section aria-label="Workload" style={{ marginTop: 28, padding: '20px 20px', borderRadius: 'var(--radius-3xl)', background: 'var(--surface-default)', border: '1px solid var(--border-subtle)', boxShadow: 'var(--shadow-xs)' }}>
      <h2 style={{ margin: 0, font: 'var(--type-section)', textTransform: 'uppercase', letterSpacing: 'var(--tracking-section)' }}>Workload</h2>
      <p style={{ margin: '8px 0 16px', font: 'var(--type-body-sm)', color: 'var(--text-secondary)' }}>Open tasks by due week, with estimated hours. Open a cell, then drag a task onto someone else to reassign it.</p>
      <div style={{ overflowX: 'auto' }} className="tkscroll">
        <table style={{ width: '100%', minWidth: 760, borderCollapse: 'separate', borderSpacing: 0, font: 'var(--type-body-sm)' }}>
          <thead>
            <tr style={{ textAlign: 'left', font: 'var(--type-label-sm)', color: 'var(--text-tertiary)' }}>
              <th style={{ padding: '4px 8px', width: 180 }}>Person</th>
              <th style={{ padding: 4 }}>Overdue</th>
              {weeks.map((w, i) => <th key={w} style={{ padding: 4 }}>{i === 0 ? 'This week' : 'Wk of ' + fmt(w)}</th>)}
              <th style={{ padding: 4 }}>Later</th>
              <th style={{ padding: 4 }}>No date</th>
              <th style={{ padding: 4 }}>Open</th>
            </tr>
          </thead>
          <tbody>
            {rows.map((r) => {
              const u = S.users[r.userId];
              return (
                <tr key={r.userId} onDragOver={(e) => { if (Array.from(e.dataTransfer.types).includes('text/tk-workload')) { e.preventDefault(); setOver(r.userId); } }} onDragLeave={() => setOver(null)} onDrop={(e) => onDrop(e, r.userId)}
                  style={{ outline: over === r.userId ? '2px dashed var(--border-focus)' : 'none', outlineOffset: -2 }}>
                  <td style={{ padding: '4px 8px' }}>
                    <span style={{ display: 'inline-flex', alignItems: 'center', gap: 8 }}>
                      <DS.Avatar name={u.name} src={u.avatar} color={u.color} size="sm" />
                      <span style={{ font: 'var(--weight-medium) var(--text-sm)/1.3 var(--font-core)' }}>{u.name}{u.id === me ? ' (you)' : ''}</span>
                    </span>
                  </td>
                  <Cell c={r.overdue} label="overdue" userId={r.userId} />
                  {r.weeks.map((c, i) => <Cell key={i} c={c} label={i === 0 ? 'this week' : 'week of ' + fmt(weeks[i])} userId={r.userId} />)}
                  <Cell c={r.later} label="later" userId={r.userId} />
                  <Cell c={r.noDate} label="no due date" userId={r.userId} />
                  <td style={{ padding: '4px 8px', font: 'var(--weight-medium) var(--text-sm)/1 var(--font-core)' }}>{r.open}</td>
                </tr>
              );
            })}
          </tbody>
        </table>
      </div>
      {open ? (
        <div style={{ marginTop: 16, padding: 12, borderRadius: 'var(--radius-lg)', border: '1px solid var(--border-subtle)', background: 'var(--surface-subtle)' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 8 }}>
            <span style={{ flex: 1, font: 'var(--type-label)', color: 'var(--text-secondary)' }}>{S.users[open.userId].name} · {open.label}</span>
            <DS.IconButton icon="x" label="Close" size="sm" variant="subtle" onClick={() => setOpen(null)} />
          </div>
          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
            {open.tasks.map((t) => (
              <span key={t.id} draggable onDragStart={(e) => { e.dataTransfer.setData('text/tk-workload', JSON.stringify({ taskId: t.id, from: open.userId })); e.dataTransfer.effectAllowed = 'move'; }}
                style={{ display: 'inline-flex', alignItems: 'center', gap: 8, padding: '4px 12px', borderRadius: 999, background: 'var(--surface-default)', border: '1px solid var(--border-subtle)', cursor: 'grab', font: 'var(--type-label-sm)' }}>
                <DS.Icon name="grip-vertical" size={12} color="var(--text-tertiary)" />
                <button type="button" onClick={() => app.openTask(t)} style={{ border: 'none', background: 'none', padding: 0, cursor: 'pointer', color: 'var(--text-primary)', font: 'inherit' }}>{t.key} {t.title}</button>
                {t.estimate ? <span style={{ color: 'var(--text-tertiary)' }}>{hours(t.estimate)}</span> : null}
              </span>
            ))}
          </div>
        </div>
      ) : null}
    </section>
  );
}
