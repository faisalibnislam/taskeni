import { afterEach, expect, test, vi } from 'vitest';
// These tests exercise the real controller's persistence lifecycle without rendering its views.
vi.mock('@/ds', () => ({ DS: {} }));
vi.mock('./generated/View', () => ({ default: () => null }));
vi.mock('./features', () => ({ GlobalLayer: () => null }));
vi.mock('./features/inbox/InboxPage', () => ({ myNotifications: () => [] }));
import TaskeniApp from './controller';
import { clone } from './sync';
import { offline } from './offline';

afterEach(async () => { vi.unstubAllGlobals(); await offline.clearUser('u1'); });

function controller(apply, data = { wsId: 'ws' }) {
  const app = new TaskeniApp({ data, api: { apply } });
  app.setState = (patch) => { Object.assign(app.state, typeof patch === 'function' ? patch(app.state) : patch); };
  app.pushToast = vi.fn();
  app.ingest = vi.fn();
  app.S = { session: { userId: 'u1' }, currentWorkspaceId: 'ws', tasks: {} };
  app._shadow = clone(app.S);
  app._pendingOps = [];
  return app;
}

test('controller saves a multi-chunk import before an edit to its final task', async () => {
  let releaseFirst;
  const wait = new Promise((resolve) => { releaseFirst = resolve; });
  const saved = new Map();
  const sizes = [];
  const apply = vi.fn(async ({ ops }) => {
    sizes.push(ops.length);
    if (sizes.length === 1) await wait;
    for (const op of ops) {
      if (!op.f.boardId) expect(saved.has(op.id)).toBe(true);
      saved.set(op.id, { ...saved.get(op.id), ...op.f });
    }
    return {};
  });
  const app = controller(apply);
  for (let i = 0; i < 401; i++) app.S.tasks['t' + i] = { id: 't' + i, title: 'Imported', boardId: 'b1', listId: 'l1' };
  const importing = app.flush();
  app.S.tasks.t400.title = 'Edited while saving';
  const editing = app.flush();
  await vi.waitFor(() => expect(sizes).toEqual([400]));
  releaseFirst();
  await Promise.all([importing, editing]);
  expect(sizes).toEqual([400, 1, 1]);
  expect(saved.get('t400').title).toBe('Edited while saving');
  expect(app._pendingOps).toEqual([]);
  expect(app.pushToast).not.toHaveBeenCalled();
});

test('unmounting an account stops its remaining chunks and queued edits', async () => {
  let releaseFirst;
  const wait = new Promise((resolve) => { releaseFirst = resolve; });
  const apply = vi.fn(() => wait);
  const app = controller(apply);
  for (let i = 0; i < 401; i++) app.S.tasks['t' + i] = { id: 't' + i, title: 'Private draft', boardId: 'b1' };
  const first = app.flush();
  app.S.tasks.t400.title = 'Private edit';
  const second = app.flush();
  await vi.waitFor(() => expect(apply).toHaveBeenCalledTimes(1));
  vi.stubGlobal('window', { removeEventListener: vi.fn() });
  app.componentWillUnmount();
  releaseFirst({});
  await Promise.all([first, second]);
  expect(apply).toHaveBeenCalledTimes(1);
  expect(app.pushToast).not.toHaveBeenCalled();
});

test('edits are kept on the device until the server confirms them, each batch with an id', async () => {
  let release;
  const wait = new Promise((resolve) => { release = resolve; });
  const apply = vi.fn(() => wait);
  const app = controller(apply);
  app.S.tasks.t1 = { id: 't1', title: 'Draft', boardId: 'b1' };
  const saving = app.flush();
  await vi.waitFor(() => expect(apply).toHaveBeenCalledTimes(1));
  const { batchId } = apply.mock.calls[0][0];
  expect(batchId).toMatch(/^sb_/);
  expect((await offline.batches('u1')).map((b) => b.id)).toEqual([batchId]);
  expect(offline.pendingCount()).toBe(1);
  release({});
  await saving;
  expect(await offline.batches('u1')).toEqual([]);
  expect(offline.pendingCount()).toBe(0);
});

