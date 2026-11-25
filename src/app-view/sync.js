/*
 * Client side of Taskeni's sync layer.
 *
 * The app logic (ported from the design prototype) reads and mutates one in-memory store `S`.
 * This module:
 *   1. builds `S` from the Convex query results (`buildState`),
 *   2. turns local edits into field-level ops by diffing `S` against a shadow copy (`diffState`),
 *   3. replays not-yet-confirmed ops on top of fresh server data (`applyOps`), and
 *   4. merges a new snapshot into the live store in place (`reconcile`), so objects the UI
 *      captured in closures (an open dialog's task, a checklist) stay the live objects.
 *
 * Server counterpart: convex/sync.ts.
 */
import { todayISO } from '@/shared/core';

const COLLS = ['categories', 'boards', 'lists', 'series', 'tasks'];
const WS_FIELDS = ['name', 'icon', 'avatar', 'timezone', 'defaultVisibility', 'ownerId'];
const PROFILE_FIELDS = ['name', 'title', 'color', 'avatar', 'timezone'];
// Fields the server owns. Local values are provisional and never sent.
const SERVER_OWNED = {
  tasks: new Set(['id', 'key', 'comments', 'activity', 'wsId', 'createdAt', 'createdBy', 'updatedAt', 'startedAt', 'settledAt', 'listEnteredAt', 'listTime', 'idleFiredFor', 'snoozedBy', 'homeHidden']),
  boards: new Set(['id', 'creatorId', 'createdAt', 'starred']),
  categories: new Set(['id', 'wsId', 'createdBy', 'createdAt']),
  lists: new Set(['id', 'wsId']),
  series: new Set(['id', 'wsId', 'createdAt', 'createdBy']),
};

const byId = (rows) => {
  const out = {};
  for (const r of rows || []) out[r.id] = r;
  return out;
};
export const clone = (x) => (x === undefined ? undefined : JSON.parse(JSON.stringify(x)));

export function deepEqual(a, b) {
  if (a === b) return true;
  if (a == null || b == null) return a == b; // null and undefined are the same "empty" to the server
  if (typeof a !== 'object' || typeof b !== 'object') return false;
  if (Array.isArray(a) !== Array.isArray(b)) return false;
  if (Array.isArray(a)) {
    if (a.length !== b.length) return false;
    for (let i = 0; i < a.length; i++) if (!deepEqual(a[i], b[i])) return false;
    return true;
  }
  const ka = Object.keys(a).filter((k) => a[k] !== undefined);
  const kb = Object.keys(b).filter((k) => b[k] !== undefined);
  if (ka.length !== kb.length) return false;
  for (const k of ka) if (!deepEqual(a[k], b[k])) return false;
  return true;
}

/* ───────── 1. server snapshot → store ───────── */

export function buildState(parts) {
  const { boot, core, tasks, threads, notes, votes, placements } = parts;
  const S = {
    version: 4,
    demoDate: todayISO(),
    session: {
      userId: boot.userId,
      startedAt: boot.account.sessionStartedAt || Date.now(),
      ...(boot.onboarding ? { onboarding: { ...boot.onboarding } } : {}),
    },
    users: clone(boot.users),
    workspaces: clone(boot.workspaces),
    currentWorkspaceId: boot.currentWorkspaceId,
    boards: byId(clone(core ? core.boards : [])),
    // Sidebar: the workspace's shared categories, and my own starred boards ({ id: boardId, order }).
    categories: byId(clone(core ? core.categories : [])),
    stars: byId(clone(core ? core.stars : [])),
    // Votes on boards with Votes on: { [taskId]: { id, ids: [userId…], pub: visitor count } }. Mine sync as "votes".
    votes: byId(clone(votes || [])),
    // One task on several boards: { [placementId]: { id, taskId, boardId, listId, order, … } }. Syncs as "placements".
    placements: byId(clone(placements || [])),
    lists: byId(clone(core ? core.lists : [])),
    series: byId(clone(core ? core.series : [])),
    tasks: {},
    invitations: clone((core ? core.invitations : []).concat((boot.myInvitations || []).map((i) => ({ ...i, mine: true })))),
    notifications: clone(notes || []),
    archive: [],
    prefs: Object.assign({ sidebarCollapsed: false, notify: { assigned: true, mentions: true, comments: true, deadlines: true } }, clone(boot.prefs || {})),
    accounts: [{
      email: boot.account.email, userId: boot.userId, verified: boot.account.verified !== false,
      tfa: boot.account.tfa ? { enabled: true, enabledAt: boot.account.tfa.enabledAt, backup: new Array(boot.account.tfa.backupLeft).fill('•') } : null,
    }],
  };
  for (const t of clone(tasks || [])) {
    t.comments = [];
    t.activity = [];
    S.tasks[t.id] = t;
    // A task placed on a board I can see, whose home board I can't: a local stand-in board (never
    // synced, never listed) so every screen can name it without learning anything about it.
    if (!S.boards[t.boardId]) S.boards[t.boardId] = stubBoard(t.boardId, t.wsId || boot.currentWorkspaceId);
  }
  if (threads) {
    for (const c of threads.comments) {
      const t = S.tasks[c.taskId];
      if (t) t.comments.push({ id: c.id, authorId: c.authorId, body: c.body, createdAt: c.createdAt, editedAt: c.editedAt ?? null, reactions: c.reactions || {}, pin: c.pin || null });
    }
    for (const a of threads.activity) {
      const t = S.tasks[a.taskId];
      if (t) t.activity.push({ id: a.id, userId: a.userId, text: a.text, at: a.at });
    }
    for (const t of Object.values(S.tasks)) {
      t.comments.sort((x, y) => x.createdAt - y.createdAt);
      t.activity.sort((x, y) => x.at - y.at);
    }
  }
  return S;
}

