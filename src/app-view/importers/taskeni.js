/*
 * Taskeni export importer (and the demo's local exporter).
 *
 * `mapTaskeniExport` turns a Taskeni export (src/shared/exportFormat.ts, or the older "Download a
 * copy" store dump) into new store objects: boards, lists, tasks (with their comments) and
 * recurring schedules, all with fresh ids. Every reference inside the file is remapped: lists,
 * labels, custom fields, parent tasks, blockers, schedules and, when files are kept, attachments.
 * Nothing existing is touched; the caller adds the result to `S`, like the Trello importer.
 *
 * Pure: no DOM, no network, no store access. Ids come from `opts.uid`, keys from `opts.nextKey`.
 *
 * Not imported (counted in `skipped`): votes, automations, request forms, time-in-column history,
 * and files unless `opts.keepFiles` (only for files from this workspace: the server keeps them).
 * People are matched to workspace members by id, email, then exact name; others are left off.
 */
import { buildExport, isTaskeniExport } from '@/shared/exportFormat';
import { snoozeProblem } from '@/shared/snooze';

const plural = (n, one, many) => n + ' ' + (n === 1 ? one : many || one + 's');
const norm = (s) => (typeof s === 'string' ? s.trim().toLowerCase() : '');
const arr = (x) => (Array.isArray(x) ? x : []);
const str = (x, d = '') => (typeof x === 'string' ? x : d);

/** The older export: a whole store dump with boards/lists/tasks keyed by id. */
function isStoreDump(json) {
  return !!(json && typeof json === 'object' && !Array.isArray(json) && !isTaskeniExport(json)
    && json.boards && typeof json.boards === 'object' && json.tasks && typeof json.tasks === 'object' && json.lists && typeof json.lists === 'object');
}

/** True for files this importer reads: a Taskeni export, or the older store dump. */
export function isTaskeniFile(json) {
  return isTaskeniExport(json) || isStoreDump(json);
}

/** Either format as { boards, lists, tasks, comments, series, people, workspace } arrays. */
export function normalizeTaskeniFile(json) {
  if (isTaskeniExport(json)) {
    if (json.version > 1) throw new Error('This file comes from a newer version of Taskeni. Reload the app to get the latest version, then import it again.');
    return {
      workspace: json.workspace || {}, people: arr(json.people), boards: arr(json.boards), lists: arr(json.lists),
      tasks: arr(json.tasks), comments: arr(json.comments), series: arr(json.series),
      automations: arr(json.automations), forms: arr(json.forms), placements: arr(json.placements),
    };
  }
  if (!isStoreDump(json)) throw new Error("This file isn't a Taskeni export. Use a file made with Export workspace (JSON) or Export board (JSON).");
  const tasks = Object.values(json.tasks).filter(Boolean);
  const comments = [];
  tasks.forEach((t) => arr(t.comments).forEach((c) => comments.push({ ...c, taskId: t.id, boardId: t.boardId, body: c.body || c.text || '' })));
  const ws = (json.workspaces || {})[json.currentWorkspaceId] || {};
  return {
    workspace: { id: ws.id, name: ws.name }, people: Object.values(json.users || {}).map((u) => ({ id: u.id, name: u.name, email: u.email })),
    boards: Object.values(json.boards).filter(Boolean), lists: Object.values(json.lists).filter(Boolean), tasks, comments,
    series: Object.values(json.series || {}).filter(Boolean), automations: [], forms: [],
    placements: Object.values(json.placements || {}).filter(Boolean),
  };
}

/** Export person id -> workspace member id: the same id, then email, then exact (unique) name. */
function buildPeopleMap(people, members) {
  const ids = new Set();
  const byEmail = new Map();
  const byName = new Map();
  arr(members).forEach((m) => {
    if (!m || !m.id) return;
    ids.add(m.id);
    const e = norm(m.email);
    if (e && !byEmail.has(e)) byEmail.set(e, m.id);
    const n = norm(m.name);
    if (n) byName.set(n, byName.has(n) && byName.get(n) !== m.id ? null : m.id);
  });
  const map = new Map();
  ids.forEach((id) => map.set(id, id));
  arr(people).forEach((p) => {
    if (!p || !p.id || map.has(p.id)) return;
    const hit = byEmail.get(norm(p.email)) || byName.get(norm(p.name));
    if (hit) map.set(p.id, hit);
  });
  return map;
}

