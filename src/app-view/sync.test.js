import { describe, expect, test } from 'vitest';
import { diffState, applyOps, reconcile, clone } from './sync';

function base() {
  return {
    session: { userId: 'u1' },
    users: { u1: { id: 'u1', name: 'Dana' } },
    workspaces: { ws: { id: 'ws', name: 'Team', ownerId: 'u1', roles: { u1: 'owner', u2: 'member' }, memberIds: ['u1', 'u2'] } },
    currentWorkspaceId: 'ws', prefs: { notify: {} },
    boards: { b: { id: 'b', wsId: 'ws', name: 'Sprint', listOrder: ['l'], labels: [], memberIds: ['u1'] } },
    lists: { l: { id: 'l', boardId: 'b', name: 'To do' } },
    series: {},
    tasks: { t: { id: 't', key: 'TSK-1', boardId: 'b', listId: 'l', title: 'Old', attachments: [], comments: [], activity: [] } },
    notifications: [], invitations: [],
  };
}

describe('diffState', () => {
  test('field edits become minimal puts; server-owned fields are never sent', () => {
    const prev = base(); const next = clone(prev);
    next.tasks.t.title = 'New'; next.tasks.t.key = 'TSK-99';
    expect(diffState(prev, next)).toEqual([{ c: 'tasks', id: 't', op: 'put', f: { title: 'New' } }]);
  });
  test('comments and history become their own rows; in-flight uploads stay local', () => {
    const prev = base(); const next = clone(prev);
    next.tasks.t.comments.push({ id: 'c1', authorId: 'u1', body: 'Hi' });
    next.tasks.t.activity.push({ id: 'a1', userId: 'u1', text: 'commented' });
    next.tasks.t.attachments.push({ id: 'f1', name: 'a.png', progress: 40 });
    const ops = diffState(prev, next);
    expect(ops.map((o) => o.c).sort()).toEqual(['activity', 'comments']);
  });
  test('removing someone from a workspace is a member delete; role changes are puts', () => {
    const prev = base(); const next = clone(prev);
    next.workspaces.ws.memberIds = ['u1']; delete next.workspaces.ws.roles.u2;
    expect(diffState(prev, next)).toEqual([{ c: 'members', id: 'ws:u2', op: 'del' }]);
  });
  test('new boards carry their workspace and come before their lists', () => {
    const prev = base(); const next = clone(prev);
    next.boards.b2 = { id: 'b2', wsId: 'ws', name: 'New', listOrder: ['l2'], labels: [], memberIds: ['u1'] };
    next.lists.l2 = { id: 'l2', boardId: 'b2', name: 'To do' };
    const ops = diffState(prev, next);
    expect(ops.map((o) => o.c)).toEqual(['boards', 'lists']);
    expect(ops[0].f.wsId).toBe('ws');
  });
});

describe('replay and reconcile', () => {
  test('unconfirmed ops replay on top of a fresh snapshot', () => {
    const prev = base(); const next = clone(prev);
    next.tasks.t.title = 'Mine';
    const ops = diffState(prev, next);
    const fresh = base(); fresh.tasks.t.listId = 'l'; fresh.boards.b.name = 'Renamed by Priya';
    applyOps(fresh, ops);
    expect(fresh.tasks.t.title).toBe('Mine');
    expect(fresh.boards.b.name).toBe('Renamed by Priya');
  });
  test('reconcile keeps object identity so open dialogs still hold live objects', () => {
    const live = base(); const held = live.tasks.t;
    const fresh = base(); fresh.tasks.t.title = 'Updated';
    reconcile(live, fresh);
    expect(live.tasks.t).toBe(held);
    expect(held.title).toBe('Updated');
  });
});

describe('sidebar: categories and stars', () => {
  test('a new category goes before the board moved into it, and carries its workspace', () => {
    const prev = base(); const next = clone(prev);
    next.categories = { c1: { id: 'c1', wsId: 'ws', name: 'Marketing', order: 1024, createdBy: 'u1', createdAt: 1 } };
    next.boards.b.categoryId = 'c1'; next.boards.b.sidebarOrder = 1024;
    expect(diffState(prev, next)).toEqual([
      { c: 'categories', id: 'c1', op: 'put', f: { name: 'Marketing', order: 1024, wsId: 'ws' } },
      { c: 'boards', id: 'b', op: 'put', f: { categoryId: 'c1', sidebarOrder: 1024 } },
    ]);
  });
  test('stars are my own rows: put with the order, delete to unstar', () => {
    const prev = base(); prev.stars = { b: { id: 'b', order: 1 } };
    const next = clone(prev);
    next.stars.b.order = 5; next.stars.b2 = { id: 'b2', order: 9 };
    expect(diffState(prev, next)).toEqual([{ c: 'stars', id: 'b', op: 'put', f: { order: 5 } }, { c: 'stars', id: 'b2', op: 'put', f: { order: 9 } }]);
    delete next.stars.b;
    expect(diffState(prev, next).filter((o) => o.op === 'del')).toEqual([{ c: 'stars', id: 'b', op: 'del' }]);
  });
  test('the legacy starred flag is never sent', () => {
    const prev = base(); const next = clone(prev);
    next.boards.b.starred = true;
    expect(diffState(prev, next)).toEqual([]);
  });
  test('replaying a category delete returns its boards to Boards until the server says so', () => {
    const S = base(); S.categories = { c1: { id: 'c1', wsId: 'ws', name: 'X', order: 1 } }; S.boards.b.categoryId = 'c1';
    applyOps(S, [{ c: 'categories', id: 'c1', op: 'del' }, { c: 'stars', id: 'b', op: 'put', f: { order: 3 } }]);
    expect(S.categories).toEqual({});
    expect(S.boards.b.categoryId).toBeNull();
    expect(S.stars).toEqual({ b: { id: 'b', order: 3 } });
  });
});

describe('votes', () => {
  test('only my own vote is sent: put to vote, delete to take it back', () => {
    const prev = base(); prev.votes = { t: { id: 't', ids: ['u2'], pub: 3 } };
    const next = clone(prev);
    next.votes.t.ids.push('u1');
    next.votes.t.pub = 4; // visitors' counts are read-only
    expect(diffState(prev, next)).toEqual([{ c: 'votes', id: 't', op: 'put' }]);
    expect(diffState(next, prev)).toEqual([{ c: 'votes', id: 't', op: 'del' }]);
  });
  test('replaying a vote adds me once; a delete removes only me', () => {
    const S = base(); S.votes = { t: { id: 't', ids: ['u2'], pub: 1 } };
    applyOps(S, [{ c: 'votes', id: 't', op: 'put' }, { c: 'votes', id: 't', op: 'put' }, { c: 'votes', id: 't2', op: 'put' }]);
    expect(S.votes.t).toEqual({ id: 't', ids: ['u2', 'u1'], pub: 1 });
    expect(S.votes.t2.ids).toEqual(['u1']);
    applyOps(S, [{ c: 'votes', id: 't', op: 'del' }]);
    expect(S.votes.t.ids).toEqual(['u2']);
  });
});