/** The stand-in for a home board the viewer can't see (see buildState). */
export function stubBoard(id, wsId) {
  return {
    id, wsId, stub: true, name: 'A private board', description: '', visibility: 'private', memberIds: [], labels: [], listOrder: [],
    fields: [], savedFilters: [], templates: [], archived: false, completionListId: null, icon: 'lock',
  };
}

/* ───────── 2. store diff → ops ───────── */

function syncableAttachments(list) {
  // Uploads still in flight have no storage id; they join the synced state once they finish.
  // An imported file names its original instead (`from`); the server finds the file and sends it back with its storage id.
  return (list || []).filter((a) => a && (a.storageId || a.from)).map((a) => (a.storageId
    ? { id: a.id, name: a.name, mime: a.mime, size: a.size, storageId: a.storageId, uploaderId: a.uploaderId, uploadedAt: a.uploadedAt }
    : { id: a.id, name: a.name, mime: a.mime, size: a.size, from: a.from, uploaderId: a.uploaderId, uploadedAt: a.uploadedAt }));
}
function syncFields(coll, doc) {
  const skip = SERVER_OWNED[coll];
  const out = {};
  for (const k of Object.keys(doc)) {
    if (skip.has(k)) continue;
    out[k] = k === 'attachments' ? syncableAttachments(doc[k]) : doc[k];
  }
  return out;
}
function diffDoc(prev, next) {
  const f = {};
  const keys = new Set([...Object.keys(prev), ...Object.keys(next)]);
  for (const k of keys) if (!deepEqual(prev[k], next[k])) f[k] = next[k] === undefined ? null : next[k];
  return f;
}

