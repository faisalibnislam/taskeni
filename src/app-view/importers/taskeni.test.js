import { describe, expect, test } from 'vitest';
import { exportFromStore, isTaskeniFile, mapTaskeniExport, normalizeTaskeniFile, remapDeep } from './taskeni';
import { buildExport, EXPORT_FORMAT, isTaskeniExport } from '@/shared/exportFormat';

const NOW = 1_790_000_000_000;

function store() {
  const S = {
    workspaces: { ws1: { id: 'ws1', name: 'Studio', memberIds: ['u_me', 'u_priya'], roles: { u_me: 'owner', u_priya: 'member' }, plan: 'business' } },
    users: {
      u_me: { id: 'u_me', name: 'Dana Reyes', email: 'dana@taskeni.test' },
      u_priya: { id: 'u_priya', name: 'Priya Shah', email: 'priya@taskeni.test' },
    },
    boards: {
      b1: {
        id: 'b1', wsId: 'ws1', name: 'Launch', description: 'Ship it', visibility: 'workspace', creatorId: 'u_me', memberIds: ['u_me', 'u_priya'],
        archived: false, icon: 'flag', color: 'teal', inboundToken: 'secret-inbound',
        labels: [{ id: 'lb_bug', name: 'Bug', tone: 'danger' }, { id: 'lb_ux', name: 'UX', tone: 'blue' }],
        completionListId: 'l_done', listOrder: ['l_todo', 'l_doing', 'l_done'],
        savedFilters: [{ id: 'sf1', name: 'Bugs', filters: { labels: ['lb_bug'] }, q: '', ownerId: 'u_me' }],
        templates: [], votes: true, guide: '# How we work',
        fields: [
          { id: 'cf_h', name: 'Hours', type: 'number', options: [] },
          { id: 'cf_r', name: 'Rate', type: 'number', options: [] },
          { id: 'cf_cost', name: 'Cost', type: 'formula', options: [], expr: '{Hours} * {Rate}' },
          { id: 'cf_size', name: 'Size', type: 'select', options: ['S', 'M', 'L'] },
        ],
        listTotals: { source: 'field:cf_h', op: 'sum' },
      },
      b2: { id: 'b2', wsId: 'ws1', name: 'Other', visibility: 'private', creatorId: 'u_me', memberIds: ['u_me'], labels: [], completionListId: 'l_x', listOrder: ['l_x'], fields: [] },
    },
    lists: {
      l_todo: { id: 'l_todo', boardId: 'b1', name: 'To do', order: 0, wipLimit: 5, staleDays: 7 },
      l_doing: { id: 'l_doing', boardId: 'b1', name: 'Doing', order: 1, wipLimit: null },
      l_done: { id: 'l_done', boardId: 'b1', name: 'Done', order: 2 },
      l_x: { id: 'l_x', boardId: 'b2', name: 'Inbox', order: 0 },
    },
    series: {
      sr1: { id: 'sr1', boardId: 'b1', listId: 'l_todo', rule: { freq: 'weekly' }, template: { title: 'Weekly sync', labelIds: ['lb_ux'] }, generated: { '2026-11-02': 't_sync' } },
    },
    tasks: {
      t_parent: {
        id: 't_parent', key: 'TSK-1', boardId: 'b1', listId: 'l_doing', order: 0, title: 'Build checkout', description: 'Stripe',
        assigneeIds: ['u_priya', 'u_ghost'], priority: 'high', labelIds: ['lb_bug', 'lb_ux'], dueDate: '2026-11-10', done: false,
        checklists: [{ id: 'cl1', title: 'Steps', items: [{ id: 'ci1', text: 'Design', done: true }, { id: 'ci2', text: 'Code', done: false }] }],
        attachments: [{ id: 'at1', name: 'spec.pdf', mime: 'application/pdf', size: 2048, storageId: 'kg_storage1', url: 'https://files.test/spec.pdf' }],
        coverAttachmentId: 'at1', followers: ['u_me', 'u_priya'], custom: { cf_h: 3, cf_r: 50, cf_size: 'M' },
        estimate: 120, timeLogs: [{ id: 'tl1', userId: 'u_priya', minutes: 30, at: NOW, billable: true }],
        blockedBy: ['t_blocker'], listEnteredAt: NOW - 1000, listTime: { l_todo: 5000 }, snoozedUntil: '2026-11-08', settledAt: 99, idleFiredFor: { r1: 1 },
        comments: [{ id: 'c1', authorId: 'u_priya', body: 'Looks good', createdAt: NOW - 5000, reactions: { '👍': ['u_me'] }, pin: { attachmentId: 'at1', x: 0.5, y: 0.5, n: 1, resolved: false } }],
        createdAt: NOW, updatedAt: NOW,
      },
      t_sub: { id: 't_sub', key: 'TSK-2', boardId: 'b1', listId: 'l_doing', order: 1, title: 'Write tests', parentId: 't_parent', assigneeIds: [], labelIds: [], done: false, checklists: [], attachments: [], followers: [], comments: [] },
      t_blocker: { id: 't_blocker', key: 'TSK-3', boardId: 'b1', listId: 'l_todo', order: 0, title: 'Pick a provider', assigneeIds: ['u_me'], labelIds: [], done: false, checklists: [], attachments: [], followers: [], comments: [] },
      t_sync: { id: 't_sync', key: 'TSK-4', boardId: 'b1', listId: 'l_todo', order: 1, title: 'Weekly sync', seriesId: 'sr1', occurrenceDate: '2026-11-02', assigneeIds: [], labelIds: ['lb_ux'], done: false, checklists: [], attachments: [], followers: [], comments: [] },
      t_done: { id: 't_done', key: 'TSK-5', boardId: 'b1', listId: 'l_done', order: 0, title: 'Kickoff', assigneeIds: [], labelIds: [], done: true, completedAt: NOW - 9000, archived: true, checklists: [], attachments: [], followers: [], comments: [] },
      t_other: { id: 't_other', key: 'TSK-6', boardId: 'b2', listId: 'l_x', order: 0, title: 'Private thing', assigneeIds: [], labelIds: [], done: false, checklists: [], attachments: [], followers: [], comments: [] },
    },
    votes: { t_parent: { id: 't_parent', ids: ['u_me', 'u_priya'], pub: 3 } },
  };
  return S;
}

