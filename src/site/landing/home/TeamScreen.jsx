/*
 * The app's Team monitoring page (src/app-view/features/team), drawn with the home page's sample
 * team. Every number is made up; every kind of number is one the real page shows. Used on the home
 * page and on /features/team-monitoring. Styles: ./team.css.
 */
import { Icon } from '@/site/ui';
import { PEOPLE } from './data';
import './team.css';

const Av = ({ w }) => (
  <span className="hm-av" style={{ background: PEOPLE[w].bg }} title={PEOPLE[w].name}>{w}
    {/* eslint-disable-next-line @next/next/no-img-element */}
    <img src={PEOPLE[w].photo} alt="" loading="lazy" />
  </span>
);

const TEAM_ROWS = [
  { who: 'DF', band: 'great', onTime: 96, overdue: 0, blocked: 0, logged: 31, est: 32 },
  { who: 'PR', band: 'track', onTime: 88, overdue: 1, blocked: 0, logged: 26, est: 30 },
  { who: 'MR', band: 'support', onTime: 54, overdue: 4, blocked: 2, logged: 38, est: 28 },
  { who: 'AC', band: 'track', onTime: 82, overdue: 1, blocked: 1, logged: 22, est: 24 },
  { who: 'JW', band: 'track', onTime: 79, overdue: 2, blocked: 0, logged: 18, est: 20 },
];
const BAND = { great: ['Doing great', 'green'], track: ['On track', 'blue'], support: ['Needs support', 'red'] };

export function TeamScreen() {
  const counts = { support: 0, track: 0, great: 0 };
  TEAM_ROWS.forEach((r) => { counts[r.band] += 1; });
  return (
    <div className="hm-tm" role="img" aria-label="Taskeni's Team monitoring page: five people sorted into Needs support, On track and Doing great, with on-time rate, overdue and blocked tasks, and hours logged against estimates">
      <div className="hm-tm-top">
        <b>Team monitoring</b>
        <span className="hm-tm-seg"><i data-on="">30 days</i><i>90 days</i><i>6 months</i><i>1 year</i></span>
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <span className="hm-tm-brief"><img src="/brand/keni-ai-mark.svg" alt="" width={14} height={14} />Brief me</span>
      </div>
      <div className="hm-tm-tabs"><i data-on="">Overview</i><i>Today</i><i>Boards</i><i>Insights</i></div>
      <div className="hm-tm-bands">
        {['support', 'track', 'great'].map((b) => (
          <div key={b} className="hm-tm-band" data-band={b}><span>{BAND[b][0]}</span><b>{counts[b]}</b></div>
        ))}
      </div>
      <div className="hm-tm-table">
        <div className="hm-tm-row hm-tm-head"><span>Person</span><span>On time</span><span>Overdue</span><span>Blocked</span><span>Hours</span></div>
        {TEAM_ROWS.map((r) => {
          const p = PEOPLE[r.who];
          const over = r.logged > r.est;
          return (
            <div key={r.who} className="hm-tm-row" data-band={r.band}>
              <span className="hm-tm-who"><Av w={r.who} /><span><b>{p.name}</b><em data-band={r.band}>{BAND[r.band][0]}</em></span></span>
              <span className="hm-tm-num"><b>{r.onTime}%</b><i><i style={{ width: `${r.onTime}%` }} /></i></span>
              <span className="hm-tm-num" data-bad={r.overdue > 2 ? '' : undefined}><b>{r.overdue}</b></span>
              <span className="hm-tm-num" data-bad={r.blocked > 1 ? '' : undefined}><b>{r.blocked}</b></span>
              <span className="hm-tm-num" data-bad={over ? '' : undefined}><b>{r.logged}h</b><small>/ {r.est}h</small></span>
            </div>
          );
        })}
      </div>
      <div className="hm-tm-alert">
        <Icon name="triangle-alert" size={15} />
        <span><b>Marco Ruiz is at high load.</b> 9 open tasks, 1.8× the team average.</span>
        <span className="hm-tm-acts"><i>Reassign</i><i>Nudge</i></span>
      </div>
    </div>
  );
}

