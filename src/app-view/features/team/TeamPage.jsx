/*
 * The Team page (/team), for workspace owners and admins: how each person and board is doing.
 *
 *   - People: everyone in three bands (Needs support, On track, Doing great) from their own track
 *     record over 30 days, 90 days, 6 months or a year, with the rule beside each name. Fewer than
 *     five tasks due in the period: not enough to judge. See src/shared/team.ts.
 *   - Watchlist: people and boards pinned to the top.
 *   - Standup, the next two weeks of deadlines, blocked and in-review work, missing details (fixed
 *     right here), the people × boards grid, every board in one table, and logged time against
 *     estimates.
 *   - Then the team analytics that used to be on Home.
 *   These sit in four tabs (People, Today, Boards, Insights; /team, /team/today …); each tab's count
 *   flags what needs a look there (people needing support, blocked work, boards at risk).
 *   - Keni AI can brief you from these numbers.
 *
 * Each person opens their 1:1 page (/team/<id>, PersonPage). Members who open /team see only their
 * own record. Owners and admins also get alerts and a Monday digest (convex/team.ts).
 */
import { useState } from 'react';
import { useQuery } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { DS } from '@/ds';
import { BANDS, PERIODS, bandReason, byUrgency } from '@/shared/team';
import { errorText, Note } from '../ui';
import { keniRun } from '../assistant/motion';
import { HEALTH, ScopeBar, TaskListDialog } from '../home/HomeExtras';
import { TeamAnalytics } from './TeamAnalytics';
import { PersonPage } from './PersonPage';
import { isSubtask, keyOrParent } from '../subtasks';
import { boardsTable, briefingFacts, deadlines, missingDetails, peopleBoards, standups, stuckWork, teamPeople } from './teamData';

import { BAND_LOOK, card, fmtMin, h2, meta } from './teamStyle';

export { BAND_LOOK, card, fmtMin, h2, meta };
const pair = { display: 'grid', gap: 16, gridTemplateColumns: 'repeat(auto-fit, minmax(min(100%, 440px), 1fr))', marginBottom: 16 };

export const isManager = (app) => { const r = app.T.roleOf(app.S, app.S.session.userId); return r === 'owner' || r === 'admin'; };

/** The page's period (days) and board filter, and the server's track record for them. */
export function useRanking(app) {
  const S = app.S;
  const days = app.state.ui.teamDays || 30;
  // Queries don't read the clock: pass the hour, so the subscription stays put within it.
  const [hour] = useState(() => Math.floor(Date.now() / 3600e3) * 3600e3);
  const scope = (app.state.ui.homeScope || []).filter((id) => S.boards[id]);
  const data = useQuery(api.team.ranking, { wsId: S.currentWorkspaceId, days, now: hour, boardIds: scope.length ? scope : null });
  return { days, data, setDays: (d) => app.setUI({ teamDays: d }) };
}

/** Pinned people and boards (a personal preference). */
export function useWatch(app) {
  const w = app.S.prefs.teamWatch || {};
  const people = w.people || [], boards = w.boards || [];
  const save = (next) => app.setPref('teamWatch', { people, boards, ...next });
  return {
    people, boards,
    hasPerson: (id) => people.includes(id),
    hasBoard: (id) => boards.includes(id),
    togglePerson: (id) => save({ people: people.includes(id) ? people.filter((x) => x !== id) : people.concat([id]) }),
    toggleBoard: (id) => save({ boards: boards.includes(id) ? boards.filter((x) => x !== id) : boards.concat([id]) }),
  };
}

export function PinButton({ on, name, onToggle }) {
  return (
    <DS.IconButton icon="star" label={on ? 'Remove ' + name + ' from your watchlist' : 'Add ' + name + ' to your watchlist'} variant="subtle" size="sm"
      onClick={(e) => { e.stopPropagation(); onToggle(); }}
      style={{ position: 'relative', zIndex: 1, color: on ? 'var(--text-warning)' : 'var(--text-tertiary)', flex: '0 0 auto' }} />
  );
}

export function BandTag({ band }) {
  const l = BAND_LOOK[band];
  return <span style={{ flex: '0 0 auto', padding: '2px 8px', borderRadius: 'var(--radius-md)', background: l.bg, color: l.ink, font: 'var(--type-label-sm)', whiteSpace: 'nowrap' }}>{BANDS[band].label}</span>;
}