/** Replaces string values (and object keys) that are old ids with their new ids, deeply. */
export function remapDeep(x, map) {
  if (typeof x === 'string') return map.has(x) ? map.get(x) : x;
  if (Array.isArray(x)) return x.map((y) => remapDeep(y, map));
  if (x && typeof x === 'object') {
    const out = {};
    for (const k of Object.keys(x)) out[map.has(k) ? map.get(k) : k] = remapDeep(x[k], map);
    return out;
  }
  return x;
}

const isoDay = (ms) => new Date(ms).toISOString().slice(0, 10);

/**
 * Map a Taskeni export to new store objects.
 *
 * @param {object} json  Parsed export (either format).
 * @param {object} opts  { wsId, meId, uid(prefix), nextKey(), members: [{id,email,name}], boardIds?: [old board id],
 *                         keepFiles?: bool, allowFormulas?: bool, allowPlacements?: bool, nameSuffix?: string, now?: ms, today?: 'YYYY-MM-DD' }
 * @returns {{ boards, lists, tasks, series, placements, skipped, stats, summary }}
 */
export function mapTaskeniExport(json, opts) {
  const o = opts || {};
  if (typeof o.uid !== 'function') throw new Error('mapTaskeniExport: opts.uid must be a function');
  if (typeof o.nextKey !== 'function') throw new Error('mapTaskeniExport: opts.nextKey must be a function');
  if (!o.meId || !o.wsId) throw new Error('mapTaskeniExport: opts.meId and opts.wsId are required');
  const src = normalizeTaskeniFile(json);
  const { uid, nextKey, meId, wsId } = o;
  const now = typeof o.now === 'number' ? o.now : Date.now();
  const today = typeof o.today === 'string' ? o.today : isoDay(now);
  const only = Array.isArray(o.boardIds) ? new Set(o.boardIds) : null;
  const srcBoards = src.boards.filter((b) => b && b.id && (!only || only.has(b.id)));
  if (!srcBoards.length) throw new Error(only ? 'That board isn’t in this file.' : 'This file has no boards to import.');

  const people = buildPeopleMap(src.people, o.members);
  const personName = new Map(arr(src.people).map((p) => [p.id, p.name]));
  const person = (id) => people.get(id) || null;
  const mapPeople = (ids) => [...new Set(arr(ids).map(person).filter(Boolean))];

  const skipped = { votes: 0, automations: 0, forms: 0, files: 0, formulaFields: 0, unmatchedPeople: 0, orphanTasks: 0, placements: 0 };
  const stats = { boards: 0, lists: 0, tasks: 0, comments: 0, files: 0, schedules: 0 };
  const idMap = new Map(); // every old id -> new id (lists, labels, fields, tasks, checklists, series, attachments)
  const boardIds = new Set(srcBoards.map((b) => b.id));
  const unmatched = new Set();

  const boards = []; const lists = []; const tasks = []; const series = [];
  const listsByBoard = new Map();
  src.lists.forEach((l) => { if (l && boardIds.has(l.boardId)) { if (!listsByBoard.has(l.boardId)) listsByBoard.set(l.boardId, []); listsByBoard.get(l.boardId).push(l); } });

  srcBoards.forEach((sb) => {
    const boardId = uid('b');
    idMap.set(sb.id, boardId);
    const boardLists = (listsByBoard.get(sb.id) || []).slice();
    const order = arr(sb.listOrder);
    boardLists.sort((a, b) => {
      const ia = order.indexOf(a.id); const ib = order.indexOf(b.id);
      return (ia < 0 ? 1e9 : ia) - (ib < 0 ? 1e9 : ib) || (Number(a.order) || 0) - (Number(b.order) || 0);
    });
    if (!boardLists.length) return;
    boardLists.forEach((l) => idMap.set(l.id, uid('l')));
    const labels = arr(sb.labels).filter((l) => l && l.id).map((l) => { const id = uid('lb'); idMap.set(l.id, id); return { id, name: str(l.name), tone: str(l.tone, 'gray') }; });
    const fields = [];
    arr(sb.fields).forEach((f) => {
      if (!f || !f.id) return;
      if (f.type === 'formula' && !o.allowFormulas) { skipped.formulaFields += 1; return; }
      const id = uid('cf'); idMap.set(f.id, id);
      fields.push({ ...f, id });
    });
    let listTotals = sb.listTotals && typeof sb.listTotals === 'object' ? { ...sb.listTotals } : null;
    if (listTotals && typeof listTotals.source === 'string' && listTotals.source.startsWith('field:')) {
      const nf = idMap.get(listTotals.source.slice(6));
      listTotals = nf ? { ...listTotals, source: 'field:' + nf } : null;
    }
    boardLists.forEach((l, i) => {
      lists.push({
        id: idMap.get(l.id), boardId, name: str(l.name, 'Untitled list'), order: i, archived: !!l.archived,
        wipLimit: typeof l.wipLimit === 'number' ? l.wipLimit : null, staleDays: typeof l.staleDays === 'number' ? l.staleDays : null,
      });
      stats.lists += 1;
    });
    const listOrder = boardLists.map((l) => idMap.get(l.id));
    const memberIds = [...new Set([meId].concat(mapPeople(sb.memberIds)))];
    arr(sb.memberIds).forEach((id) => { if (!person(id)) unmatched.add(id); });
    boards.push({
      id: boardId, wsId, name: str(sb.name, 'Imported board') + (o.nameSuffix || ''), description: str(sb.description),
      visibility: sb.visibility === 'private' ? 'private' : 'workspace', creatorId: meId, memberIds,
      archived: !!sb.archived, icon: sb.icon || undefined, color: sb.color || undefined, labels,
      completionListId: idMap.get(sb.completionListId) || listOrder[listOrder.length - 1], listOrder,
      savedFilters: [], templates: [], fields, listTotals, guide: typeof sb.guide === 'string' ? sb.guide : undefined,
      votes: sb.votes ? true : undefined, createdAt: now,
      // Filled in below, once every id is known.
      _src: sb,
    });
    stats.boards += 1;
  });
  if (!boards.length) throw new Error('The boards in this file have no lists, so there is nothing to import.');

  /* ids for tasks, checklists, attachments and schedules first, so references can point forward */
  const srcTasks = src.tasks.filter((t) => t && t.id && idMap.has(t.boardId) && idMap.has(t.listId));
  skipped.orphanTasks = src.tasks.filter((t) => t && boardIds.has(t.boardId) && !idMap.has(t.listId)).length;
  srcTasks.forEach((t) => idMap.set(t.id, uid('t')));
  src.series.forEach((s) => { if (s && s.id && idMap.has(s.boardId)) idMap.set(s.id, uid('sr')); });

  boards.forEach((b) => {
    const sb = b._src; delete b._src;
    const fresh = (prefix) => (x) => (x && typeof x === 'object' ? { ...x, id: uid(prefix) } : x);
    b.savedFilters = remapDeep(arr(sb.savedFilters), idMap).filter(Boolean).map(fresh('sf'));
    b.templates = remapDeep(arr(sb.templates), idMap).filter(Boolean).map(fresh('tp'));
    if (b.guide === undefined) delete b.guide;
    if (b.votes === undefined) delete b.votes;
    if (b.icon === undefined) delete b.icon;
    if (b.color === undefined) delete b.color;
  });

  const commentsByTask = new Map();
  src.comments.forEach((c) => { if (c && idMap.has(c.taskId)) { if (!commentsByTask.has(c.taskId)) commentsByTask.set(c.taskId, []); commentsByTask.get(c.taskId).push(c); } });
  const fieldIds = new Set(boards.flatMap((b) => b.fields.map((f) => f.id)));

  srcTasks.forEach((t) => {
    const id = idMap.get(t.id);
    const checklists = arr(t.checklists).map((c) => ({
      id: uid('cl'), title: str(c && c.title, 'Checklist'),
      items: arr(c && c.items).map((it) => ({ id: uid('ci'), text: str(it && it.text), done: !!(it && it.done) })),
    }));
    let attachments = [];
    if (o.keepFiles) {
      // The file names no storage id: the copy points at the original task's attachment and the
      // server looks the file up there (convex/lib/uploads.ts), if it's still stored and the person can see it.
      attachments = arr(t.attachments).filter((a) => a && a.id && t.id).map((a) => {
        const nid = uid('at'); idMap.set(a.id, nid);
        return { id: nid, name: str(a.name, 'file'), mime: a.mime, size: a.size, from: { taskId: t.id, attachmentId: a.id }, uploaderId: person(a.uploaderId) || meId, uploadedAt: a.uploadedAt, url: a.url || null };
      });
      stats.files += attachments.length;
    }
    skipped.files += arr(t.attachments).length - attachments.length;
    if (t.votes && (t.votes.team || t.votes.visitors)) skipped.votes += 1;
    const custom = {};
    Object.keys(t.custom && typeof t.custom === 'object' ? t.custom : {}).forEach((k) => { const nk = idMap.get(k); if (nk && fieldIds.has(nk)) custom[nk] = t.custom[k]; });
    const authorOf = (c) => personName.get(c.authorId) || 'Someone';
    const comments = (commentsByTask.get(t.id) || []).slice().sort((a, b) => (a.createdAt || 0) - (b.createdAt || 0)).map((c) => {
      // Comments are added by the person importing; the original author and date lead the text.
      const when = typeof c.createdAt === 'number' ? ' · ' + isoDay(c.createdAt) : '';
      const pin = c.pin && idMap.has(c.pin.attachmentId) ? { ...c.pin, attachmentId: idMap.get(c.pin.attachmentId) } : null;
      stats.comments += 1;
      return { id: uid('c'), authorId: meId, body: '**' + authorOf(c) + '**' + when + '\n\n' + str(c.body), createdAt: now, editedAt: null, reactions: {}, pin };
    });
    const assigneeIds = mapPeople(t.assigneeIds);
    arr(t.assigneeIds).forEach((x) => { if (!person(x)) unmatched.add(x); });
    tasks.push({
      id, key: nextKey(), boardId: idMap.get(t.boardId), listId: idMap.get(t.listId), order: Number(t.order) || 0,
      title: str(t.title, 'Untitled task'), description: str(t.description), assigneeIds, priority: str(t.priority, 'none'),
      labelIds: arr(t.labelIds).map((x) => idMap.get(x)).filter(Boolean),
      startDate: t.startDate || null, dueDate: t.dueDate || null, dueTime: t.dueTime || null,
      done: !!t.done, completedAt: t.done ? (typeof t.completedAt === 'number' ? t.completedAt : now) : null,
      checklists, attachments, comments,
      activity: [{ id: uid('a'), userId: meId, text: 'imported this from a Taskeni export', at: now }],
      coverAttachmentId: t.coverAttachmentId && idMap.has(t.coverAttachmentId) ? idMap.get(t.coverAttachmentId) : null,
      seriesId: t.seriesId && idMap.has(t.seriesId) ? idMap.get(t.seriesId) : null, occurrenceDate: t.occurrenceDate || null,
      followers: [...new Set([meId].concat(mapPeople(t.followers)))],
      archived: !!t.archived, archivedWithList: t.archivedWithList && idMap.has(t.archivedWithList) ? idMap.get(t.archivedWithList) : null,
      createdAt: now, createdBy: meId, updatedAt: now,
      estimate: typeof t.estimate === 'number' ? t.estimate : null,
      timeLogs: arr(t.timeLogs).map((l) => ({ ...l, userId: person(l && l.userId) || (l && l.userId) })),
      timer: null,
      parentId: t.parentId && idMap.has(t.parentId) ? idMap.get(t.parentId) : null,
      custom,
      blockedBy: arr(t.blockedBy).map((x) => idMap.get(x)).filter(Boolean),
      reminder: t.reminder || null,
      // A snooze that has already ended (or that the server would refuse) comes in awake.
      snoozedUntil: typeof t.snoozedUntil === 'string' && t.snoozedUntil > today && !snoozeProblem(t.snoozedUntil, today) ? t.snoozedUntil : null,
    });
    stats.tasks += 1;
  });

  src.series.forEach((s) => {
    if (!s || !idMap.has(s.id)) return;
    const generated = {};
    Object.keys(s.generated && typeof s.generated === 'object' ? s.generated : {}).forEach((d) => { const nt = idMap.get(s.generated[d]); if (nt) generated[d] = nt; });
    series.push({
      id: idMap.get(s.id), boardId: idMap.get(s.boardId), listId: s.listId && idMap.has(s.listId) ? idMap.get(s.listId) : null,
      rule: s.rule, template: remapDeep(s.template, idMap), paused: !!s.paused, ended: !!s.ended,
      skipped: arr(s.skipped), generated, createdAt: now, createdBy: meId,
    });
    stats.schedules += 1;
  });

  /* Tasks that also show on another board: copied when both the task and that board's column come
     in (and the plan has it, Pro); a reference to a task that isn't in the file is left out. */
  const placements = [];
  const placedOn = new Set();
  arr(src.placements).forEach((p) => {
    if (!p || !boardIds.has(p.boardId)) return;
    const taskId = idMap.get(p.taskId); const boardId = idMap.get(p.boardId); const listId = idMap.get(p.listId);
    const home = taskId && tasks.find((t) => t.id === taskId);
    const pair = taskId + '|' + boardId;
    if (!o.allowPlacements || !home || !listId || home.boardId === boardId || home.parentId || placedOn.has(pair)) { skipped.placements += 1; return; }
    placedOn.add(pair);
    placements.push({ id: uid('pl'), taskId, boardId, listId, order: Number(p.order) || 0, createdBy: meId, createdAt: now });
  });
  stats.placements = placements.length;

  skipped.automations = src.automations.filter((a) => a && boardIds.has(a.boardId)).length;
  skipped.forms = src.forms.filter((f) => f && boardIds.has(f.boardId)).length;
  skipped.unmatchedPeople = unmatched.size;
  return { boards, lists, tasks, series, placements, skipped, stats, summary: buildSummary(boards, stats, skipped, !!o.keepFiles) };
}