export function diffState(prev, next) {
  const puts = { workspaces: [], members: [], users: [], categories: [], boards: [], lists: [], series: [], tasks: [], comments: [], activity: [], notifications: [], invitations: [], stars: [], votes: [], placements: [] };
  const dels = { workspaces: [], members: [], categories: [], boards: [], lists: [], series: [], tasks: [], comments: [], notifications: [], invitations: [], stars: [], votes: [], placements: [] };
  const me = next.session.userId;

  // Workspaces and their membership.
  const memberWs = (S) => Object.values(S.workspaces || {}).filter((w) => !w.invitedOnly);
  const prevWs = byId(memberWs(prev));
  for (const w of memberWs(next)) {
    const p = prevWs[w.id];
    if (!p) {
      puts.workspaces.push({ c: 'workspaces', id: w.id, op: 'put', f: pickKeys(w, WS_FIELDS) });
      continue;
    }
    const f = diffDoc(pickKeys(p, WS_FIELDS), pickKeys(w, WS_FIELDS));
    if (Object.keys(f).length) puts.workspaces.push({ c: 'workspaces', id: w.id, op: 'put', f });
    const pr = p.roles || {};
    const nr = w.roles || {};
    for (const uid of p.memberIds || []) {
      if ((w.memberIds || []).indexOf(uid) < 0) dels.members.push({ c: 'members', id: w.id + ':' + uid, op: 'del' });
      else if (nr[uid] && nr[uid] !== pr[uid] && nr[uid] !== 'owner') puts.members.push({ c: 'members', id: w.id + ':' + uid, op: 'put', f: { role: nr[uid] } });
    }
  }
  for (const id of Object.keys(prevWs)) if (!next.workspaces[id]) dels.workspaces.push({ c: 'workspaces', id, op: 'del' });

  // People: profile fields for anyone (the server decides what's allowed), plus my own settings.
  for (const u of Object.values(next.users || {})) {
    const p = (prev.users || {})[u.id];
    if (!p) continue;
    const f = diffDoc(pickKeys(p, PROFILE_FIELDS), pickKeys(u, PROFILE_FIELDS));
    if (u.id === me) {
      if (!deepEqual(prev.prefs, next.prefs)) f.prefs = clone(next.prefs);
      if ((prev.currentWorkspaceId || null) !== (next.currentWorkspaceId || null)) f.currentWorkspaceId = next.currentWorkspaceId || null;
      const po = prev.session.onboarding || null;
      const no = next.session.onboarding || null;
      if (!deepEqual(po, no)) f.onboarding = no ? { step: no.step || 1 } : null;
    }
    if (Object.keys(f).length) puts.users.push({ c: 'users', id: u.id, op: 'put', f });
  }

  // Boards, lists, series, tasks.
  for (const coll of COLLS) {
    const pm = prev[coll] || {};
    const nm = next[coll] || {};
    for (const id of Object.keys(nm)) {
      if ((nm[id] && nm[id].stub) || (pm[id] && pm[id].stub)) continue; // a stand-in for a private home board, local only
      const n = syncFields(coll, nm[id]);
      if (!pm[id]) { puts[coll].push({ c: coll, id, op: 'put', f: n }); continue; }
      const f = diffDoc(syncFields(coll, pm[id]), n);
      if (Object.keys(f).length) {
        // Inserts need their parent; updates only send what changed.
        puts[coll].push({ c: coll, id, op: 'put', f });
      }
    }
    for (const id of Object.keys(pm)) if (!nm[id] && !(pm[id] && pm[id].stub)) dels[coll].push({ c: coll, id, op: 'del' });
  }
  // Boards and categories created locally carry their workspace.
  for (const o of puts.boards) if (!(prev.boards || {})[o.id]) o.f.wsId = next.boards[o.id].wsId;
  for (const o of puts.categories) if (!(prev.categories || {})[o.id]) o.f.wsId = next.categories[o.id].wsId;

  // My starred boards: one row each, keyed by the board.
  const ps = prev.stars || {};
  const ns = next.stars || {};
  for (const id of Object.keys(ns)) if (!ps[id] || ps[id].order !== ns[id].order) puts.stars.push({ c: 'stars', id, op: 'put', f: { order: ns[id].order } });
  for (const id of Object.keys(ps)) if (!ns[id]) dels.stars.push({ c: 'stars', id, op: 'del' });

  // My votes: one row per task I voted on (other people's votes are read-only here).
  const pv = prev.votes || {};
  const nv = next.votes || {};
  const voted = (m, id) => !!(m[id] && (m[id].ids || []).indexOf(me) >= 0);
  for (const id of new Set([...Object.keys(pv), ...Object.keys(nv)])) {
    const was = voted(pv, id);
    const is = voted(nv, id);
    if (is && !was) puts.votes.push({ c: 'votes', id, op: 'put' });
    else if (was && !is) dels.votes.push({ c: 'votes', id, op: 'del' });
  }

  // Where tasks also show: a new row carries its task, board and column; a move sends listId/order.
  const pp = prev.placements || {};
  const np = next.placements || {};
  for (const p of Object.values(np)) {
    const was = pp[p.id];
    if (!was) { puts.placements.push({ c: 'placements', id: p.id, op: 'put', f: { taskId: p.taskId, boardId: p.boardId, listId: p.listId, order: p.order || 0 } }); continue; }
    const f = {};
    if (was.listId !== p.listId) f.listId = p.listId;
    if ((was.order || 0) !== (p.order || 0)) f.order = p.order || 0;
    if (Object.keys(f).length) puts.placements.push({ c: 'placements', id: p.id, op: 'put', f });
  }
  for (const id of Object.keys(pp)) if (!np[id]) dels.placements.push({ c: 'placements', id, op: 'del' });

  // Comments and activity live on tasks locally but are their own rows on the server.
  const tasksPrev = prev.tasks || {};
  for (const t of Object.values(next.tasks || {})) {
    const pt = tasksPrev[t.id];
    const pc = byId(pt ? pt.comments : []);
    for (const c of t.comments || []) {
      const p = pc[c.id];
      if (!p) puts.comments.push({ c: 'comments', id: c.id, op: 'put', f: { taskId: t.id, body: c.body || c.text || '', reactions: c.reactions || {}, ...(c.pin ? { pin: c.pin } : {}) } });
      else {
        const f = {};
        if ((p.body || '') !== (c.body || '')) f.body = c.body || '';
        if (!deepEqual(p.reactions || {}, c.reactions || {})) f.reactions = c.reactions || {};
        if (c.pin && !deepEqual(p.pin || null, c.pin)) f.pin = c.pin;
        if (Object.keys(f).length) puts.comments.push({ c: 'comments', id: c.id, op: 'put', f });
      }
    }
    if (pt) {
      const nc = byId(t.comments);
      for (const c of pt.comments || []) if (!nc[c.id]) dels.comments.push({ c: 'comments', id: c.id, op: 'del' });
    }
    const pa = byId(pt ? pt.activity : []);
    for (const a of t.activity || []) if (!pa[a.id]) puts.activity.push({ c: 'activity', id: a.id, op: 'put', f: { taskId: t.id, text: a.text } });
  }

  // Inbox rows (mine to mark read; new ones for teammates).
  const pn = byId(prev.notifications);
  const nn = byId(next.notifications);
  for (const n of next.notifications || []) {
    const p = pn[n.id];
    if (!p) puts.notifications.push({ c: 'notifications', id: n.id, op: 'put', f: { userId: n.userId, kind: n.kind, taskId: n.taskId || null, text: n.text, read: !!n.read } });
    else {
      const f = {};
      for (const k of ['read', 'archived', 'bookmarked']) if (!!p[k] !== !!n[k]) f[k] = !!n[k];
      if (Object.keys(f).length) puts.notifications.push({ c: 'notifications', id: n.id, op: 'put', f });
    }
  }
  for (const n of prev.notifications || []) if (!nn[n.id] && n.userId === me) dels.notifications.push({ c: 'notifications', id: n.id, op: 'del' });

  // Invitations the workspace sends (invitations addressed to me go through their own mutations).
  const inviteFields = ['role', 'status', 'boardId', 'sentAt', 'expiresAt'];
  const pi = byId((prev.invitations || []).filter((i) => !i.mine));
  const ni = byId((next.invitations || []).filter((i) => !i.mine));
  for (const i of Object.values(ni)) {
    const p = pi[i.id];
    if (!p) puts.invitations.push({ c: 'invitations', id: i.id, op: 'put', f: { wsId: i.wsId, email: i.email, role: i.role, boardId: i.boardId || null } });
    else {
      const f = diffDoc(pickKeys(p, inviteFields), pickKeys(i, inviteFields));
      if (Object.keys(f).length) puts.invitations.push({ c: 'invitations', id: i.id, op: 'put', f });
    }
  }
  for (const id of Object.keys(pi)) if (!ni[id]) dels.invitations.push({ c: 'invitations', id, op: 'del' });

  // A new category goes before the boards moved into it; a new board before its star.
  return [
    ...puts.workspaces, ...puts.users, ...puts.categories, ...puts.boards, ...puts.lists, ...puts.series, ...puts.tasks,
    ...puts.placements,
    ...puts.comments, ...puts.activity, ...puts.notifications, ...puts.invitations, ...puts.members, ...puts.stars, ...puts.votes,
    ...dels.placements, ...dels.votes, ...dels.stars, ...dels.notifications, ...dels.comments, ...dels.tasks, ...dels.series, ...dels.lists, ...dels.boards,
    ...dels.categories, ...dels.invitations, ...dels.members, ...dels.workspaces,
  ];
}

