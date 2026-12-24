/*
 * Home's cards about your own work, below At a glance and Your tasks:
 *
 *   - My week ahead: your open tasks due each of the next 7 days, with what's overdue in front.
 *   - Waiting on me: other people's tasks blocked by yours, and tasks you asked for (created) that
 *     wait in a review list for your sign-off.
 *   - Done lately: what you finished in the last 7 days, against your usual week.
 *   - My track record: your own band and on-time rate (the Team page's rules, src/shared/team.ts).
 *     Only you see it here.
 *   - My time this week: what you logged by day and by board, and logged time against estimates.
 *   - My boards: the boards you're on, with their health and your share of the work.
 *   - Following: the latest changes by others on tasks you follow but don't have.
 *
 * Everything but the track record comes from the tasks in the app (open work and the last 60 days),
 * worked out once per data change. The controller's `myKey` changes with the data, so the cards skip
 * redraws on UI-only changes.
 */
import { memo, useState } from 'react';
import { useQuery } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { DS } from '@/ds';
import { BANDS, PERIODS, bandReason } from '@/shared/team';
import { HEALTH, TaskListDialog, healthOf } from './HomeExtras';
import { Update, myNotifications, openNotification } from '../inbox/InboxPage';
import { BAND_LOOK, card, fmtMin, h2, meta } from '../team/teamStyle';
import { isSubtask, parentLabel } from '../subtasks';

