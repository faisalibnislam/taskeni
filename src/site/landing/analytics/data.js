/*
 * Sample data for the team analytics section: the showcase workspace's team and boards
 * (convex/devSeed.ts, seedShowAll) with numbers made up for the demo. The rules that turn the
 * numbers into tags and statuses are the app's own (src/app-view/features/home/HomeExtras.jsx):
 * load tags against the team average, board health, WIP "juggling" at 6+, stages grouped by list
 * name across boards with the first list of a board counted as "not started".
 */

// Each person: open, overdue, in progress (wip), done in 30 days, on-time % (30 days), median days
// to done, completed per week for 8 weeks, unanswered @mentions, and what is waiting on them.
export const PEOPLE = [
  {
    id: 'dana', name: 'Dana Fisk', role: 'Owner · Design lead', av: 'DF', color: '#E3A58C', you: true,
    open: 7, overdue: 1, wip: 4, done: 14, onTime: 84, cycle: 4.6, weeks: [2, 1, 2, 3, 3, 4, 3, 4], mentions: 0,
    items: [{ title: 'Fix the password-reset redirect', board: 'Customer support', note: '1 day late', tone: 'late' }],
  },
  {
    id: 'priya', name: 'Priya Nair', role: 'Content lead', av: 'PN', color: '#A9D0D4',
    open: 8, overdue: 3, wip: 4, done: 6, onTime: 58, cycle: 7.9, weeks: [3, 2, 3, 2, 2, 1, 2, 1], mentions: 1,
    items: [
      { title: 'Pricing page FAQ', board: 'Content calendar', note: '2 days late', tone: 'late' },
      { title: 'Q4 newsletter sequence', board: 'Marketing campaigns', note: '1 day late', tone: 'late' },
      { title: 'Write the content lead job post', board: 'Hiring pipeline', note: '1 day late', tone: 'late' },
      { title: 'Pricing page FAQ', board: 'Content calendar', note: '@mention, 2 days', tone: 'mention' },
    ],
  },
  {
    id: 'marco', name: 'Marco Rossi', role: 'Designer', av: 'MR', color: '#C9C3E3',
    open: 11, overdue: 1, wip: 7, done: 9, onTime: 74, cycle: 6.4, weeks: [2, 3, 2, 2, 2, 3, 2, 2], mentions: 0,
    items: [
      { title: 'Designer: onsite loop', board: 'Hiring pipeline', note: '1 day late', tone: 'late' },
      { title: 'Press kit and screenshots', board: 'Product launch', note: 'idle 12 days', tone: 'idle' },
      { title: 'Mobile board: card density', board: 'Design studio', note: 'idle 9 days', tone: 'idle' },
    ],
  },
  {
    id: 'amara', name: 'Amara Okafor', role: 'Product manager', av: 'AO', color: '#F0CDBF',
    open: 5, overdue: 0, wip: 2, done: 7, onTime: 88, cycle: 4.2, weeks: [1, 2, 1, 2, 2, 2, 1, 2], mentions: 0,
    items: [{ title: 'Partner co-marketing brief', board: 'Marketing campaigns', note: 'idle 10 days', tone: 'idle' }],
  },
  {
    id: 'jun', name: 'Jun Watanabe', role: 'Writer', av: 'JW', color: '#E2C680',
    open: 3, overdue: 0, wip: 1, done: 8, onTime: 91, cycle: 3.6, weeks: [2, 1, 2, 2, 2, 2, 2, 2], mentions: 0, items: [],
  },
  {
    id: 'leo', name: 'Leo Park', role: 'Engineer', av: 'LP', color: '#B9D3E6',
    open: 5, overdue: 0, wip: 3, done: 10, onTime: 86, cycle: 4.8, weeks: [2, 3, 2, 3, 2, 3, 2, 3], mentions: 0, items: [],
  },
  {
    id: 'sofia', name: 'Sofia Alvarez', role: 'Support lead', av: 'SA', color: '#EBC1CF',
    open: 6, overdue: 1, wip: 4, done: 12, onTime: 79, cycle: 2.9, weeks: [3, 3, 2, 3, 3, 3, 3, 3], mentions: 0,
    items: [{ title: 'Calendar sync stuck on ‘pending’', board: 'Customer support', note: '1 day late', tone: 'late' }],
  },
  {
    id: 'omar', name: 'Omar Haddad', role: 'Recruiter', av: 'OH', color: '#B4D18E',
    open: 5, overdue: 2, wip: 3, done: 4, onTime: 64, cycle: 9.2, weeks: [1, 1, 2, 1, 1, 1, 1, 1], mentions: 2,
    items: [
      { title: 'Offer letter: product analyst', board: 'Hiring pipeline', note: '2 days late', tone: 'late' },
      { title: 'Senior engineer: portfolio review', board: 'Hiring pipeline', note: '1 day late', tone: 'late' },
      { title: 'Designer: onsite loop', board: 'Hiring pipeline', note: '@mention, 3 days', tone: 'mention' },
    ],
  },
];

