/*
 * Sample data for the "work gets lost between tools" story. Everything here is drawn from what the
 * product really does (see the notes on each scrap); the people, boards and tasks are the landing
 * page's sample workspace, Taskeni Team. The story is pinned to Monday 19 October 2026 so the
 * server and the browser render the same dates.
 */
import { parseQuickAdd } from '@/shared/quickAdd';

export const TODAY = '2026-10-19';

export const PEOPLE = { DF: 'Dana Fisk', PR: 'Priya Raman', MR: 'Marco Ruiz', AC: 'Amara Cole', JW: 'Jun Wei' };

/* ───────── dates (UTC-safe, on YYYY-MM-DD strings) ───────── */

const DAY = 86400000;
const WD = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const MO = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const toDays = (iso) => { const [y, m, d] = iso.split('-').map(Number); return Date.UTC(y, m - 1, d) / DAY; };
const fromDays = (n) => {
  const dt = new Date(n * DAY);
  return `${dt.getUTCFullYear()}-${String(dt.getUTCMonth() + 1).padStart(2, '0')}-${String(dt.getUTCDate()).padStart(2, '0')}`;
};
const parts = (iso) => { const dt = new Date(toDays(iso) * DAY); return { wd: dt.getUTCDay(), mo: dt.getUTCMonth(), d: dt.getUTCDate() }; };

export const addDays = (iso, n) => fromDays(toDays(iso) + n);
export const daysBetween = (a, b) => toDays(b) - toDays(a);
/** "Fri, Oct 23", the way quick add and the app write a date. */
export const longDate = (iso) => { const p = parts(iso); return `${WD[p.wd]}, ${MO[p.mo]} ${p.d}`; };
export const shortDate = (iso) => { const p = parts(iso); return `${MO[p.mo]} ${p.d}`; };
export const dayNum = (iso) => parts(iso).d;
export const weekday = (iso) => WD[parts(iso).wd];

/** The overdue wording Home uses (src/app-view/features/home/HomeExtras.jsx). */
export const lateLabel = (iso) => { const n = daysBetween(iso, TODAY); return n === 1 ? '1 day late' : `${n} days late`; };

/* ───────── quick add, parsed by the app's own parser (src/shared/quickAdd.ts) ───────── */

const MEMBERS = Object.entries(PEOPLE).map(([id, name]) => ({ id, name }));
const LABELS = [{ id: 'launch', name: 'launch' }, { id: 'bug', name: 'bug' }];
export const QA_LINE = 'Write the launch brief fri 3pm !high @marco #launch';
export const QA = parseQuickAdd(QA_LINE, { today: TODAY, members: MEMBERS, labels: LABELS });
const QA_TIME = QA.tokens.find((t) => t.kind === 'time');

/* ───────── the scraps: work sitting in other tools ───────── */

/*
 * fly: the parts of the board each scrap turns into (their data-flip ids).
 * Grounding:
 *   chat   → quick add in plain words (src/shared/quickAdd.ts)
 *   email  → email to task: subject → title (Re:/Fwd: dropped), text → description, files kept (convex/inbound.ts)
 *   slack  → the "Create task in Taskeni" message shortcut, with a link back (convex/slack.ts)
 *   github → a task key in a PR's branch, title or description links the PR to that task (convex/github.ts)
 *   sheet  → CSV import into one board (src/shared/csv.ts)
 *   notes  → Keni AI notes into tasks: action items with owners and dates, reviewed first (features/ai.ts)
 *   trello → Import from Trello: a board's JSON export becomes a new board (src/app-view/importers/trello.js)
 */
export const SCRAPS = [
  { id: 'chat', tool: 'Team chat', icon: 'message-square', tint: 'blue', x: 0, y: 0, r: -2.5, fly: ['qa'], landed: 'In Taskeni as TSK-62',
    how: 'Quick add', note: 'Date, time, priority, person and label are picked out as you type. The rest is the title.' },
  { id: 'email', tool: 'Email', icon: 'mail', tint: 'amber', x: 51, y: 3.5, r: 2, fly: ['em'], landed: 'In Taskeni as TSK-63',
    how: 'Email to task', note: 'Forwarded to the board’s own address: the subject is the title, “Fwd:” dropped, and the PDF is a file.' },
  { id: 'slack', tool: 'Slack', icon: '#', tint: 'lilac', x: 3, y: 24, r: 1.5, fly: ['sl'], landed: 'In Taskeni as TSK-64',
    how: 'Slack', note: 'The Create task in Taskeni shortcut filed the message, with a link back to it.' },
  { id: 'github', tool: 'GitHub', icon: 'git-pull-request', tint: 'sage', x: 50, y: 28.5, r: -1.5, fly: ['pr'], landed: 'Linked to TSK-61',
    how: 'GitHub', note: 'The branch names TSK-61, so pull request #214 shows on that task with its state.' },
  { id: 'sheet', tool: 'Spreadsheet', icon: 'table-2', tint: 'leaf', x: 6, y: 80, r: -1, fly: ['cs'], landed: 'In Taskeni as TSK-65',
    how: 'CSV import', note: 'The row came in with its owner, due date and list. It was already late.' },
  { id: 'notes', tool: 'Docs', icon: 'file-text', tint: 'lilac', x: 51, y: 54, r: 2.5, fly: ['n1', 'n2'], landed: 'In Taskeni as TSK-66, TSK-67',
    how: 'Keni AI', note: 'Notes into tasks found two action items with owners and dates. You tick what gets created.' },
  { id: 'trello', tool: 'Trello', icon: 'columns-3', tint: 'blue', x: 1, y: 49, r: -2, fly: ['trello'], landed: 'Now the Press kit board',
    how: 'Import from Trello', note: 'The Press kit board came over with its lists, checklists, labels and due dates.' },
];
export const SCRAP_BY = Object.fromEntries(SCRAPS.map((s) => [s.id, s]));
export const SCRAP_IDS = SCRAPS.map((s) => s.id);