test('started from the saved copy, edits wait for live data and then go in order', async () => {
  const seen = [];
  const apply = vi.fn(async ({ ops, batchId }) => { seen.push([batchId, ops[0].f.title]); return {}; });
  const app = controller(apply, { wsId: 'ws', offline: true });
  app.S.tasks.t1 = { id: 't1', title: 'First', boardId: 'b1' };
  const one = app.flush();
  app.S.tasks.t1.title = 'Second';
  const two = app.flush();
  await new Promise((r) => setTimeout(r, 20));
  expect(apply).not.toHaveBeenCalled();
  expect(await offline.batches('u1')).toHaveLength(2);
  // The live data arrives.
  const prev = app.props;
  app.props = { ...prev, data: { wsId: 'ws' } };
  app.componentDidUpdate(prev);
  await Promise.all([one, two]);
  expect(seen.map((x) => x[1])).toEqual(['First', 'Second']);
  expect(new Set(seen.map((x) => x[0])).size).toBe(2);
  expect(await offline.batches('u1')).toEqual([]);
});

test('edits left on the device by an earlier visit are sent first, with their original ids', async () => {
  await offline.addBatch('u1', { id: 'sb_saved_1', ops: [{ c: 'tasks', id: 't9', op: 'put', f: { title: 'From last time' } }] });
  const sent = [];
  const apply = vi.fn(async ({ batchId }) => { sent.push(batchId); return {}; });
  const app = controller(apply);
  const restoring = app.restoreOutbox('u1');
  app.S.tasks.t1 = { id: 't1', title: 'New', boardId: 'b1' };
  const editing = app.flush();
  await Promise.all([restoring, editing]);
  expect(sent[0]).toBe('sb_saved_1');
  expect(sent).toHaveLength(2);
  expect(app.ingest).toHaveBeenCalled();
  expect(await offline.batches('u1')).toEqual([]);
});

test('a batch the server refuses leaves the device too, with a notice', async () => {
  const apply = vi.fn(async () => { throw new Error('No access'); });
  const app = controller(apply);
  app.S.tasks.t1 = { id: 't1', title: 'Nope', boardId: 'b1' };
  await app.flush();
  expect(app.pushToast).toHaveBeenCalledWith(expect.objectContaining({ tone: 'error' }));
  expect(await offline.batches('u1')).toEqual([]);
  expect(app._pendingOps).toEqual([]);
});

test('a touch that lifted a card but never moved opens the task (a slow tap)', () => {
  const app = controller(vi.fn());
  app.S.tasks.t1 = { id: 't1', title: 'Card', boardId: 'b1' };
  app.openTask = vi.fn();
  app.cancelPress = vi.fn(() => { app._press = null; });
  app.dragEnd = vi.fn();
  app._press = { kind: 'task', id: 't1', touch: true, started: true, maxDist: 3, at: Date.now() - 320 };
  app.pointerUp();
  expect(app.openTask).toHaveBeenCalledWith(app.S.tasks.t1);
  expect(app.dragEnd).not.toHaveBeenCalled();
  expect(app._justDragged).toBe(true);
});

test('a real drag, a long hold or a mouse drag still ends as a drag and opens nothing', () => {
  for (const press of [
    { touch: true, started: true, maxDist: 40, at: Date.now() - 400 },
    { touch: true, started: true, maxDist: 2, at: Date.now() - 1500 },
    { touch: false, started: true, maxDist: 2, at: Date.now() - 100 },
  ]) {
    const app = controller(vi.fn());
    app.S.tasks.t1 = { id: 't1', title: 'Card', boardId: 'b1' };
    app.openTask = vi.fn();
    app.dragEnd = vi.fn(() => { app._press = null; });
    app._press = { kind: 'task', id: 't1', ...press };
    app.pointerUp();
    expect(app.openTask).not.toHaveBeenCalled();
    expect(app.dragEnd).toHaveBeenCalled();
    expect(app._justDragged).toBe(true);
  }
});
