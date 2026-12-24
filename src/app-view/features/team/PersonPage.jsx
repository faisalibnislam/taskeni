/*
 * A person's 1:1 page (/team/<userId>), for owners and admins: their track record for the period,
 * their standup, every open task (reassign it, or nudge them), where their work sits by board, and
 * private notes for your 1:1s. Notes are stored per writer (convex/team.ts): no one else, not even
 * the person or another admin, can read yours.
 */
import { useState } from 'react';
import { useMutation, useQuery } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { DS } from '@/ds';
import { BANDS, PERIODS, bandReason } from '@/shared/team';
import { errorText } from '../ui';
import { dueInfo } from '../home/HomeExtras';
import { BandTag, PinButton, card, fmtMin, h2, isManager, meta, useRanking, useWatch } from './TeamPage';
import { standups, teamPeople } from './teamData';

function Stat({ label, value, sub, tone }) {
  return (
    <div style={{ flex: '1 1 140px', minWidth: 0, padding: '16px 16px', borderRadius: 'var(--radius-2xl)', background: 'var(--tk-row)' }}>
      <div style={{ ...meta, marginBottom: 8 }}>{label}</div>
      <div style={{ font: '300 30px/1 var(--font-core)', letterSpacing: '-.04em', color: tone || 'var(--text-primary)', fontVariantNumeric: 'tabular-nums' }}>{value}</div>
      {sub ? <div style={{ ...meta, marginTop: 8 }}>{sub}</div> : null}
    </div>
  );
}

