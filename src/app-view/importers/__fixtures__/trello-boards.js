/* Trello board export fixtures for trello.test.js. Shapes follow Trello's "Export as JSON"
   output (trimmed to the fields the importer reads plus some realistic noise).
   Dates are built from local wall-clock times so assertions don't depend on the test machine's zone. */

const local = (y, mo, d, h = 0, mi = 0) => new Date(y, mo - 1, d, h, mi).toISOString();

/* 1. Small board: three lists, a handful of cards, a link + a file attachment, a comment. */
export function smallBoard() {
  return {
    id: '65a000000000000000000001',
    name: 'Website refresh',
    desc: 'Q3 marketing site work.',
    closed: false,
    url: 'https://trello.com/b/AbCdEf12/website-refresh',
    prefs: { permissionLevel: 'private', background: 'blue' },
    labels: [
      { id: 'lbl-design', idBoard: '65a000000000000000000001', name: 'Design', color: 'purple' },
      { id: 'lbl-bug', idBoard: '65a000000000000000000001', name: 'Bug', color: 'red' },
    ],
    lists: [
      { id: 'list-doing', name: 'Doing', closed: false, pos: 32768, idBoard: '65a000000000000000000001' },
      { id: 'list-todo', name: 'To Do', closed: false, pos: 16384, idBoard: '65a000000000000000000001' },
      { id: 'list-review', name: 'Review', closed: false, pos: 49152, idBoard: '65a000000000000000000001' },
    ],
    cards: [
      {
        id: 'card-hero', name: 'Redesign hero', desc: 'Use the **new** brand palette.\n\n- mobile first', closed: false,
        idList: 'list-todo', pos: 65535, idLabels: ['lbl-design'], idMembers: [], due: null, start: null, dueComplete: false,
        badges: { comments: 0, attachments: 2 },
        attachments: [
          { id: 'att-1', name: 'Figma file', url: 'https://www.figma.com/file/abc', isUpload: false, bytes: null, mimeType: '' },
          { id: 'att-2', name: 'hero.png', url: 'https://trello.com/1/cards/card-hero/attachments/att-2/download/hero.png', isUpload: true, bytes: 48213, mimeType: 'image/png' },
        ],
      },
      {
        id: 'card-nav', name: 'Fix nav on Safari', desc: '', closed: false,
        idList: 'list-todo', pos: 16384, idLabels: ['lbl-bug', 'lbl-missing'], idMembers: [], due: null, start: null, dueComplete: false,
        badges: { comments: 1, attachments: 0 }, attachments: [],
      },
      {
        id: 'card-copy', name: 'Write About copy', desc: '', closed: false,
        idList: 'list-doing', pos: 1, idLabels: [], idMembers: [], due: null, start: local(2026, 6, 2, 9, 0), dueComplete: false,
        badges: { comments: 0 }, attachments: [
          { id: 'att-3', name: 'https://docs.google.com/doc/xyz', url: 'https://docs.google.com/doc/xyz', isUpload: false },
        ],
      },
    ],
    checklists: [],
    members: [{ id: 'mem-dana', fullName: 'Dana Scully', username: 'danascully' }],
    actions: [
      { id: 'act-1', type: 'commentCard', data: { text: 'Repro on 17.2', card: { id: 'card-nav' } } },
      { id: 'act-2', type: 'createCard', data: { card: { id: 'card-nav' } } },
    ],
    customFields: [],
    pluginData: [],
  };
}

/* 2. Labels-heavy: every Trello color, _light/_dark variants, null color, unnamed labels. */
export function labelsBoard() {
  const colors = [
    'green', 'yellow', 'orange', 'red', 'purple', 'blue', 'sky', 'lime', 'pink', 'black',
    'green_light', 'red_dark', 'sky_light', 'purple_dark', 'black_light', null,
  ];
  const labels = colors.map((color, i) => ({
    id: 'lbl-' + i, idBoard: 'b2', color,
    name: i % 2 === 0 ? '' : 'Named ' + i,
  }));
  return {
    id: 'b2', name: 'Label zoo', desc: '', closed: false,
    labels,
    lists: [
      { id: 'l-a', name: 'Backlog', closed: false, pos: 1 },
      { id: 'l-b', name: 'Shipped', closed: false, pos: 2 },
      { id: 'l-c', name: 'Icebox', closed: false, pos: 3 },
    ],
    cards: [
      { id: 'c-1', name: 'Everything', desc: '', closed: false, idList: 'l-a', pos: 1, idLabels: labels.map((l) => l.id), idMembers: [] },
      { id: 'c-2', name: 'Dupes', desc: '', closed: false, idList: 'l-a', pos: 2, idLabels: ['lbl-0', 'lbl-0', 'lbl-3'], idMembers: [] },
      { id: 'c-3', name: 'Shipped thing', desc: '', closed: false, idList: 'l-b', pos: 1, idLabels: [], idMembers: [], dateLastActivity: '2026-05-01T10:00:00.000Z' },
    ],
    checklists: [],
    members: [],
    actions: [],
    customFields: [
      { id: 'cf-1', name: 'Story points', type: 'number' },
      { id: 'cf-2', name: 'Sprint', type: 'list' },
    ],
    boardPlugins: [{ id: 'bp-1', idPlugin: 'plugin-calendar' }],
    pluginData: [{ id: 'pd-1', idPlugin: 'plugin-calendar', value: '{}' }, { id: 'pd-2', idPlugin: 'plugin-voting', value: '{}' }],
  };
}

