'use client';

/*
 * The app's Team monitoring page (src/app-view/features/team), drawn with the home page's sample
 * team and working like the real one: the People, Today, Boards and Insights tabs, the period
 * switch, Brief me with Keni AI, each person's 1:1 page and the high load alert. Every number is
 * made up (./team-data.js); every kind of number is one the real page shows.
 *
 * Uncontrolled by default (`initial` sets the first view); pass `view` and `onView` to drive it from
 * outside, as the home page's tour does. Used on the home page and on /features/team-monitoring.
 * Styles: ./team.css (.tm-*).
 */
import { useState } from 'react';
import { Icon } from '@/site/ui';
import { PEOPLE } from './data';
import {
  ALERT, AT_RISK, BANDS, BLOCKED_COUNT, BOARDS, DEADLINES, DOW, GRID, HEALTH, ORDER, PERIODS, SINCE, STANDUP, STUCK,
  bandReason, briefing, first, fmtMin, openWorkOf, periodLabel, recordOf, recordsFor,
} from './team-data';
import './team.css';

export const TEAM_TABS = [
  { id: 'people', label: 'People' },
  { id: 'today', label: 'Today' },
  { id: 'boards', label: 'Boards' },
  { id: 'insights', label: 'Insights' },
];

const DEFAULT_VIEW = { tab: 'people', days: 30, person: null, brief: false, alert: false };

export const Av = ({ w, size = 28 }) => (
  <span className="tm-av" style={{ background: PEOPLE[w].bg, width: size, height: size }}>
    {w}
    {/* eslint-disable-next-line @next/next/no-img-element */}
    <img src={PEOPLE[w].photo} alt="" loading="lazy" />
  </span>
);

const BandTag = ({ band }) => <span className="tm-band-tag" data-band={band}>{BANDS[band].label}</span>;

function Seg({ value, options, onChange, label }) {
  return (
    <span className="tm-seg" role="radiogroup" aria-label={label}>
      {options.map((o) => (
        <button key={o.value} type="button" role="radio" aria-checked={o.value === value} onClick={() => onChange(o.value)}>{o.label}</button>
      ))}
    </span>
  );
}

function CardHead({ title, note, children }) {
  return (
    <div className="tm-card-head">
      <div><h4>{title}</h4>{note ? <p>{note}</p> : null}</div>
      {children}
    </div>
  );
}

/* ───────── People ───────── */

function PersonRow({ r, onOpen, hot }) {
  return (
    <button type="button" className="tm-prow" data-hot={hot ? '' : undefined} onClick={() => onOpen(r.who)} aria-label={`Open ${PEOPLE[r.who].name}’s 1:1 page`}>
      <Av w={r.who} size={32} />
      <span className="tm-prow-name"><b>{PEOPLE[r.who].name}</b><small>{bandReason(r)}</small></span>
      <span className="tm-prow-pct"><b data-bad={r.overdueNow >= 3 ? '' : undefined}>{Math.round(r.rate * 100)}%</b><small>{r.onTime} of {r.due}</small></span>
      <Icon name="star" size={14} />
    </button>
  );
}

function People({ v, set }) {
  const recs = recordsFor(v.days);
  const band = (b, wide) => {
    const list = recs.filter((r) => r.band === b).sort((x, y) => x.rate - y.rate);
    return (
      <div className="tm-band" data-wide={wide ? '' : undefined}>
        <div className="tm-band-h"><i data-band={b} /><b>{BANDS[b].label}</b><small>{list.length}</small></div>
        <p className="tm-meta">{BANDS[b].rule}</p>
        <div className="tm-band-list">
          {list.map((r) => <PersonRow key={r.who} r={r} onOpen={(w) => set({ person: w })} hot={r.who === ALERT.who && v.alert} />)}
          {!list.length ? <p className="tm-meta tm-empty">{b === 'support' ? 'No one needs support right now.' : 'No one here.'}</p> : null}
        </div>
      </div>
    );
  };
  return (
    <section className="tm-card">
      <CardHead title="People" note={'Tasks due in the last ' + periodLabel(v.days)} />
      <div className="tm-bands">
        {band('great', true)}
        <div className="tm-bands-pair">{band('track')}{band('support')}</div>
      </div>
    </section>
  );
}