function buildSummary(boards, stats, skipped, keepFiles) {
  const what = boards.length === 1 ? '“' + boards[0].name + '”' : plural(boards.length, 'board');
  let s = 'Adds ' + what + ' as new: ' + plural(stats.lists, 'list') + ', ' + plural(stats.tasks, 'task');
  if (stats.comments) s += ', ' + plural(stats.comments, 'comment');
  if (stats.files) s += ', ' + plural(stats.files, 'file');
  s += '. Nothing already in the workspace changes.';
  const left = [];
  if (skipped.files) left.push(plural(skipped.files, 'file') + (keepFiles ? ' no longer stored' : ' (download them from the links in the file)'));
  if (skipped.votes) left.push('votes on ' + plural(skipped.votes, 'task'));
  if (skipped.automations) left.push(plural(skipped.automations, 'automation'));
  if (skipped.forms) left.push(plural(skipped.forms, 'request form'));
  if (skipped.placements) left.push(plural(skipped.placements, 'task') + ' shown on another board');
  if (skipped.formulaFields) left.push(plural(skipped.formulaFields, 'formula field') + ' (Pro)');
  if (skipped.unmatchedPeople) left.push(plural(skipped.unmatchedPeople, 'person', 'people') + ' who aren’t in this workspace');
  if (left.length) s += ' Not copied: ' + left.join(', ') + '.';
  if (stats.comments) s += ' Comments are added by you, with the original author and date on top.';
  return s;
}

