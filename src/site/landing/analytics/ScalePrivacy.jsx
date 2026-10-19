'use client';

/*
 * Scale and permissions. "From 3 people to 1,000": the By person list as it works on Home —
 * search, the four sorts, the top few with View all and Show 25 more (PeopleLoad and
 * PagedListDialog in src/app-view/features/home/HomeExtras.jsx). "Who sees what": canSeeScorecard —
 * owners and admins open anyone's scorecard, members open their own. Then two real screens.
 */
import { useMemo, useState } from 'react';
import Image from 'next/image';
import { Icon } from '@/site/ui';
import { Chip } from '../bits';
import { bigTeam, SORTS, PEOPLE } from './data';

const SIZES = [[8, '8 people'], [200, '200'], [1000, '1,000']];

function Row({ p, max }) {
  return (
    <li className="an-row">
      <span className="an-av" style={{ width: 28, height: 28, background: p.color, fontSize: 10 }} aria-hidden="true">{p.av}</span>
      <span className="an-row-main">
        <span className="an-row-top"><b>{p.name}</b><span><b>{p.open}</b> open</span></span>
        <span className="an-seg an-seg-sm" aria-hidden="true">
          <i className="an-seg-late" style={{ '--v': p.overdue / max }} />
          <i className="an-seg-track" style={{ '--v': (p.open - p.overdue) / max }} />
          <i className="an-seg-done" style={{ '--v': p.done / max }} />
        </span>
        <small className="an-row-sub"><span data-late={p.overdue ? '' : undefined}>{p.overdue} overdue</span> · {p.done} done</small>
      </span>
    </li>
  );
}

function Scale() {
  const [size, setSize] = useState(1000);
  const [q, setQ] = useState('');
  const [sort, setSort] = useState('overdue');
  const [limit, setLimit] = useState(5);
  const team = useMemo(() => bigTeam(size), [size]);
  const max = useMemo(() => Math.max(...team.map((p) => p.open + p.done)), [team]);
  const words = q.trim().toLowerCase().split(/\s+/).filter(Boolean);
  const cmp = (SORTS.find((s) => s.value === sort) || SORTS[0]).cmp;
  const list = team.filter((p) => words.every((w) => p.name.toLowerCase().includes(w))).sort(cmp);
  const shown = list.slice(0, limit);
  const pickSize = (n) => { setSize(n); setLimit(5); };
  return (
    <article className="an-panel an-scale" data-rise="" aria-labelledby="an-scale-h">
      <div className="an-panel-head">
        <h3 id="an-scale-h" className="an-h3">From 3 people to 1,000</h3>
        <span className="an-segc" role="group" aria-label="Team size">
          {SIZES.map(([n, l]) => <button key={n} type="button" aria-pressed={size === n} onClick={() => pickSize(n)}>{l}</button>)}
        </span>
      </div>
      <p className="an-note">The top few first, then View all with search and sort.</p>
      <div className="an-find">
        <label className="an-search">
          <Icon name="search" size={16} color="#5B635E" />
          <span className="lp-sr">Search people</span>
          <input type="search" value={q} placeholder={'Search ' + size.toLocaleString() + ' people'} onChange={(e) => { setQ(e.target.value); setLimit(5); }} />
        </label>
        <label className="an-select">
          <span className="lp-sr">Sort</span>
          <select value={sort} onChange={(e) => { setSort(e.target.value); setLimit(5); }}>
            {SORTS.map((s) => <option key={s.value} value={s.value}>{s.label}</option>)}
          </select>
          <Icon name="chevron-down" size={14} />
        </label>
      </div>
      <p className="an-count" aria-live="polite">{list.length ? 'Showing ' + shown.length.toLocaleString() + ' of ' + list.length.toLocaleString() + (words.length ? ' matching' : '') : 'No one matches “' + q.trim() + '”.'}</p>
      <ul className={'an-rows' + (limit > 5 ? ' an-rows-scroll' : '')} tabIndex={limit > 5 ? 0 : undefined} aria-label={limit > 5 ? 'People' : undefined}>
        {shown.map((p) => <Row key={p.id} p={p} max={max} />)}
      </ul>
      {list.length > limit ? (
        <button type="button" className="an-viewall" onClick={() => setLimit(limit === 5 ? 25 : limit + 25)}>
          {limit === 5 ? 'View all ' + list.length.toLocaleString() + (words.length ? ' matches' : ' people') : 'Show ' + Math.min(25, list.length - limit) + ' more'}<Icon name="arrow-right" size={14} />
        </button>
      ) : null}
      <p className="an-fine">Need longer trends? Reports on Pro and Business: cycle time, throughput and the overdue trend over 4, 12 or 26 weeks.</p>
    </article>
  );
}