function Empty({ children }) {
  return <p style={{ margin: 0, padding: '16px 0', font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' }}>{children}</p>;
}

/** A card's head. `wide`: its control (a segmented switch) gets its own full-width row. */
function CardHead({ title, note, info, wide, children }) {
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

/* ───────── People ranking ───────── */

function PersonRow({ app, r, watch }) {
  const u = app.S.users[r.userId];
  if (!u) return null;
  const pct = r.rate === null ? '—' : Math.round(r.rate * 100) + '%';
  return (
    // The name is the button and covers the row; the watchlist star sits above it (a button can't hold another).
    <div className="tkhb tk-linkcard" style={{ position: 'relative', flex: '0 0 auto', display: 'flex', alignItems: 'center', gap: 12, padding: '12px 8px 12px 12px', borderRadius: 'var(--radius-2xl)', background: 'var(--tk-row)', cursor: 'pointer' }}>
      <DS.Avatar name={u.name} src={u.avatar || null} color={u.color} size="md" />
      <button type="button" className="tk-linkcard-main" title={'Open ' + u.name + '’s 1:1 page'} onClick={() => app.go('/team/' + u.id)}
        style={{ position: 'static', flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 3, padding: 0, border: 'none', background: 'none', textAlign: 'left', cursor: 'pointer' }}>
        <span style={{ maxWidth: '100%', font: 'var(--weight-medium) var(--text-sm)/1.2 var(--font-core)', color: 'var(--text-primary)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{u.name}</span>
        <span style={{ maxWidth: '100%', ...meta, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{bandReason(r)}</span>
      </button>
      <span style={{ flex: '0 0 auto', display: 'flex', flexDirection: 'column', alignItems: 'flex-end', gap: 2 }}>
        <span style={{ font: '300 22px/1 var(--font-core)', letterSpacing: '-.03em', color: r.overdueNow >= 3 ? 'var(--text-danger)' : 'var(--text-primary)', fontVariantNumeric: 'tabular-nums' }}>{pct}</span>
        <span style={meta}>{r.due ? r.onTime + ' of ' + r.due : 'on time'}</span>
      </span>
      <PinButton on={watch.hasPerson(u.id)} name={u.name} onToggle={() => watch.togglePerson(u.id)} />
    </div>
  );
}

function Ranking({ app, rank, watch }) {
  const [q, setQ] = useState('');
  const [showNew, setShowNew] = useState(false);
  const S = app.S;
  const records = (rank.data && rank.data.records) || [];
  const words = q.trim().toLowerCase().split(/\s+/).filter(Boolean);
  const match = (r) => { const u = S.users[r.userId]; const hay = ((u && u.name) + ' ' + ((u && u.title) || '')).toLowerCase(); return words.every((w) => hay.includes(w)); };
  const shown = records.filter((r) => S.users[r.userId] && match(r)).sort(byUrgency);
  const fresh = shown.filter((r) => r.band === 'new');
  const period = (PERIODS.find((p) => p.days === rank.days) || PERIODS[0]).label;
  const band = (b, wide) => {
    const list = shown.filter((r) => r.band === b);
    return (
      <div style={{ display: 'flex', flexDirection: 'column', minWidth: 0 }}>
        <div style={{ display: 'flex', alignItems: 'baseline', gap: 8, marginBottom: 4 }}>
          <span style={{ width: 8, height: 8, borderRadius: 2, background: BAND_LOOK[b].bar, alignSelf: 'center' }} />
          <span style={{ font: 'var(--type-label)', color: 'var(--text-primary)' }}>{BANDS[b].label}</span>
          <span style={meta}>{list.length}</span>
        </div>
        <p style={{ ...meta, margin: '0 0 12px' }}>{BANDS[b].rule}</p>
        <div className="tkscroll" data-cut-lines="" style={wide
          ? { display: 'grid', gap: 8, gridTemplateColumns: 'repeat(auto-fill, minmax(min(100%, 280px), 1fr))', alignContent: 'start', maxHeight: 300, overflowY: 'auto', margin: '0 -8px', padding: '0 8px' }
          : { display: 'flex', flexDirection: 'column', gap: 8, maxHeight: 452, overflowY: 'auto', margin: '0 -8px', padding: '0 8px' }}>
          {list.map((r) => <PersonRow key={r.userId} app={app} r={r} watch={watch} />)}
          {!list.length ? <Empty>{words.length ? 'No one here matches.' : b === 'support' ? 'No one needs support right now.' : 'No one here.'}</Empty> : null}
        </div>
      </div>
    );
  };
  return (
    <section style={{ ...card, marginBottom: 16 }}>
      <CardHead title="People" note={'Tasks due in the last ' + period} info="Each person’s own tasks: how many were finished on time, and what is overdue now. Tasks with no due date don’t count.">
        {records.length > 8 ? <div style={{ width: 240, maxWidth: '100%' }}><DS.SearchField value={q} placeholder={'Search ' + records.length + ' people'} onChange={(e) => setQ(e.target.value)} onClear={() => setQ('')} style={{ maxWidth: 'none' }} /></div> : null}
      </CardHead>
      {rank.data === undefined ? (
        <div role="status" style={{ display: 'flex', alignItems: 'center', gap: 8, padding: '20px 0', font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' }}><DS.Spinner size={16} /> Working out everyone’s track record…</div>
      ) : (
        <>
          {/* Doing great across the full width first, then On track beside Needs support. */}
          <div style={{ display: 'flex', flexDirection: 'column', gap: 20 }}>
            {band('great', true)}
            <div style={{ display: 'grid', gap: 16, gridTemplateColumns: 'repeat(auto-fit, minmax(min(100%, 300px), 1fr))' }}>
              {band('track')}
              {band('support')}
            </div>
          </div>
          {fresh.length ? (
            <div style={{ marginTop: 16, paddingTop: 12, borderTop: '1px solid var(--border-subtle)' }}>
              <button type="button" onClick={() => setShowNew((x) => !x)} aria-expanded={showNew} className="tkhr"
                style={{ display: 'flex', alignItems: 'center', gap: 12, width: '100%', padding: '8px 4px', border: 'none', borderRadius: 'var(--radius-lg)', background: 'none', cursor: 'pointer', textAlign: 'left' }}>
                <DS.Icon name={showNew ? 'chevron-up' : 'chevron-down'} size={14} color="var(--text-tertiary)" />
                <span style={{ font: 'var(--type-label)', color: 'var(--text-primary)' }}>{BANDS.new.label}</span>
                <span style={meta}>{fresh.length} · {BANDS.new.rule.toLowerCase()}</span>
                <span style={{ flex: 1 }} />
                <DS.AvatarGroup members={fresh.map((r) => S.users[r.userId]).filter(Boolean).map((u) => ({ id: u.id, name: u.name, src: u.avatar || null, color: u.color }))} size="sm" max={6} />
              </button>
              {showNew ? (
                <div style={{ display: 'grid', gap: 8, gridTemplateColumns: 'repeat(auto-fill, minmax(min(100%, 280px), 1fr))', marginTop: 8 }}>
                  {fresh.map((r) => <PersonRow key={r.userId} app={app} r={r} watch={watch} />)}
                </div>
              ) : null}
            </div>
          ) : null}
          {rank.data && rank.data.truncated ? <div style={{ marginTop: 12 }}><Note>This workspace has more tasks than one read covers, so the oldest may be missing. Pick fewer boards or a shorter period for exact numbers.</Note></div> : null}
        </>
      )}
    </section>
  );
}

/* ───────── Watchlist ───────── */

function Watchlist({ app, rank, watch }) {
  const S = app.S;
  if (!watch.people.length && !watch.boards.length) return null;
  const rec = new Map(((rank.data && rank.data.records) || []).map((r) => [r.userId, r]));
  const health = new Map(boardsTable(app).map((h) => [h.b.id, h]));
  const chip = { position: 'relative', display: 'flex', alignItems: 'center', gap: 12, minWidth: 0, padding: '12px 8px 12px 12px', borderRadius: 'var(--radius-2xl)', background: 'var(--tk-row)', cursor: 'pointer', border: 'none', textAlign: 'left', color: 'var(--text-primary)' };
  return (
    <section style={{ ...card, marginBottom: 16 }}>
      <CardHead title="Watchlist" note="Only you see this." />
      <div style={{ display: 'grid', gap: 8, gridTemplateColumns: 'repeat(auto-fill, minmax(min(100%, 260px), 1fr))' }}>
        {watch.people.map((id) => S.users[id]).filter(Boolean).map((u) => {
          const r = rec.get(u.id);
          return (
            <div key={u.id} style={chip} className="tkhb tk-linkcard">
              <DS.Avatar name={u.name} src={u.avatar || null} color={u.color} size="sm" />
              <button type="button" className="tk-linkcard-main" onClick={() => app.go('/team/' + u.id)}
                style={{ position: 'static', flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 3, padding: 0, border: 'none', background: 'none', textAlign: 'left', cursor: 'pointer', color: 'inherit' }}>
                <span style={{ maxWidth: '100%', font: 'var(--weight-medium) var(--text-sm)/1.2 var(--font-core)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{u.name}</span>
                <span style={{ maxWidth: '100%', ...meta, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{r ? bandReason(r) : 'Loading…'}</span>
              </button>
              {r ? <BandTag band={r.band} /> : null}
              <PinButton on name={u.name} onToggle={() => watch.togglePerson(u.id)} />
            </div>
          );
        })}
        {watch.boards.map((id) => S.boards[id]).filter(Boolean).map((b) => {
          const h = health.get(b.id);
          const look = h ? HEALTH[h.status] : null;
          return (
            <div key={b.id} style={chip} className="tkhb tk-linkcard">
              <DS.BoardIcon board={b} size="sm" />
              <button type="button" className="tk-linkcard-main" onClick={() => app.go('/b/' + b.id)}
                style={{ position: 'static', flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 3, padding: 0, border: 'none', background: 'none', textAlign: 'left', cursor: 'pointer', color: 'inherit' }}>
                <span style={{ maxWidth: '100%', font: 'var(--weight-medium) var(--text-sm)/1.2 var(--font-core)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{b.name}</span>
                <span style={{ maxWidth: '100%', ...meta, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{h ? h.why.join(' · ') : 'Not in the current board filter'}</span>
              </button>
              {look ? <span style={{ flex: '0 0 auto', padding: '2px 8px', borderRadius: 'var(--radius-md)', background: look.bg, color: look.ink, font: 'var(--type-label-sm)' }}>{look.label}</span> : null}
              <PinButton on name={b.name} onToggle={() => watch.toggleBoard(b.id)} />
            </div>
          );
        })}
      </div>
    </section>
  );
}

/* ───────── Keni AI briefing ───────── */

function useBriefing(app, rank) {
  const S = app.S;
  const [hour] = useState(() => Math.floor(Date.now() / 3600e3) * 3600e3);
  const ai = useQuery(api.ai.status, { wsId: S.currentWorkspaceId, now: hour });
  const [busy, setBusy] = useState(false);
  const [res, setRes] = useState(null);
  const on = !!(ai && ai.configured && ai.enabled);
  const run = async () => {
    const records = (rank.data && rank.data.records) || [];
    if (!records.length) return;
    setBusy(true);
    try {
      const ids = records.map((r) => r.userId).concat(app.homeIdx().boards.map((b) => b.id));
      setRes(await keniRun(() => app.props.api.convex.action(api.ai.teamBriefing, { wsId: S.currentWorkspaceId, facts: briefingFacts(app, records), ids })));
    } catch (err) { app.pushToast({ tone: 'error', title: 'Couldn’t write the briefing', description: errorText(err) }); }
    finally { setBusy(false); }
  };
  return { on, busy, res, run, clear: () => setRes(null) };
}

function Briefing({ app, br }) {
  const S = app.S;
  if (!br.res) return null;
  const ref = (id) => {
    if (S.users[id]) return <button className="tk-textlink" key={id} type="button" onClick={() => app.go('/team/' + id)} style={linkBtn}>{S.users[id].name.split(' ')[0]}</button>;
    if (S.boards[id]) return <button className="tk-textlink" key={id} type="button" onClick={() => app.go('/b/' + id)} style={linkBtn}>{S.boards[id].name}</button>;
    return null;
  };
  return (
    <section aria-live="polite" style={{ ...card, marginBottom: 16, background: 'var(--tk-hero)', borderColor: 'var(--tk-hero)' }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 8 }}>
        <DS.Icon name="keni-ai" size={15} />
        <h2 style={{ ...h2, flex: 1 }}>Keni’s briefing</h2>
        <DS.IconButton icon="x" label="Close the briefing" variant="subtle" size="sm" onClick={br.clear} />
      </div>
      {br.res.points.length ? (
        <ul style={{ margin: 0, paddingLeft: 20, display: 'flex', flexDirection: 'column', gap: 8, font: 'var(--type-body-sm)' }}>
          {br.res.points.map((p, i) => <li key={i}>{p.text} {p.refs.slice(0, 5).map(ref)}</li>)}
        </ul>
      ) : <p style={{ margin: 0, font: 'var(--type-body-sm)' }}>Nothing stands out right now.</p>}
      <p style={{ ...meta, margin: '12px 0 0', color: 'var(--text-secondary)' }}>Written by Keni AI from the numbers on this page. Check before acting on it.</p>
    </section>
  );
}
const linkBtn = { border: 'none', background: 'none', padding: 0, margin: '0 8px 0 0', color: 'var(--text-secondary)', textDecoration: 'underline', textUnderlineOffset: 3, cursor: 'pointer', font: 'var(--type-meta)' };

/* ───────── Standup ───────── */

function TaskChips({ app, tasks, tone, empty }) {
  if (!tasks.length) return <span style={{ ...meta }}>{empty}</span>;
  return (
    <span style={{ display: 'flex', flexDirection: 'column', margin: '-2px 0', minWidth: 0 }}>
      {tasks.slice(0, 2).map((t) => (
        <button className="tk-textlink" key={t.id} type="button" data-ctx={'task:' + t.id} onClick={() => app.openTask(t)} title={t.title}
          style={{ minHeight: 24, border: 'none', background: 'none', padding: 0, textAlign: 'left', cursor: 'pointer', font: 'var(--type-body-sm)', color: tone || 'var(--text-primary)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis', maxWidth: '100%' }}>{t.title}</button>
      ))}
      {tasks.length > 2 ? <span style={meta}>+{tasks.length - 2} more</span> : null}
    </span>
  );
}

function Standup({ app }) {
  const [q, setQ] = useState('');
  const [all, setAll] = useState(false);
  const { rows, sinceLabel } = standups(app);
  const words = q.trim().toLowerCase().split(/\s+/).filter(Boolean);
  const busy = (r) => r.done.length || r.dueToday.length || r.overdue.length || r.blocked.length;
  const list = rows.filter((r) => (all || words.length || busy(r)) && words.every((w) => (r.u.name + ' ' + (r.u.title || '')).toLowerCase().includes(w)))
    .sort((a, b) => b.blocked.length - a.blocked.length || b.overdue.length - a.overdue.length || a.u.name.localeCompare(b.u.name));
  const col = { flex: '1 1 0', minWidth: 0 };
  return (
    <section style={{ ...card, display: 'flex', flexDirection: 'column' }}>
      <CardHead title="Standup" info={sinceLabel + ' done, due today, and what’s in the way, for each person.'}>
        <DS.Button size="sm" variant="subtle" flush="end" onClick={() => setAll((x) => !x)}>{all ? 'Only people with news' : 'Everyone'}</DS.Button>
      </CardHead>
      <DS.SearchField value={q} placeholder={'Search ' + rows.length + ' people'} onChange={(e) => setQ(e.target.value)} onClear={() => setQ('')} style={{ maxWidth: 'none', marginBottom: 12 }} />
      <div style={{ display: 'flex', gap: 12, padding: '0 12px 8px 48px', ...meta }}>
        <span style={col}>{sinceLabel}</span><span style={col}>Today</span><span style={col}>In the way</span>
      </div>
      <div className="tkscroll" data-cut-lines="" style={{ display: 'flex', flexDirection: 'column', gap: 8, maxHeight: 420, overflowY: 'auto', margin: '0 -8px', padding: '0 8px' }}>
        {list.map((r) => (
          <div key={r.u.id} style={{ flex: '0 0 auto', display: 'flex', alignItems: 'flex-start', gap: 12, padding: '12px', borderRadius: 'var(--radius-xl)', background: 'var(--tk-row)' }}>
            <button className="tk-textlink" type="button" onClick={() => app.go('/team/' + r.u.id)} title={r.u.name} style={{ border: 'none', background: 'none', padding: 0, cursor: 'pointer', borderRadius: '50%' }}>
              <DS.Avatar name={r.u.name} src={r.u.avatar || null} color={r.u.color} size="sm" />
            </button>
            <span style={col}><TaskChips app={app} tasks={r.done} empty="Nothing finished" /></span>
            <span style={col}><TaskChips app={app} tasks={r.dueToday.concat(r.overdue)} empty="Nothing due" /></span>
            <span style={col}>
              {r.blocked.length || r.overdue.length ? (
                <span style={{ display: 'flex', flexDirection: 'column', gap: 3 }}>
                  {r.blocked.length ? <TaskChips app={app} tasks={r.blocked} tone="var(--text-warning)" empty="" /> : null}
                  {r.overdue.length ? <span style={{ font: 'var(--type-meta)', color: 'var(--text-danger)' }}>{r.overdue.length} overdue</span> : null}
                </span>
              ) : <span style={meta}>Nothing</span>}
            </span>
          </div>
        ))}
        {!list.length ? <Empty>{words.length ? 'No one matches.' : 'Quiet day: nothing finished, due or stuck yet.'}</Empty> : null}
      </div>
    </section>
  );
}

/* ───────── Deadlines, the next two weeks ───────── */

function Deadlines({ app }) {
  const [open, setOpen] = useState(null);
  const { days, overdue, max } = deadlines(app);
  const T = app.T;
  return (
    <section style={{ ...card, display: 'flex', flexDirection: 'column' }}>
      <CardHead title="Deadlines" note="Next 2 weeks">
        {overdue.length ? <DS.Button size="sm" variant="subtle" flush="end" iconLeft="triangle-alert" onClick={() => setOpen({ title: 'Overdue', tasks: overdue })} style={{ color: 'var(--text-danger)' }}>{overdue.length} overdue</DS.Button> : null}
      </CardHead>
      <div role="list" className="tk-days14" style={{ display: 'grid', gridTemplateColumns: 'repeat(14, minmax(0, 1fr))', gap: 4, alignItems: 'end', flex: '1 1 auto', minHeight: 220 }}>
        {days.map((d, i) => (
          <button key={d.iso} type="button" role="listitem" disabled={!d.tasks.length}
            onClick={() => setOpen({ title: 'Due ' + (i === 0 ? 'today' : T.fmtShort(d.iso)), tasks: d.tasks })}
            aria-label={(i === 0 ? 'Today' : d.dow + ' ' + T.fmtShort(d.iso)) + ': ' + d.tasks.length + ' due'}
            className={d.tasks.length ? 'tkhb' : undefined}
            style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'flex-end', gap: 6, height: '100%', padding: '8px 0', border: 'none', borderRadius: 'var(--radius-xl)', background: 'none', cursor: d.tasks.length ? 'pointer' : 'default', color: 'var(--text-primary)' }}>
            <span style={{ flex: '1 1 auto', minHeight: 0, width: '100%', display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'flex-end', gap: 6 }}>
              <span style={{ font: 'var(--type-label-sm)', fontVariantNumeric: 'tabular-nums' }}>{d.tasks.length || ''}</span>
              <span className="tk-bar" style={{ width: '70%', maxWidth: 26, height: d.tasks.length ? `max(6px, ${(d.tasks.length / max) * 90}%)` : 2, borderRadius: d.tasks.length ? 4 : 1, background: !d.tasks.length ? 'var(--border-default)' : i === 0 ? 'var(--text-primary)' : d.weekend ? 'var(--sage-300)' : 'var(--data-2)' }} />
            </span>
            <span style={{ font: 'var(--type-meta)', color: i === 0 ? 'var(--text-primary)' : 'var(--text-tertiary)' }}>{i === 0 ? <><span className="tk-day-long">Today</span><span className="tk-day-short">{d.dow.slice(0, 2)}</span></> : d.dow.slice(0, 2)}</span>
            <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{d.day}</span>
          </button>
        ))}
      </div>
      {open ? <TaskListDialog app={app} title={open.title} tasks={open.tasks} onClose={() => setOpen(null)} /> : null}
    </section>
  );
}

/* ───────── Blocked and in review ───────── */

function StuckRow({ app, t, detail, late }) {
  const S = app.S;
  const people = (t.assigneeIds || []).map((id) => S.users[id]).filter(Boolean);
  const canNudge = people.some((u) => u.id !== S.session.userId);
  return (
    <div data-ctx={'task:' + t.id} className="tk-row" style={{ position: 'relative', flex: '0 0 auto', display: 'flex', alignItems: 'center', gap: 12, padding: '8px 8px 8px 12px', borderRadius: 'var(--radius-xl)', background: 'var(--tk-row)' }}>
      <button type="button" className="tk-row-main" onClick={() => app.openTask(t)} style={{ flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 3, border: 'none', background: 'none', padding: 0, textAlign: 'left', cursor: 'pointer', color: 'var(--text-primary)' }}>
        <span style={{ font: 'var(--weight-medium) var(--text-sm)/1.3 var(--font-core)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis', maxWidth: '100%' }}>{t.title}</span>
        <span style={{ font: 'var(--type-meta)', color: late ? 'var(--text-danger)' : 'var(--text-tertiary)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis', maxWidth: '100%' }}>{detail}</span>
      </button>
      {people.length ? <DS.AvatarGroup members={people.map((u) => ({ id: u.id, name: u.name, src: u.avatar || null, color: u.color }))} size="xs" max={2} /> : null}
      <DS.IconButton icon="bell" label={'Nudge ' + (people[0] ? people[0].name.split(' ')[0] : 'the assignee')} variant="subtle" size="sm" style={{ position: 'relative', zIndex: 1 }} disabled={!canNudge} onClick={() => app.nudge(t)} />
    </div>
  );
}

function Stuck({ app }) {
  const [tab, setTab] = useState('blocked');
  const { blocked, review } = stuckWork(app);
  const S = app.S, T = app.T;
  const ago = (ms) => T.relTime(ms, app.nowMs());
  return (
    <section style={{ ...card, display: 'flex', flexDirection: 'column' }}>
      <CardHead title="Blocked and in review" wide info="Work waiting on other work or on a sign-off. Nudge notifies the assignee.">
        <DS.SegmentedControl size="sm" fullWidth value={tab} onChange={setTab} options={[{ value: 'blocked', label: 'Blocked', count: blocked.length }, { value: 'review', label: 'In review', count: review.length }]} />
      </CardHead>
      <div className="tkscroll" data-cut-lines="" style={{ display: 'flex', flexDirection: 'column', gap: 8, maxHeight: 420, overflowY: 'auto', margin: '0 -8px', padding: '0 8px' }}>
        {tab === 'blocked'
          ? blocked.map((x) => <StuckRow key={x.t.id} app={app} t={x.t} detail={'Waiting on ' + x.on.map((o) => (isSubtask(app.S, o) ? o.title : o.key || o.title)).join(', ') + ' · ' + (S.boards[x.t.boardId] || {}).name + ' · since ' + ago(x.since)} />)
          : review.map((x) => <StuckRow key={x.t.id} app={app} t={x.t} late={x.days >= 5} detail={(S.lists[x.t.listId] || {}).name + ' for ' + (x.days === 0 ? 'under a day' : x.days === 1 ? '1 day' : x.days + ' days') + ' · ' + (S.boards[x.t.boardId] || {}).name} />)}
        {(tab === 'blocked' ? !blocked.length : !review.length) ? <Empty>{tab === 'blocked' ? 'Nothing is blocked.' : 'Nothing is waiting in a review list.'}</Empty> : null}
      </div>
    </section>
  );
}

/* ───────── Missing details, fixed in place ───────── */

function Missing({ app }) {
  const [tab, setTab] = useState('unassigned');
  const [n, setN] = useState(20);
  const { unassigned, noDue } = missingDetails(app);
  const S = app.S;
  const people = teamPeople(app).map((u) => ({ value: u.id, label: u.name }));
  const list = tab === 'unassigned' ? unassigned : noDue;
  return (
    <section style={{ ...card, display: 'flex', flexDirection: 'column' }}>
      <CardHead title="Missing details" wide note="No owner or no due date">
        <DS.SegmentedControl size="sm" fullWidth value={tab} onChange={(x) => { setTab(x); setN(20); }} options={[{ value: 'unassigned', label: 'No one', count: unassigned.length }, { value: 'nodue', label: 'No date', count: noDue.length }]} />
      </CardHead>
      <div className="tkscroll" data-cut-lines="" style={{ display: 'flex', flexDirection: 'column', gap: 8, maxHeight: 420, overflowY: 'auto', margin: '0 -8px', padding: '0 8px' }}>
        {list.slice(0, n).map((t) => (
          <div key={t.id} data-ctx={'task:' + t.id} style={{ flex: '0 0 auto', display: 'flex', alignItems: 'center', gap: 12, padding: '8px 8px 8px 12px', borderRadius: 'var(--radius-xl)', background: 'var(--tk-row)' }}>
            <button className="tk-rowlink" type="button" onClick={() => app.openTask(t)} style={{ flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 3, border: 'none', background: 'none', padding: 0, textAlign: 'left', cursor: 'pointer', color: 'var(--text-primary)' }}>
              <span style={{ font: 'var(--weight-medium) var(--text-sm)/1.3 var(--font-core)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis', maxWidth: '100%' }}>{t.title}</span>
              <span style={{ ...meta, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis', maxWidth: '100%' }}>{keyOrParent(app.S, t)} · {(S.boards[t.boardId] || {}).name}{t.priority && t.priority !== 'none' ? ' · ' + t.priority + ' priority' : ''}</span>
            </button>
            {tab === 'unassigned' ? (
              <div style={{ width: 170, flex: '0 0 auto' }}>
                <DS.Select size="sm" searchable searchPlaceholder="Search people" placeholder="Assign" options={people} value={undefined} onChange={(id) => app.setAssignees(t, [id])} />
              </div>
            ) : (
              <input type="date" aria-label={'Due date for ' + t.title} onChange={(e) => e.target.value && app.setDue(t, e.target.value)}
                style={{ flex: '0 0 auto', height: 'var(--control-height-sm)', padding: '0 8px', border: '1px solid var(--border-default)', borderRadius: 'var(--radius-md)', background: 'var(--surface-default)', color: 'var(--text-primary)', font: 'var(--type-body-sm)' }} />
            )}
          </div>
        ))}
        {!list.length ? <Empty>{tab === 'unassigned' ? 'Every open task has someone.' : 'Every assigned task has a due date.'}</Empty> : null}
        {list.length > n ? <DS.Button size="sm" variant="subtle" onClick={() => setN((x) => x + 20)} style={{ alignSelf: 'center', margin: '4px 0 8px' }}>Show {Math.min(20, list.length - n)} more of {list.length - n}</DS.Button> : null}
      </div>
    </section>
  );
}

/* ───────── People × boards ───────── */

function Grid({ app }) {
  const [q, setQ] = useState('');
  const [open, setOpen] = useState(null);
  const { boards, rows, max } = peopleBoards(app);
  const words = q.trim().toLowerCase().split(/\s+/).filter(Boolean);
  const list = rows.filter((r) => words.every((w) => r.u.name.toLowerCase().includes(w))).sort((a, b) => b.open - a.open);
  const cellW = 46;
  return (
    <section style={{ ...card, marginBottom: 16 }}>
      <CardHead title="People × boards" note="Open tasks" info="Red corners have overdue work.">
        <div style={{ width: 240, maxWidth: '100%' }}><DS.SearchField value={q} placeholder={'Search ' + rows.length + ' people'} onChange={(e) => setQ(e.target.value)} onClear={() => setQ('')} style={{ maxWidth: 'none' }} /></div>
      </CardHead>
      {!boards.length ? <Empty>No open work on these boards.</Empty> : (
        <div className="tkscroll" data-cut-lines="top" style={{ overflow: 'auto', maxHeight: 520, margin: '0 -20px', padding: '0 20px 12px' }}>
          <table style={{ borderCollapse: 'separate', borderSpacing: 3, font: 'var(--type-body-sm)' }}>
            <thead>
              <tr>
                <th style={{ position: 'sticky', left: 0, top: 0, zIndex: 2, background: 'var(--surface-default)', minWidth: 190 }} />
                {boards.map((b) => (
                  <th key={b.id} scope="col" title={b.name} style={{ position: 'sticky', top: 0, zIndex: 1, background: 'var(--surface-default)', width: cellW, minWidth: cellW, height: 112, verticalAlign: 'bottom', padding: '0 0 8px' }}>
                    <button className="tk-textlink" type="button" onClick={() => app.go('/b/' + b.id)} style={{ writingMode: 'vertical-rl', transform: 'rotate(180deg)', border: 'none', background: 'none', padding: 0, cursor: 'pointer', font: 'var(--type-meta)', color: 'var(--text-secondary)', maxHeight: 104, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{b.name}</button>
                  </th>
                ))}
                <th scope="col" style={{ position: 'sticky', top: 0, zIndex: 1, background: 'var(--surface-default)', verticalAlign: 'bottom', padding: '0 8px 8px', ...meta, fontWeight: 'normal' }}>Open</th>
              </tr>
            </thead>
            <tbody>
              {list.map((r) => (
                <tr key={r.u.id}>
                  <th scope="row" style={{ position: 'sticky', left: 0, zIndex: 1, background: 'var(--surface-default)', textAlign: 'left', fontWeight: 'normal', padding: '0 8px 0 0' }}>
                    <button className="tk-textlink" type="button" onClick={() => app.go('/team/' + r.u.id)} style={{ display: 'flex', alignItems: 'center', gap: 8, border: 'none', background: 'none', padding: 0, cursor: 'pointer', color: 'var(--text-primary)', font: 'var(--type-body-sm)', maxWidth: 190 }}>
                      <DS.Avatar name={r.u.name} src={r.u.avatar || null} color={r.u.color} size="xs" />
                      <span style={{ whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{r.u.name}</span>
                    </button>
                  </th>
                  {boards.map((b) => {
                    const c = r.cells[b.id];
                    const n = c ? c.tasks.length : 0;
                    const mix = n ? Math.round(18 + (n / max) * 62) : 0;
                    return (
                      <td key={b.id} style={{ padding: 0 }}>
                        {n ? (
                          <button type="button" onClick={() => setOpen({ title: r.u.name.split(' ')[0] + ' on ' + b.name, tasks: c.tasks })}
                            aria-label={r.u.name + ', ' + b.name + ': ' + n + ' open' + (c.overdue ? ', ' + c.overdue + ' overdue' : '')} className="tkhb"
                            style={{ position: 'relative', width: cellW, height: 30, border: 'none', borderRadius: 6, cursor: 'pointer', background: `color-mix(in srgb, var(--data-2) ${mix}%, var(--surface-page))`, color: mix > 55 ? '#1B1A14' : 'var(--text-primary)', font: 'var(--type-label-sm)', fontVariantNumeric: 'tabular-nums' }}>
                            {n}
                            {c.overdue ? <span aria-hidden="true" style={{ position: 'absolute', top: 0, right: 0, width: 0, height: 0, borderTop: '9px solid var(--state-danger)', borderLeft: '9px solid transparent', borderTopRightRadius: 6 }} /> : null}
                          </button>
                        ) : <span style={{ display: 'block', width: cellW, height: 30, borderRadius: 6, background: 'var(--surface-page)' }} />}
                      </td>
                    );
                  })}
                  <td style={{ padding: '0 8px', font: 'var(--type-label-sm)', fontVariantNumeric: 'tabular-nums', textAlign: 'right' }}>{r.open}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
      {open ? <TaskListDialog app={app} title={open.title} tasks={open.tasks} onClose={() => setOpen(null)} /> : null}
    </section>
  );
}

/* ───────── Every board in one table ───────── */

const BOARD_SORTS = {
  health: (a, b) => HEALTH[a.status].rank - HEALTH[b.status].rank || b.overdue.length - a.overdue.length,
  name: (a, b) => a.b.name.localeCompare(b.b.name),
  open: (a, b) => b.open - a.open,
  overdue: (a, b) => b.overdue.length - a.overdue.length,
  done: (a, b) => b.doneRecent.length - a.doneRecent.length,
  blocked: (a, b) => b.blocked - a.blocked,
  review: (a, b) => b.review - a.review,
  unassigned: (a, b) => b.unassigned - a.unassigned,
};

function BoardsTable({ app, watch }) {
  const [sort, setSort] = useState({ key: 'health', dir: 'desc' });
  const rows = boardsTable(app).slice().sort(BOARD_SORTS[sort.key] || BOARD_SORTS.health);
  const num = (n, danger) => <span style={{ fontVariantNumeric: 'tabular-nums', color: danger && n ? 'var(--text-danger)' : n ? 'var(--text-primary)' : 'var(--text-tertiary)' }}>{n}</span>;
  const columns = [
    { key: 'name', label: 'Board', sortable: true, render: (r) => (
      <span style={{ display: 'flex', alignItems: 'center', gap: 8, minWidth: 180 }}>
        <DS.BoardIcon board={r.b} size="xs" />
        <button type="button" className="tk-textlink" onClick={(e) => { e.stopPropagation(); app.go('/b/' + r.b.id); }} style={{ padding: 0, border: 'none', background: 'none', color: 'inherit', cursor: 'pointer', font: 'var(--weight-medium) var(--text-sm)/1.2 var(--font-core)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{r.b.name}</button>
      </span>
    ) },
    { key: 'health', label: 'Health', sortable: true, render: (r) => { const l = HEALTH[r.status]; return <span title={r.why.join(' · ')} style={{ padding: '2px 8px', borderRadius: 'var(--radius-md)', background: l.bg, color: l.ink, font: 'var(--type-label-sm)', whiteSpace: 'nowrap' }}>{l.label}</span>; } },
    { key: 'open', label: 'Open', sortable: true, align: 'right', render: (r) => num(r.open) },
    { key: 'overdue', label: 'Overdue', sortable: true, align: 'right', render: (r) => num(r.overdue.length, true) },
    { key: 'done', label: 'Done, 14 days', sortable: true, align: 'right', render: (r) => num(r.doneRecent.length) },
    { key: 'blocked', label: 'Blocked', sortable: true, align: 'right', render: (r) => num(r.blocked) },
    { key: 'review', label: 'In review', sortable: true, align: 'right', render: (r) => num(r.review) },
    { key: 'unassigned', label: 'No one', sortable: true, align: 'right', render: (r) => num(r.unassigned) },
    { key: 'pin', label: '', align: 'right', render: (r) => <PinButton on={watch.hasBoard(r.b.id)} name={r.b.name} onToggle={() => watch.toggleBoard(r.b.id)} /> },
  ];
  return (
    <section style={{ ...card, marginBottom: 16 }}>
      <CardHead title="All boards" />
      <div className="tkscroll" style={{ overflowX: 'auto', margin: '0 -20px -20px', borderTop: '1px solid var(--border-subtle)', borderRadius: '0 0 var(--radius-3xl) var(--radius-3xl)' }}>
        <DS.DataTable columns={columns} rows={rows.map((r) => ({ ...r, id: r.b.id }))} sort={sort}
          onSort={(key) => setSort((s) => ({ key, dir: s.key === key && s.dir === 'desc' ? 'asc' : 'desc' }))}
          onRowClick={(r) => app.go('/b/' + r.b.id)} style={{ border: 'none', borderRadius: 0, boxShadow: 'none', minWidth: 760 }} />
      </div>
    </section>
  );
}

/* ───────── Logged time vs estimate ───────── */


function TimeVsEstimate({ app, rank }) {
  const S = app.S;
  const rows = ((rank.data && rank.data.records) || []).filter((r) => r.estimated > 0 && S.users[r.userId])
    .map((r) => ({ ...r, ratio: r.logged / r.estimated })).sort((a, b) => b.ratio - a.ratio);
  const max = Math.max(1.5, ...rows.map((r) => r.ratio));
  const period = (PERIODS.find((p) => p.days === rank.days) || PERIODS[0]).label;
  return (
    <section style={{ ...card, marginBottom: 16 }}>
      <CardHead title="Logged time vs estimate" note={'Finished in the last ' + period} info="Tasks with an estimate and logged time. The line marks the estimate." />
      {!rows.length ? <Empty>{rank.data === undefined ? 'Loading…' : 'No finished tasks with both an estimate and logged time in this period.'}</Empty> : (
        <div className="tkscroll" data-cut-lines="" style={{ display: 'grid', gap: '8px 24px', gridTemplateColumns: 'repeat(auto-fill, minmax(min(100%, 380px), 1fr))', maxHeight: 360, overflowY: 'auto', margin: '0 -8px', padding: '0 8px' }}>
          {rows.map((r) => {
            const u = S.users[r.userId];
            const over = r.ratio > 1.25;
            return (
              <button key={r.userId} type="button" onClick={() => app.go('/team/' + u.id)} className="tkhr"
                style={{ display: 'grid', gridTemplateColumns: '24px minmax(0, 130px) minmax(48px, 1fr) 92px', alignItems: 'center', gap: 12, padding: '8px', border: 'none', borderRadius: 'var(--radius-lg)', background: 'none', cursor: 'pointer', textAlign: 'left', color: 'var(--text-primary)' }}>
                <DS.Avatar name={u.name} src={u.avatar || null} color={u.color} size="xs" />
                <span style={{ font: 'var(--type-body-sm)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{u.name}</span>
                <span aria-hidden="true" style={{ position: 'relative', height: 8, borderRadius: 4, background: 'var(--surface-page)' }}>
                  <span style={{ position: 'absolute', left: 0, top: 0, bottom: 0, width: Math.min(100, (r.ratio / max) * 100) + '%', borderRadius: 4, background: over ? 'var(--state-warning)' : 'var(--data-3)' }} />
                  <span style={{ position: 'absolute', top: -3, bottom: -3, left: (1 / max) * 100 + '%', width: 2, background: 'var(--text-primary)', borderRadius: 1 }} />
                </span>
                <span style={{ font: 'var(--type-meta)', color: over ? 'var(--text-warning)' : 'var(--text-secondary)', textAlign: 'right', fontVariantNumeric: 'tabular-nums' }} title={fmtMin(r.logged) + ' logged of ' + fmtMin(r.estimated) + ' estimated'}>
                  {fmtMin(r.logged)} / {fmtMin(r.estimated)}
                </span>
              </button>
            );
          })}
        </div>
      )}
    </section>
  );
}

/* ───────── the page ───────── */

function MemberView({ app, rank }) {
  const me = app.S.users[app.S.session.userId];
  const r = rank.data && rank.data.records.find((x) => x.userId === me.id);
  return (
    <section style={{ ...card, maxWidth: 560 }}>
      <CardHead title="Your track record" note="Last 30 days" />
      {r ? (
        <div style={{ display: 'flex', alignItems: 'center', gap: 12 }}>
          <DS.Avatar name={me.name} src={me.avatar || null} color={me.color} size="lg" />
          <span style={{ flex: 1, display: 'flex', flexDirection: 'column', gap: 4 }}>
            <span style={{ font: 'var(--type-label)' }}>{BANDS[r.band].label}</span>
            <span style={meta}>{bandReason(r)}</span>
          </span>
          <BandTag band={r.band} />
        </div>
      ) : <DS.Spinner size={16} />}
    </section>
  );
}

export function TeamPage({ v }) {
  const app = v && v.ctrl;
  if (!app) return null;
  const r = app.state.route;
  if (r.personId) return <PersonPage key={r.personId} v={v} userId={r.personId} />;
  return <TeamOverview v={v} app={app} />;
}

function TeamOverview({ v, app }) {
  const rank = useRanking(app);
  const watch = useWatch(app);
  const br = useBriefing(app, rank);
  const manager = isManager(app);
  const wrap = (children) => <div style={{ paddingTop: '92px', paddingLeft: 'var(--pad-page-x)', paddingRight: 'var(--pad-page-x)' }} className="tkpage">{children}</div>;
  const header = (
    // As on Activities: Keni AI's button right after the title; which boards and what period on the right.
    <div className="tk-pagehead" style={{ marginBottom: 16 }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 16 }}>
      <h1 style={{ minWidth: 0, font: 'var(--type-title-lg)', letterSpacing: 'var(--tracking-display)', margin: 0 }}>Team monitoring</h1>
      {manager && br.on ? <DS.Button size="sm" variant="keni" iconLeft="keni-ai" loading={br.busy} disabled={!rank.data} onClick={br.run}>Brief me</DS.Button> : null}
      </div>
      {manager ? (
        <div style={{ display: 'flex', alignItems: 'center', gap: 8, flexWrap: 'wrap' }}>
          <ScopeBar app={app} />
          <DS.SegmentedControl value={String(rank.days)} onChange={(x) => rank.setDays(Number(x))} options={PERIODS.map((p) => ({ value: String(p.days), label: p.label }))} />
        </div>
      ) : null}
    </div>
  );
  if (!manager) return wrap(<>{header}<MemberView app={app} rank={rank} /></>);
  const tab = app.state.route.tab || 'people';
  const records = (rank.data && rank.data.records) || [];
  const support = records.filter((x) => x.band === 'support').length;
  const blocked = stuckWork(app).blocked.length;
  const atRisk = boardsTable(app).filter((h) => h.status === 'risk').length;
  const tabs = [
    { value: 'people', label: 'People', count: support || null },
    { value: 'today', label: 'Today', count: blocked || null },
    { value: 'boards', label: 'Boards', count: atRisk || null },
    { value: 'insights', label: 'Insights' },
  ];
  return wrap(
    <>
      {header}
      <Briefing app={app} br={br} />
      <DS.Tabs items={tabs} value={tab} onChange={(x) => app.go(x === 'people' ? '/team' : '/team/' + x)} style={{ marginBottom: 16 }} />
      {tab === 'people' ? (
        <>
          <Watchlist app={app} rank={rank} watch={watch} />
          <Ranking app={app} rank={rank} watch={watch} />
        </>
      ) : null}
      {tab === 'today' ? (
        <>
          <div style={pair}><Standup app={app} /><Deadlines app={app} /></div>
          <div style={pair}><Stuck app={app} /><Missing app={app} /></div>
        </>
      ) : null}
      {tab === 'boards' ? (
        <>
          <BoardsTable app={app} watch={watch} />
          <Grid app={app} />
        </>
      ) : null}
      {tab === 'insights' ? (
        <>
          <TimeVsEstimate app={app} rank={rank} />
          <TeamAnalytics v={v} />
        </>
      ) : null}
    </>,
  );
}