const DAY = 86400e3;
const REVIEW_RE = /review|verif|approv|\bqa\b|testing/i;
const pair = { display: 'grid', gap: 16, gridTemplateColumns: 'repeat(auto-fit, minmax(min(100%, 440px), 1fr))', marginBottom: 16 };
const startOf = (iso) => new Date(iso + 'T00:00:00').getTime();
const ellipsis = { whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis', maxWidth: '100%' };
const rowBox = { position: 'relative', flex: '0 0 auto', display: 'flex', alignItems: 'center', gap: 12, minHeight: 52, boxSizing: 'border-box', padding: '8px 12px', borderRadius: 'var(--radius-xl)', background: 'var(--tk-row)' };
const scroller = { flex: '1 1 auto', display: 'flex', flexDirection: 'column', gap: 8, maxHeight: 330, overflowY: 'auto', margin: '0 -8px', padding: '0 8px' };

/** Everything the cards show, once per data change. */
function mine(app) {
  const S = app.S, T = app.T, me = S.session.userId, today = S.demoDate;
  const key = app.state.rev + '|' + me + '|' + S.currentWorkspaceId + '|' + today + '|' + (S.prefs.lastHomeAt || 0);
  if (app._mine && app._mine.key === key) return app._mine;
  const boards = T.visibleBoards(S, me).filter((b) => !b.archived);
  const boardIds = new Set(boards.map((b) => b.id));
  const all = Object.values(S.tasks).filter((t) => !t.archived && boardIds.has(t.boardId));
  const byBoard = new Map();
  for (const t of all) (byBoard.get(t.boardId) || byBoard.set(t.boardId, []).get(t.boardId)).push(t);
  const isMine = (t) => (t.assigneeIds || []).includes(me);
  const my = all.filter(isMine);
  const open = my.filter((t) => !t.done);

  // The next 7 days, from today.
  const week = Array.from({ length: 7 }, (_, i) => {
    const iso = T.addDays(today, i);
    const d = new Date(iso + 'T12:00:00');
    return { iso, dow: T.DOW[d.getDay()], day: d.getDate(), weekend: d.getDay() === 0 || d.getDay() === 6, tasks: open.filter((t) => t.dueDate === iso) };
  });
  const overdue = open.filter((t) => t.dueDate && t.dueDate < today).sort((a, b) => a.dueDate.localeCompare(b.dueDate));

  // Others' work held up by mine, and work I asked for that waits for sign-off.
  const openIds = new Set(open.map((t) => t.id));
  const holding = new Map();
  for (const t of all) {
    if (t.done || isMine(t)) continue;
    for (const id of t.blockedBy || []) if (openIds.has(id)) (holding.get(id) || holding.set(id, []).get(id)).push(t);
  }
  const blocking = [...holding].map(([id, waiting]) => ({ t: S.tasks[id], waiting })).sort((a, b) => b.waiting.length - a.waiting.length);
  const review = all
    .filter((t) => !t.done && t.createdBy === me && !isMine(t) && S.lists[t.listId] && REVIEW_RE.test(S.lists[t.listId].name))
    .sort((a, b) => (a.updatedAt || 0) - (b.updatedAt || 0));

  // Finished: this week (the last 7 days) and the 7 weeks before it.
  const todayEnd = startOf(today) + DAY;
  const weeks = Array.from({ length: 8 }, (_, i) => ({ from: todayEnd - (8 - i) * 7 * DAY, to: todayEnd - (7 - i) * 7 * DAY, n: 0 }));
  const doneWeek = [];
  for (const t of my) {
    if (!t.done || !t.completedAt) continue;
    const w = weeks.find((x) => t.completedAt >= x.from && t.completedAt < x.to);
    if (w) w.n++;
    if (t.completedAt >= weeks[7].from) doneWeek.push(t);
  }
  doneWeek.sort((a, b) => b.completedAt - a.completedAt);
  const before = weeks.slice(0, 7).map((w) => w.n).sort((a, b) => a - b);
  const usual = before[3];

  // Time logged this week (from Monday), by day and by board; logged against estimate on what I finished in 30 days.
  const dow = new Date(today + 'T12:00:00').getDay();
  const monday = T.addDays(today, -((dow + 6) % 7));
  const days = Array.from({ length: 7 }, (_, i) => ({ iso: T.addDays(monday, i), min: 0 }));
  const perBoard = new Map();
  let est = 0, logged = 0, estN = 0;
  const since30 = todayEnd - 30 * DAY;
  for (const t of all) {
    const logs = (t.timeLogs || []).filter((l) => l.userId === me);
    for (const l of logs) {
      const d = days.find((x) => l.at >= startOf(x.iso) && l.at < startOf(x.iso) + DAY);
      if (!d) continue;
      d.min += l.minutes;
      perBoard.set(t.boardId, (perBoard.get(t.boardId) || 0) + l.minutes);
    }
    if (isMine(t) && t.done && (t.completedAt || 0) >= since30 && t.estimate > 0) {
      const m = logs.reduce((n, l) => n + l.minutes, 0);
      if (m > 0) { est += t.estimate; logged += m; estN++; }
    }
  }
  const time = { days, total: days.reduce((n, d) => n + d.min, 0), boards: [...perBoard].map(([id, min]) => ({ b: S.boards[id], min })).filter((x) => x.b).sort((a, b) => b.min - a.min), est, logged, estN };

  // Boards I'm on: a member, or with work of mine open there.
  const myBoards = boards
    .filter((b) => (b.memberIds || []).includes(me) || open.some((t) => t.boardId === b.id))
    .map((b) => {
      const list = byBoard.get(b.id) || [];
      const h = healthOf(T, today, b, list);
      const mineOpen = list.filter((t) => !t.done && isMine(t));
      return { ...h, mineOpen, mineOverdue: mineOpen.filter((t) => t.dueDate && t.dueDate < today).length };
    })
    .sort((a, b) => HEALTH[a.status].rank - HEALTH[b.status].rank || b.mineOpen.length - a.mineOpen.length);

  // Others' changes on tasks I follow but don't have, in the last 14 days.
  const since14 = todayEnd - 14 * DAY;
  const follow = [];
  for (const t of all) {
    if (isMine(t) || !(t.followers || []).includes(me)) continue;
    for (const a of t.activity || []) if (a.userId !== me && a.at >= since14) follow.push({ id: a.id, focus: 'a-' + a.id, who: a.userId, text: a.text, at: a.at, t });
    for (const c of t.comments || []) if (c.authorId !== me && c.createdAt >= since14) follow.push({ id: c.id, focus: 'c-' + c.id, who: c.authorId, text: 'commented on', at: c.createdAt, t });
  }
  follow.sort((a, b) => b.at - a.at);

  app._mine = { key, week, overdue, weekMax: Math.max(1, ...week.map((d) => d.tasks.length)), blocking, review, weeks, doneWeek, usual, time, myBoards, follow: follow.slice(0, 40) };
  return app._mine;
}

/** A card's head. `wide`: its control (a segmented switch) gets its own full-width row. */
function Head({ title, note, info, wide, children }) {
  return (
    <div style={{ display: 'flex', alignItems: 'flex-start', gap: 12, flexWrap: 'wrap', marginBottom: 16 }}>
      <div style={{ flex: '1 1 200px', minWidth: 0 }}>
        <h2 style={{ ...h2, display: 'flex', alignItems: 'center', gap: 8 }}>{title}{info ? <DS.InfoTip content={info} /> : null}</h2>
        {note ? <p style={{ ...meta, margin: '4px 0 0' }}>{note}</p> : null}
      </div>
      {wide ? <div style={{ flex: '1 1 100%' }}>{children}</div> : children ? <div style={{ marginTop: -6 }}>{children}</div> : null}
    </div>
  );
}

/** Nothing to list: a quiet tile and one line, centred in the height the card has. */
function Empty({ icon = 'circle-check', children }) {
  return (
    <div style={{ flex: '1 1 auto', minHeight: 132, display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: 12, padding: '8px', textAlign: 'center' }}>
      <span style={{ width: 40, height: 40, borderRadius: 'var(--radius-3xl)', display: 'grid', placeItems: 'center', background: 'var(--surface-muted)' }}><DS.Icon name={icon} size={18} color="var(--text-tertiary)" /></span>
      <p style={{ margin: 0, maxWidth: 280, font: 'var(--type-body-sm)', color: 'var(--text-tertiary)', textWrap: 'balance' }}>{children}</p>
    </div>
  );
}

function TaskRow({ app, t, detail, tone, right }) {
  return (
    <div data-ctx={'task:' + t.id} className="tk-row" style={rowBox}>
      <button type="button" className="tk-row-main" onClick={() => app.openTask(t)} style={{ flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 3, border: 'none', background: 'none', padding: 0, textAlign: 'left', cursor: 'pointer', color: 'var(--text-primary)' }}>
        <span style={{ font: 'var(--weight-medium) var(--text-sm)/1.3 var(--font-core)', ...ellipsis }}>{t.title}</span>
        <span style={{ font: 'var(--type-meta)', color: tone || 'var(--text-tertiary)', ...ellipsis }}>{[parentLabel(app.S, t), detail].filter(Boolean).join(' · ')}</span>
      </button>
      {right}
    </div>
  );
}

const plural = (n, one, many) => n + ' ' + (n === 1 ? one : many);

/* ───────── My week ahead ───────── */

function WeekAhead({ app, d }) {
  const [open, setOpen] = useState(null);
  const T = app.T;
  return (
    <section style={{ ...card, display: 'flex', flexDirection: 'column' }}>
      <Head title="My week ahead" note="Next 7 days">
        {d.overdue.length ? <DS.Button size="sm" variant="subtle" flush="end" iconLeft="triangle-alert" onClick={() => setOpen({ title: 'Your overdue tasks', tasks: d.overdue })} style={{ color: 'var(--text-danger)' }}>{d.overdue.length} overdue</DS.Button> : null}
      </Head>
      <div role="list" style={{ display: 'grid', gridTemplateColumns: 'repeat(7, minmax(0, 1fr))', gap: 8, alignItems: 'end', flex: '1 1 auto', minHeight: 180 }}>
        {d.week.map((x, i) => (
          <button key={x.iso} type="button" role="listitem" disabled={!x.tasks.length}
            onClick={() => setOpen({ title: 'Due ' + (i === 0 ? 'today' : i === 1 ? 'tomorrow' : x.dow + ' ' + T.fmtShort(x.iso)), tasks: x.tasks })}
            aria-label={(i === 0 ? 'Today' : x.dow + ' ' + T.fmtShort(x.iso)) + ': ' + x.tasks.length + ' due'}
            className={x.tasks.length ? 'tkhb' : undefined}
            style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'flex-end', gap: 6, height: '100%', padding: '8px 0', border: 'none', borderRadius: 'var(--radius-xl)', background: 'none', cursor: x.tasks.length ? 'pointer' : 'default', color: 'var(--text-primary)' }}>
            {/* The count rides on top of the bar; the tallest bar uses the height the card has. */}
            <span style={{ flex: '1 1 auto', minHeight: 0, width: '100%', display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'flex-end', gap: 6 }}>
              <span style={{ font: 'var(--type-label-sm)', fontVariantNumeric: 'tabular-nums' }}>{x.tasks.length || ''}</span>
              <span className="tk-bar" style={{ width: '70%', maxWidth: 40, height: x.tasks.length ? `max(6px, ${(x.tasks.length / d.weekMax) * 86}%)` : 2, borderRadius: x.tasks.length ? 4 : 1, background: !x.tasks.length ? 'var(--border-default)' : i === 0 ? 'var(--text-primary)' : x.weekend ? 'var(--sage-300)' : 'var(--data-2)' }} />
            </span>
            <span style={{ font: 'var(--type-meta)', color: i === 0 ? 'var(--text-primary)' : 'var(--text-tertiary)' }}>{i === 0 ? 'Today' : x.dow}</span>
            <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{x.day}</span>
          </button>
        ))}
      </div>
      {open ? <TaskListDialog app={app} title={open.title} tasks={open.tasks} onClose={() => setOpen(null)} /> : null}
    </section>
  );
}