/* ───────── One person's 1:1 page ───────── */

function Stat({ label, value, sub, tone }) {
  return (
    <div className="tm-stat">
      <span className="tm-meta">{label}</span>
      <b data-tone={tone}>{value}</b>
      <span className="tm-meta">{sub}</span>
    </div>
  );
}

function Person({ v, set }) {
  const r = recordOf(v.person, v.days);
  const p = PEOPLE[v.person];
  const ratio = r.logged / r.estimated;
  const period = periodLabel(v.days);
  const work = openWorkOf(v.person);
  const st = STANDUP.find((x) => x.who === v.person);
  return (
    <>
      <button type="button" className="tm-back" onClick={() => set({ person: null })}><Icon name="chevron-left" size={14} />Team monitoring</button>
      <div className="tm-person-head">
        <Av w={v.person} size={48} />
        <div>
          <div className="tm-person-name"><h3>{p.name}</h3><BandTag band={r.band} /></div>
          <p className="tm-meta">{r.title} · Member · {bandReason(r)}</p>
        </div>
      </div>
      <section className="tm-card">
        <div className="tm-card-head"><div><h4>Last {period}</h4><p>{BANDS[r.band].label}: {BANDS[r.band].rule.toLowerCase()}</p></div></div>
        <div className="tm-stats">
          <Stat label="On time" value={Math.round(r.rate * 100) + '%'} sub={r.onTime + ' of ' + r.due + ' due'} />
          <Stat label="Finished late" value={r.late} sub="Counts against on time" />
          <Stat label="Overdue now" value={r.overdueNow} sub={r.missed + ' due in this period'} tone={r.overdueNow >= 3 ? 'danger' : undefined} />
          <Stat label="Open" value={r.open} sub={r.blocked + ' blocked'} />
          <Stat label="Finished" value={r.done} sub={'In the last ' + period} />
          <Stat label="Time vs estimate" value={Math.round(ratio * 10) / 10 + '×'} sub={fmtMin(r.logged) + ' of ' + fmtMin(r.estimated)} tone={ratio > 1.25 ? 'warning' : undefined} />
        </div>
      </section>
      <div className="tm-pair tm-pair-person">
        <section className="tm-card">
          <CardHead title="Open work"><span className="tm-chips"><i data-on="">All {r.open}</i><i>Overdue {r.overdueNow}</i><i>Blocked {r.blocked}</i></span></CardHead>
          <div className="tm-list">
            {work.map((t) => (
              <div key={t.title} className="tm-task">
                <span><b>{t.title}</b><small>{t.key} · {t.board}</small></span>
                <em data-late={t.late ? '' : undefined}>{t.due}</em>
                <span className="tm-fake-select">Reassign<Icon name="chevron-down" size={12} /></span>
                <span className="tm-icon-btn" title={'Nudge ' + first(v.person) + ' about this'}><Icon name="bell" size={14} /></span>
              </div>
            ))}
          </div>
        </section>
        <section className="tm-card">
          <CardHead title="Standup" />
          <div className="tm-standup-cols">
            {[[SINCE, st.done, 'Nothing finished'], ['Today', st.today, 'Nothing due today'], ['In the way', st.blocked, st.overdue ? '' : 'Nothing']].map(([label, tasks, none]) => (
              <div key={label}>
                <span className="tm-meta">{label}</span>
                {tasks.map((t) => <p key={t}>{t}</p>)}
                {label === 'In the way' && st.overdue ? <p className="tm-danger">{st.overdue} overdue</p> : null}
                {!tasks.length && none ? <p className="tm-meta">{none}</p> : null}
              </div>
            ))}
          </div>
        </section>
      </div>
    </>
  );
}

/* ───────── Today ───────── */

