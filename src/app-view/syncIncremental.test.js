import { describe, expect, test } from 'vitest';
import { buildState, diffState, clone, reconcile, changedDocs, diffChanged, refreshShadow, stubBoard } from './sync';
import { bigWorkspace } from './perfFixture';

/*
 * The incremental save path (changedDocs → diffChanged → refreshShadow) must send exactly what
 * the full diff sends, in the same order, and leave the shadow equal to a fresh deep copy. Random
 * edits of every kind the app makes, applied in rounds like a person working.
 */
const INVERSE = ['tasks', 'lists', 'boards', 'series', 'comments', 'categories', 'stars', 'placements'];

function rng(seed) {
  let s = seed;
  return () => { s = (s * 16807) % 2147483647; return (s - 1) / 2147483646; };
}

function edits(S, rnd) {
  const pick = (o) => { const k = Object.keys(o); return k.length ? o[k[Math.floor(rnd() * k.length)]] : null; };
  const t = pick(S.tasks);
  let n = Math.floor(rnd() * 22);
  if (!t || !pick(S.lists)) n = 11;
  const id = 'x' + Math.floor(rnd() * 1e9).toString(36);
  switch (n) {
    case 0: t.title = 'Edited ' + id; break;
    case 1: t.listId = pick(S.lists).id; t.order = rnd(); break;
    case 2: S.tasks[id] = { id, key: '', boardId: t.boardId, listId: t.listId, title: 'New', attachments: [], comments: [], activity: [], checklists: [] }; break;
    case 3: delete S.tasks[t.id]; break;
    case 4: t.comments.push({ id, authorId: S.session.userId, body: 'Hi', createdAt: 1, reactions: {} }); break;
    case 5: if (t.comments[0]) t.comments[0].body = 'changed ' + id; break;
    case 6: t.comments = t.comments.slice(1); break;
    case 7: t.activity.push({ id, userId: S.session.userId, text: 'did a thing', at: 2 }); break;
    case 8: { const b = pick(S.boards).id; S.stars[b] = { id: b, order: rnd() }; break; }
    case 9: S.workspaces[S.currentWorkspaceId].name = 'WS ' + id; break;
    case 10: if (S.notifications[0]) S.notifications[0].read = !S.notifications[0].read; break;
    case 11: S.boards[id] = { id, wsId: S.currentWorkspaceId, name: 'B', listOrder: [], labels: [], memberIds: [] }; break;
    case 12: delete S.lists[pick(S.lists).id]; break;
    case 13: t.description = undefined; break;
    case 14: S.placements[id] = { id, taskId: t.id, boardId: pick(S.boards).id, listId: pick(S.lists).id, order: 1 }; break;
    case 15: S.votes[t.id] = { id: t.id, ids: [S.session.userId], pub: 0 }; break;
    case 16: S.prefs.sidebarCollapsed = !S.prefs.sidebarCollapsed; break;
    case 17: S.boards['stub' + id] = stubBoard('stub' + id, S.currentWorkspaceId); break;
    case 18: (t.checklists ||= []).push({ id, title: 'C', items: [{ id: id + 'i', text: 'a', done: false }] }); break;
    case 19: if (t.checklists && t.checklists[0]) t.checklists[0].items.forEach((i) => { i.done = !i.done; }); break;
    case 20: t.comments.push({ id, authorId: S.session.userId, body: 'pinned', createdAt: 3, reactions: { '👍': ['u1'] }, pin: { x: 1, y: 2 } }); break;
    default: S.users[S.session.userId].name = 'Me ' + id; break;
  }
}

describe('incremental sync matches the full diff', () => {
  test.each([1, 2, 3, 4, 5])('random edits, seed %i', (seed) => {
    const data = bigWorkspace({ boards: 3, lists: 3, tasks: 60, comments: 2, activity: 2, people: 4 });
    const S = buildState({ boot: data.boot, core: data.core, tasks: data.tasks, threads: data.threads, notes: data.notes, votes: [], placements: [] });
    let fullShadow = clone(S);
    const shadow = clone(S);
    const rnd = rng(seed * 7919);
    for (let round = 0; round < 120; round++) {
      const k = 1 + Math.floor(rnd() * 3);
      for (let i = 0; i < k; i++) edits(S, rnd);
      const changed = changedDocs(shadow, S);
      expect(diffChanged(shadow, S, changed)).toEqual(diffState(fullShadow, S));
      expect(diffChanged(S, shadow, changed).filter((o) => INVERSE.includes(o.c))).toEqual(diffState(S, fullShadow).filter((o) => INVERSE.includes(o.c)));
      refreshShadow(shadow, S, changed);
      fullShadow = clone(S);
      expect(JSON.parse(JSON.stringify(shadow))).toEqual(fullShadow);
    }
  });

  test('the shadow is a private copy: later edits to the store never leak into it', () => {
    const data = bigWorkspace({ boards: 1, lists: 2, tasks: 5, comments: 1, activity: 1, people: 2 });
    const S = buildState({ boot: data.boot, core: data.core, tasks: data.tasks, threads: data.threads, notes: data.notes, votes: [], placements: [] });
    const shadow = clone(S);
    S.tasks.t1.checklists = [{ id: 'c', title: 'C', items: [{ id: 'i', text: 'a', done: false }] }];
    refreshShadow(shadow, S);
    S.tasks.t1.checklists[0].items[0].done = true;
    S.prefs.theme = 'dark';
    expect(diffChanged(shadow, S)).toEqual([
      { c: 'users', id: 'u0', op: 'put', f: { prefs: S.prefs } },
      { c: 'tasks', id: 't1', op: 'put', f: { checklists: S.tasks.t1.checklists } },
    ].sort((a, b) => (a.c === 'users' ? -1 : 1) - (b.c === 'users' ? -1 : 1)));
  });

  test('reconcile leaves equal parts untouched (same objects and arrays)', () => {
    const data = bigWorkspace({ boards: 1, lists: 2, tasks: 5, comments: 2, activity: 1, people: 2 });
    const parts = { boot: data.boot, core: data.core, tasks: data.tasks, threads: data.threads, notes: data.notes, votes: [], placements: [] };
    const S = buildState(parts);
    const t0 = S.tasks.t0; const c1 = S.tasks.t1.comments; const t2 = S.tasks.t2;
    data.tasks[2].title = 'Changed remotely';
    reconcile(S, buildState(parts));
    expect(S.tasks.t0).toBe(t0);
    expect(S.tasks.t1.comments).toBe(c1);
    expect(S.tasks.t2).toBe(t2);
    expect(S.tasks.t2.title).toBe('Changed remotely');
    expect(JSON.parse(JSON.stringify(S))).toEqual(JSON.parse(JSON.stringify({ ...buildState(parts), demoDate: S.demoDate })));
  });
});