/* ───────── Waiting on me ───────── */

function WaitingOnMe({ app, d }) {
  const [tab, setTab] = useState(d.blocking.length || !d.review.length ? 'blocking' : 'review');
  const S = app.S, T = app.T;
  const names = (ts) => [...new Set(ts.flatMap((t) => t.assigneeIds || []))].map((id) => S.users[id]).filter(Boolean);
  return (
    <section style={{ ...card, display: 'flex', flexDirection: 'column' }}>
      <Head title="Waiting on me" wide info="Work others can’t start until yours is done, and tasks waiting for your sign-off.">
        <DS.SegmentedControl size="sm" fullWidth value={tab} onChange={setTab} options={[{ value: 'blocking', label: 'Holding up', count: d.blocking.length }, { value: 'review', label: 'To sign off', count: d.review.length }]} />
      </Head>
      <div className="tkscroll" data-cut-lines="" style={scroller}>
        {tab === 'blocking' ? d.blocking.map((x) => {
          const people = names(x.waiting);
          return (
            <TaskRow key={x.t.id} app={app} t={x.t}
              detail={'Holding up ' + x.waiting.map((w) => (isSubtask(S, w) ? w.title : w.key || w.title)).join(', ') + (people.length ? ' for ' + people.map((u) => u.name.split(' ')[0]).join(', ') : '')}
              tone={x.t.dueDate && x.t.dueDate < S.demoDate ? 'var(--text-danger)' : undefined}
              right={people.length ? <DS.AvatarGroup members={people.map((u) => ({ id: u.id, name: u.name, src: u.avatar || null, color: u.color }))} size="xs" max={3} /> : null} />
          );
        }) : d.review.map((t) => {
          const people = (t.assigneeIds || []).map((id) => S.users[id]).filter(Boolean);
          return (
            <TaskRow key={t.id} app={app} t={t}
              detail={(S.lists[t.listId] || {}).name + ' · ' + (S.boards[t.boardId] || {}).name + ' · moved ' + T.relTime(t.updatedAt || t.createdAt, app.nowMs())}
              right={people.length ? <DS.AvatarGroup members={people.map((u) => ({ id: u.id, name: u.name, src: u.avatar || null, color: u.color }))} size="xs" max={2} /> : null} />
          );
        })}
        {(tab === 'blocking' ? !d.blocking.length : !d.review.length) ? <Empty>{tab === 'blocking' ? 'None of your tasks is holding anyone up.' : 'Nothing you asked for is waiting in review.'}</Empty> : null}
      </div>
    </section>
  );
}

