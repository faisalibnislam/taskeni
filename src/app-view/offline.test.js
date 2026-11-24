import { describe, expect, it, vi } from 'vitest';
import { createOfflineStore, memoryBackend } from './offline';
import { bannerText } from './ConnectionBanner';

vi.mock('@/ds', () => ({ DS: {} }));

const store = () => createOfflineStore(memoryBackend());

describe('outbox', () => {
  it('keeps batches per person, oldest first, until removed', async () => {
    const s = store();
    const a = await s.addBatch('u1', { id: 'b1', ops: [1] });
    await s.addBatch('u2', { id: 'x', ops: [] });
    await s.addBatch('u1', { id: 'b2', ops: [2] });
    await s.addBatch('u1', { id: 'b3', ops: [3] });
    expect((await s.batches('u1')).map((b) => b.id)).toEqual(['b1', 'b2', 'b3']);
    await s.removeBatch(a);
    expect((await s.batches('u1')).map((b) => b.id)).toEqual(['b2', 'b3']);
    expect((await s.batches('u2')).map((b) => b.id)).toEqual(['x']);
  });

  it('orders many batches made in the same millisecond', async () => {
    const s = store();
    vi.spyOn(Date, 'now').mockReturnValue(1_800_000_000_000);
    for (let i = 0; i < 12; i++) await s.addBatch('u1', { id: 'b' + i, ops: [] });
    vi.restoreAllMocks();
    expect((await s.batches('u1')).map((b) => b.id)).toEqual(Array.from({ length: 12 }, (_, i) => 'b' + i));
  });
});

describe('snapshots', () => {
  it('opens the last workspace of the last person, or a named one', async () => {
    const s = store();
    await s.saveSnapshot('u1', 'ws1', { wsId: 'ws1', core: { boards: [1] } });
    await s.saveSnapshot('u1', 'ws2', { wsId: 'ws2', core: { boards: [2] } });
    expect(await s.lastUser()).toBe('u1');
    expect((await s.loadSnapshot('u1')).wsId).toBe('ws2');
    expect((await s.loadSnapshot('u1', 'ws1')).core.boards).toEqual([1]);
    expect(await s.loadSnapshot('u2')).toBeNull();
    expect(await s.loadSnapshot('u1', 'nope')).toBeNull();
  });

  it('signing out removes the person’s copies and unsent edits only', async () => {
    const s = store();
    await s.saveSnapshot('u2', 'ws9', { wsId: 'ws9' });
    await s.saveSnapshot('u1', 'ws1', { wsId: 'ws1' });
    await s.addBatch('u1', { id: 'b1', ops: [] });
    await s.addBatch('u2', { id: 'b2', ops: [] });
    s.setPending(1);
    await s.clearUser('u1');
    expect(await s.loadSnapshot('u1', 'ws1')).toBeNull();
    expect(await s.batches('u1')).toEqual([]);
    expect(await s.lastUser()).toBeNull();
    expect((await s.loadSnapshot('u2', 'ws9')).wsId).toBe('ws9');
    expect(await s.batches('u2')).toHaveLength(1);
    expect(s.pendingCount()).toBe(0);
  });
});

describe('waiting count', () => {
  it('tells subscribers when it changes', () => {
    const s = store();
    const fn = vi.fn();
    const off = s.subscribePending(fn);
    s.setPending(3);
    s.setPending(3);
    s.setPending(0);
    off();
    s.setPending(5);
    expect(fn).toHaveBeenCalledTimes(2);
    expect(s.pendingCount()).toBe(5);
  });
});

describe('bannerText', () => {
  it('says what waits', () => {
    expect(bannerText({ down: false, fromSaved: false, waiting: 0 })).toBeNull();
    expect(bannerText({ down: false, fromSaved: false, waiting: 2 })).toBe('Syncing 2 changes…');
    expect(bannerText({ down: true, fromSaved: false, waiting: 1 })).toBe('Reconnecting… 1 change waiting to sync.');
    expect(bannerText({ down: true, fromSaved: false, waiting: 0 })).toMatch(/^Reconnecting… Changes you make now sync/);
    expect(bannerText({ down: false, fromSaved: true, waiting: 4 })).toMatch(/offline.*4 changes will sync/);
  });
});
