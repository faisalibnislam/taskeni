import { describe, expect, test } from 'vitest';
import { mapTrelloExport, isTrelloExport, trelloTone } from './trello';
import { smallBoard, labelsBoard, checklistBoard, bigBoard } from './__fixtures__/trello-boards';

const NOW = 1_790_000_000_000;

function makeOpts(extra) {
  let n = 0;
  let seq = 100;
  return {
    wsId: 'ws1',
    meId: 'u-me',
    uid: (p = 'x') => p + '_' + (n++),
    nextKey: () => 'TSK-' + (++seq),
    members: [
      { id: 'u-me', email: 'me@taskeni.app', name: 'Me Myself' },
      { id: 'u-fox', email: 'fox@fbi.gov', name: 'F. Mulder' },
      { id: 'u-walter', email: 'ws@fbi.gov', name: 'Walter Skinner' },
      { id: 'u-dana', email: 'dana@fbi.gov', name: 'Dana Scully' },
    ],
    today: '2026-04-01',
    now: NOW,
    ...extra,
  };
}

const byTitle = (res, title) => res.tasks.find((t) => t.title === title);
const listName = (res, id) => res.lists.find((l) => l.id === id).name;

describe('validation', () => {
  test('isTrelloExport recognises boards and rejects everything else', () => {
    expect(isTrelloExport(smallBoard())).toBe(true);
    expect(isTrelloExport(null)).toBe(false);
    expect(isTrelloExport([])).toBe(false);
    expect(isTrelloExport({ lists: [] })).toBe(false);
    expect(isTrelloExport({ boards: {}, tasks: {}, lists: {} })).toBe(false);
  });

  test('throws helpful errors for non-Trello input', () => {
    expect(() => mapTrelloExport({ foo: 1 }, makeOpts())).toThrow(/isn't a Trello board export.*Export as JSON/);
    expect(() => mapTrelloExport({ boards: {}, tasks: {}, lists: {} }, makeOpts())).toThrow(/Taskeni export/);
    expect(() => mapTrelloExport(undefined, makeOpts())).toThrow(/lists.*cards/);
  });

  test('throws when required opts are missing or the board has no open lists', () => {
    expect(() => mapTrelloExport(smallBoard(), { ...makeOpts(), uid: undefined })).toThrow(/opts\.uid/);
    expect(() => mapTrelloExport(smallBoard(), { ...makeOpts(), nextKey: null })).toThrow(/opts\.nextKey/);
    const b = smallBoard();
    b.lists.forEach((l) => { l.closed = true; });
    expect(() => mapTrelloExport(b, makeOpts())).toThrow(/no open lists/);
  });
});

describe('small board', () => {
  const res = mapTrelloExport(smallBoard(), makeOpts());

  test('board shape', () => {
    expect(res.board).toEqual({
      id: res.board.id, wsId: 'ws1', name: 'Website refresh', description: 'Q3 marketing site work.',
      visibility: 'workspace', creatorId: 'u-me', memberIds: ['u-me'], starred: false, archived: false,
      icon: 'columns-3', labels: res.board.labels, completionListId: res.lists[2].id,
      listOrder: res.lists.map((l) => l.id), savedFilters: [], templates: [], fields: [], createdAt: NOW,
    });
    expect(res.board.id).toMatch(/^b_/);
  });

  test('lists keep Trello pos order and have the Taskeni list shape', () => {
    expect(res.lists.map((l) => l.name)).toEqual(['To Do', 'Doing', 'Review']);
    expect(res.lists[0]).toEqual({ id: res.lists[0].id, boardId: res.board.id, name: 'To Do', order: 0, archived: false, wipLimit: null });
    expect(res.lists.map((l) => l.order)).toEqual([0, 1, 2]);
  });

  test('completion list falls back to the last open list when no name matches', () => {
    expect(listName(res, res.board.completionListId)).toBe('Review');
  });

  test('tasks are ordered by pos within a list and carry every addTask default', () => {
    const todo = res.tasks.filter((t) => t.listId === res.lists[0].id);
    expect(todo.map((t) => [t.title, t.order])).toEqual([['Fix nav on Safari', 0], ['Redesign hero', 1]]);
    const t = byTitle(res, 'Fix nav on Safari');
    expect(t).toEqual({
      id: t.id, key: t.key, boardId: res.board.id, listId: res.lists[0].id, order: 0, title: 'Fix nav on Safari',
      description: '', assigneeIds: [], priority: 'none', labelIds: [res.board.labels[1].id],
      startDate: null, dueDate: null, dueTime: null, done: false, completedAt: null,
      checklists: [], attachments: [], comments: [],
      activity: [{ id: t.activity[0].id, userId: 'u-me', text: 'imported this from Trello', at: NOW }],
      coverAttachmentId: null, seriesId: null, occurrenceDate: null, followers: ['u-me'],
      archived: false, createdAt: NOW, createdBy: 'u-me', updatedAt: NOW,
      estimate: null, timeLogs: [], timer: null, parentId: null, custom: {}, blockedBy: [], reminder: null,
    });
  });

  test('keys come from nextKey in board order', () => {
    expect(res.tasks.map((t) => t.key)).toEqual(['TSK-101', 'TSK-102', 'TSK-103']);
  });

  test('description keeps Markdown and gets a Links section for link attachments only', () => {
    const hero = byTitle(res, 'Redesign hero');
    expect(hero.description).toBe('Use the **new** brand palette.\n\n- mobile first\n\n**Links**\n\n- [Figma file](https://www.figma.com/file/abc)');
    expect(hero.attachments).toEqual([]);
    expect(byTitle(res, 'Write About copy').description).toBe('**Links**\n\n- <https://docs.google.com/doc/xyz>');
  });

  test('start date maps to local YYYY-MM-DD; unknown label ids are dropped', () => {
    expect(byTitle(res, 'Write About copy').startDate).toBe('2026-06-02');
    expect(byTitle(res, 'Fix nav on Safari').labelIds).toHaveLength(1);
  });

  test('skipped counts and summary', () => {
    expect(res.skipped).toEqual({
      attachments: 1, comments: 1, customFields: 0, powerUps: 0, closedLists: 0, cardsInClosedLists: 0, unmatchedAssignees: 0,
    });
    expect(res.summary).toBe('Imported "Website refresh": 3 lists and 3 tasks. Not imported: 1 file attachment, 1 comment.');
  });

  test('deterministic for a deterministic uid', () => {
    expect(mapTrelloExport(smallBoard(), makeOpts())).toEqual(res);
  });
});

describe('labels board', () => {
  const res = mapTrelloExport(labelsBoard(), makeOpts());

  test('every Trello color maps to the right tone', () => {
    expect(res.board.labels.map((l) => l.tone)).toEqual([
      'teal', 'amber', 'orange', 'danger', 'lavender', 'blue', 'blue', 'teal', 'lavender', 'gray',
      'teal', 'danger', 'blue', 'lavender', 'gray', 'gray',
    ]);
    expect(trelloTone('chartreuse')).toBe('gray');
    expect(trelloTone(undefined)).toBe('gray');
  });

  test('unnamed labels are named after their color; named labels keep their name', () => {
    const names = res.board.labels.map((l) => l.name);
    expect(names.slice(0, 4)).toEqual(['Green', 'Named 1', 'Orange', 'Named 3']);
    expect(names[10]).toBe('Green light');
    expect(names[12]).toBe('Sky light');
    expect(names[14]).toBe('Black light');
    expect(names[15]).toBe('Named 15');
    const unnamedNull = mapTrelloExport({ lists: [{ id: 'l', name: 'A' }], cards: [], labels: [{ id: 'x', name: '', color: null }] }, makeOpts());
    expect(unnamedNull.board.labels[0]).toMatchObject({ name: 'Label', tone: 'gray' });
  });

  test('card labels map to new ids, deduped', () => {
    expect(byTitle(res, 'Everything').labelIds).toEqual(res.board.labels.map((l) => l.id));
    expect(byTitle(res, 'Dupes').labelIds).toEqual([res.board.labels[0].id, res.board.labels[3].id]);
  });

  test('completion list is the last name match ("Shipped"), not the last list', () => {
    expect(listName(res, res.board.completionListId)).toBe('Shipped');
    const shipped = byTitle(res, 'Shipped thing');
    expect(shipped.done).toBe(true);
    expect(shipped.completedAt).toBe(Date.parse('2026-05-01T10:00:00.000Z'));
    expect(byTitle(res, 'Everything').done).toBe(false);
  });

  test('custom fields and Power-Ups are counted, Power-Ups deduped by plugin id', () => {
    expect(res.skipped.customFields).toBe(2);
    expect(res.skipped.powerUps).toBe(2);
    expect(res.board.fields).toEqual([]);
    expect(res.summary).toContain('2 custom fields, 2 Power-Ups');
  });
});

describe('checklist board', () => {
  const res = mapTrelloExport(checklistBoard(), makeOpts());
  const launch = byTitle(res, 'Ship launch email');

  test('closed lists and their cards are skipped', () => {
    expect(res.lists.map((l) => l.name)).toEqual(['To do', 'Done 🎉', 'Later']);
    expect(res.skipped.closedLists).toBe(2);
    expect(res.skipped.cardsInClosedLists).toBe(2);
    expect(res.tasks.some((t) => t.title.startsWith('Dropped'))).toBe(false);
    expect(listName(res, res.board.completionListId)).toBe('Done 🎉');
  });

  test('checklists ordered by pos with item state mapped', () => {
    expect(launch.checklists.map((c) => c.title)).toEqual(['Approvals', 'Before send']);
    expect(launch.checklists[1].items.map((i) => [i.text, i.done])).toEqual([
      ['Subject line A/B', true], ['Links checked', true], ['Final proofread', false],
    ]);
    expect(launch.checklists[0].id).toMatch(/^cl_/);
    expect(launch.checklists[0].items[0].id).toMatch(/^ci_/);
  });

  test('assignees match by email first, then full name (case-insensitive); unmatched are dropped and counted', () => {
    expect(launch.assigneeIds).toEqual(['u-fox', 'u-walter']);
    expect(byTitle(res, 'Press kit').assigneeIds).toEqual(['u-dana']);
    expect(res.skipped.unmatchedAssignees).toBe(1);
    expect(res.summary).toContain('1 assignee with no matching workspace member');
  });

  test('ambiguous full-name matches are not guessed', () => {
    const r = mapTrelloExport(checklistBoard(), makeOpts({
      members: [{ id: 'a', email: 'a@x.io', name: 'Dana Scully' }, { id: 'b', email: 'b@x.io', name: 'dana scully' }],
    }));
    expect(byTitle(r, 'Press kit').assigneeIds).toEqual([]);
  });

  test('due ISO maps to local date and HH:MM; start to local date; bad dates become null', () => {
    expect(launch.dueDate).toBe('2026-03-05');
    expect(launch.dueTime).toBe('14:30');
    expect(launch.startDate).toBe('2026-03-01');
    const bad = byTitle(res, 'Bad date');
    expect([bad.dueDate, bad.dueTime, bad.startDate]).toEqual([null, null, null]);
  });

  test('done from dueComplete or the completion list; completedAt from last activity else now', () => {
    expect(launch.done).toBe(true);
    expect(launch.completedAt).toBe(Date.parse('2026-03-05T15:00:00.000Z'));
    const retro = byTitle(res, 'Retro');
    expect(retro.done).toBe(true);
    expect(retro.completedAt).toBe(NOW);
    expect(byTitle(res, 'Press kit')).toMatchObject({ done: false, completedAt: null });
  });

  test('archived cards are imported as archived and ordered by pos', () => {
    const old = byTitle(res, 'Old banner');
    expect(old.archived).toBe(true);
    expect(old.order).toBe(0);
    expect(launch.order).toBe(1);
  });

  test('comment actions are counted, not imported', () => {
    expect(res.skipped.comments).toBe(2);
    expect(launch.comments).toEqual([]);
  });

  test('stats and summary report overdue against opts.today', () => {
    expect(res.stats).toEqual({ lists: 3, tasks: 5, archived: 1, done: 2, overdue: 1 });
    expect(res.summary).toBe(
      'Imported "Launch plan": 3 lists and 5 tasks (1 archived, 2 done, 1 overdue). '
      + 'Not imported: 2 comments, 2 archived lists, 2 cards in archived lists, 1 assignee with no matching workspace member.',
    );
  });

  test('ids are unique across everything produced', () => {
    const ids = [res.board.id, ...res.board.labels.map((l) => l.id), ...res.lists.map((l) => l.id)];
    res.tasks.forEach((t) => {
      ids.push(t.id, ...t.activity.map((a) => a.id));
      t.checklists.forEach((c) => ids.push(c.id, ...c.items.map((i) => i.id)));
    });
    expect(new Set(ids).size).toBe(ids.length);
  });
});

describe('scale', () => {
  test('a 300-card board maps in under 1 s', () => {
    const json = bigBoard(300);
    const t0 = performance.now();
    const res = mapTrelloExport(json, makeOpts({ members: [{ id: 'u0', email: 'x@y.z', name: 'Person 0' }] }));
    const ms = performance.now() - t0;
    expect(ms).toBeLessThan(1000);
    expect(res.tasks).toHaveLength(300);
    expect(res.lists).toHaveLength(5);
    expect(res.skipped.attachments).toBe(43);
    expect(res.skipped.unmatchedAssignees).toBe(250);
    // per-list orders are a contiguous 0..n-1 sequence
    res.lists.forEach((l) => {
      const orders = res.tasks.filter((t) => t.listId === l.id).map((t) => t.order);
      expect(orders).toEqual(orders.map((_, i) => i));
    });
    expect(new Set(res.tasks.map((t) => t.key)).size).toBe(300);
  });
});
