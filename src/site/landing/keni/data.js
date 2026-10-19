/*
 * Scripts for the Keni AI band. Every capability here exists in the app, and each says where it
 * comes from in code; the words follow the app's own labels. Sample data only, matching the rest of
 * the landing page (workspace "Taskeni Team", src/site/AppMock.jsx). Nothing here is a customer claim.
 */
import { PLANS } from '@/shared/plans';

export const PEOPLE = { DF: 'Dana Fisk', PR: 'Priya Raman', MR: 'Marco Ruiz', AC: 'Amara Cole', JW: 'Jun Wei' };

/* The slice of work the stage shows ("what Keni AI reads"). */
export const TASKS = [
  { id: '278', key: 'TSK-278', title: 'Pricing page FAQ', board: 'Content calendar', list: 'Editing', who: ['PR'], due: 'Today', tone: 'amber', pri: 'Urgent', check: '3/5' },
  { id: '273', key: 'TSK-273', title: 'Permissions guide rewrite', board: 'Content calendar', list: 'Editing', who: ['JW'], due: 'Overdue', tone: 'melon' },
  { id: '277', key: 'TSK-277', title: 'Onboarding checklist copy', board: 'Content calendar', list: 'Drafting', who: ['JW'], due: 'Wed', tone: 'sage', check: '1/4' },
  { id: '274', key: 'TSK-274', title: 'Launch email for the calendar view', board: 'Content calendar', list: 'Scheduled', who: ['MR'], due: 'Thu', tone: 'sage' },
  { id: '291', key: 'TSK-291', title: 'Release checklist for v2.4', board: 'Product launch', list: 'In progress', who: ['AC'], due: 'Overdue', tone: 'melon' },
];

/*
 * kind: how the console draws it. input: typed by the visitor (question, notes, search).
 * press: a button the visitor clicks instead of typing. sources: what Keni AI reads, lit in turn.
 * reads / cites: stage cards lit while reading / marked once the answer lands.
 */