/* ───────── 2b. the same diff, at the cost of what changed ───────── */

/*
 * A save (a keystroke, a drag) used to diff the whole store both ways and deep-copy it again for
 * the next save: three full passes, about 180 ms for a 3,000-task workspace on a fast Mac and
 * several times that on a phone. These do the same work in one comparison pass that allocates
 * nothing for unchanged documents, then run the real diffState over the changed documents only.
 */

/** Deep equality that treats a missing key and an undefined value alike (as JSON copies do). */
function same(a, b) {
  if (a === b) return true;
  if (a === null || b === null || typeof a !== 'object' || typeof b !== 'object') return a === b || (Number.isNaN(a) && Number.isNaN(b));
  const arr = Array.isArray(a);
  if (arr !== Array.isArray(b)) return false;
  if (arr) {
    if (a.length !== b.length) return false;
    for (let i = 0; i < a.length; i++) if (!same(a[i], b[i])) return false;
    return true;
  }
  let na = 0;
  for (const k in a) {
    const v = a[k];
    if (v === undefined) continue;
    na++;
    if (!same(v, b[k])) return false;
  }
  let nb = 0;
  for (const k in b) if (b[k] !== undefined) nb++;
  return na === nb;
}

/**
 * The documents of the big collections (boards, lists, series, tasks with their comments and
 * history, categories) that differ in any way between `prev` and `next`: { [coll]: Set<id> }.
 * Always a superset of what diffState would send for them.
 */
