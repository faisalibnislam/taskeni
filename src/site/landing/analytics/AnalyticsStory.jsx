'use client';

/* The team analytics section (for admins). */
import { Icon } from '@/site/ui';
import { AnalyticsPicture } from '../sections';

/* ───────── team analytics ───────── */

const ANA_POINTS = [
  ['Board health, with the reasons', 'Every board is On track, Needs attention or At risk, and says why.'],
  ['Pace and backlog', 'Tasks finished per week, days from created to done, and whether the backlog is growing.'],
  ['Where work waits', 'The stages where tasks sit longest, across every board.'],
  ['On-time rate', 'How much lands by its due date, by board or by person.'],
  ['Person scorecards', 'Each person against the team average. Admins see everyone; members see their own.'],
  ['Early warnings', 'People juggling too much, mentions with no reply, boards growing faster than they finish.'],
  ['Filter by board', 'Look at one team’s boards, or the whole workspace.'],
  ['From 3 people to 1,000', 'Short lists with View all, search and sort, so big teams stay readable.'],
];

export function AnalyticsStory() {
  return (
    <section className="lp-sec" data-field="page" aria-labelledby="lp-ana-h">
      <div className="lp-wrap">
        <div className="lp-ana-head">
          <div data-rise="">
            <p className="lp-label">Team analytics</p>
            <h2 id="lp-ana-h" className="lp-h2">See how the team is really doing</h2>
          </div>
          <p className="lp-lead" data-rise="" style={{ '--i': 1 }}>Home turns the tasks you already track into answers: which boards are slipping and why, how fast work moves, where it waits, and who could use a hand. Every number opens the tasks behind it.</p>
        </div>
        <div className="lp-ana-pic" aria-hidden="true" data-ui="" data-rise="" style={{ '--i': 2 }}>
          <AnalyticsPicture />
        </div>
        <div className="lp-ana-points">
          {ANA_POINTS.map(([title, body], i) => (
            <div key={title} data-rise="" style={{ '--i': (i % 4) + 1 }}>
              <Icon name="circle-check" size={18} color="#4F6A2E" />
              <h3>{title}</h3>
              <p className="lp-body">{body}</p>
            </div>
          ))}
        </div>
      </div>
    </section>
  );
}