/* ───────── the demo's export: the same document, built from the local store ───────── */

/**
 * Export parts from the app store, for the demo (no backend) and tests. Comments live on tasks in
 * the store; here they become rows again. `boardIds` limits it to some boards.
 */
export function exportFromStore(S, { wsId, boardIds, scope, now } = {}) {
  const ws = S.workspaces[wsId] || {};
  const only = boardIds ? new Set(boardIds) : null;
  // A stand-in for a private home board (sync.js, `stub`) is never exported.
  const boards = Object.values(S.boards).filter((b) => b.wsId === wsId && !b.stub && (!only || only.has(b.id)));
  const ids = new Set(boards.map((b) => b.id));
  const tasks = Object.values(S.tasks).filter((t) => ids.has(t.boardId));
  const comments = [];
  tasks.forEach((t) => arr(t.comments).forEach((c) => comments.push({ id: c.id, taskId: t.id, boardId: t.boardId, authorId: c.authorId, body: c.body || c.text || '', createdAt: c.createdAt, editedAt: c.editedAt ?? null, reactions: c.reactions || {}, pin: c.pin || null })));
  return buildExport({
    scope: scope || (boardIds ? 'board' : 'workspace'),
    exportedAt: typeof now === 'number' ? now : Date.now(),
    workspace: { id: ws.id, name: ws.name, icon: ws.icon, timezone: ws.timezone, defaultVisibility: ws.defaultVisibility, plan: ws.plan },
    people: arr(ws.memberIds).map((id) => S.users[id]).filter(Boolean).map((u) => ({ id: u.id, name: u.name, email: u.email, role: (ws.roles || {})[u.id] })),
    boards,
    lists: Object.values(S.lists).filter((l) => ids.has(l.boardId)),
    tasks,
    comments,
    series: Object.values(S.series || {}).filter((s) => ids.has(s.boardId)),
    votes: S.votes || {},
    // Tasks of other boards shown here; one that isn't exported carries its key and title.
    placements: Object.values(S.placements || {}).filter((p) => ids.has(p.boardId) && S.tasks[p.taskId]).map((p) => ({ ...p, task: { key: S.tasks[p.taskId].key, title: S.tasks[p.taskId].title } })),
  });
}