export const CAPS = [
  {
    // convex/assistant.ts `ask`, src/app-view/features/assistant/AssistantPanel.jsx
    id: 'ask', kind: 'ask', icon: 'keni-ai',
    label: 'Ask Keni AI', blurb: 'Plain questions, answered from your boards',
    place: 'Keni AI', sub: 'Answers from the work you can see · ⌘J',
    input: 'What’s due this week on Content calendar?',
    sources: ['Content calendar', 'TSK-278', 'TSK-273', 'TSK-277', 'TSK-274'],
    reading: 'Looking through the work you can see…',
    reads: ['278', '273', '277', '274'],
    answer: 'Four tasks. TSK-278 Pricing page FAQ is due today and marked urgent (Priya). TSK-277 Onboarding checklist copy is due Wednesday and TSK-274 Launch email for the calendar view Thursday. TSK-273 Permissions guide rewrite is already overdue (Jun).',
    cites: ['278', '277', '274', '273'],
    foot: 'Used 0.4 Keni AI credits.',
  },
  {
    // assistant.ts change types (assign, unassign, due…) and their lines in convex/lib/assistant.ts;
    // apply.js makes the accepted changes one batch with one Undo.
    id: 'plan', kind: 'ask', icon: 'calendar',
    label: 'Reassign and reschedule', blurb: 'It proposes, you Apply, one Undo',
    place: 'Keni AI', sub: 'Answers from the work you can see · ⌘J',
    input: 'Jun is off this week. Give his tasks to Amara and move the overdue one to Friday.',
    sources: ['Content calendar', 'TSK-273', 'TSK-277', 'People'],
    reading: 'Looking through the work you can see…',
    reads: ['273', '277'],
    answer: 'Jun has two open tasks on Content calendar. Here’s what I’d change. Nothing happens until you click Apply.',
    cites: ['273', '277'],
    items: [
      { text: 'Assign Amara Cole to TSK-273 ‘Permissions guide rewrite’', op: { id: '273', add: 'AC' } },
      { text: 'Unassign Jun Wei from TSK-273 ‘Permissions guide rewrite’', op: { id: '273', remove: 'JW' } },
      { text: 'Set the due date of TSK-273 ‘Permissions guide rewrite’ to Friday', op: { id: '273', due: ['Fri', 'sage'] } },
      { text: 'Assign Amara Cole to TSK-277 ‘Onboarding checklist copy’', op: { id: '277', add: 'AC' } },
      { text: 'Unassign Jun Wei from TSK-277 ‘Onboarding checklist copy’', op: { id: '277', remove: 'JW' } },
    ],
    itemsTitle: 'Proposed changes',
    apply: (n) => (n === 1 ? 'Apply 1 change' : 'Apply ' + n + ' changes'),
    done: (n) => (n === 1 ? '1 change applied.' : n + ' changes applied.'),
    undo: true,
    foot: 'Nothing changes until you click Apply. One Undo (⌘Z) reverts the whole batch.',
  },
  {
    // convex/ai.ts `catchUpHome`, CatchUpResult in src/app-view/features/home/HomeExtras.jsx
    id: 'catchup', kind: 'points', icon: 'house',
    label: 'Catch me up', blurb: 'What moved while you were away',
    place: 'Home', sub: 'At a glance',
    press: 'Catch me up',
    sources: ['Content calendar', 'Product launch', 'Customer support', 'Design studio'],
    busy: 'Keni AI is reading…', reading: 'Reading the boards you can see…',
    reads: ['278', '273', '277', '274', '291'],
    title: 'What changed since Fri 5:40 PM',
    items: [
      { text: 'Priya moved Pricing page FAQ to Editing. It’s due today.', keys: ['TSK-278'] },
      { text: 'Release checklist for v2.4 is now overdue on Product launch.', keys: ['TSK-291'] },
      { text: 'Marco moved Launch email for the calendar view to Scheduled, and Priya set a reminder.', keys: ['TSK-274'] },
      { text: 'Jun attached 2 files to Permissions guide rewrite, which is still overdue.', keys: ['TSK-273'] },
    ],
    cites: ['278', '291', '274', '273'],
    foot: 'Each line links to the tasks it’s about. On a task, each point links to the comment it came from.',
  },
  {
    // convex/ai.ts `breakdown`, the Suggested steps panel in src/app-view/features/task/TaskExtras.jsx
    id: 'steps', kind: 'steps', icon: 'list',
    label: 'Suggest steps', blurb: 'A task broken into 3 to 8 steps',
    place: 'Task', sub: 'Content calendar → Scheduled',
    press: 'Suggest steps', pressAlt: 'Catch me up',
    sources: ['Title', 'Description', 'Content calendar', 'Existing checklist'],
    busy: 'Keni AI is thinking…', reading: 'Reading the task…',
    reads: ['274'],
    itemsTitle: 'Suggested steps: edit, untick, then add',
    items: [
      { text: 'Write the subject line and preview text' },
      { text: 'Draft the body around the calendar view' },
      { text: 'Add two screenshots from Design studio' },
      { text: 'Send a test to the team' },
      { text: 'Schedule the send for launch morning' },
    ],
    cites: ['274'],
    apply: () => 'Add to checklist',
    alt: 'Add as subtasks',
    done: (n) => 'Added ' + n + ' checklist items to TSK-274.',
    effect: (n) => [{ id: '274', check: '0/' + n }],
  },
  {
    // convex/ai.ts `parseNotes`, "Find action items" in src/app-view/features/QuickAdd.jsx
    id: 'notes', kind: 'notes', icon: 'file-text',
    label: 'Notes into tasks', blurb: 'Action items from meeting notes',
    place: 'Quick add', sub: 'Press Q · Content calendar → Ideas',
    input: 'Launch sync. Marco drafts the October newsletter by Tuesday. Priya collects launch screenshots on Wednesday. Dana books the venue for the team day, Thursday.',
    press: 'Find action items',
    sources: ['Your notes', 'People on the board', 'Board labels', 'Today’s date'],
    busy: 'Keni AI is reading…', reading: 'Reading your notes…',
    reads: [],
    itemsTitle: 'Action items found',
    items: [
      { text: 'Draft the October newsletter', who: 'MR', due: 'Tue', label: ['Newsletter', 'amber'], key: 'TSK-292' },
      { text: 'Collect launch screenshots', who: 'PR', due: 'Wed', label: ['Web', 'melon'], key: 'TSK-293' },
      { text: 'Book the venue for the team day', who: 'DF', due: 'Thu', key: 'TSK-294' },
    ],
    cites: [],
    apply: (n) => (n === 1 ? 'Create 1 task' : 'Create ' + n + ' tasks'),
    alt: 'Back',
    done: (n) => (n === 1 ? '1 task created in Content calendar → Ideas.' : n + ' tasks created in Content calendar → Ideas.'),
    undo: true,
  },
  {
    // convex/ai.ts `weeklyProse`, "Summarise" in the This week review (HomeExtras.jsx)
    id: 'week', kind: 'prose', icon: 'chart-column',
    label: 'Summarise the week', blurb: 'One paragraph for the Friday update',
    place: 'Home', sub: 'This week · Show review',
    press: 'Summarise',
    stats: [['9', 'done this week'], ['+4', 'on the 8-week average'], ['3 of 6', 'open on Product launch are overdue']],
    sources: ['This week’s counts', 'Task names in the review'],
    busy: 'Keni AI is writing…', reading: 'Reading this week’s review…',
    reads: ['291', '278', '274', '273'],
    answer: 'The team finished 9 tasks this week, 4 more than its eight-week average. Product launch is the board to watch: 3 of its 6 open tasks are overdue, Release checklist for v2.4 among them. Customer support and Content calendar have 1 overdue task each, and Design studio has none. Due next: Pricing page FAQ today and Launch email for the calendar view on Thursday.',
    cites: ['291', '273', '278', '274'],
    foot: 'Copy includes the summary.',
  },
  {
    // convex/smartSearch.ts, the "Keni AI search" group in ⌘K (src/app-view/features/Palette.jsx)
    id: 'search', kind: 'search', icon: 'search',
    label: 'Search by meaning', blurb: 'Finds what you meant, not just the words',
    place: 'Search', sub: '⌘K',
    input: 'where we explain what each plan includes',
    sources: ['Task titles', 'Descriptions', 'Comments'],
    reading: 'Comparing meaning…',
    reads: ['278', '274'],
    items: [
      { text: 'Pricing page FAQ', meta: 'TSK-278 · Content calendar' },
      { text: 'Launch email for the calendar view', meta: 'TSK-274 · comment: “Link the plan comparison from the footer”' },
    ],
    cites: ['278', '274'],
    foot: 'Keni AI search uses no Keni AI credits.',
  },
];

/* Plan allowances, read from the plans file so the band never disagrees with pricing. */
export const CREDITS = ['free', 'pro', 'business'].map((id) => {
  const p = PLANS[id];
  const each = p.aiCreditsPerMember > 0;
  return { id, name: p.name, n: each ? p.aiCreditsPerMember : p.aiCreditsPerWorkspace, unit: each ? 'per member a month, pooled' : 'per workspace a month' };
});