export function changedDocs(prev, next) {
  const out = {};
  for (const coll of COLLS) {
    const pm = prev[coll] || {};
    const nm = next[coll] || {};
    const ids = new Set();
    for (const id in nm) if (!same(pm[id], nm[id])) ids.add(id);
    for (const id in pm) if (!(id in nm)) ids.add(id);
    out[coll] = ids;
  }
  return out;
}

/** `S` with only the `changed` documents in the big collections (other parts are shared, not copied). */
export function narrow(S, changed) {
  const out = { ...S };
  for (const coll of COLLS) {
    const m = S[coll] || {};
    const ids = changed[coll];
    const sub = {};
    // In the store's own key order, so the ops come out in the same order as the full diff.
    if (ids.size) for (const id in m) if (ids.has(id)) sub[id] = m[id];
    out[coll] = sub;
  }
  return out;
}

/** diffState(prev, next), computed from the changed documents only. Same ops, same order. */
export function diffChanged(prev, next, changed = changedDocs(prev, next)) {
  return diffState(narrow(prev, changed), narrow(next, changed));
}

/**
 * Makes `shadow` (a private deep copy of the store) match `S` again after the `changed` documents
 * were sent: copies just those, plus the small parts (workspaces, people, inbox, preferences, …).
 */
export function refreshShadow(shadow, S, changed = changedDocs(shadow, S)) {
  for (const k of Object.keys(shadow)) if (!(k in S)) delete shadow[k];
  for (const k of Object.keys(S)) {
    if (COLLS.includes(k)) continue;
    shadow[k] = clone(S[k]);
  }
  for (const coll of COLLS) {
    const m = S[coll] || {};
    const sm = shadow[coll] || (shadow[coll] = {});
    for (const id of changed[coll]) {
      if (id in m) sm[id] = clone(m[id]);
      else delete sm[id];
    }
  }
  return shadow;
}

function pickKeys(o, keys) {
  const out = {};
  for (const k of keys) if (o[k] !== undefined) out[k] = o[k];
  return out;
}

/* ───────── 3. replay unconfirmed ops on a fresh snapshot ───────── */