const REVIEW = [
  { title: 'Changelog for 1.3', who: 'JW', detail: 'In review for 1 day', board: 'Content calendar' },
  { title: 'Help center layout', who: 'DF', detail: 'In review for 2 days', board: 'Website relaunch' },
];

function Today({ set }) {
  const [stuck, setStuck] = useState('blocked');
  const max = Math.max(...DEADLINES);
  return (
    <>
      <section className="tm-card">
        <CardHead title="Standup" note={SINCE + ' done, due today, and what’s in the way'} />
        <div className="tm-standup-h tm-meta"><span>{SINCE}</span><span>Today</span><span>In the way</span></div>
        <div className="tm-list">
          {STANDUP.map((r) => (
            <div key={r.who} className="tm-standup-row">
              <button type="button" onClick={() => set({ person: r.who })} aria-label={`Open ${PEOPLE[r.who].name}’s 1:1 page`}><Av w={r.who} size={24} /></button>
              <span><b>{r.done[0]}</b>{r.done.length > 1 ? <small>+{r.done.length - 1} more</small> : null}</span>
              <span>{r.today.length ? <b>{r.today[0]}</b> : <small>Nothing due</small>}{r.today.length > 1 ? <small>+{r.today.length - 1} more</small> : null}</span>
              <span>
                {r.blocked.length ? <b className="tm-warn">{r.blocked[0]}</b> : null}
                {r.overdue ? <small className="tm-danger">{r.overdue} overdue</small> : null}
                {!r.blocked.length && !r.overdue ? <small>Nothing</small> : null}
              </span>
            </div>
          ))}
        </div>
      </section>
      <div className="tm-pair">
        <section className="tm-card">
          <CardHead title="Deadlines" note="Next 2 weeks" />
          <div className="tm-dead">
            {DEADLINES.map((n, i) => (
              <span key={i} data-today={i === 0 ? '' : undefined} title={`${n} due`}>
                <small>{n || ''}</small>
                <i style={{ height: n ? 6 + (n / max) * 46 : 2 }} />
                <em>{i === 0 ? 'Today' : DOW[i]}</em>
              </span>
            ))}
          </div>
        </section>
        <section className="tm-card">
          <CardHead title="Blocked and in review" />
          <Seg label="Blocked or in review" value={stuck} onChange={setStuck} options={[{ value: 'blocked', label: 'Blocked ' + BLOCKED_COUNT }, { value: 'review', label: 'In review 2' }]} />
          <div className="tm-list" style={{ marginTop: 10 }}>
            {(stuck === 'blocked' ? STUCK : REVIEW).map((t) => (
              <div key={t.title} className="tm-stuck">
                <Av w={t.who} size={22} />
                <span><b>{t.title}</b><small>{t.detail} · {t.board}</small></span>
                <span className="tm-mini-btn">Nudge</span>
              </div>
            ))}
          </div>
        </section>
      </div>
    </>
  );
}

/* ───────── Boards ───────── */

function Boards({ set }) {
  return (
    <>
      <section className="tm-card">
        <CardHead title="All boards" />
        <div className="tm-table" role="table" aria-label="All boards">
          <div className="tm-tr tm-th" role="row">
            <span role="columnheader">Board</span><span role="columnheader">Health</span><span role="columnheader">Open</span><span role="columnheader">Overdue</span>
            <span role="columnheader" className="tm-opt">Done, 14 days</span><span role="columnheader" className="tm-opt">Blocked</span><span role="columnheader" className="tm-opt2">In review</span><span role="columnheader" className="tm-opt2">No one</span>
          </div>
          {BOARDS.map((b) => (
            <div key={b.id} className="tm-tr" role="row">
              <span role="cell" className="tm-board"><i style={{ background: b.color }} />{b.name}</span>
              <span role="cell"><em className="tm-health" data-s={b.status}>{HEALTH[b.status]}</em></span>
              <span role="cell">{b.open}</span>
              <span role="cell" data-bad={b.overdue ? '' : undefined}>{b.overdue}</span>
              <span role="cell" className="tm-opt">{b.done14}</span><span role="cell" className="tm-opt">{b.blocked}</span>
              <span role="cell" className="tm-opt2">{b.review}</span><span role="cell" className="tm-opt2">{b.none}</span>
            </div>
          ))}
        </div>
      </section>
      <section className="tm-card">
        <CardHead title="People × boards" note="Open tasks. Red corners have overdue work." />
        <div className="tm-grid" style={{ '--cols': BOARDS.length }}>
          <span />
          {BOARDS.map((b) => <span key={b.id} className="tm-grid-h" title={b.name}><i style={{ background: b.color }} />{b.name}</span>)}
          {ORDER.map((w) => (
            <div key={w} className="tm-grid-row">
              <button type="button" onClick={() => set({ person: w })} className="tm-grid-who" aria-label={first(w)}><Av w={w} size={22} /><span>{first(w)}</span></button>
              {GRID[w].map(([n, od], i) => (
                <span key={BOARDS[i].id} className="tm-cell" data-n={n ? '' : undefined} data-od={od ? '' : undefined} title={n ? `${n} open${od ? `, ${od} overdue` : ''}` : 'None'}>{n || ''}</span>
              ))}
            </div>
          ))}
        </div>
      </section>
    </>
  );
}