function opts(extra) {
  let n = 0; let seq = 100;
  return {
    wsId: 'ws2', meId: 'u_me', uid: (p = 'x') => p + '_n' + (n++), nextKey: () => 'NEW-' + (++seq), now: NOW,
    members: [{ id: 'u_me', email: 'dana@taskeni.test', name: 'Dana Reyes' }, { id: 'u_p2', email: 'priya@taskeni.test', name: 'P. Shah' }],
    allowFormulas: true,
    ...extra,
  };
}

/* The import result as a store, so it can be exported again. */
function asStore(res, base) {
  const S = { workspaces: { ws2: { id: 'ws2', name: 'New', memberIds: ['u_me', 'u_p2'], roles: { u_me: 'owner', u_p2: 'member' } } }, users: { u_me: base.users.u_me, u_p2: { id: 'u_p2', name: 'P. Shah', email: 'priya@taskeni.test' } }, boards: {}, lists: {}, tasks: {}, series: {} };
  res.boards.forEach((b) => { S.boards[b.id] = b; });
  res.lists.forEach((l) => { S.lists[l.id] = l; });
  res.tasks.forEach((t) => { S.tasks[t.id] = t; });
  res.series.forEach((s) => { S.series[s.id] = s; });
  return S;
}

/* A board described without ids: what "equivalent" means for a round trip. */
function shape(doc) {
  const lists = new Map(doc.lists.map((l) => [l.id, l]));
  const tasks = new Map(doc.tasks.map((t) => [t.id, t]));
  return doc.boards.map((b) => {
    const label = new Map(b.labels.map((l) => [l.id, l.name]));
    const field = new Map((b.fields || []).map((f) => [f.id, f.name]));
    return {
      name: b.name, labels: b.labels.map((l) => [l.name, l.tone]), fields: (b.fields || []).map((f) => [f.name, f.type, f.expr || null]),
      totals: b.listTotals ? [b.listTotals.op, b.listTotals.source.startsWith('field:') ? field.get(b.listTotals.source.slice(6)) : b.listTotals.source] : null,
      completion: lists.get(b.completionListId).name, lists: b.listOrder.map((id) => [lists.get(id).name, lists.get(id).wipLimit ?? null, lists.get(id).staleDays ?? null]),
      guide: b.guide || null, votes: !!b.votes,
      filters: (b.savedFilters || []).map((f) => [f.name, (f.filters.labels || []).map((id) => label.get(id))]),
      tasks: doc.tasks.filter((t) => t.boardId === b.id).map((t) => ({
        title: t.title, list: lists.get(t.listId).name, order: t.order, done: !!t.done, archived: !!t.archived, priority: t.priority || 'none',
        labels: (t.labelIds || []).map((id) => label.get(id)), due: t.dueDate || null, estimate: t.estimate ?? null,
        checklists: (t.checklists || []).map((c) => [c.title, c.items.map((i) => [i.text, i.done])]),
        custom: Object.fromEntries(Object.entries(t.custom || {}).map(([k, v]) => [field.get(k), v])),
        formulas: t.formulas ? Object.fromEntries(Object.entries(t.formulas).map(([k, v]) => [field.get(k), v])) : null,
        parent: t.parentId ? tasks.get(t.parentId).title : null, blockedBy: (t.blockedBy || []).map((id) => tasks.get(id).title),
        series: !!t.seriesId, snoozedUntil: t.snoozedUntil || null, logged: (t.timeLogs || []).map((l) => [l.minutes, !!l.billable]),
      })).sort((a, b2) => a.title.localeCompare(b2.title)),
    };
  });
}