/* ───────── Done lately ───────── */

function DoneLately({ app, d }) {
  const S = app.S, T = app.T;
  const n = d.doneWeek.length;
  const max = Math.max(1, ...d.weeks.map((w) => w.n));
  const vs = d.usual === undefined ? '' : n > d.usual ? 'above usual (' + d.usual + ')' : n < d.usual ? 'below usual (' + d.usual + ')' : 'about usual';
  return (
    <section style={{ ...card, display: 'flex', flexDirection: 'column' }}>
      <Head title="Done lately" note={'Last 7 days' + (vs ? ' · ' + vs : '')} info="“Usual” is your middle week of the 7 before." />
      <div style={{ display: 'flex', alignItems: 'flex-end', gap: 20, marginBottom: 16 }}>
        <span style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
          <span style={{ font: '300 44px/1 var(--font-core)', letterSpacing: '-.04em', fontVariantNumeric: 'tabular-nums' }}>{n}</span>
          <span style={meta}>{n === 1 ? 'task' : 'tasks'} this week</span>
        </span>
        <span aria-label={'Tasks finished each week, the last 8 weeks: ' + d.weeks.map((w) => w.n).join(', ')} role="img" style={{ flex: 1, display: 'flex', alignItems: 'flex-end', gap: 4, height: 52 }}>
          {d.weeks.map((w, i) => <span key={i} title={w.n + ' done, week of ' + T.fmtShort(T.toISO(new Date(w.from)))} style={{ flex: 1, height: Math.max(3, (w.n / max) * 52), borderRadius: 3, background: i === 7 ? 'var(--text-primary)' : 'var(--data-3)' }} />)}
        </span>
      </div>
      <div className="tkscroll" data-cut-lines="" style={{ ...scroller, maxHeight: 220 }}>
        {d.doneWeek.map((t) => <TaskRow key={t.id} app={app} t={t} detail={(S.boards[t.boardId] || {}).name + ' · done ' + T.relTime(t.completedAt, app.nowMs())} />)}
        {!n ? <Empty icon="clock">Nothing finished in the last 7 days yet.</Empty> : null}
      </div>
    </section>
  );
}