export const WEEK_LABELS = ['Aug 25', 'Sep 1', 'Sep 8', 'Sep 15', 'Sep 22', 'Sep 29', 'Oct 6', 'Now'];

const mean = (xs) => xs.reduce((a, b) => a + b, 0) / xs.length;
export const TEAM_AVG = {
  open: mean(PEOPLE.map((p) => p.open)),
  overdue: mean(PEOPLE.map((p) => p.overdue)),
  wip: mean(PEOPLE.map((p) => p.wip)),
  done: mean(PEOPLE.map((p) => p.done)),
  onTime: mean(PEOPLE.map((p) => p.onTime)),
  cycle: mean(PEOPLE.map((p) => p.cycle)),
};
export const TEAM_MAX = {
  open: Math.max(...PEOPLE.map((p) => p.open)),
  overdue: Math.max(...PEOPLE.map((p) => p.overdue)),
  wip: Math.max(...PEOPLE.map((p) => p.wip)),
  done: Math.max(...PEOPLE.map((p) => p.done)),
  onTime: 100,
  cycle: Math.max(...PEOPLE.map((p) => p.cycle)),
};

export const WIP_HIGH = 6;

/** The app's load tag: High load at 1.5× the team average (and 3+ above it), Has room at half (and 2+ below). */
export function loadTag(p, avg = TEAM_AVG.open) {
  if (p.open >= avg * 1.5 && p.open - avg >= 3) return { label: 'High load', tint: 'melon' };
  if (p.open <= avg * 0.5 && avg - p.open >= 2) return { label: 'Has room', tint: 'leaf' };
  return null;
}

/** Why someone could use a hand, from the app's own signals. Empty when all is well. */
export function reasons(p) {
  const out = [];
  if (p.overdue >= 2) out.push(p.overdue + ' overdue');
  const tag = loadTag(p);
  if (tag && tag.label === 'High load') out.push('High load');
  if (p.wip >= WIP_HIGH) out.push('Juggling ' + p.wip);
  if (p.mentions) out.push(p.mentions + (p.mentions === 1 ? ' mention' : ' mentions') + ' waiting');
  return out;
}

// The roster's order is the app's default sort, Most overdue (then most open).
export const ROSTER = PEOPLE.slice().sort((a, b) => b.overdue - a.overdue || b.open - a.open || a.name.localeCompare(b.name));
export const FLAGGED = ROSTER.filter((p) => reasons(p).length).map((p) => p.id);

/* Boards. Health follows the app's rules (boardHealth in HomeExtras.jsx):
     At risk         — 40%+ of open work overdue (2+ tasks), or 3+ overdue with nothing done in 14 days
     Needs attention — anything overdue, open work but nothing done in 14 days, or most open work unassigned
     On track        — everything else
   Stages are each board's lists, in order; the first one is "not started". days = average days
   open tasks have sat in that list. */
export const BOARDS = [
  {
    id: 'cc', name: 'Content calendar', total: 20, open: 8, overdue: 1, done14: 8, weekDone: 4, weekMissed: 1, onTime: [8, 11], created14: 6,
    stages: [['Ideas', 2, 4.5], ['Drafting', 3, 4.5], ['Editing', 2, 3.2], ['Scheduled', 1, 1.5]],
  },
  {
    id: 'cs', name: 'Customer support', total: 15, open: 5, overdue: 2, done14: 9, weekDone: 5, weekMissed: 1, onTime: [6, 9], created14: 5,
    stages: [['New', 1, 1.2], ['Investigating', 3, 6.1], ['Waiting on customer', 1, 9.4]],
  },
  {
    id: 'ds', name: 'Design studio', total: 12, open: 4, overdue: 0, done14: 4, weekDone: 2, weekMissed: 0, onTime: [5, 6], created14: 4,
    stages: [['Backlog', 1, 5], ['In progress', 2, 5.2], ['Review', 1, 6.8]],
  },
  {
    id: 'pl', name: 'Product launch', total: 14, open: 6, overdue: 1, done14: 3, weekDone: 3, weekMissed: 0, onTime: [7, 9], created14: 9,
    stages: [['Plan', 2, 3], ['Build', 3, 4.1], ['Ready', 1, 2]],
  },
  {
    id: 'hp', name: 'Hiring pipeline', total: 10, open: 5, overdue: 2, done14: 1, weekDone: 1, weekMissed: 1, onTime: [3, 5], created14: 5,
    stages: [['Applied', 1, 2.5], ['Screen', 2, 3.5], ['Interview', 1, 5.6], ['Offer', 1, 4]],
  },
  {
    id: 'mc', name: 'Marketing campaigns', total: 11, open: 4, overdue: 0, done14: 5, weekDone: 3, weekMissed: 0, onTime: [5, 6], created14: 3,
    stages: [['Planned', 2, 6.5], ['In progress', 2, 3.4]],
  },
];