/* ───────── the story's four steps (the old "why projects slip" columns ride along, struck out) ───────── */

export const STEPS = [
  { n: '01', title: 'Pull it in', line: 'Chat, email, Slack, notes and old boards become tasks.', was: 'Tasks spread over five tools' },
  { n: '02', title: 'See the plan', line: 'The same tasks as a board, list, table, calendar or timeline.', was: 'Deadlines nobody can see' },
  { n: '03', title: 'Let it run', line: 'Rules, reminders and merged pull requests move work along.', was: 'Routine moves done by hand' },
  { n: '04', title: 'Know the status', line: 'Home shows what’s late and why, without asking anyone.', was: 'Chasing updates every Friday' },
];

export const VIEWS = [
  { id: 'board', name: 'Board', icon: 'columns-3', line: 'Cards in lists, moved by dragging.' },
  { id: 'list', name: 'List', icon: 'list', line: 'Rows grouped by list, sorted by date.' },
  { id: 'table', name: 'Table', icon: 'table-2', line: 'One row per task, one column per field.' },
  { id: 'calendar', name: 'Calendar', icon: 'calendar', line: 'Every task on its due date.' },
  { id: 'timeline', name: 'Timeline', icon: 'calendar-days', line: 'Four weeks, start to due, today marked.' },
];
export const VIEW_IDS = VIEWS.map((v) => v.id);

export const LISTS = [['todo', 'To do'], ['doing', 'In progress'], ['review', 'Review'], ['done', 'Done']];
export const LIST_NAME = Object.fromEntries(LISTS);

/* What happens in step three, one beat at a time (convex/lib/automations.ts, convex/github.ts, reminders). */
export const PHASE_NOTES = [
  null,
  { how: 'Board', note: 'Marco moved Write the launch brief to Review.' },
  { how: 'Rule: Review handoff', note: 'Assigned Priya Raman and set the due date to 2 days from now.' },
  { how: 'GitHub', note: 'Pull request #214 merged, so TSK-61 moved to Done.' },
  { how: 'Reminder', note: 'Draft the pricing FAQ is due tomorrow. Amara got a nudge.' },
];

/* ───────── the Product launch board, given what's been pulled in and how far step three got ───────── */

/**
 * @param {string[]} pulled scrap ids, in the order they arrived
 * @param {number} phase 0 nothing yet · 1 moved to Review · 2 rule ran · 3 PR merged · 4 reminder sent
 */
export function buildTasks(pulled, phase) {
  const has = (id) => pulled.includes(id);
  const at = (id) => pulled.indexOf(id) + 10; // arrivals sit under the cards already there
  const tasks = [
    { id: 't61', key: 'TSK-61', title: 'Fix the sign-up redirect', list: phase >= 3 ? 'done' : 'doing', done: phase >= 3, who: ['DF'], labels: ['bug'], start: '2026-10-13', due: '2026-10-20', pr: has('github') ? (phase >= 3 ? 'Merged' : 'Open') : null, order: phase >= 3 ? 50 : 0 },
    { id: 't55', key: 'TSK-55', title: 'Agree on the launch goal', list: 'done', done: true, who: ['AC'], labels: ['launch'], start: '2026-10-08', due: '2026-10-14', order: 0 },
  ];
  if (has('chat')) {
    tasks.push({ id: 'qa', key: 'TSK-62', title: QA.title, list: phase >= 1 ? 'review' : 'todo', who: phase >= 2 ? ['MR', 'PR'] : ['MR'], priority: 'High', labels: ['launch'],
      start: TODAY, due: phase >= 2 ? addDays(TODAY, 2) : QA.dueDate, time: QA_TIME ? QA_TIME.display : null, via: 'chat', order: at('chat') });
  }
  if (has('email')) tasks.push({ id: 'em', key: 'TSK-63', title: 'Confirm the venue for launch day', list: 'todo', who: [], labels: [], files: 1, via: 'email', order: at('email') });
  if (has('slack')) tasks.push({ id: 'sl', key: 'TSK-64', title: 'Pricing page still shows the old plan names', list: 'todo', who: [], labels: [], via: 'slack', order: at('slack') });
  if (has('sheet')) tasks.push({ id: 'cs', key: 'TSK-65', title: 'Send the launch email', list: 'doing', who: ['MR'], labels: [], start: '2026-10-09', due: '2026-10-16', via: 'sheet', order: at('sheet') });
  if (has('notes')) {
    tasks.push({ id: 'n1', key: 'TSK-66', title: 'Draft the pricing FAQ', list: 'todo', who: ['AC'], labels: ['launch'], start: TODAY, due: '2026-10-20', via: 'notes', order: at('notes') });
    tasks.push({ id: 'n2', key: 'TSK-67', title: 'Book the launch photographer', list: 'todo', who: ['JW'], labels: [], start: TODAY, due: TODAY, via: 'notes', order: at('notes') + 0.5 });
  }
  return tasks.sort((a, b) => a.order - b.order);
}

/** How a due date reads on a card: overdue, today, or the date. */
export function dueState(t) {
  if (!t.due) return null;
  if (!t.done && t.due < TODAY) return { tint: 'melon', text: shortDate(t.due), late: true };
  if (t.due === TODAY) return { tint: 'amber', text: 'Today' };
  return { tint: 'sage', text: longDate(t.due) };
}