const SAMPLE = ['dana', 'priya', 'marco', 'jun'].map((id) => PEOPLE.find((p) => p.id === id));

function Privacy() {
  const [as, setAs] = useState('admin');
  const me = as === 'admin' ? 'dana' : 'jun';
  return (
    <article className="an-panel an-privacy" data-rise="" style={{ '--i': 1 }} aria-labelledby="an-priv-h">
      <div className="an-panel-head">
        <h3 id="an-priv-h" className="an-h3">Who sees what</h3>
        <span className="an-segc" role="group" aria-label="View as">
          <button type="button" aria-pressed={as === 'admin'} onClick={() => setAs('admin')}>Owner or admin</button>
          <button type="button" aria-pressed={as === 'member'} onClick={() => setAs('member')}>Member</button>
        </span>
      </div>
      <p className="an-note">{as === 'admin' ? 'Dana is the owner: she can open anyone’s scorecard to support them.' : 'Jun is a member: he sees the team view and opens his own scorecard.'}</p>
      <ul className="an-perm">
        {SAMPLE.map((p) => {
          const can = as === 'admin' || p.id === me;
          return (
            <li key={p.id} data-can={can || undefined}>
              <span className="an-av" style={{ width: 28, height: 28, background: p.color, fontSize: 10 }} aria-hidden="true">{p.av}</span>
              <b>{p.name}{p.id === me ? <em> · You</em> : null}</b>
              {can ? <Chip tint="leaf"><Icon name="eye" size={13} style={{ marginRight: 5 }} />Scorecard</Chip>
                : <span className="an-lock"><Icon name="lock" size={13} />Owners and admins only</span>}
            </li>
          );
        })}
      </ul>
      <ul className="an-promises">
        <li><Icon name="circle-check" size={16} color="#4F6A2E" />Built from tasks: done, due dates, stages and replies. Never time online.</li>
        <li><Icon name="circle-check" size={16} color="#4F6A2E" />When work gets done is shown for the team, never per person.</li>
        <li><Icon name="circle-check" size={16} color="#4F6A2E" />Every number opens the tasks behind it, so a check-in starts from facts.</li>
      </ul>
      <p className="an-fine an-foot"><Icon name="users" size={14} />Owners and admins change roles on the Members page.</p>
    </article>
  );
}

export function ScalePrivacy() {
  return (
    <>
      <div className="an-grid an-grid-2">
        <Scale />
        <Privacy />
      </div>
      <figure className="an-real" data-rise="">
        <figcaption>
          <span className="an-h4">In the app</span>
          <span className="an-real-text">Real screens from Home in the sample workspace: By person, and a person’s scorecard.</span>
        </figcaption>
        <div className="an-shots">
          <span className="an-shot an-shot-people"><Image src="/brand/analytics/by-person.png" alt="Taskeni Home, By person: people with overdue, on-track and done bars and a High load tag on Marco Rossi." width={828} height={1100} sizes="(max-width: 600px) 92vw, 320px" /></span>
          <span className="an-shot an-shot-card"><Image src="/brand/analytics/scorecard-marco.png" alt="Marco Rossi’s scorecard: open now, overdue, in progress, done, on time and days to done, each against the team average." width={1100} height={1013} sizes="(max-width: 600px) 92vw, 460px" /></span>
        </div>
      </figure>
    </>
  );
}
