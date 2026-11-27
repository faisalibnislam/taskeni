/*
 * Sample numbers for the Team monitoring mock (TeamScreen.jsx), with the home page's sample team
 * (./data.js PEOPLE). Every number is made up. Every kind of number is one the real page
 * (src/app-view/features/team) shows, worked out with the same rules (src/shared/team.ts):
 *   - bands: Doing great = 90% or more on time and nothing overdue now; Needs support = under 60%
 *     on time or 3 or more overdue now; On track in between.
 *   - high load: at least 1.5x the team's average open tasks, and 3 more (convex/team.ts alerts).
 *   - board health: At risk, Needs attention, On track (Boards tab).
 * The numbers agree with each other: open tasks per person add up to the people × boards grid,
 * blocked work matches the Today tab's count, and so on.
 */
import { PEOPLE } from './data';

export const ORDER = ['DF', 'PR', 'MR', 'AC', 'JW'];
export const first = (w) => PEOPLE[w].name.split(' ')[0];

export const PERIODS = [
  { days: 30, label: '30 days' },
  { days: 90, label: '90 days' },
  { days: 182, label: '6 months' },
  { days: 365, label: '1 year' },
];
export const periodLabel = (days) => (PERIODS.find((p) => p.days === days) || PERIODS[0]).label;

export const BANDS = {
  great: { label: 'Doing great', rule: '90% or more on time, and nothing overdue now' },
  track: { label: 'On track', rule: 'Between the other two' },
  support: { label: 'Needs support', rule: 'Under 60% on time, or 3 or more overdue now' },
};

/** What's true now, whatever the period: open, overdue and blocked tasks, and a job title. */
const NOW = {
  DF: { title: 'Engineering', open: 4, overdue: 0, blocked: 0 },
  PR: { title: 'Design', open: 6, overdue: 1, blocked: 0 },
  MR: { title: 'Marketing', open: 11, overdue: 4, blocked: 2 },
  AC: { title: 'Design', open: 5, overdue: 0, blocked: 1 },
  JW: { title: 'Content', open: 4, overdue: 0, blocked: 0 },
};
export const TEAM_AVG_OPEN = ORDER.reduce((s, w) => s + NOW[w].open, 0) / ORDER.length; // 6

/** Tasks due in the period and how many were finished on time; logged and estimated minutes. */
const PERIOD = {
  30: { DF: [24, 23, 31, 32], PR: [18, 15, 26, 30], MR: [13, 7, 38, 27], AC: [15, 14, 22, 24], JW: [12, 10, 18, 20] },
  90: { DF: [70, 66, 92, 95], PR: [52, 45, 74, 86], MR: [41, 27, 108, 80], AC: [44, 38, 63, 70], JW: [36, 32, 52, 58] },
  182: { DF: [138, 129, 180, 186], PR: [101, 90, 150, 170], MR: [80, 56, 214, 160], AC: [85, 76, 126, 140], JW: [70, 64, 104, 116] },
  365: { DF: [270, 251, 350, 362], PR: [196, 178, 296, 330], MR: [150, 108, 420, 310], AC: [160, 146, 248, 270], JW: [120, 108, 204, 226] },
};

/** One person's record for a period, shaped like the app's PersonRecord. */
export function recordOf(w, days) {
  const [due, onTime, loggedH, estH] = PERIOD[days][w];
  const n = NOW[w];
  const rate = onTime / due;
  const band = rate < 0.6 || n.overdue >= 3 ? 'support' : rate >= 0.9 && n.overdue === 0 ? 'great' : 'track';
  const late = due - onTime - n.overdue;
  return {
    who: w, title: n.title, band, due, onTime, rate, late, missed: n.overdue, done: onTime + late,
    overdueNow: n.overdue, open: n.open, blocked: n.blocked, logged: loggedH * 60, estimated: estH * 60,
    high: n.open >= TEAM_AVG_OPEN * 1.5 && n.open - TEAM_AVG_OPEN >= 3,
  };
}

export const recordsFor = (days) => ORDER.map((w) => recordOf(w, days));

/** "96% on time · nothing overdue", as bandReason() in src/shared/team.ts. */
export function bandReason(r) {
  return Math.round(r.rate * 100) + '% on time · ' + (r.overdueNow ? r.overdueNow + ' overdue now' : 'nothing overdue');
}

export const fmtMin = (m) => (m >= 60 ? Math.round((m / 60) * 10) / 10 + 'h' : m + 'm');

/* ───────── Today ───────── */

export const SINCE = 'Yesterday';