/* ───────── Insights ───────── */

function Insights({ v, set }) {
  const recs = recordsFor(v.days).map((r) => ({ ...r, ratio: r.logged / r.estimated })).sort((a, b) => b.ratio - a.ratio);
  const max = Math.max(1.5, ...recs.map((r) => r.ratio));
  const maxOpen = Math.max(...recs.map((r) => r.open));
  return (
    <>
      <section className="tm-card">
        <CardHead title="Logged time vs estimate" note={'Finished in the last ' + periodLabel(v.days)} />
        <div className="tm-tve">
          {recs.map((r) => {
            const over = r.ratio > 1.25;
            return (
              <button key={r.who} type="button" onClick={() => set({ person: r.who })} className="tm-tve-row">
                <Av w={r.who} size={22} />
                <span className="tm-tve-name">{PEOPLE[r.who].name}</span>
                <span className="tm-tve-bar" aria-hidden="true">
                  <i data-over={over ? '' : undefined} style={{ width: Math.min(100, (r.ratio / max) * 100) + '%' }} />
                  <u style={{ left: (1 / max) * 100 + '%' }} />
                </span>
                <span className="tm-tve-num" data-over={over ? '' : undefined}>{fmtMin(r.logged)} / {fmtMin(r.estimated)}</span>
              </button>
            );
          })}
        </div>
      </section>
      <section className="tm-card">
        <CardHead title="By person" note="Who has the most overdue and open work" />
        <div className="tm-load">
          {[...recs].sort((a, b) => b.overdueNow - a.overdueNow || b.open - a.open).map((r) => (
            <div key={r.who} className="tm-load-row">
              <Av w={r.who} size={22} />
              <span className="tm-tve-name">{PEOPLE[r.who].name}</span>
              <span className="tm-load-bar" aria-hidden="true">
                <i className="tm-load-od" style={{ width: (r.overdueNow / maxOpen) * 100 + '%' }} />
                <i style={{ width: ((r.open - r.overdueNow) / maxOpen) * 100 + '%' }} />
              </span>
              <span className="tm-load-num"><b>{r.open}</b> open{r.overdueNow ? <> · <b className="tm-danger">{r.overdueNow}</b> overdue</> : null}</span>
              {r.high ? <em className="tm-load-tag">High load</em> : <span className="tm-load-tag-gap" />}
            </div>
          ))}
        </div>
      </section>
    </>
  );
}

/* ───────── Keni's briefing, the alert, and the page ───────── */

function Briefing({ v, set }) {
  return (
    <section className="tm-card tm-brief" aria-live="polite">
      <div className="tm-brief-h">
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img src="/brand/keni-ai-mark.svg" alt="" width={16} height={16} />
        <h4>Keni’s briefing</h4>
        <button type="button" className="tm-icon-btn" aria-label="Close the briefing" onClick={() => set({ brief: false })}><Icon name="x" size={14} /></button>
      </div>
      <ul>{briefing(v.days).map((p) => <li key={p.text}>{p.text} {p.refs.map((x) => <u key={x}>{x}</u>)}</li>)}</ul>
      <p className="tm-meta">Written by Keni AI from the numbers on this page. Check before acting on it.</p>
    </section>
  );
}

