'use client';

/*
 * Boards and flow, as on Home: the board filter (ScopeBar), Every board at a glance with each
 * board's health and why, the on-time rate by board or by person (Team insights), where work
 * waits and what is stuck (Productivity deep dive, Aging & stuck), and the early warnings (Team
 * signals). All from src/app-view/features/home/HomeExtras.jsx; sample numbers.
 */
import { useState } from 'react';
import { Icon } from '@/site/ui';
import { Chip } from '../bits';
import { BOARDS, HEALTH, healthOf, PEOPLE, STUCK, WEEKDAYS, WIP_HIGH } from './data';

const pct = (a, b) => Math.round((a / b) * 100);
const rateTint = (r) => (r >= 80 ? 'good' : r >= 60 ? 'warn' : 'bad');

function Seg({ value, onChange, options, label }) {
  return (
    <span className="an-segc" role="group" aria-label={label}>
      {options.map(([v, l]) => (
        <button key={v} type="button" aria-pressed={value === v} onClick={() => onChange(v)}>{l}</button>
      ))}
    </span>
  );
}

export function BoardsBand({ onPerson }) {
  const [scope, setScope] = useState([]); // empty = all boards
  const [status, setStatus] = useState('all');
  const [by, setBy] = useState('board');
  const [waitView, setWaitView] = useState('stages');
  const [allRates, setAllRates] = useState(false);

  const inScope = (b) => !scope.length || scope.includes(b.id);
  const boards = BOARDS.filter(inScope).map((b) => ({ ...b, h: healthOf(b) }));
  const counts = { risk: 0, attention: 0, good: 0 };
  boards.forEach((b) => { counts[b.h.status]++; });
  const shownBoards = boards.filter((b) => status === 'all' || b.h.status === status).sort((a, b) => HEALTH[a.h.status].rank - HEALTH[b.h.status].rank);
  const toggle = (id) => setScope((cur) => (cur.includes(id) ? cur.filter((x) => x !== id) : cur.concat(id)));

  // On-time rate, last 30 days.
  const onT = boards.reduce((s, b) => s + b.onTime[0], 0);
  const onN = boards.reduce((s, b) => s + b.onTime[1], 0);
  const overall = onN ? pct(onT, onN) : null;
  const rateRows = by === 'board'
    ? boards.map((b) => ({ k: b.id, name: b.name, r: pct(b.onTime[0], b.onTime[1]), sub: b.onTime[0] + ' of ' + b.onTime[1] + ' on time' }))
    : PEOPLE.map((p) => ({ k: p.id, name: p.name, r: p.onTime, sub: scope.length ? 'last 30 days · all boards' : 'last 30 days' }));
  rateRows.sort((a, b) => a.r - b.r);

  // Where work waits: open work by stage, grouped by list name across boards, slowest first.
  const stages = new Map();
  for (const b of boards) {
    b.stages.forEach(([name, n, days], i) => {
      const k = name.toLowerCase();
      if (!stages.has(k)) stages.set(k, { name, n: 0, sum: 0, backlog: i === 0 });
      const g = stages.get(k);
      g.n += n; g.sum += n * days;
    });
  }
  const stageRows = [...stages.values()].filter((g) => g.n).map((g) => ({ ...g, avg: g.sum / g.n })).sort((a, b) => b.avg - a.avg);
  const peak = Math.max(1, ...stageRows.map((g) => g.avg));
  const worst = stageRows.find((g) => !g.backlog);
  const stuck = STUCK.filter((t) => inScope({ id: t.board }));
  const boardName = (id) => (BOARDS.find((b) => b.id === id) || {}).name;

  // Team signals.
  const juggling = PEOPLE.filter((p) => p.wip >= WIP_HIGH);
  const mentions = PEOPLE.filter((p) => p.mentions).sort((a, b) => b.mentions - a.mentions);
  const growth = BOARDS.filter(inScope).map((b) => ({ b, net: b.created14 - b.done14 })).sort((a, b) => b.net - a.net);
  const growing = growth.filter((g) => g.net >= 5);
  const dayPeak = Math.max(...WEEKDAYS.map((d) => d[1]));

  return (
    <div className="an-band">
      <div className="an-scope" data-rise="">
        <span className="an-scope-label">Team analytics for</span>
        <div className="an-scope-chips" role="group" aria-label="Filter by board">
          <button type="button" className="an-pill" aria-pressed={!scope.length} onClick={() => setScope([])}><Icon name="columns-3" size={14} />All boards</button>
          {BOARDS.map((b) => (
            <button key={b.id} type="button" className="an-pill" aria-pressed={scope.includes(b.id)} onClick={() => toggle(b.id)}>{b.name}</button>
          ))}
        </div>
      </div>

      <div className="an-grid">
        <article className="an-panel an-health" data-rise="" aria-labelledby="an-health-h">
          <div className="an-panel-head">
            <h3 id="an-health-h" className="an-h4">Every board at a glance</h3>
            <Seg label="Show boards by status" value={status} onChange={setStatus}
              options={[['all', 'All ' + boards.length], ['risk', counts.risk + ' at risk'], ['attention', counts.attention + ' need attention'], ['good', counts.good + ' on track']]} />
          </div>
          <ul className="an-boards">
            {shownBoards.map((b) => {
              const hs = HEALTH[b.h.status];
              return (
                <li key={b.id} className="an-board" data-status={b.h.status}>
                  <span className="an-board-top">
                    <b>{b.name}</b>
                    <Chip tint={hs.tint}>{hs.label}</Chip>
                    <span className="an-board-week">
                      {b.weekDone ? <Chip tint="leaf">{b.weekDone} done</Chip> : null}
                      {b.weekMissed ? <Chip tint="melon">{b.weekMissed} missed</Chip> : null}
                    </span>
                  </span>
                  <span className="an-board-foot">
                  <span className="an-board-why"><span className="lp-sr">Why: </span>{b.h.why.join(' · ')}</span>
                  <span className="an-board-pct">
                    <span className="an-track an-track-plain" aria-hidden="true"><i style={{ '--v': (b.total - b.open) / b.total }} /></span>
                    {pct(b.total - b.open, b.total)}% of {b.total} done
                  </span>
                  </span>
                </li>
              );
            })}
            {!shownBoards.length ? <li className="an-empty">No board in this filter has that status.</li> : null}
          </ul>
        </article>

        <article className="an-panel an-ontime" data-rise="" style={{ '--i': 1 }} aria-labelledby="an-ot-h">
          <div className="an-panel-head">
            <h3 id="an-ot-h" className="an-h4">On-time rate</h3>
            <Seg label="On-time rate by" value={by} onChange={setBy} options={[['board', 'Boards'], ['person', 'People']]} />
          </div>
          <p className="an-big" data-tone={overall == null ? undefined : rateTint(overall)}>{overall == null ? '—' : overall + '%'}<small>finished by the due date, last 30 days · lowest first</small></p>
          <ul className="an-rates" key={by}>
            {rateRows.slice(0, allRates ? rateRows.length : 6).map((g) => (
              <li key={g.k}>
                <span className="an-rate-name"><b>{g.name}</b><small>{g.sub}</small></span>
                <span className="an-track an-track-rate" data-tone={rateTint(g.r)} aria-hidden="true"><i style={{ '--v': g.r / 100 }} /></span>
                <b className="an-rate-n" data-tone={rateTint(g.r)}>{g.r}%</b>
              </li>
            ))}
          </ul>
          {rateRows.length > 6 ? <button type="button" className="an-link an-more" aria-expanded={allRates} onClick={() => setAllRates(!allRates)}>{allRates ? 'Show fewer' : 'All ' + rateRows.length + (by === 'board' ? ' boards' : ' people')}</button> : null}
        </article>

        <article className="an-panel an-waits" data-rise="" aria-labelledby="an-wait-h">
          <div className="an-panel-head">
            <h3 id="an-wait-h" className="an-h4">{waitView === 'stages' ? 'Where work waits' : 'Aging & stuck work'}</h3>
            <Seg label="Show" value={waitView} onChange={setWaitView} options={[['stages', 'Stages'], ['stuck', stuck.length + ' stuck 7+ days']]} />
          </div>
          {waitView === 'stages' ? (
            <>
              <p className="an-note">{worst ? <>Slowest stage: <b>{worst.name}</b>, {worst.avg.toFixed(1)} days on average</> : 'Work is flowing.'}</p>
              <ul className="an-stages">
                {stageRows.slice(0, 6).map((g) => (
                  <li key={g.name}>
                    <span className="an-rate-name"><b>{g.name}{g.backlog ? ' (not started)' : ''}</b><small>{g.n} open · {g.avg.toFixed(1)} days avg</small></span>
                    <span className="an-track an-track-stage" data-kind={g.backlog ? 'backlog' : g.avg >= 5 ? 'slow' : 'ok'} aria-hidden="true"><i style={{ '--v': g.avg / peak }} /></span>
                  </li>
                ))}
              </ul>
              <p className="an-fine">Time since each open task entered its list, grouped by list name across boards.</p>
            </>
          ) : (
            <>
              <p className="an-note">No update or comment for a week or more, longest first.</p>
              <ul className="an-stages">
                {stuck.map((t) => (
                  <li key={t.title}>
                    <span className="an-rate-name"><b>{t.title}</b><small>{boardName(t.board)}</small></span>
                    <Chip tint="amber">idle {t.idle} days</Chip>
                  </li>
                ))}
                {!stuck.length ? <li className="an-empty">Nothing stuck on these boards.</li> : null}
              </ul>
            </>
          )}
        </article>

        <article className="an-panel an-signals" data-rise="" style={{ '--i': 1 }} aria-labelledby="an-sig-h">
          <div className="an-panel-head">
            <h3 id="an-sig-h" className="an-h4">Early warnings</h3>
            <span className="an-head-note">Team signals</span>
          </div>
          <ul className="an-sig-list">
            <li>
              <span className="an-sig-icon" data-tint="melon"><Icon name="layout-grid" size={16} /></span>
              <span className="an-sig-text"><b>Juggling {WIP_HIGH}+ at once</b><small>{juggling.length ? juggling.map((p) => p.name + ' · ' + p.wip + ' in progress').join(', ') : 'No one'}</small></span>
              {juggling[0] ? <button type="button" className="an-link" onClick={() => onPerson(juggling[0].id)}>See {juggling[0].name.split(' ')[0]}</button> : null}
            </li>
            <li>
              <span className="an-sig-icon" data-tint="blue"><Icon name="bell" size={16} /></span>
              <span className="an-sig-text"><b>{mentions.reduce((s, p) => s + p.mentions, 0)} @mentions with no reply after 48 hours</b><small>{mentions.map((p) => p.name.split(' ')[0] + ' ' + p.mentions).join(' · ')}</small></span>
              {mentions[0] ? <button type="button" className="an-link" onClick={() => onPerson(mentions[0].id)}>See {mentions[0].name.split(' ')[0]}</button> : null}
            </li>
            <li>
              <span className="an-sig-icon" data-tint="amber"><Icon name="triangle-alert" size={16} /></span>
              <span className="an-sig-text"><b>{growing.length ? growing.length + (growing.length === 1 ? ' board' : ' boards') + ' growing faster than they finish' : 'Scope under control'}</b><small>{growing.length ? growing.map((g) => g.b.name + ' +' + g.net + ' in 14 days (' + g.b.created14 + ' added, ' + g.b.done14 + ' done)').join(', ') : 'No board added 5+ more tasks than it finished in 14 days'}</small></span>
              {growing[0] && !(scope.length === 1 && scope[0] === growing[0].b.id) ? <button type="button" className="an-link" onClick={() => setScope([growing[0].b.id])}>Filter</button> : null}
            </li>
          </ul>
          <div className="an-days">
            <span className="an-days-head"><b>When work gets done</b><small>last 8 weeks · team-wide, never per person</small></span>
            <span className="an-days-bars" role="img" aria-label={'Completed by weekday: ' + WEEKDAYS.map(([d, n]) => d + ' ' + n).join(', ')}>
              {WEEKDAYS.map(([d, n], i) => (
                <span key={d} className="an-bar-col" style={{ '--v': n / dayPeak, '--d': i }}>
                  <small>{n}</small>
                  <i data-weekend={i >= 5 || undefined} />
                  <em>{d}</em>
                </span>
              ))}
            </span>
          </div>
        </article>
      </div>
    </div>
  );
}
