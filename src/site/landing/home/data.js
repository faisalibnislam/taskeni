/*
 * Sample content for the home page's product mocks. Every name, task and number here is made up
 * to show the UI; none of it is a customer, a user count or a claim.
 */

/* Same sample team as the Keni AI band (../keni/data.js). Photos: stock headshots, names made up. */
export const PEOPLE = {
  DF: { name: 'Dana Fisk', bg: '#E3A58C', photo: '/brand/people/person-1.jpg' },
  PR: { name: 'Priya Raman', bg: '#A9D0D4', photo: '/brand/people/person-2.jpg' },
  MR: { name: 'Marco Ruiz', bg: '#C9C3E3', photo: '/brand/people/person-3.jpg' },
  AC: { name: 'Amara Cole', bg: '#B4D18E', photo: '/brand/people/person-4.jpg' },
  JW: { name: 'Jun Wei', bg: '#E2C680', photo: '/brand/people/person-5.jpg' },
};

/** The hero board: "Website relaunch". */
export const HERO_COLUMNS = [
  {
    name: 'To do', count: 4, cards: [
      { title: 'App Store description', label: ['Marketing', 'peach'], due: 'Nov 12', who: ['MR'] },
      { title: 'Pricing page table', label: ['Design', 'lavender'], due: 'Nov 14', who: ['AC'], check: '0/3' },
      { title: 'Digest email copy', label: ['Content', 'yellow'], who: ['JW'] },
    ],
  },
  {
    name: 'Doing', count: 2, cards: [
      { title: 'Hero animation', label: ['Design', 'lavender'], due: 'Nov 8', who: ['PR', 'AC'], check: '2/4', mover: true },
      { title: 'Reset link lands on sign-in', key: 'TSK-128', label: ['Bug', 'red'], who: ['DF'], pr: '#412 open' },
    ],
  },
  {
    name: 'Review', count: 1, cards: [
      { title: 'Changelog for 1.3', label: ['Docs', 'blue'], due: 'Today', who: ['JW'], comments: 3 },
    ],
  },
  {
    name: 'Done', count: 12, done: true, cards: [
      { title: 'Onboarding emails', label: ['Content', 'yellow'], who: ['MR'] },
      { title: 'Mac menu bar icons', label: ['Design', 'lavender'], who: ['AC'] },
    ],
  },
];

/** iPhone Home. */
export const PHONE_HOME = [
  { group: 'Overdue', items: [{ title: 'Send Q4 invoice', meta: 'Yesterday · Finance', late: true }] },
  { group: 'Today', items: [{ title: 'Review hero animation', meta: 'Website relaunch', checkable: true }, { title: 'Standup notes', meta: '10:00 · Team' }, { title: 'Reply to Acme brief', meta: 'Clients' }] },
  { group: 'Next 7 days', items: [{ title: 'App Store screenshots', meta: 'Mon · Launch' }, { title: 'Pricing page table', meta: 'Fri · Website relaunch' }] },
];

export const VIEWS = ['Board', 'List', 'Table', 'Calendar', 'Timeline'];

export const ROWS = [
  { title: 'Hero animation', list: 'Doing', who: 'PR', due: 'Nov 8', est: '6h', logged: '4h', prio: 'High' },
  { title: 'Reset link lands on sign-in', list: 'Doing', who: 'DF', due: 'Nov 7', est: '3h', logged: '2.5h', prio: 'Urgent' },
  { title: 'Changelog for 1.3', list: 'Review', who: 'JW', due: 'Nov 6', est: '2h', logged: '2h', prio: 'Medium' },
  { title: 'App Store description', list: 'To do', who: 'MR', due: 'Nov 12', est: '3h', logged: '—', prio: 'Medium' },
  { title: 'Pricing page table', list: 'To do', who: 'AC', due: 'Nov 14', est: '5h', logged: '—', prio: 'Low' },
];

/** Built-in features (the Power-Up set). `plan` marks the paid ones. */
export const BUILT_IN = [
  { key: 'stale', icon: 'clock', name: 'Stale-work signals', body: 'See how long a task has sat in a column. Idle cards fade and get a chip.' },
  { key: 'snooze', icon: 'moon', name: 'Snooze', body: 'Hide a task until Monday. It comes back with a note in your Inbox.' },
  { key: 'totals', icon: 'sigma', name: 'Number totals', body: 'Sum or average estimates, logged time or any number field on every list.' },
  { key: 'rollup', icon: 'list', name: 'Subtask roll-ups', body: 'Parent tasks add up their subtasks: count, hours and progress.' },
  { key: 'formula', icon: 'calculator', name: 'Formula fields', body: 'Hours × Rate on every card, worked out for you.', plan: 'Pro' },
  { key: 'guide', icon: 'book-open', name: 'Board guide', body: 'A short how-we-work page per board, with a list and label legend.' },
  { key: 'multi', icon: 'copy-plus', name: 'One task, several boards', body: 'Put the same task in another team’s column. One task, no copies.', plan: 'Pro' },
  { key: 'votes', icon: 'thumbs-up', name: 'Votes', body: 'Let people vote on tasks, and on your public request form.' },
  { key: 'lanes', icon: 'rows-3', name: 'Swimlanes', body: 'Group board rows by assignee, priority, label or a dropdown field.' },
  { key: 'timesheets', icon: 'table-2', name: 'Timesheets', body: 'People by days for a week, estimate against actual, billable time.', plan: 'Pro' },
  { key: 'backups', icon: 'archive', name: 'Nightly backups', body: 'Kept 30 days, with restore. Full JSON export is on every plan.', plan: 'Business' },
];

/** Where work comes from, in the order the inbox column fills. */
export const INFLOW = [
  { icon: 'file-text', source: 'Request form', title: 'Logo files for the Berlin event', meta: 'From a visitor · no account', tint: 'peach' },
  { icon: 'mail', source: 'Email', title: 'Re: Contract renewal, needs a reply', meta: 'Forwarded by Dana · 1 file', tint: 'blue' },
  { icon: 'message-square', source: 'Slack', title: 'Checkout button overlaps on iPad', meta: '#support · filed by Priya', tint: 'lavender' },
  { icon: 'git-pull-request', source: 'GitHub', title: 'TSK-128 · PR #412 merged', meta: 'Moved to Done', tint: 'green' },
  { icon: 'bot', source: 'MCP', title: 'Draft release notes for 1.3', meta: 'Created from Claude', tint: 'yellow' },
];

/** The Mac menu bar's Today tab. */
export const MENU_TODAY = [
  { title: 'Review hero animation', board: 'Website relaunch', time: '' },
  { title: 'Standup notes', board: 'Team', time: '10:00' },
  { title: 'Reply to Acme brief', board: 'Clients', time: '' },
];

export const QUICK_ADD = 'Send invoice to Acme tomorrow 3pm #finance';

export const DIGEST = [
  { group: 'Overdue', rows: [['Send Q4 invoice', 'Finance · 1 day late']] },
  { group: 'Due today', rows: [['Changelog for 1.3', 'Website relaunch'], ['Standup notes', 'Team']] },
  { group: 'Unread', rows: [['Priya mentioned you on Hero animation', '“Can you check the timing?”']] },
];

export const IMPORT_STEPS = [
  ['Lists', '6'],
  ['Cards', '142'],
  ['Checklists', '38'],
  ['Labels', '9'],
  ['Start and due dates', '97'],
  ['Assignees matched by email', '7 of 8'],
];