/* ───────── My track record ───────── */

function TrackRecord({ app }) {
  const S = app.S;
  const [days, setDays] = useState(30);
  const [hour] = useState(() => Math.floor(Date.now() / 3600e3) * 3600e3);
  const data = useQuery(api.team.ranking, { wsId: S.currentWorkspaceId, days, now: hour, boardIds: null });
  const r = data && data.records.find((x) => x.userId === S.session.userId);
  const period = (PERIODS.find((p) => p.days === days) || PERIODS[0]).label;
  const stat = (n, label, danger) => (
    <span style={{ display: 'flex', flexDirection: 'column', gap: 3, minWidth: 0 }}>
      <span style={{ font: '300 24px/1 var(--font-core)', letterSpacing: '-.03em', fontVariantNumeric: 'tabular-nums', color: danger && n ? 'var(--text-danger)' : 'var(--text-primary)' }}>{n}</span>
      <span style={meta}>{label}</span>
    </span>
  );
  return (
    <section style={{ ...card, display: 'flex', flexDirection: 'column' }}>
      <Head title="My track record" wide note={'Last ' + period + ' · only you'} info="Your tasks due in this period: how many were finished on time, and what is overdue now.">
        <DS.SegmentedControl size="sm" fullWidth value={String(days)} onChange={(x) => setDays(Number(x))} options={PERIODS.map((p) => ({ value: String(p.days), label: p.label }))} />
      </Head>
      {!r ? <div role="status" style={{ display: 'flex', alignItems: 'center', gap: 8, padding: '20px 0', font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' }}><DS.Spinner size={16} /> Working out your record…</div> : (
        <>
          <div style={{ display: 'flex', alignItems: 'center', gap: 16, padding: '12px 16px', borderRadius: 'var(--radius-2xl)', background: BAND_LOOK[r.band].bg, marginBottom: 16 }}>
            <span style={{ font: '300 44px/1 var(--font-core)', letterSpacing: '-.04em', fontVariantNumeric: 'tabular-nums', color: BAND_LOOK[r.band].ink }}>{r.rate === null ? '—' : Math.round(r.rate * 100) + '%'}</span>
            <span style={{ flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 4 }}>
              <span style={{ font: 'var(--type-label)', color: 'var(--text-primary)' }}>{BANDS[r.band].label}</span>
              <span style={{ ...meta, color: 'var(--text-secondary)' }}>{bandReason(r)} · {BANDS[r.band].rule}</span>
            </span>
          </div>
          <div style={{ display: 'grid', gap: 12, gridTemplateColumns: 'repeat(auto-fit, minmax(64px, 1fr))' }}>
            {stat(r.due, 'due')}
            {stat(r.onTime, 'on time')}
            {stat(r.late, 'finished late', true)}
            {stat(r.overdueNow, 'overdue now', true)}
            {stat(r.done, 'done')}
          </div>
        </>
      )}
    </section>
  );
}

/* ───────── My time this week ───────── */

function MyTime({ app, d }) {
  const T = app.T;
  const tm = d.time;
  const max = Math.max(60, ...tm.days.map((x) => x.min));
  const ratio = tm.est ? tm.logged / tm.est : 0;
  return (
    <section style={{ ...card, display: 'flex', flexDirection: 'column' }}>
      <Head title="My time this week" note={tm.total ? fmtMin(tm.total) + ' since Monday' : 'None since Monday'} />
      <div role="img" aria-label={'Time logged each day this week: ' + tm.days.map((x) => fmtMin(x.min)).join(', ')} style={{ display: 'grid', gridTemplateColumns: 'repeat(7, minmax(0, 1fr))', gap: 8, alignItems: 'end', height: 120, marginBottom: 12 }}>
        {tm.days.map((x) => (
          <span key={x.iso} style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'flex-end', gap: 4, height: '100%' }}>
            <span style={{ font: 'var(--type-meta)', color: x.min ? 'var(--text-secondary)' : 'var(--text-tertiary)', fontVariantNumeric: 'tabular-nums' }}>{x.min ? fmtMin(x.min) : ''}</span>
            <span style={{ width: '70%', maxWidth: 40, height: x.min ? Math.max(6, (x.min / max) * 70) : 2, borderRadius: x.min ? 4 : 1, background: !x.min ? 'var(--border-default)' : x.iso === app.S.demoDate ? 'var(--text-primary)' : 'var(--data-3)' }} />
            <span style={{ font: 'var(--type-meta)', color: x.iso === app.S.demoDate ? 'var(--text-primary)' : 'var(--text-tertiary)' }}>{T.DOW[new Date(x.iso + 'T12:00:00').getDay()]}</span>
          </span>
        ))}
      </div>
      {tm.boards.length ? (
        <div style={{ display: 'flex', flexDirection: 'column', gap: 2, marginBottom: 12 }}>
          {tm.boards.slice(0, 4).map((x) => (
            <button key={x.b.id} type="button" onClick={() => app.go('/b/' + x.b.id)} className="tkhr" style={{ display: 'grid', gridTemplateColumns: '20px minmax(0, 1fr) minmax(0, 1.2fr) 48px', alignItems: 'center', gap: 12, margin: '0 -8px', padding: '6px 8px', border: 'none', borderRadius: 'var(--radius-lg)', background: 'none', cursor: 'pointer', textAlign: 'left', color: 'var(--text-primary)' }}>
              <DS.BoardIcon board={x.b} size="sm" />
              <span style={{ font: 'var(--type-body-sm)', ...ellipsis }}>{x.b.name}</span>
              <span aria-hidden="true" style={{ height: 6, borderRadius: 3, background: 'var(--surface-page)' }}><span style={{ display: 'block', height: '100%', width: (x.min / tm.total) * 100 + '%', borderRadius: 3, background: 'var(--data-3)' }} /></span>
              <span style={{ ...meta, textAlign: 'right', fontVariantNumeric: 'tabular-nums' }}>{fmtMin(x.min)}</span>
            </button>
          ))}
        </div>
      ) : null}
      <p style={{ margin: 'auto 0 0', paddingTop: 12, borderTop: '1px solid var(--border-subtle)', font: 'var(--type-body-sm)', color: 'var(--text-secondary)' }}>
        {tm.estN ? <>On the {plural(tm.estN, 'task', 'tasks')} you finished in 30 days with an estimate, you logged <strong style={{ color: ratio > 1.25 ? 'var(--text-warning)' : 'var(--text-primary)', fontWeight: 500 }}>{fmtMin(tm.logged)}</strong> against <strong style={{ color: 'var(--text-primary)', fontWeight: 500 }}>{fmtMin(tm.est)}</strong> estimated ({Math.round(ratio * 100)}%).</> : 'Estimate a task and log time on it to compare the two here.'}
      </p>
    </section>
  );
}

