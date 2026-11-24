/*
 * What the app keeps on this device so it opens and takes edits with no network
 * (docs/CROSS_PLATFORM.md › Offline). One IndexedDB database, one key-value store:
 *
 *   snap:<userId>:<wsId>   the last live data of a workspace this person opened (AppRoot saves it)
 *   last                   { userId, wsId }: whose data to open when the server can't be reached
 *   out:<userId>:<seq>     edits not yet confirmed by the server, oldest first (the controller adds
 *                          them before sending and removes them once the server answers)
 *
 * Signing out clears that person's keys. The backend is swappable so tests can use a Map.
 */

const DB_NAME = 'taskeni-offline';
const STORE = 'kv';

/** IndexedDB as a sorted key-value store. Every call resolves (null/[] on failure): offline support is best effort. */
export function idbBackend(idb = typeof indexedDB !== 'undefined' ? indexedDB : null) {
  let opening = null;
  const open = () => {
    if (!idb) return Promise.resolve(null);
    opening ||= new Promise((resolve) => {
      try {
        const req = idb.open(DB_NAME, 1);
        req.onupgradeneeded = () => { if (!req.result.objectStoreNames.contains(STORE)) req.result.createObjectStore(STORE); };
        req.onsuccess = () => resolve(req.result);
        req.onerror = () => resolve(null);
        req.onblocked = () => resolve(null);
      } catch { resolve(null); }
    });
    return opening;
  };
  const run = (mode, fn) => open().then((db) => new Promise((resolve) => {
    if (!db) { resolve(mode === 'list' ? [] : null); return; }
    try {
      const tx = db.transaction(STORE, mode === 'list' || mode === 'get' ? 'readonly' : 'readwrite');
      const out = fn(tx.objectStore(STORE));
      tx.oncomplete = () => resolve(out.result !== undefined ? out.result : null);
      tx.onerror = () => resolve(mode === 'list' ? [] : null);
      tx.onabort = () => resolve(mode === 'list' ? [] : null);
    } catch { resolve(mode === 'list' ? [] : null); }
  }));
  const range = (prefix) => IDBKeyRange.bound(prefix, prefix + '￿');
  return {
    get: (key) => run('get', (s) => s.get(key)),
    put: (key, value) => run('put', (s) => s.put(value, key)),
    del: (key) => run('del', (s) => s.delete(key)),
    /** Values whose key starts with prefix, in key order. */
    list: (prefix) => run('list', (s) => s.getAll(range(prefix))),
    delPrefix: (prefix) => run('del', (s) => s.delete(range(prefix))),
  };
}

/** A Map with the same interface (tests, and browsers without IndexedDB). */
export function memoryBackend() {
  const m = new Map();
  const sorted = (prefix) => [...m.keys()].filter((k) => k.startsWith(prefix)).sort();
  return {
    get: async (k) => (m.has(k) ? structuredClone(m.get(k)) : null),
    put: async (k, v) => { m.set(k, structuredClone(v)); return null; },
    del: async (k) => { m.delete(k); return null; },
    list: async (prefix) => sorted(prefix).map((k) => structuredClone(m.get(k))),
    delPrefix: async (prefix) => { for (const k of sorted(prefix)) m.delete(k); return null; },
  };
}

// Keys sort in the order edits were made: milliseconds, then a counter for edits in the same one.
let lastMs = 0;
let counter = 0;
function nextSeq() {
  const ms = Date.now();
  if (ms === lastMs) counter += 1; else { lastMs = ms; counter = 0; }
  return String(ms).padStart(15, '0') + '.' + String(counter).padStart(6, '0');
}

export function createOfflineStore(backend) {
  // How many edits are waiting for the server, for the connection banner.
  let pending = 0;
  const listeners = new Set();
  const setPending = (n) => { if (n !== pending) { pending = n; listeners.forEach((fn) => fn()); } };

  return {
    /* ───── the outbox ───── */
    /** Keeps a batch ({ id, ops }) until the server confirms it. Returns its key. */
    async addBatch(userId, batch) {
      const key = 'out:' + userId + ':' + nextSeq();
      await backend.put(key, { key, id: batch.id, ops: batch.ops, at: Date.now() });
      return key;
    },
    removeBatch: (key) => backend.del(key),
    /** This person's unsent batches, oldest first: [{ key, id, ops, at }]. */
    batches: (userId) => backend.list('out:' + userId + ':'),

    /* ───── workspace snapshots ───── */
    async saveSnapshot(userId, wsId, data) {
      await backend.put('snap:' + userId + ':' + (wsId || '-'), { ...data, savedAt: Date.now() });
      await backend.put('last', { userId, wsId: wsId || null });
    },
    /** The saved data for a workspace, or for the last one opened (wsId omitted); null if none. */
    async loadSnapshot(userId, wsId) {
      let ws = wsId;
      if (ws === undefined) {
        const last = await backend.get('last');
        if (!last || last.userId !== userId) return null;
        ws = last.wsId;
      }
      return backend.get('snap:' + userId + ':' + (ws || '-'));
    },
    lastUser: async () => { const last = await backend.get('last'); return last ? last.userId : null; },

    /** Signing out: this person's snapshots and unsent edits leave the device. */
    async clearUser(userId) {
      await backend.delPrefix('snap:' + userId + ':');
      await backend.delPrefix('out:' + userId + ':');
      const last = await backend.get('last');
      if (last && last.userId === userId) await backend.del('last');
      setPending(0);
    },

    /* ───── waiting count ───── */
    setPending,
    pendingCount: () => pending,
    subscribePending: (fn) => { listeners.add(fn); return () => listeners.delete(fn); },
  };
}

/** The app's store (IndexedDB in the browser). */
export const offline = createOfflineStore(typeof indexedDB !== 'undefined' ? idbBackend() : memoryBackend());