/* 3. Checklist-heavy: closed list, archived cards, matched/unmatched members, due with time, dueComplete. */
export function checklistBoard() {
  return {
    id: 'b3', name: 'Launch plan', desc: 'Everything for the v2 launch.', closed: false,
    labels: [{ id: 'lbl-p', name: 'Priority', color: 'orange' }],
    lists: [
      { id: 'l-todo', name: 'To do', closed: false, pos: 100 },
      { id: 'l-old', name: 'Old ideas', closed: true, pos: 150 },
      { id: 'l-done', name: 'Done 🎉', closed: false, pos: 200 },
      { id: 'l-later', name: 'Later', closed: false, pos: 300 },
      { id: 'l-done-old', name: 'Completed (2025)', closed: true, pos: 400 },
    ],
    cards: [
      {
        id: 'c-launch', name: 'Ship launch email', desc: 'Draft in Mailchimp.', closed: false, idList: 'l-todo', pos: 10,
        idLabels: ['lbl-p'], idMembers: ['m-fox', 'm-walter', 'm-ghost', 'm-fox'],
        start: local(2026, 3, 1, 8, 0), due: local(2026, 3, 5, 14, 30), dueComplete: true,
        dateLastActivity: '2026-03-05T15:00:00.000Z', idChecklists: ['ch-2', 'ch-1'],
      },
      {
        id: 'c-press', name: 'Press kit', desc: '', closed: false, idList: 'l-todo', pos: 20,
        idLabels: [], idMembers: ['m-dana'], due: local(2026, 2, 1, 23, 59), dueComplete: false,
      },
      {
        id: 'c-archived', name: 'Old banner', desc: '', closed: true, idList: 'l-todo', pos: 5,
        idLabels: [], idMembers: [], due: null, dueComplete: false,
      },
      { id: 'c-retro', name: 'Retro', desc: '', closed: false, idList: 'l-done', pos: 1, idLabels: [], idMembers: [] },
      { id: 'c-dropped', name: 'Dropped idea', desc: '', closed: false, idList: 'l-old', pos: 1, idLabels: [], idMembers: [] },
      { id: 'c-dropped-2', name: 'Dropped idea 2', desc: '', closed: true, idList: 'l-done-old', pos: 1, idLabels: [], idMembers: [] },
      { id: 'c-bad-date', name: 'Bad date', desc: '', closed: false, idList: 'l-later', pos: 1, idLabels: [], idMembers: [], due: 'not a date', start: '' },
    ],
    checklists: [
      {
        id: 'ch-1', idCard: 'c-launch', name: 'Before send', pos: 32768,
        checkItems: [
          { id: 'i-3', name: 'Final proofread', state: 'incomplete', pos: 300 },
          { id: 'i-1', name: 'Subject line A/B', state: 'complete', pos: 100 },
          { id: 'i-2', name: 'Links checked', state: 'complete', pos: 200 },
        ],
      },
      {
        id: 'ch-2', idCard: 'c-launch', name: 'Approvals', pos: 16384,
        checkItems: [{ id: 'i-4', name: 'Legal', state: 'incomplete', pos: 1 }],
      },
      { id: 'ch-3', idCard: 'c-dropped', name: 'Ignored', pos: 1, checkItems: [] },
    ],
    members: [
      { id: 'm-fox', fullName: 'Fox Mulder', username: 'fmulder', email: 'FOX@fbi.gov' },
      { id: 'm-walter', fullName: 'walter skinner', username: 'wskinner' },
      { id: 'm-ghost', fullName: 'Cigarette Smoking Man', username: 'csm' },
      { id: 'm-dana', fullName: 'Dana Scully', username: 'dscully', email: 'dana@elsewhere.org' },
    ],
    actions: [
      { id: 'a1', type: 'commentCard', data: { card: { id: 'c-launch' }, text: 'Looks good' } },
      { id: 'a2', type: 'commentCard', data: { card: { id: 'c-launch' }, text: 'Sent!' } },
      { id: 'a3', type: 'updateCard', data: { card: { id: 'c-launch' } } },
    ],
    customFields: [],
  };
}

/* Generated board with `n` cards spread over 5 lists, for the performance check. */
export function bigBoard(n = 300) {
  const lists = ['Backlog', 'To do', 'Doing', 'Review', 'Done'].map((name, i) => ({ id: 'L' + i, name, closed: false, pos: (i + 1) * 1000 }));
  const labels = ['green', 'red', 'blue', 'yellow'].map((color, i) => ({ id: 'LB' + i, name: color === 'red' ? 'Urgent' : '', color }));
  const members = Array.from({ length: 6 }, (_, i) => ({ id: 'M' + i, fullName: 'Person ' + i, username: 'p' + i }));
  const cards = [];
  const checklists = [];
  for (let i = 0; i < n; i += 1) {
    const id = 'C' + i;
    cards.push({
      id, name: 'Card ' + i, desc: 'Body ' + i, closed: i % 37 === 0, idList: 'L' + (i % 5), pos: n - i,
      idLabels: [labels[i % 4].id], idMembers: [members[i % 6].id],
      due: i % 3 === 0 ? local(2026, 1 + (i % 12), 1 + (i % 28), i % 24, 15) : null, dueComplete: i % 10 === 0,
      attachments: i % 7 === 0 ? [{ id: 'A' + i, name: 'f.pdf', url: 'https://trello.com/x', isUpload: true }] : [],
    });
    checklists.push({ id: 'CH' + i, idCard: id, name: 'List ' + i, pos: 1, checkItems: [{ id: 'CI' + i, name: 'Item', state: i % 2 ? 'complete' : 'incomplete', pos: 1 }] });
  }
  return { id: 'big', name: 'Big board', desc: '', labels, lists, cards, checklists, members, actions: [], customFields: [] };
}