/* ───────── My boards ───────── */

function MyBoards({ app, d }) {
  return (
    <section style={{ ...card, display: 'flex', flexDirection: 'column' }}>
      <Head title="My boards" />
      <div className="tkscroll" data-cut-lines="" style={scroller}>
        {d.myBoards.map((h) => {
          const look = HEALTH[h.status];
          return (
            <button key={h.b.id} type="button" onClick={() => app.go('/b/' + h.b.id)} className="tkhb" title={h.why.join(' · ')}
              style={{ ...rowBox, border: 'none', cursor: 'pointer', textAlign: 'left', color: 'var(--text-primary)' }}>
              <DS.BoardIcon board={h.b} size="sm" />
              <span style={{ flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 3 }}>
                <span style={{ font: 'var(--weight-medium) var(--text-sm)/1.2 var(--font-core)', ...ellipsis }}>{h.b.name}</span>
                <span style={{ ...meta, color: h.mineOverdue ? 'var(--text-danger)' : 'var(--text-tertiary)', ...ellipsis }}>
                  {h.mineOpen.length ? plural(h.mineOpen.length, 'of yours', 'of yours') + ' open' + (h.mineOverdue ? ', ' + h.mineOverdue + ' overdue' : '') : 'Nothing of yours open'} · {h.open} open in all
                </span>
              </span>
              <span style={{ flex: '0 0 auto', padding: '2px 8px', borderRadius: 'var(--radius-md)', background: look.bg, color: look.ink, font: 'var(--type-label-sm)', whiteSpace: 'nowrap' }}>{look.label}</span>
            </button>
          );
        })}
        {!d.myBoards.length ? <Empty icon="layout-grid">You aren’t on any boards yet.</Empty> : null}
      </div>
    </section>
  );
}

