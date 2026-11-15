import { expect, test } from 'vitest';
import { createSaveQueue } from './saveQueue';

function deferred() {
  let resolve;
  const promise = new Promise((done) => { resolve = done; });
  return { promise, resolve };
}

test('an edit to an imported task waits for every chunk that creates it', async () => {
  const enqueue = createSaveQueue();
  const firstChunk = deferred();
  const calls = [];
  const tasks = new Set();
  const importing = enqueue(async () => {
    calls.push('import chunk 1');
    await firstChunk.promise;
    calls.push('import chunk 2');
    tasks.add('last-task');
  });
  const editing = enqueue(async () => {
    expect(tasks.has('last-task')).toBe(true);
    calls.push('edit last-task');
  });
  await Promise.resolve();
  expect(calls).toEqual(['import chunk 1']);
  firstChunk.resolve();
  await Promise.all([importing, editing]);
  expect(calls).toEqual(['import chunk 1', 'import chunk 2', 'edit last-task']);
});

test('a rejected save does not stall later edits', async () => {
  const enqueue = createSaveQueue();
  const failed = enqueue(async () => { throw new Error('No permission'); });
  const next = enqueue(async () => 'saved');
  await expect(failed).rejects.toThrow('No permission');
  await expect(next).resolves.toBe('saved');
});