/** The standup, sorted like the app: most blocked, then most overdue. */
export const STANDUP = [
  { who: 'MR', done: ['Onboarding emails'], today: ['App Store description', 'Digest email copy', 'Launch email'], blocked: ['Press kit', 'Partner newsletter'], overdue: 4 },
  { who: 'AC', done: ['Mac menu bar icons'], today: ['Pricing page table'], blocked: ['Help center search'], overdue: 0 },
  { who: 'PR', done: ['Hero animation'], today: ['App Store screenshots'], blocked: [], overdue: 1 },
  { who: 'DF', done: ['Reset link lands on sign-in', 'Billing page copy'], today: ['Q1 roadmap draft'], blocked: [], overdue: 0 },
  { who: 'JW', done: ['Release notes draft'], today: [], blocked: [], overdue: 0 },
];
export const BLOCKED_COUNT = STANDUP.reduce((s, r) => s + r.blocked.length, 0); // 3

/** Tasks due on each of the next 14 days (index 0 = today). */
export const DEADLINES = [5, 2, 3, 0, 0, 4, 1, 2, 3, 1, 0, 0, 2, 1];
export const DOW = ['Th', 'Fr', 'Sa', 'Su', 'Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su', 'Mo', 'Tu', 'We'];

export const STUCK = [
  { title: 'Press kit', who: 'MR', detail: 'Waiting on Launch photos', board: 'Website relaunch' },
  { title: 'Partner newsletter', who: 'MR', detail: 'Waiting on Press kit', board: 'Content calendar' },
  { title: 'Help center search', who: 'AC', detail: 'Waiting on Search API', board: 'Website relaunch' },
];

/* ───────── Boards ───────── */

export const BOARDS = [
  { id: 'web', name: 'Website relaunch', color: '#E3A58C', status: 'risk', open: 13, overdue: 4, done14: 9, blocked: 2, review: 1, none: 1 },
  { id: 'content', name: 'Content calendar', color: '#E2C680', status: 'attention', open: 8, overdue: 1, done14: 6, blocked: 1, review: 1, none: 0 },
  { id: 'mobile', name: 'Mobile app 1.4', color: '#A9D0D4', status: 'good', open: 7, overdue: 0, done14: 11, blocked: 0, review: 0, none: 1 },
  { id: 'acme', name: 'Client: Acme', color: '#B4D18E', status: 'good', open: 4, overdue: 0, done14: 5, blocked: 0, review: 0, none: 0 },
];
export const HEALTH = { risk: 'At risk', attention: 'Needs attention', good: 'On track' };
export const AT_RISK = BOARDS.filter((b) => b.status === 'risk').length;

/** Open tasks per person per board [open, overdue], in BOARDS order. Rows add up to each person's open. */
export const GRID = {
  DF: [[2, 0], [0, 0], [2, 0], [0, 0]],
  PR: [[3, 1], [1, 0], [2, 0], [0, 0]],
  MR: [[5, 3], [4, 1], [0, 0], [2, 0]],
  AC: [[2, 0], [0, 0], [2, 0], [1, 0]],
  JW: [[0, 0], [3, 0], [0, 0], [1, 0]],
};

/* ───────── One person's page (Marco's open work) ───────── */

export const OPEN_WORK = {
  MR: [
    { title: 'App Store description', key: 'TSK-131', board: 'Website relaunch', due: '3 days late', late: true },
    { title: 'Launch email', key: 'TSK-140', board: 'Website relaunch', due: '2 days late', late: true },
    { title: 'Partner newsletter', key: 'TSK-92', board: 'Content calendar', due: '1 day late', late: true },
    { title: 'Digest email copy', key: 'TSK-144', board: 'Website relaunch', due: 'Today' },
  ],
};

/** A small person view for everyone else: what they finished, what's next. */
export function openWorkOf(w) {
  if (OPEN_WORK[w]) return OPEN_WORK[w];
  const s = STANDUP.find((x) => x.who === w);
  const t = s.today.concat(s.blocked).slice(0, 3);
  return t.map((title, i) => ({ title, key: 'TSK-' + (150 + i * 7 + w.charCodeAt(0)), board: i % 2 ? 'Mobile app 1.4' : 'Website relaunch', due: i ? 'Fri' : 'Today' }));
}

/* ───────── Keni AI's briefing, from the numbers above ───────── */

export function briefing(days) {
  const recs = recordsFor(days);
  const mr = recs.find((r) => r.who === 'MR');
  const p = periodLabel(days);
  const least = recs.filter((r) => r.open === Math.min(...recs.map((x) => x.open))).map((r) => first(r.who));
  return [
    { text: `Marco needs support: ${Math.round(mr.rate * 100)}% on time over ${p}, ${mr.overdueNow} overdue now and ${mr.blocked} blocked.`, refs: ['Marco'] },
    { text: 'Website relaunch is at risk: 4 of 13 open tasks are overdue, 3 of them Marco’s.', refs: ['Website relaunch'] },
    { text: `Marco has ${mr.open} open tasks against a team average of ${TEAM_AVG_OPEN}. ${least.join(' and ')} have ${Math.min(...recs.map((x) => x.open))} each, so start by moving one of his overdue tasks.`, refs: least },
  ];
}

/** The overload alert, worded like convex/team.ts. */
export const ALERT = { who: 'MR', text: `has a high load: ${NOW.MR.open} open tasks (the team averages ${TEAM_AVG_OPEN})` };