export function TeamAlert({ onOpen, onClose, still }) {
  return (
    <div className="tm-alert" data-still={still ? '' : undefined} role="status">
      <Av w={ALERT.who} size={30} />
      <span className="tm-alert-t">
        <b>{PEOPLE[ALERT.who].name}</b> {ALERT.text}
        <small>Team monitoring · just now</small>
      </span>
      {onOpen ? <button type="button" className="tm-alert-btn" onClick={onOpen}>Open</button> : null}
      {onClose ? <button type="button" className="tm-icon-btn tm-alert-x" aria-label="Dismiss the alert" onClick={onClose}><Icon name="x" size={14} /></button> : null}
    </div>
  );
}

/**
 * @param {{ view?: object, onView?: (patch: object) => void, initial?: object, height?: number | string, label?: string }} props
 */
export function TeamScreen({ view, onView, initial, height, label = 'Interactive preview of Taskeni’s Team monitoring page, with sample people and numbers' }) {
  const [own, setOwn] = useState(() => ({ ...DEFAULT_VIEW, ...initial }));
  const v = view ? { ...DEFAULT_VIEW, ...view } : own;
  const set = (patch) => (onView ? onView(patch) : setOwn((o) => ({ ...o, ...patch })));
  const support = recordsFor(v.days).filter((r) => r.band === 'support').length;
  const counts = { people: support, today: BLOCKED_COUNT, boards: AT_RISK };
  const sceneKey = v.person ? 'p-' + v.person : v.tab;
  return (
    <div className="tm" role="group" aria-label={label} style={height ? { '--tm-h': typeof height === 'number' ? height + 'px' : height } : undefined}>
      <div className="tm-scroll">
        {v.person ? null : (
          <div className="tm-head">
            <div className="tm-title"><h3>Team monitoring</h3>
              <button type="button" className="tm-keni" aria-pressed={v.brief} onClick={() => set({ brief: !v.brief })}>
                {/* eslint-disable-next-line @next/next/no-img-element */}
                <img src="/brand/keni-ai-mark.svg" alt="" width={14} height={14} />Brief me
              </button>
            </div>
            <Seg label="Period" value={v.days} onChange={(d) => set({ days: d })} options={PERIODS.map((p) => ({ value: p.days, label: p.label }))} />
          </div>
        )}
        {v.person ? (
          <div className="tm-body" key={sceneKey}>
            <div className="tm-person-seg"><Seg label="Period" value={v.days} onChange={(d) => set({ days: d })} options={PERIODS.map((p) => ({ value: p.days, label: p.label }))} /></div>
            <Person v={v} set={set} />
          </div>
        ) : (
          <>
            {v.brief ? <Briefing v={v} set={set} /> : null}
            <div className="tm-tabs" role="tablist" aria-label="Team monitoring tabs">
              {TEAM_TABS.map((t) => (
                <button key={t.id} type="button" role="tab" aria-selected={v.tab === t.id} onClick={() => set({ tab: t.id, person: null })}>
                  {t.label}{counts[t.id] ? <small>{counts[t.id]}</small> : null}
                </button>
              ))}
            </div>
            <div className="tm-body" key={sceneKey} role="tabpanel">
              {v.tab === 'people' ? <People v={v} set={set} /> : null}
              {v.tab === 'today' ? <Today set={set} /> : null}
              {v.tab === 'boards' ? <Boards set={set} /> : null}
              {v.tab === 'insights' ? <Insights v={v} set={set} /> : null}
            </div>
          </>
        )}
      </div>
      {v.alert && !v.person ? <TeamAlert onOpen={() => set({ person: ALERT.who, alert: false })} onClose={() => set({ alert: false })} /> : null}
    </div>
  );
}
