'use client';

/*
 * The manager's view: Home's By person list as a roster (most overdue first, with the app's load
 * tags), and the selected person's scorecard against the team average (PersonScorecard in
 * src/app-view/features/home/HomeExtras.jsx), what is waiting on them, and ways to step in.
 * While nobody is using it and it's on screen, it walks through the people who could use a hand.
 */
import { useEffect, useRef, useState } from 'react';
import { Icon } from '@/site/ui';
import { Chip } from '../bits';
import { PEOPLE, ROSTER, FLAGGED, TEAM_AVG, TEAM_MAX, WEEK_LABELS, loadTag, reasons, BOARDS } from './data';

const fmt = (n) => (Math.round(n * 10) / 10).toString();

/* Velocity across the team (Team insights → Velocity). */
const TEAM_WEEKS = WEEK_LABELS.map((_, i) => PEOPLE.reduce((s, p) => s + p.weeks[i], 0));
const THIS_WEEK = TEAM_WEEKS[7];
const AVG7 = TEAM_WEEKS.slice(0, 7).reduce((a, b) => a + b, 0) / 7;
const MISSED = BOARDS.reduce((s, b) => s + b.weekMissed, 0);
const CREATED14 = BOARDS.reduce((s, b) => s + b.created14, 0);
const DONE14 = BOARDS.reduce((s, b) => s + b.done14, 0);

function Avatar({ p, size = 32 }) {
  return <span className="an-av" style={{ width: size, height: size, background: p.color, fontSize: Math.round(size * 0.34) }} aria-hidden="true">{p.av}</span>;
}

/* One scorecard number: value, label, team average, and a track with a tick at the average. */
function Stat({ label, value, shown, avg, max, worseHigh, suffix = '' }) {
  const tone = worseHigh ? (value > avg * 1.25 ? 'bad' : value < avg * 0.8 ? 'good' : '') : (value < avg * 0.8 ? 'bad' : value > avg * 1.25 ? 'good' : '');
  return (
    <div className="an-stat" data-tone={tone || undefined}>
      <b>{shown ?? value}{suffix}</b>
      <span className="an-stat-label">{label}</span>
      <span className="an-track" aria-hidden="true">
        <i style={{ '--v': Math.min(1, value / max) }} />
        <em style={{ left: Math.min(100, (avg / max) * 100) + '%' }} />
      </span>
      <span className="an-stat-avg">Team avg {fmt(avg)}{suffix}</span>
    </div>
  );
}

const ACTIONS = [
  { id: 'tasks', icon: 'list', label: 'See the tasks' },
  { id: 'check', icon: 'message-square', label: 'Check in' },
  { id: 'move', icon: 'users', label: 'Reassign' },
  { id: 'keni', icon: 'keni-ai', label: 'Ask Keni AI' },
];

function StepIn({ p, action }) {
  const first = p.name.split(' ')[0];
  const late = p.items.filter((t) => t.tone === 'late');
  const target = p.items[0];
  const room = PEOPLE.filter((x) => x.id !== p.id && loadTag(x) && loadTag(x).label === 'Has room');
  const helper = room[0] || PEOPLE.filter((x) => x.id !== p.id).sort((a, b) => a.open - b.open)[0];
  const helperFirst = helper.name.split(' ')[0];
  if (action === 'tasks') {
    return p.items.length ? (
      <ul className="an-tasks">
        {p.items.map((t, i) => (
          <li key={i}>
            <span className="an-task-t"><b>{t.title}</b><small>{t.board}</small></span>
            <Chip tint={t.tone === 'late' ? 'melon' : t.tone === 'mention' ? 'blue' : 'amber'}>{t.note}</Chip>
          </li>
        ))}
      </ul>
    ) : <p className="an-empty"><Icon name="circle-check" size={16} color="#4F6A2E" />Nothing overdue, stuck or waiting on {first}.</p>;
  }
  if (action === 'check') {
    return target ? (
      <div className="an-mock">
        <span className="an-mock-meta"><Icon name="message-square" size={14} />Comment on <b>{target.title}</b></span>
        <p className="an-comment"><span className="an-at">@{first}</span> how is this going? Anything I can take off your plate?</p>
        <span className="an-mock-foot">{first} gets a notification and can reply on the task.</span>
      </div>
    ) : <p className="an-empty"><Icon name="circle-check" size={16} color="#4F6A2E" />Nothing needs a check-in. A thank-you comment always lands well.</p>;
  }
  if (action === 'move') {
    if (!target || (loadTag(p) && loadTag(p).label === 'Has room')) {
      return <p className="an-empty"><Icon name="circle-check" size={16} color="#4F6A2E" />{first} has room for more. Assign new work here.</p>;
    }
    const pick = late[late.length - 1] || target;
    return (
      <div className="an-mock">
        <span className="an-mock-meta"><Icon name="users" size={14} />Change the assignee on <b>{pick.title}</b></span>
        <span className="an-move">
          <span className="an-move-who"><Avatar p={p} size={26} />{first}<small>{p.open} open</small></span>
          <Icon name="arrow-right" size={16} color="#4F5652" />
          <span className="an-move-who"><Avatar p={helper} size={26} />{helperFirst}<small>{helper.open} open</small></span>
          {loadTag(helper) ? <Chip tint="leaf">{loadTag(helper).label}</Chip> : null}
        </span>
        <span className="an-mock-foot">Load tags compare each person with the team average of {fmt(TEAM_AVG.open)} open.</span>
      </div>
    );
  }
  return (
    <div className="an-mock">
      <span className="an-mock-meta"><Icon name="keni-ai" size={14} />Ask Keni AI <kbd>⌘J</kbd></span>
      <p className="an-q">Which of {first}’s tasks need help, and who has room?</p>
      <p className="an-a">
        {p.items.length
          ? <>{late.length ? late.length + ' overdue' : 'Nothing overdue'}{p.items.some((t) => t.tone === 'idle') ? ', ' + p.items.filter((t) => t.tone === 'idle').length + ' idle for a week or more' : ''}{p.mentions ? ', ' + p.mentions + ' @mention' + (p.mentions > 1 ? 's' : '') + ' waiting' : ''}. {helper.name} has room ({helper.open} open).</>
          : <>{first} is on track: nothing overdue and {p.onTime}% on time.</>}
      </p>
      <span className="an-mock-foot">Keni AI can propose the change; nothing changes until you review it and click Apply.</span>
    </div>
  );
}