describe('export format', () => {
  const doc = exportFromStore(store(), { wsId: 'ws1', now: NOW });

  test('is versioned and recognised', () => {
    expect(doc.format).toBe(EXPORT_FORMAT);
    expect(doc.version).toBe(1);
    expect(doc.exportedAt).toBe(new Date(NOW).toISOString());
    expect(isTaskeniExport(doc)).toBe(true);
    expect(isTaskeniFile(doc)).toBe(true);
    expect(isTaskeniFile({ lists: [], cards: [] })).toBe(false);
    expect(doc.counts).toEqual({ boards: 2, lists: 4, tasks: 6, comments: 1, attachments: 1 });
  });

  test('keeps every task field, the new ones too, and leaves secrets and bookkeeping out', () => {
    const t = doc.tasks.find((x) => x.id === 't_parent');
    expect(t.listTime).toEqual({ l_todo: 5000 });
    expect(t.listEnteredAt).toBe(NOW - 1000);
    expect(t.snoozedUntil).toBe('2026-11-08');
    expect(t.timeLogs[0].billable).toBe(true);
    expect(t.formulas).toEqual({ cf_cost: 150 });
    expect(t.votes).toEqual({ team: 2, visitors: 3 });
    expect(t.attachments[0]).toMatchObject({ id: 'at1', name: 'spec.pdf', url: 'https://files.test/spec.pdf' });
    expect(t).not.toHaveProperty('settledAt');
    expect(t).not.toHaveProperty('idleFiredFor');
    expect(t).not.toHaveProperty('comments');
    const b = doc.boards.find((x) => x.id === 'b1');
    expect(b).not.toHaveProperty('inboundToken');
    expect(b.listTotals).toEqual({ source: 'field:cf_h', op: 'sum' });
    expect(b.guide).toBe('# How we work');
    expect(JSON.stringify(doc)).not.toContain('secret-inbound');
    expect(doc.people.map((p) => p.email)).toEqual(['dana@taskeni.test', 'priya@taskeni.test']);
  });

  test('a board export holds only that board', () => {
    const one = exportFromStore(store(), { wsId: 'ws1', boardIds: ['b2'], now: NOW });
    expect(one.scope).toBe('board');
    expect(one.boards.map((b) => b.id)).toEqual(['b2']);
    expect(one.tasks.map((t) => t.id)).toEqual(['t_other']);
    expect(one.series).toEqual([]);
  });

  test('buildExport drops trashed tasks and comments on tasks outside the export', () => {
    const d = buildExport({ scope: 'board', exportedAt: NOW, workspace: { id: 'w', name: 'W', ownerId: 'u' }, people: [], boards: [{ id: 'b', labels: [] }], lists: [{ id: 'l', boardId: 'b' }], tasks: [{ id: 't1', boardId: 'b', attachments: [] }, { id: 't2', boardId: 'b', deletedAt: 5, attachments: [] }], comments: [{ id: 'c', taskId: 't2', body: 'x' }] });
    expect(d.tasks.map((t) => t.id)).toEqual(['t1']);
    expect(d.comments).toEqual([]);
    expect(d.workspace).toEqual({ id: 'w', name: 'W' });
  });
});