function TaskRow({ app, t, person, people }) {
  const S = app.S;
  const due = dueInfo(app.T, S.demoDate, t);
  const others = people.filter((p) => p.value !== person.id);
  const reassign = (id) => app.setAssignees(t, (t.assigneeIds || []).filter((x) => x !== person.id && x !== id).concat([id]));
  return (
    <div data-ctx={'task:' + t.id} style={{ flex: '0 0 auto', display: 'flex', alignItems: 'center', gap: 8, padding: '8px 8px 8px 12px', borderRadius: 'var(--radius-xl)', background: 'var(--tk-row)' }}>
      <button className="tk-rowlink" type="button" onClick={() => app.openTask(t)} style={{ flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 3, border: 'none', background: 'none', padding: 0, textAlign: 'left', cursor: 'pointer', color: 'var(--text-primary)' }}>
        <span style={{ font: 'var(--weight-medium) var(--text-sm)/1.3 var(--font-core)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis', maxWidth: '100%' }}>{t.title}</span>
        <span style={{ ...meta, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis', maxWidth: '100%' }}>{t.key} · {(S.boards[t.boardId] || {}).name} · {(S.lists[t.listId] || {}).name}</span>
      </button>
      {due ? <DS.DueDateBadge size="sm" status={due.status} date={due.label} /> : <span style={meta}>No date</span>}
      <div style={{ width: 128, flex: '0 0 auto' }}>
        <DS.Select size="sm" searchable searchPlaceholder="Search people" placeholder="Reassign" options={others} value={undefined} onChange={reassign} />
      </div>
      <DS.IconButton icon="bell" label={'Nudge ' + person.name.split(' ')[0] + ' about this'} variant="subtle" size="sm" disabled={person.id === S.session.userId} onClick={() => app.nudge(t)} />
    </div>
  );
}

function Notes({ app, person }) {
  const wsId = app.S.currentWorkspaceId;
  const rows = useQuery(api.team.notes, { wsId, subjectId: person.id });
  const add = useMutation(api.team.addNote);
  const update = useMutation(api.team.updateNote);
  const remove = useMutation(api.team.removeNote);
  const [draft, setDraft] = useState('');
  const [editing, setEditing] = useState(null);
  const [busy, setBusy] = useState(false);
  const run = async (fn, done) => {
    setBusy(true);
    try { await fn(); if (done) done(); }
    catch (err) { app.pushToast({ tone: 'error', title: 'Couldn’t save the note', description: errorText(err) }); }
    finally { setBusy(false); }
  };
  const when = (ms) => new Date(ms).toLocaleDateString(undefined, { weekday: 'short', month: 'short', day: 'numeric', year: 'numeric' });
  return (
    <section style={{ ...card, display: 'flex', flexDirection: 'column' }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 4 }}>
        <DS.Icon name="lock" size={13} color="var(--text-tertiary)" />
        <h2 style={h2}>1:1 notes</h2>
      </div>
      <p style={{ ...meta, margin: '0 0 12px' }}>Only you can read these, not {person.name.split(' ')[0]} or anyone else on the workspace.</p>
      <DS.Textarea value={draft} rows={3} maxLength={5000} placeholder={'Talking points, how ' + person.name.split(' ')[0] + ' is doing, what you agreed…'} onChange={(e) => setDraft(e.target.value)} />
      <div style={{ display: 'flex', justifyContent: 'flex-end', marginTop: 8 }}>
        <DS.Button size="sm" variant="primary" disabled={!draft.trim() || busy} onClick={() => run(() => add({ wsId, subjectId: person.id, body: draft }), () => setDraft(''))}>Add note</DS.Button>
      </div>
      <div className="tkscroll" data-cut-lines="top" style={{ display: 'flex', flexDirection: 'column', gap: 8, marginTop: 12, maxHeight: 460, overflowY: 'auto', margin: '12px -8px 0', padding: '0 8px 4px' }}>
        {rows === undefined ? <DS.Spinner size={16} /> : null}
        {rows && !rows.length ? <p style={{ ...meta, margin: 0 }}>No notes yet.</p> : null}
        {(rows || []).map((n) => (
          <div key={n.id} style={{ flex: '0 0 auto', padding: '12px 12px', borderRadius: 'var(--radius-xl)', background: 'var(--tk-row)' }}>
            <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 4 }}>
              <span style={{ ...meta, flex: 1 }}>{when(n.createdAt)}{n.updatedAt > n.createdAt + 60e3 ? ' · edited' : ''}</span>
              <DS.IconButton icon="pencil" label="Edit this note" variant="subtle" size="sm" onClick={() => setEditing({ id: n.id, body: n.body })} />
              <DS.IconButton icon="trash" label="Delete this note" variant="subtle" size="sm" onClick={() => app.openDialog({
                kind: 'confirm', tone: 'danger', title: 'Delete this note?', description: 'It can’t be brought back.', confirmLabel: 'Delete note',
                onConfirm: () => { app.closeDialog(); run(() => remove({ id: n.id })); },
              })} />
            </div>
            {editing && editing.id === n.id ? (
              <>
                <DS.Textarea value={editing.body} rows={3} maxLength={5000} onChange={(e) => setEditing({ id: n.id, body: e.target.value })} />
                <div style={{ display: 'flex', justifyContent: 'flex-end', gap: 8, marginTop: 8 }}>
                  <DS.Button size="sm" variant="subtle" onClick={() => setEditing(null)}>Cancel</DS.Button>
                  <DS.Button size="sm" variant="primary" disabled={!editing.body.trim() || busy} onClick={() => run(() => update({ id: n.id, body: editing.body }), () => setEditing(null))}>Save</DS.Button>
                </div>
              </>
            ) : <p style={{ margin: 0, font: 'var(--type-body-sm)', color: 'var(--text-primary)', whiteSpace: 'pre-wrap', overflowWrap: 'anywhere' }}>{n.body}</p>}
          </div>
        ))}
      </div>
    </section>
  );
}