export function ManagerView({ selected, onSelect, tabRefs }) {
  const p = PEOPLE.find((x) => x.id === selected) || PEOPLE[0];
  const [action, setAction] = useState('tasks');
  const tag = loadTag(p);
  const why = reasons(p);
  const peakWeek = Math.max(...PEOPLE.flatMap((x) => x.weeks));
  const peakTeam = Math.max(...TEAM_WEEKS);

  // When the roster sits above the scorecard (narrow screens), bring the scorecard into view.
  const revealCard = () => {
    const card = document.getElementById('an-card');
    if (!card || !window.matchMedia('(max-width: 960px)').matches) return;
    if (card.getBoundingClientRect().top > window.innerHeight * 0.55) {
      card.scrollIntoView({ block: 'start', behavior: window.matchMedia('(prefers-reduced-motion: reduce)').matches ? 'auto' : 'smooth' });
    }
  };

  const onKey = (e, i) => {
    const n = ROSTER.length;
    const go = { ArrowDown: i + 1, ArrowRight: i + 1, ArrowUp: i - 1, ArrowLeft: i - 1, Home: 0, End: n - 1 }[e.key];
    if (go == null) return;
    e.preventDefault();
    const next = ROSTER[(go + n) % n];
    onSelect(next.id, true);
    const el = tabRefs.current[next.id];
    if (el) el.focus();
  };

  return (
    <div className="an-mv" data-rise="" style={{ '--i': 2 }}>
      <div className="an-kpis" aria-label="This week across the team" role="group">
        <div className="an-kpi an-kpi-vel">
          <span className="an-kpi-label">Velocity · completed per week</span>
          <span className="an-kpi-row">
            <b>{THIS_WEEK}</b>
            <small>this week · {Math.round(THIS_WEEK - AVG7)} above the 8-week average</small>
          </span>
          <span className="an-vel" role="img" aria-label={'Completed per week: ' + TEAM_WEEKS.join(', ')}>
            {TEAM_WEEKS.map((n, i) => <i key={i} data-now={i === 7 || undefined} style={{ '--v': n / peakTeam, '--d': i }} />)}
          </span>
        </div>
        <div className="an-kpi"><span className="an-kpi-label">Missed this week</span><b className="an-ink-bad">{MISSED}</b><small>due this week, not done in time</small></div>
        <div className="an-kpi"><span className="an-kpi-label">Created to done</span><b>4.7<span> days</span></b><small>median, last 30 days</small></div>
        <div className="an-kpi"><span className="an-kpi-label">Backlog, 14 days</span><b className="an-ink-bad">+{CREATED14 - DONE14}</b><small>{CREATED14} created, {DONE14} done</small></div>
      </div>

      <div className="an-mv-body">
        <div className="an-roster">
          <div className="an-roster-head">
            <span className="an-h4">By person</span>
            <span className="an-roster-sort">Most overdue<Icon name="chevron-down" size={14} /></span>
          </div>
          <p className="an-legend"><i aria-hidden="true" />Could use a hand</p>
          <div className="an-people" role="tablist" aria-orientation="vertical" aria-label="Team members">
            {ROSTER.map((x, i) => {
              const t = loadTag(x);
              const on = x.id === p.id;
              const flag = FLAGGED.includes(x.id);
              const total = Math.max(...PEOPLE.map((y) => y.open + y.done));
              return (
                <button key={x.id} type="button" role="tab" id={'an-tab-' + x.id} aria-selected={on} aria-controls="an-card" tabIndex={on ? 0 : -1}
                  ref={(el) => { tabRefs.current[x.id] = el; }}
                  className="an-person" onClick={() => { onSelect(x.id, true); revealCard(); }} onKeyDown={(e) => onKey(e, i)}>
                  <span className="an-person-top">
                    <span className="an-av-wrap"><Avatar p={x} size={30} />{flag ? <i className="an-flag" aria-hidden="true" /> : null}</span>
                    <span className="an-person-name"><b>{x.name.split(' ')[0]}<span className="an-last"> {x.name.split(' ').slice(1).join(' ')}</span>{x.you ? <em> · You</em> : null}</b><small>{x.role.replace('Owner · ', '')}</small></span>
                    {t ? <span className="an-person-tag"><Chip tint={t.tint}>{t.label}</Chip></span> : null}
                    <span className="an-person-open"><b>{x.open}</b> open</span>
                  </span>
                  <span className="an-seg" aria-hidden="true">
                    <i className="an-seg-late" style={{ '--v': x.overdue / total }} />
                    <i className="an-seg-track" style={{ '--v': (x.open - x.overdue) / total }} />
                    <i className="an-seg-done" style={{ '--v': x.done / total }} />
                  </span>
                  <span className="lp-sr">{x.overdue} overdue, {x.done} done in 30 days{flag ? ', could use a hand' : ''}</span>
                </button>
              );
            })}
          </div>
          <p className="an-seg-key" aria-hidden="true"><span><i className="an-seg-late" />overdue</span><span><i className="an-seg-track" />on track</span><span><i className="an-seg-done" />done</span></p>
        </div>

        <div className="an-card" id="an-card" role="tabpanel" aria-labelledby={'an-tab-' + p.id} tabIndex={0}>
          <div className="an-card-head" key={'h' + p.id}>
            <Avatar p={p} size={48} />
            <span className="an-card-name">
              <b>{p.name}</b>
              <small>{p.role} · last 30 days unless noted</small>
            </span>
            <span className="an-card-tags">
              {tag ? <Chip tint={tag.tint}>{tag.label}</Chip> : null}
              {why.length ? <span className="an-hand">Could use a hand</span> : <Chip tint="leaf">On track</Chip>}
            </span>
          </div>
          {why.length ? <p className="an-why"><Icon name="info" size={14} />{why.join(' · ')}</p> : null}

          <div className="an-stats" key={'s' + p.id}>
            <Stat label="Open now" value={p.open} avg={TEAM_AVG.open} max={TEAM_MAX.open} worseHigh />
            <Stat label="Overdue" value={p.overdue} avg={TEAM_AVG.overdue} max={Math.max(3, TEAM_MAX.overdue)} worseHigh />
            <Stat label="In progress" value={p.wip} avg={TEAM_AVG.wip} max={TEAM_MAX.wip} worseHigh />
            <Stat label="Done" value={p.done} avg={TEAM_AVG.done} max={TEAM_MAX.done} />
            <Stat label="On time" value={p.onTime} avg={TEAM_AVG.onTime} max={100} suffix="%" />
            <Stat label="Days to done" value={p.cycle} avg={TEAM_AVG.cycle} max={TEAM_MAX.cycle} worseHigh />
          </div>

          <div className="an-card-split">
            <div className="an-week">
              <span className="an-h4">Completed per week</span>
              <span className="an-bars" role="img" aria-label={p.name + ', completed per week: ' + p.weeks.join(', ')}>
                {p.weeks.map((n, i) => (
                  <span key={i} className="an-bar-col" style={{ '--v': n / peakWeek, '--d': i }}>
                    <small>{n}</small>
                    <i data-now={i === 7 || undefined} />
                    <em>{i === 7 ? 'Now' : i % 2 === 0 ? WEEK_LABELS[i] : ''}</em>
                  </span>
                ))}
              </span>
            </div>
            <div className="an-step">
              <span className="an-h4">Step in</span>
              <div className="an-actions" role="group" aria-label={'Ways to help ' + p.name.split(' ')[0]}>
                {ACTIONS.map((a) => (
                  <button key={a.id} type="button" className="an-act" aria-pressed={action === a.id} onClick={() => setAction(a.id)}>
                    <Icon name={a.icon} size={15} />{a.label}
                  </button>
                ))}
              </div>
              <div className="an-step-body" key={action + p.id}>
                <StepIn p={p} action={action} />
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}

/** Steps through the people who could use a hand while the view is on screen and untouched. */
export function useTour({ rootRef, reduce, paused, onStep }) {
  const [visible, setVisible] = useState(false);
  const step = useRef(onStep);
  useEffect(() => { step.current = onStep; });
  useEffect(() => {
    const el = rootRef.current;
    if (!el || !('IntersectionObserver' in window)) return undefined;
    const io = new IntersectionObserver(([e]) => setVisible(e.isIntersecting), { threshold: 0.35 });
    io.observe(el);
    return () => io.disconnect();
  }, [rootRef]);
  useEffect(() => {
    if (!visible || reduce || paused) return undefined;
    const t = setInterval(() => step.current(), 5200);
    return () => clearInterval(t);
  }, [visible, reduce, paused]);
  return visible;
}