export const HEALTH = {
  risk: { label: 'At risk', tint: 'melon', rank: 0 },
  attention: { label: 'Needs attention', tint: 'amber', rank: 1 },
  good: { label: 'On track', tint: 'leaf', rank: 2 },
};

export function healthOf(b) {
  const share = b.open ? b.overdue / b.open : 0;
  const status = (b.overdue >= 2 && share >= 0.4) || (b.overdue >= 3 && !b.done14) ? 'risk'
    : b.overdue || (b.open && !b.done14) ? 'attention' : 'good';
  const why = [];
  if (b.overdue) why.push(b.overdue + ' of ' + b.open + ' open ' + (b.overdue === 1 ? 'is' : 'are') + ' overdue');
  if (b.done14) why.push(b.done14 + ' done in 14 days');
  else if (b.open) why.push('nothing done in 14 days');
  if (!b.overdue) why.push('nothing overdue');
  return { status, why };
}

/** Open tasks idle (no update or comment) for 7+ days. */
export const STUCK = [
  { title: 'September product notes', board: 'cc', idle: 13 },
  { title: 'Press kit and screenshots', board: 'pl', idle: 12 },
  { title: 'Partner co-marketing brief', board: 'mc', idle: 10 },
  { title: 'Mobile board: card density', board: 'ds', idle: 9 },
  { title: 'Refund request: Acme yearly plan', board: 'cs', idle: 8 },
  { title: 'Write the content lead job post', board: 'hp', idle: 7 },
];

// Completions by weekday over 8 weeks — team-wide only, never per person.
export const WEEKDAYS = [['Mon', 30], ['Tue', 27], ['Wed', 28], ['Thu', 25], ['Fri', 21], ['Sat', 3], ['Sun', 2]];

/* A bigger team for the "3 to 1,000" demo: the real eight, then names from the load-test seed's
   lists, with steady pseudo-random numbers so server and browser agree. */
const FIRST = ['Ava', 'Ben', 'Chloe', 'Dev', 'Ella', 'Femi', 'Grace', 'Hugo', 'Isla', 'Jon', 'Kai', 'Lena', 'Mo', 'Nia', 'Omar', 'Pia', 'Quinn', 'Rosa', 'Sam', 'Tara', 'Uma', 'Vik', 'Wen', 'Xan', 'Yara', 'Zed'];
const LAST = ['Ahmed', 'Brooks', 'Chen', 'Diaz', 'Evans', 'Fischer', 'Garcia', 'Hughes', 'Ito', 'Jones', 'Khan', 'Lopez', 'Moreau', 'Novak', 'Okafor', 'Patel', 'Quist', 'Rossi', 'Silva', 'Tanaka',
  'Adeyemi', 'Berg', 'Costa', 'Dubois', 'Eriksen', 'Ferreira', 'Gupta', 'Hansen', 'Ibrahim', 'Jensen', 'Kowalski', 'Larsen', 'Mensah', 'Nguyen', 'Olsen', 'Pereira', 'Reyes', 'Sato', 'Torres', 'Varga'];
const TINTS = ['#E3A58C', '#A9D0D4', '#C9C3E3', '#B4D18E', '#E2C680', '#F0CDBF', '#B9D3E6', '#EBC1CF'];

function rng(seed) {
  let s = seed >>> 0;
  return () => {
    s = (s + 0x6D2B79F5) >>> 0;
    let t = s;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

export function bigTeam(n) {
  const out = PEOPLE.slice(0, Math.min(n, PEOPLE.length)).map((p) => ({ id: p.id, name: p.name, av: p.av, color: p.color, open: p.open, overdue: p.overdue, done: p.done }));
  const r = rng(77 + n);
  for (let i = out.length; i < n; i++) {
    const f = FIRST[i % FIRST.length];
    const l = LAST[Math.floor(i / FIRST.length) % LAST.length];
    const open = Math.floor(r() * 12);
    const overdue = r() < 0.7 ? 0 : Math.min(open, 1 + Math.floor(r() * 4));
    out.push({ id: 'p' + i, name: f + ' ' + l, av: f[0] + l[0], color: TINTS[i % TINTS.length], open, overdue, done: Math.floor(r() * 22) });
  }
  return out;
}

export const SORTS = [
  { value: 'overdue', label: 'Most overdue', cmp: (a, b) => b.overdue - a.overdue || b.open - a.open || a.name.localeCompare(b.name) },
  { value: 'open', label: 'Most open', cmp: (a, b) => b.open - a.open || b.overdue - a.overdue },
  { value: 'done', label: 'Most done', cmp: (a, b) => b.done - a.done || a.name.localeCompare(b.name) },
  { value: 'name', label: 'Name', cmp: (a, b) => a.name.localeCompare(b.name) },
];