/* ───────── Following ───────── */

function Following({ app, d }) {
  const S = app.S, T = app.T;
  const [n, setN] = useState(12);
  return (
    <section style={{ ...card, display: 'flex', flexDirection: 'column' }}>
      <Head title="Following" note="Last 14 days" info="Tasks you follow but aren’t assigned to." />
      <div className="tkscroll" data-cut-lines="" style={scroller}>
        {d.follow.slice(0, n).map((x) => {
          const who = S.users[x.who];
          return (
            <div key={x.id + x.t.id} data-ctx={'task:' + x.t.id} className="tk-row" style={rowBox}>
              {who ? <DS.Avatar name={who.name} src={who.avatar || null} color={who.color} size="sm" /> : null}
              <button type="button" className="tk-row-main" onClick={() => app.openTask(x.t, x.focus)} style={{ flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 3, border: 'none', background: 'none', padding: 0, textAlign: 'left', cursor: 'pointer', color: 'var(--text-primary)' }}>
                <span style={{ font: 'var(--type-body-sm)', ...ellipsis }}><span style={{ fontWeight: 500 }}>{who ? who.name.split(' ')[0] : 'Someone'}</span> {x.text}</span>
                <span style={{ ...meta, ...ellipsis }}>{x.t.title} · {T.relTime(x.at, app.nowMs())}</span>
              </button>
            </div>
          );
        })}
        {!d.follow.length ? <Empty icon="eye">Nothing new on the tasks you follow.</Empty> : null}
        {d.follow.length > n ? <DS.Button size="sm" variant="subtle" onClick={() => setN((x) => x + 12)} style={{ alignSelf: 'center', margin: '4px 0 8px' }}>Show more</DS.Button> : null}
      </div>
    </section>
  );
}

function MyHomeCards({ v }) {
  const app = v && v.ctrl;
  if (!app) return null;
  const d = mine(app);
  return (
    <div>
      <div style={pair}><WeekAhead app={app} d={d} /><WaitingOnMe app={app} d={d} /></div>
      <div style={pair}><DoneLately app={app} d={d} /><TrackRecord app={app} /></div>
      <div style={pair}><MyTime app={app} d={d} /><MyBoards app={app} d={d} /></div>
      <div style={pair}><Following app={app} d={d} /></div>
    </div>
  );
}

// Redraw only when the data behind the cards changes (see `myKey` in the controller).
export const MyHome = memo(MyHomeCards, (a, b) => !!a.v && !!b.v && a.v.ctrl === b.v.ctrl && a.v.myKey === b.v.myKey);

/* Home's top row, beside At a glance and Your tasks: the latest in the Inbox, one row per task,
   unread first. A row opens the task at that update; the header goes to the Inbox. */