export function PersonPage({ v, userId }) {
  const app = v.ctrl;
  const S = app.S;
  const rank = useRanking(app);
  const watch = useWatch(app);
  const [filter, setFilter] = useState('open');
  const person = S.users[userId];
  const wrap = (children) => <div style={{ paddingTop: '92px', paddingLeft: 'var(--pad-page-x)', paddingRight: 'var(--pad-page-x)' }} className="tkpage">{children}</div>;
  const back = <DS.Button size="sm" variant="subtle" iconLeft="arrow-left" onClick={() => app.go('/team')} style={{ marginBottom: 12 }}>Team</DS.Button>;
  if (!isManager(app) || !person || !S.workspaces[S.currentWorkspaceId].memberIds.includes(userId)) {
    return wrap(<>{back}<DS.EmptyState icon="users" title={person ? 'Only owners and admins can open 1:1 pages' : 'This person isn’t on the workspace'} description="Go back to the Team page to see everyone." /></>);
  }
  const r = rank.data && rank.data.records.find((x) => x.userId === userId);
  const st = standups(app).rows.find((x) => x.u.id === userId);
  const today = S.demoDate;
  const open = (st ? st.open : []).slice().sort((a, b) => (a.dueDate || '9999').localeCompare(b.dueDate || '9999'));
  const lists = { open, overdue: open.filter((t) => t.dueDate && t.dueDate < today), blocked: st ? st.blocked : [], nodate: open.filter((t) => !t.dueDate) };
  const shown = lists[filter] || open;
  const people = teamPeople(app).map((u) => ({ value: u.id, label: u.name }));
  const byBoard = Object.entries(open.reduce((m, t) => { m[t.boardId] = (m[t.boardId] || 0) + 1; return m; }, {})).map(([id, n]) => ({ b: S.boards[id], n })).filter((x) => x.b).sort((a, b) => b.n - a.n);
  const maxB = Math.max(1, ...byBoard.map((x) => x.n));
  const role = app.T.roleOf(S, userId);
  const period = (PERIODS.find((p) => p.days === rank.days) || PERIODS[0]).label;
  const ratio = r && r.estimated ? r.logged / r.estimated : null;
  return wrap(
    <>
      {back}
      <div style={{ display: 'flex', alignItems: 'center', gap: 16, flexWrap: 'wrap', marginBottom: 16 }}>
        {/* Your own page: your picture as a rounded square, like the top bar's account button. */}
        <DS.Avatar name={person.name} src={person.avatar || null} color={person.color} size="xl" style={person.id === S.session.userId ? { borderRadius: 'var(--radius-xl)' } : undefined} />
        <div style={{ flex: '1 1 260px', minWidth: 0 }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 8, flexWrap: 'wrap' }}>
            <h1 style={{ font: 'var(--type-title-lg)', letterSpacing: 'var(--tracking-display)', margin: 0 }}>{person.name}</h1>
            {r ? <BandTag band={r.band} /> : null}
            <PinButton on={watch.hasPerson(userId)} name={person.name} onToggle={() => watch.togglePerson(userId)} />
          </div>
          <p style={{ font: 'var(--type-body-sm)', color: 'var(--text-secondary)', margin: '4px 0 0' }}>
            {[person.title, role === 'owner' ? 'Owner' : role === 'admin' ? 'Admin' : role === 'guest' ? 'Guest' : 'Member'].filter(Boolean).join(' · ')}
            {r ? ' · ' + bandReason(r) : ''}
          </p>
        </div>
        <DS.SegmentedControl size="sm" value={String(rank.days)} onChange={(x) => rank.setDays(Number(x))} options={PERIODS.map((p) => ({ value: String(p.days), label: p.label }))} />
      </div>

      <section style={{ ...card, marginBottom: 16 }}>
        <div style={{ display: 'flex', alignItems: 'baseline', gap: 8, marginBottom: 12, flexWrap: 'wrap' }}>
          <h2 style={h2}>Last {period}</h2>
          {r ? <span style={meta}>{BANDS[r.band].label}: {BANDS[r.band].rule.toLowerCase()}</span> : null}
        </div>
        {!r ? <DS.Spinner size={16} /> : (
          <div style={{ display: 'flex', gap: 12, flexWrap: 'wrap' }}>
            <Stat label="On time" value={r.rate === null ? '—' : Math.round(r.rate * 100) + '%'} sub={r.onTime + ' of ' + r.due + ' due'} />
            <Stat label="Finished late" value={r.late} sub="Counts against on time" />
            <Stat label="Overdue now" value={r.overdueNow} sub={r.missed + ' due in this period'} tone={r.overdueNow >= 3 ? 'var(--text-danger)' : undefined} />
            <Stat label="Open" value={r.open} sub={(st ? st.blocked.length : 0) + ' blocked'} />
            <Stat label="Finished" value={r.done} sub={'In the last ' + period} />
            <Stat label="Time vs estimate" value={ratio === null ? '—' : (Math.round(ratio * 10) / 10) + '×'} sub={ratio === null ? 'No estimated tasks with time' : fmtMin(r.logged) + ' of ' + fmtMin(r.estimated)} tone={ratio && ratio > 1.25 ? 'var(--text-warning)' : undefined} />
          </div>
        )}
      </section>

      <div style={{ display: 'grid', gap: 16, gridTemplateColumns: 'repeat(auto-fit, minmax(min(100%, 440px), 1fr))', alignItems: 'start' }}>
        <div style={{ display: 'flex', flexDirection: 'column', gap: 16, minWidth: 0 }}>
          <section style={card}>
            <h2 style={{ ...h2, marginBottom: 12 }}>Standup</h2>
            <div style={{ display: 'grid', gap: 12, gridTemplateColumns: 'repeat(auto-fit, minmax(150px, 1fr))' }}>
              {[[standups(app).sinceLabel, st ? st.done : [], 'Nothing finished'], ['Today', st ? st.dueToday : [], 'Nothing due today'], ['In the way', st ? [...new Set(st.blocked.concat(st.overdue))] : [], 'Nothing']].map(([label, tasks, none]) => (
                <div key={label} style={{ minWidth: 0 }}>
                  <div style={{ ...meta, marginBottom: 8 }}>{label}</div>
                  {tasks.length ? tasks.slice(0, 5).map((t) => (
                    <button className="tk-textlink" key={t.id} type="button" onClick={() => app.openTask(t)} style={{ display: 'block', maxWidth: '100%', border: 'none', background: 'none', padding: '2px 0', textAlign: 'left', cursor: 'pointer', font: 'var(--type-body-sm)', color: 'var(--text-primary)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{t.title}</button>
                  )) : <span style={meta}>{none}</span>}
                  {tasks.length > 5 ? <span style={meta}>+{tasks.length - 5} more</span> : null}
                </div>
              ))}
            </div>
          </section>

          <section style={card}>
            <div style={{ display: 'flex', alignItems: 'center', gap: 12, flexWrap: 'wrap', marginBottom: 12 }}>
              <h2 style={{ ...h2, flex: 1 }}>Open work</h2>
              <DS.SegmentedControl size="sm" value={filter} onChange={setFilter} options={[
                { value: 'open', label: 'All', count: lists.open.length }, { value: 'overdue', label: 'Overdue', count: lists.overdue.length },
                { value: 'blocked', label: 'Blocked', count: lists.blocked.length }, { value: 'nodate', label: 'No date', count: lists.nodate.length },
              ]} />
            </div>
            <div className="tkscroll" data-cut-lines="" style={{ display: 'flex', flexDirection: 'column', gap: 8, maxHeight: 560, overflowY: 'auto', margin: '0 -8px', padding: '0 8px' }}>
              {shown.map((t) => <TaskRow key={t.id} app={app} t={t} person={person} people={people} />)}
              {!shown.length ? <p style={{ ...meta, margin: 0, padding: '12px 0' }}>Nothing here.</p> : null}
            </div>
          </section>

          <section style={card}>
            <h2 style={{ ...h2, marginBottom: 12 }}>By board</h2>
            {byBoard.length ? byBoard.map((x) => (
              <button key={x.b.id} type="button" onClick={() => app.go('/b/' + x.b.id)} className="tkhr"
                style={{ display: 'grid', gridTemplateColumns: '20px minmax(0, 160px) minmax(0, 1fr) 32px', alignItems: 'center', gap: 12, width: '100%', padding: '8px', border: 'none', borderRadius: 'var(--radius-lg)', background: 'none', cursor: 'pointer', textAlign: 'left', color: 'var(--text-primary)' }}>
                <DS.BoardIcon board={x.b} size="xs" />
                <span style={{ font: 'var(--type-body-sm)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{x.b.name}</span>
                <span aria-hidden="true" style={{ height: 8, borderRadius: 4, background: 'var(--surface-page)' }}><span style={{ display: 'block', height: '100%', width: (x.n / maxB) * 100 + '%', borderRadius: 4, background: 'var(--data-2)' }} /></span>
                <span style={{ font: 'var(--type-label-sm)', textAlign: 'right', fontVariantNumeric: 'tabular-nums' }}>{x.n}</span>
              </button>
            )) : <p style={{ ...meta, margin: 0 }}>No open work.</p>}
          </section>
        </div>
        <Notes app={app} person={person} />
      </div>
    </>,
  );
}
