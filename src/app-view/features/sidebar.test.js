import { describe, expect, test } from 'vitest';
import { sidebarModel, sortSection, placeAt, categoriesOf } from './sidebar';

function state() {
  const b = (id, extra = {}) => ({ id, wsId: 'ws', name: id, visibility: 'workspace', memberIds: ['u1'], ...extra });
  return {
    currentWorkspaceId: 'ws',
    workspaces: { ws: { id: 'ws', roles: { u1: 'owner', u2: 'member' }, memberIds: ['u1', 'u2'] } },
    boards: {
      alpha: b('alpha'), beta: b('beta', { categoryId: 'c1', sidebarOrder: 2048 }), gamma: b('gamma', { categoryId: 'c1', sidebarOrder: 1024 }),
      delta: b('delta', { categoryId: 'gone' }), old: b('old', { archived: true }), secret: b('secret', { visibility: 'private', categoryId: 'c1' }),
      other: { ...b('other'), wsId: 'ws2' },
    },
    categories: { c1: { id: 'c1', wsId: 'ws', name: 'Marketing', order: 2 }, c0: { id: 'c0', wsId: 'ws', name: 'Design', order: 1 }, cx: { id: 'cx', wsId: 'ws2', name: 'Theirs', order: 0 } },
    stars: { delta: { id: 'delta', order: 2 }, gamma: { id: 'gamma', order: 1 }, old: { id: 'old', order: 0 } },
  };
}

describe('sidebarModel', () => {
  test('categorised boards leave Boards; unknown categories fall back to Boards; archived stay out', () => {
    const m = sidebarModel(state(), 'u1');
    expect(m.categories.map((c) => [c.category.name, c.boards.map((b) => b.id)])).toEqual([['Design', []], ['Marketing', ['gamma', 'beta', 'secret']]]);
    expect(m.boards.map((b) => b.id)).toEqual(['alpha', 'delta']);
  });
  test('Starred is my shortcuts in my order, and they stay in their section too', () => {
    const m = sidebarModel(state(), 'u1');
    expect(m.starred.map((b) => b.id)).toEqual(['gamma', 'delta']);
    expect(m.categories[1].boards.some((b) => b.id === 'gamma')).toBe(true);
  });
  test('people only see the boards in a category they can see', () => {
    const m = sidebarModel(state(), 'u2');
    expect(m.categories[1].boards.map((b) => b.id)).toEqual(['gamma', 'beta']);
  });
  test('categories are per workspace, by order', () => {
    expect(categoriesOf(state()).map((c) => c.id)).toEqual(['c0', 'c1']);
  });
});

describe('ordering', () => {
  test('placed boards first by order, then the rest by name', () => {
    const rows = [{ id: 'z', name: 'Zed' }, { id: 'b', name: 'B', sidebarOrder: 5 }, { id: 'a', name: 'Alpha' }, { id: 'c', name: 'C', sidebarOrder: 1 }];
    expect(sortSection(rows).map((r) => r.id)).toEqual(['c', 'b', 'a', 'z']);
  });
  const key = (x) => x.order;
  test('drops land between neighbours, at either end, or first in an empty list', () => {
    const list = [{ id: 'a', order: 100 }, { id: 'b', order: 200 }];
    expect(placeAt(list, 'b', key)).toEqual({ order: 150, renumber: [] });
    expect(placeAt(list, 'a', key)).toEqual({ order: 100 - 1024, renumber: [] });
    expect(placeAt(list, null, key)).toEqual({ order: 200 + 1024, renumber: [] });
    expect(placeAt(list, 'not-a-board', key)).toEqual({ order: 1224, renumber: [] });
    expect(placeAt([], null, key)).toEqual({ order: 1024, renumber: [] });
  });
  test('unplaced items or a used-up gap renumber the whole list', () => {
    expect(placeAt([{ id: 'a', order: null }, { id: 'b', order: null }], 'b', key)).toEqual({ order: 2048, renumber: [['a', 1024], ['b', 3072]] });
    expect(placeAt([{ id: 'a', order: 1 }, { id: 'b', order: 1 + 1e-9 }], 'b', key)).toEqual({ order: 2048, renumber: [['a', 1024], ['b', 3072]] });
  });
});