export function applyOps(S, ops) {
  for (const o of ops) {
    const f = o.f || {};
    switch (o.c) {
      case 'stars': {
        if (!S.stars) S.stars = {};
        if (o.op === 'del') delete S.stars[o.id];
        else S.stars[o.id] = { id: o.id, order: f.order };
        break;
      }
      case 'placements': {
        if (!S.placements) S.placements = {};
        if (o.op === 'del') { delete S.placements[o.id]; break; }
        if (!S.placements[o.id]) S.placements[o.id] = { id: o.id, createdBy: S.session.userId, createdAt: Date.now(), listEnteredAt: Date.now() };
        Object.assign(S.placements[o.id], clone(f));
        break;
      }
      case 'votes': {
        if (!S.votes) S.votes = {};
        const me = S.session.userId;
        const e = S.votes[o.id] || (S.votes[o.id] = { id: o.id, ids: [], pub: 0 });
        e.ids = (e.ids || []).filter((x) => x !== me);
        if (o.op !== 'del') e.ids.push(me);
        break;
      }
      case 'categories': {
        if (!S.categories) S.categories = {};
        if (o.op === 'del') {
          delete S.categories[o.id];
          // The server returns its boards to Boards; do the same until its snapshot arrives.
          for (const b of Object.values(S.boards)) if (b.categoryId === o.id) b.categoryId = null;
          break;
        }
        if (!S.categories[o.id]) S.categories[o.id] = { id: o.id };
        Object.assign(S.categories[o.id], clone(f));
        break;
      }
      case 'boards': case 'lists': case 'series': case 'tasks': {
        const m = S[o.c];
        if (o.op === 'del') { delete m[o.id]; break; }
        if (!m[o.id]) m[o.id] = o.c === 'tasks' ? { id: o.id, key: '', comments: [], activity: [], attachments: [] } : { id: o.id };
        Object.assign(m[o.id], clone(f));
        break;
      }
      case 'comments': {
        if (o.op === 'del') {
          for (const t of Object.values(S.tasks)) t.comments = (t.comments || []).filter((c) => c.id !== o.id);
          break;
        }
        const owner = f.taskId ? S.tasks[f.taskId] : Object.values(S.tasks).find((t) => (t.comments || []).some((c) => c.id === o.id));
        if (!owner) break;
        const c = owner.comments.find((x) => x.id === o.id);
        if (c) Object.assign(c, clone(f));
        else owner.comments.push({ id: o.id, authorId: S.session.userId, body: f.body, createdAt: Date.now(), editedAt: null, reactions: f.reactions || {}, pin: f.pin || null });
        break;
      }
      case 'activity': {
        const t = S.tasks[f.taskId];
        if (t && !t.activity.some((a) => a.id === o.id)) t.activity.push({ id: o.id, userId: S.session.userId, text: f.text, at: Date.now() });
        break;
      }
      case 'notifications': {
        const n = S.notifications.find((x) => x.id === o.id);
        if (o.op === 'del') { S.notifications = S.notifications.filter((x) => x.id !== o.id); break; }
        if (n) Object.assign(n, clone(f));
        else if (f.userId === S.session.userId) S.notifications.unshift({ id: o.id, at: Date.now(), ...clone(f) });
        break;
      }
      case 'invitations': {
        const i = S.invitations.find((x) => x.id === o.id);
        if (o.op === 'del') { S.invitations = S.invitations.filter((x) => x.id !== o.id); break; }
        if (i) Object.assign(i, clone(f));
        else S.invitations.push({ id: o.id, status: 'pending', sentAt: Date.now(), expiresAt: Date.now() + 7 * 86400e3, ...clone(f) });
        break;
      }
      case 'workspaces': {
        if (o.op === 'del') { delete S.workspaces[o.id]; break; }
        const w = S.workspaces[o.id];
        if (w) Object.assign(w, clone(f));
        else S.workspaces[o.id] = { id: o.id, taskSeq: 0, ownerId: S.session.userId, roles: { [S.session.userId]: 'owner' }, memberIds: [S.session.userId], ...clone(f) };
        break;
      }
      case 'members': {
        const [wsId, uid] = o.id.split(':');
        const w = S.workspaces[wsId];
        if (!w) break;
        if (o.op === 'del') { w.memberIds = w.memberIds.filter((x) => x !== uid); delete w.roles[uid]; }
        else w.roles[uid] = f.role;
        break;
      }
      case 'users': {
        const u = S.users[o.id];
        if (!u) break;
        for (const k of PROFILE_FIELDS) if (k in f) u[k] = f[k] ?? undefined;
        if (o.id === S.session.userId) {
          if ('prefs' in f) S.prefs = clone(f.prefs);
          if ('currentWorkspaceId' in f) S.currentWorkspaceId = f.currentWorkspaceId;
          if ('onboarding' in f) { if (f.onboarding) S.session.onboarding = clone(f.onboarding); else delete S.session.onboarding; }
        }
        break;
      }
    }
  }
  return S;
}

/* ───────── 4. merge a snapshot into the live store in place ───────── */

function isObj(x) { return x && typeof x === 'object' && !Array.isArray(x); }

/**
 * Makes `target` deep-equal to `source`, reusing nested objects (by id for arrays of records).
 * Parts that are already equal are left alone, objects and arrays included, so an update that
 * changes one task touches (and re-renders) only that task.
 */
export function reconcile(target, source) {
  for (const k of Object.keys(target)) if (!(k in source)) delete target[k];
  for (const k of Object.keys(source)) {
    const sv = source[k];
    const tv = target[k];
    if (tv === sv) continue;
    if (Array.isArray(sv) && Array.isArray(tv)) { if (!same(tv, sv)) target[k] = reconcileArray(tv, sv); }
    else if (isObj(sv) && isObj(tv)) { if (!same(tv, sv)) reconcile(tv, sv); }
    else target[k] = sv;
  }
  return target;
}
function reconcileArray(tv, sv) {
  const keyed = sv.every((x) => isObj(x) && x.id != null) && tv.every((x) => isObj(x) && x.id != null);
  if (!keyed) return sv;
  const old = byId(tv);
  return sv.map((x) => (old[x.id] ? reconcile(old[x.id], x) : x));
}
