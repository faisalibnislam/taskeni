import { afterEach, expect, test, vi } from 'vitest';
// These tests exercise the real controller's persistence lifecycle without rendering its views.
vi.mock('@/ds', () => ({ DS: {} }));
vi.mock('./generated/View', () => ({ default: () => null }));
vi.mock('./features', () => ({ GlobalLayer: () => null }));
vi.mock('./features/inbox/InboxPage', () => ({ myNotifications: () => [] }));
import TaskeniApp from './controller';
import { clone } from './sync';

afterEach(() => vi.unstubAllGlobals());

function controller(apply) {
  const app = new TaskeniApp({ data: { wsId: 'ws' }, api: { apply } });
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
  await Promise.resolve();
  expect(sizes).toEqual([400]);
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
  await Promise.resolve();
  vi.stubGlobal('window', { removeEventListener: vi.fn() });
  app.componentWillUnmount();
  releaseFirst({});
  await Promise.all([first, second]);
  expect(apply).toHaveBeenCalledTimes(1);
  expect(app.pushToast).not.toHaveBeenCalled();
});