describe('import', () => {
  const S = store();
  const doc = JSON.parse(JSON.stringify(exportFromStore(S, { wsId: 'ws1', now: NOW })));

  test('round trip: export, import, export again gives equivalent boards', () => {
    const res = mapTaskeniExport(doc, opts());
    const again = exportFromStore(asStore(res, S), { wsId: 'ws2', now: NOW });
    const a = shape(doc); const b = shape(again);
    // Votes aren't copied, so compare without them (they're checked below).
    expect(b).toEqual(a);
  });

  test('every id is new and every reference points inside the import', () => {
    const res = mapTaskeniExport(doc, opts());
    const old = new Set([...Object.keys(S.boards), ...Object.keys(S.lists), ...Object.keys(S.tasks), 'lb_bug', 'lb_ux', 'cf_h', 'cf_r', 'cf_cost', 'cf_size', 'sr1']);
    const ids = [...res.boards.map((b) => b.id), ...res.lists.map((l) => l.id), ...res.tasks.map((t) => t.id), ...res.series.map((s) => s.id)];
    ids.forEach((id) => expect(old.has(id)).toBe(false));
    const taskIds = new Set(res.tasks.map((t) => t.id));
    const listIds = new Set(res.lists.map((l) => l.id));
    res.tasks.forEach((t) => {
      expect(listIds.has(t.listId)).toBe(true);
      if (t.parentId) expect(taskIds.has(t.parentId)).toBe(true);
      (t.blockedBy || []).forEach((x) => expect(taskIds.has(x)).toBe(true));
      expect(t.key).toMatch(/^NEW-/);
    });
    const launch = res.boards.find((b) => b.name === 'Launch');
    expect(launch.wsId).toBe('ws2');
    expect(launch.listTotals.source).toBe('field:' + launch.fields[0].id);
    expect(launch.savedFilters[0].filters.labels).toEqual([launch.labels[0].id]);
    const sync = res.tasks.find((t) => t.title === 'Weekly sync');
    expect(res.series[0].generated).toEqual({ '2026-11-02': sync.id });
    expect(res.series[0].template.labelIds).toEqual([launch.labels[1].id]);
  });

  test('people are matched by id, then email; others are left off', () => {
    const res = mapTaskeniExport(doc, opts());
    const t = res.tasks.find((x) => x.title === 'Build checkout');
    expect(t.assigneeIds).toEqual(['u_p2']); // Priya by email; the ghost isn't a member
    expect(t.timeLogs[0].userId).toBe('u_p2');
    expect(res.boards.find((b) => b.name === 'Launch').memberIds).toEqual(['u_me', 'u_p2']);
    expect(res.skipped.unmatchedPeople).toBe(1);
  });

  test('comments come in under the importer, with the original author and date first', () => {
    const res = mapTaskeniExport(doc, opts());
    const c = res.tasks.find((x) => x.title === 'Build checkout').comments[0];
    expect(c.authorId).toBe('u_me');
    expect(c.body).toBe('**Priya Shah** · ' + new Date(NOW - 5000).toISOString().slice(0, 10) + '\n\nLooks good');
    expect(c.pin).toBeNull(); // the file it pinned isn't kept
  });

  test('files are kept only when asked (restoring into the same workspace)', () => {
    const plain = mapTaskeniExport(doc, opts());
    const t1 = plain.tasks.find((x) => x.title === 'Build checkout');
    expect(t1.attachments).toEqual([]);
    expect(t1.coverAttachmentId).toBeNull();
    expect(plain.skipped.files).toBe(1);
    const kept = mapTaskeniExport(doc, opts({ keepFiles: true }));
    const t2 = kept.tasks.find((x) => x.title === 'Build checkout');
    expect(t2.attachments).toHaveLength(1);
    // A storage id in the file (older exports had them) is never trusted: the copy names the original
    // task and attachment, and the server finds the file there (convex/lib/uploads.ts).
    expect(t2.attachments[0]).toMatchObject({ name: 'spec.pdf', from: { taskId: 't_parent', attachmentId: 'at1' }, url: 'https://files.test/spec.pdf' });
    expect(t2.attachments[0]).not.toHaveProperty('storageId');
    expect(t2.coverAttachmentId).toBe(t2.attachments[0].id);
    expect(t2.comments[0].pin.attachmentId).toBe(t2.attachments[0].id);
  });

  test('one board, a name suffix, and no formulas without Pro', () => {
    const res = mapTaskeniExport(doc, opts({ boardIds: ['b1'], nameSuffix: ' (restored)', allowFormulas: false }));
    expect(res.boards.map((b) => b.name)).toEqual(['Launch (restored)']);
    expect(res.tasks.some((t) => t.title === 'Private thing')).toBe(false);
    expect(res.boards[0].fields.map((f) => f.name)).toEqual(['Hours', 'Rate', 'Size']);
    expect(res.skipped.formulaFields).toBe(1);
    expect(res.summary).toMatch(/^Adds “Launch \(restored\)” as new: 3 lists, 5 tasks, 1 comment\./);
    expect(res.summary).toMatch(/votes on 1 task/);
    expect(() => mapTaskeniExport(doc, opts({ boardIds: ['nope'] }))).toThrow(/isn’t in this file/);
  });

  test('a private board stays private', () => {
    const res = mapTaskeniExport(doc, opts({ boardIds: ['b2'] }));
    expect(res.boards[0].visibility).toBe('private');
    expect(res.boards[0].memberIds).toEqual(['u_me']);
  });

  test('reads the older "Download a copy" store dump', () => {
    const dump = JSON.parse(JSON.stringify({ ...store(), currentWorkspaceId: 'ws1' }));
    expect(isTaskeniFile(dump)).toBe(true);
    const n = normalizeTaskeniFile(dump);
    expect(n.comments).toHaveLength(1);
    const res = mapTaskeniExport(dump, opts({ boardIds: ['b1'] }));
    expect(res.tasks).toHaveLength(5);
  });

  test('refuses files it can’t read', () => {
    expect(() => mapTaskeniExport({ foo: 1 }, opts())).toThrow(/isn't a Taskeni export/);
    expect(() => mapTaskeniExport({ ...doc, version: 2 }, opts())).toThrow(/newer version/);
    expect(() => mapTaskeniExport(doc, { ...opts(), uid: null })).toThrow(/opts\.uid/);
  });

  test('remapDeep swaps ids in values and keys', () => {
    expect(remapDeep({ a: ['x', 'y'], x: 1 }, new Map([['x', 'z']]))).toEqual({ a: ['z', 'y'], z: 1 });
  });
});

describe('placements (one task on several boards)', () => {
  // Build checkout (home: Launch) also shows on Other's Inbox; the stand-in for a private home board never exports.
  const placedStore = () => {
    const S = store();
    S.placements = { p1: { id: 'p1', taskId: 't_parent', boardId: 'b2', listId: 'l_x', order: 3, createdBy: 'u_me', createdAt: NOW } };
    S.boards.b_hidden = { id: 'b_hidden', wsId: 'ws1', stub: true, name: 'A private board', labels: [], listOrder: [], memberIds: [] };
    return S;
  };

  test('a workspace export carries them; import copies them with new ids, pointing inside the import', () => {
    const doc = JSON.parse(JSON.stringify(exportFromStore(placedStore(), { wsId: 'ws1', now: NOW })));
    expect(doc.boards.map((b) => b.id)).not.toContain('b_hidden');
    expect(doc.placements).toEqual([{ id: 'p1', taskId: 't_parent', boardId: 'b2', listId: 'l_x', order: 3, createdAt: NOW }]);
    const res = mapTaskeniExport(doc, opts({ allowPlacements: true }));
    expect(res.placements).toHaveLength(1);
    const [p] = res.placements;
    const task = res.tasks.find((t) => t.id === p.taskId);
    const board = res.boards.find((b) => b.id === p.boardId);
    expect(task.title).toBe('Build checkout');
    expect(board.name).toBe('Other');
    expect(res.lists.find((l) => l.id === p.listId).name).toBe('Inbox');
    expect(task.boardId).not.toBe(p.boardId);
    expect(p).toMatchObject({ order: 3, createdBy: 'u_me' });
    expect(p.id).not.toBe('p1');
  });

  test('a board export keeps a reference with the key and title; import leaves it out, as without Pro', () => {
    const doc = JSON.parse(JSON.stringify(exportFromStore(placedStore(), { wsId: 'ws1', boardIds: ['b2'], now: NOW })));
    expect(doc.tasks.map((t) => t.title)).toEqual(['Private thing']);
    expect(doc.placements).toEqual([expect.objectContaining({ id: 'p1', task: { key: 'TSK-1', title: 'Build checkout' } })]);
    const res = mapTaskeniExport(doc, opts({ allowPlacements: true }));
    expect(res.placements).toEqual([]);
    expect(res.skipped.placements).toBe(1);
    expect(res.summary).toMatch(/1 task shown on another board/);
    const full = JSON.parse(JSON.stringify(exportFromStore(placedStore(), { wsId: 'ws1', now: NOW })));
    expect(mapTaskeniExport(full, opts()).placements).toEqual([]); // no allowPlacements: Free
  });
});