export function HomeInbox({ v }) {
  const app = v && v.ctrl;
  if (!app) return null;
  const S = app.S;
  const map = new Map();
  for (const n of myNotifications(app)) {
    if (n.archived) continue;
    const key = n.taskId || n.id;
    (map.get(key) || map.set(key, { key, t: n.taskId ? S.tasks[n.taskId] : null, items: [] }).get(key)).items.push(n);
  }
  const groups = [...map.values()];
  groups.forEach((g) => { g.items.sort((a, b) => b.at - a.at); g.unread = g.items.some((n) => !n.read); });
  groups.sort((a, b) => (b.unread - a.unread) || b.items[0].at - a.items[0].at);
  const unread = groups.filter((g) => g.unread).length;
  const open = (g) => {
    const n = g.items.find((x) => !x.read) || g.items[0];
    g.items.forEach((x) => { x.read = true; });
    app.touch();
    openNotification(app, n);
  };
  return (
    <div style={{ display: 'flex', flexDirection: 'column', flex: '1.3 1 300px', minWidth: 0, height: 460, overflow: 'hidden', padding: '16px 20px 0', borderRadius: 8, background: 'var(--surface-default)', border: '1px solid var(--border-subtle)' }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 12, minHeight: 30 }}>
        <span style={{ font: 'var(--type-section)', textTransform: 'uppercase', letterSpacing: 'var(--tracking-section)', whiteSpace: 'nowrap' }}>Inbox</span>
        {unread ? <span style={{ minWidth: 20, padding: '1px 6px', borderRadius: 'var(--radius-md)', textAlign: 'center', background: '#A23F28', color: '#FFFFFF', font: 'var(--weight-medium) var(--text-2xs)/18px var(--font-core)' }}>{unread}</span> : null}
        <span style={{ flex: 1 }} />
        <DS.Button variant="subtle" size="sm" flush="end" iconRight="arrow-right" onClick={() => app.go('/inbox')}>Open Inbox</DS.Button>
      </div>
      <div className="tkscroll" data-cut-lines="top" style={{ display: 'flex', flexDirection: 'column', gap: 8, flex: 1, minHeight: 0, overflowY: 'auto', margin: '0 -20px', padding: '0 20px 16px' }}>
        {groups.slice(0, 5).map((g) => (
          <div key={g.key} role="button" tabIndex={0} className="tkhb" onClick={(e) => { if (!e.target.closest('button')) open(g); }} onKeyDown={(e) => { if (e.key === 'Enter') open(g); }}
            style={{ flex: '0 0 auto', display: 'flex', flexDirection: 'column', gap: 8, padding: '12px 12px', borderRadius: 7, background: 'var(--tk-row)', cursor: 'pointer' }}>
            {g.t ? <span style={{ font: (g.unread ? 'var(--weight-semibold, 600)' : 'var(--weight-medium)') + ' var(--text-sm)/1.3 var(--font-core)', color: 'var(--text-primary)', ...ellipsis }}>{g.t.title}</span> : null}
            <Update app={app} n={g.items.find((x) => !x.read) || g.items[0]} t={g.t} compact />
          </div>
        ))}
        {!groups.length ? (
          // Centred in whatever height the card has: a soft success tile, then one line.
          <div style={{ flex: '1 1 auto', minHeight: 180, display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: 12, padding: '24px 8px', textAlign: 'center' }}>
            <span style={{ width: 48, height: 48, borderRadius: '50%', display: 'grid', placeItems: 'center', background: 'var(--surface-success-subtle)' }}>
              <DS.Icon name="circle-check" size={24} color="var(--text-success)" />
            </span>
            <p style={{ margin: 0, font: 'var(--weight-medium) var(--text-sm)/1.3 var(--font-core)', color: 'var(--text-primary)' }}>You’re all caught up</p>
          </div>
        ) : null}
        {groups.length > 5 ? <button className="tk-textlink" type="button" onClick={() => app.go('/inbox')} style={{ alignSelf: 'center', border: 'none', background: 'none', padding: '4px 0', cursor: 'pointer', font: 'var(--type-meta)', color: 'var(--text-secondary)' }}>{groups.length - 5} more in your inbox</button> : null}
      </div>
    </div>
  );
}
