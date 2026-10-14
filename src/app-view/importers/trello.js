/*
 * Trello board importer.
 *
 * Maps a Trello board JSON export (board menu -> "Print, export and share" -> "Export as JSON")
 * into Taskeni store objects: one board, its open lists, and one task per card.
 *
 * Pure: no DOM, no network, no store access. All ids come from `opts.uid` and all task keys from
 * `opts.nextKey`, so the output is deterministic for deterministic inputs (pass `opts.now` to pin
 * timestamps as well). The caller decides how to merge the result into `S`.
 *
 * Not imported (counted in `skipped`): file attachments, comments, custom fields, Power-Ups,
 * closed lists and the cards in them, and assignees who can't be matched to a workspace member.
 */

const COMPLETION_RE = /done|complete|finished|shipped|published|closed/i;

const TONE_BY_COLOR = {
  green: 'teal',
  lime: 'teal',
  yellow: 'amber',
  orange: 'orange',
  red: 'danger',
  purple: 'lavender',
  pink: 'lavender',
  blue: 'blue',
  sky: 'blue',
  black: 'gray',
};

const NOT_TRELLO_HELP =
  'In Trello, open the board menu, choose "Print, export and share", then "Export as JSON", and import that file.';

/** True when `json` looks like a Trello board export (has `lists` and `cards` arrays). */
export function isTrelloExport(json) {
  return !!json && typeof json === 'object' && !Array.isArray(json) && Array.isArray(json.lists) && Array.isArray(json.cards);
}

/** Trello label color (incl. `_light` / `_dark` variants, or null) -> Taskeni label tone. */
export function trelloTone(color) {
  if (!color || typeof color !== 'string') return 'gray';
  const base = color.toLowerCase().replace(/_(light|dark)$/, '');
  return TONE_BY_COLOR[base] || 'gray';
}

/** Name for a Trello label that has none: its color, capitalised ("green_dark" -> "Green dark"). */
function colorName(color) {
  if (!color || typeof color !== 'string') return 'Label';
  const words = color.toLowerCase().split('_').filter(Boolean);
  if (!words.length) return 'Label';
  const s = words.join(' ');
  return s.charAt(0).toUpperCase() + s.slice(1);
}

const pad = (n) => String(n).padStart(2, '0');

/** Parse a Trello date (ISO instant) into a local Date, or null when missing/invalid. */
function parseDate(v) {
  if (v == null || v === '') return null;
  const d = new Date(v);
  return Number.isNaN(d.getTime()) ? null : d;
}
const localISODate = (d) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
const localHHMM = (d) => `${pad(d.getHours())}:${pad(d.getMinutes())}`;

const byPos = (a, b) => (Number(a.pos) || 0) - (Number(b.pos) || 0);
const norm = (s) => (typeof s === 'string' ? s.trim().toLowerCase() : '');
const plural = (n, one, many) => n + ' ' + (n === 1 ? one : many || one + 's');

function validate(json, opts) {
  if (!isTrelloExport(json)) {
    if (json && typeof json === 'object' && json.boards && json.tasks) {
      throw new Error("This looks like a Taskeni export, not a Trello one. Use Import JSON for Taskeni files.");
    }
    if (Array.isArray(json)) {
      throw new Error("This file isn't a Trello board export (it's a list, not a board). " + NOT_TRELLO_HELP);
    }
    throw new Error("This file isn't a Trello board export: it needs \"lists\" and \"cards\" arrays. " + NOT_TRELLO_HELP);
  }
  const o = opts || {};
  if (typeof o.uid !== 'function') throw new Error('mapTrelloExport: opts.uid must be a function');
  if (typeof o.nextKey !== 'function') throw new Error('mapTrelloExport: opts.nextKey must be a function');
  if (!o.meId) throw new Error('mapTrelloExport: opts.meId is required');
  if (!o.wsId) throw new Error('mapTrelloExport: opts.wsId is required');
}

/** Build a Trello member id -> Taskeni user id map. Email first, then exact full name (case-insensitive). */
function buildMemberMap(trelloMembers, members) {
  const byEmail = new Map();
  const byName = new Map();
  (members || []).forEach((m) => {
    if (!m || !m.id) return;
    const e = norm(m.email);
    if (e && !byEmail.has(e)) byEmail.set(e, m.id);
    const n = norm(m.name);
    if (n) byName.set(n, byName.has(n) && byName.get(n) !== m.id ? null : m.id); // null = ambiguous
  });
  const map = new Map();
  (trelloMembers || []).forEach((tm) => {
    if (!tm || !tm.id) return;
    const e = norm(tm.email);
    let id = e ? byEmail.get(e) : undefined;
    if (!id) {
      const n = norm(tm.fullName);
      const hit = n ? byName.get(n) : undefined;
      if (hit) id = hit;
    }
    if (id) map.set(tm.id, id);
  });
  return map;
}

/**
 * Map a Trello board export to Taskeni objects.
 *
 * @param {object} json  Parsed Trello export.
 * @param {object} opts  { wsId, meId, uid(prefix), members: [{id,email,name}], nextKey(), today: 'YYYY-MM-DD', now?: ms }
 * @returns {{ board, lists, tasks, skipped, stats, summary }}
 */
export function mapTrelloExport(json, opts) {
  validate(json, opts);
  const { wsId, meId, uid, nextKey } = opts;
  const now = typeof opts.now === 'number' ? opts.now : Date.now();
  const today = typeof opts.today === 'string' ? opts.today : localISODate(new Date(now));

  const skipped = {
    attachments: 0,
    comments: 0,
    customFields: 0,
    powerUps: 0,
    closedLists: 0,
    cardsInClosedLists: 0,
    unmatchedAssignees: 0,
  };

  /* board shell + labels */
  const boardId = uid('b');
  const labelMap = new Map();
  const labels = (Array.isArray(json.labels) ? json.labels : []).filter((l) => l && l.id).map((l) => {
    const id = uid('lb');
    labelMap.set(l.id, id);
    const name = typeof l.name === 'string' && l.name.trim() ? l.name.trim() : colorName(l.color);
    return { id, name, tone: trelloTone(l.color) };
  });

  /* lists: open ones only, in Trello order */
  const allLists = json.lists.filter((l) => l && l.id).slice().sort(byPos);
  const openLists = allLists.filter((l) => !l.closed);
  skipped.closedLists = allLists.length - openLists.length;
  if (!openLists.length) {
    throw new Error('This Trello board has no open lists, so there is nothing to import.');
  }
  const listMap = new Map();
  const lists = openLists.map((l, i) => {
    const id = uid('l');
    listMap.set(l.id, id);
    return { id, boardId, name: typeof l.name === 'string' && l.name.trim() ? l.name : 'Untitled list', order: i, archived: false, wipLimit: null };
  });
  const listOrder = lists.map((l) => l.id);
  let completionIdx = -1;
  openLists.forEach((l, i) => { if (COMPLETION_RE.test(l.name || '')) completionIdx = i; });
  const completionListId = listOrder[completionIdx >= 0 ? completionIdx : listOrder.length - 1];

  const board = {
    id: boardId, wsId, name: (typeof json.name === 'string' && json.name.trim()) || 'Trello board',
    description: typeof json.desc === 'string' ? json.desc : '',
    visibility: 'workspace', creatorId: meId, memberIds: [meId],
    starred: false, archived: false, icon: 'columns-3', labels,
    completionListId, listOrder, savedFilters: [], templates: [], fields: [], createdAt: now,
  };

  /* lookups */
  const memberMap = buildMemberMap(json.members, opts.members);
  const checklistsByCard = new Map();
  (Array.isArray(json.checklists) ? json.checklists : []).forEach((c) => {
    if (!c || !c.idCard) return;
    if (!checklistsByCard.has(c.idCard)) checklistsByCard.set(c.idCard, []);
    checklistsByCard.get(c.idCard).push(c);
  });
  const commentActions = new Map();
  (Array.isArray(json.actions) ? json.actions : []).forEach((a) => {
    if (!a || a.type !== 'commentCard') return;
    const cid = a.data && a.data.card && a.data.card.id;
    if (cid) commentActions.set(cid, (commentActions.get(cid) || 0) + 1);
  });

  /* board-level things we don't carry over */
  skipped.customFields = Array.isArray(json.customFields) ? json.customFields.length : 0;
  const plugins = new Set();
  ['powerUps', 'boardPlugins', 'pluginData'].forEach((k) => {
    (Array.isArray(json[k]) ? json[k] : []).forEach((p, i) => {
      if (p && typeof p === 'object') plugins.add(p.idPlugin || p.id || k + ':' + i);
      else if (typeof p === 'string') plugins.add(p);
    });
  });
  skipped.powerUps = plugins.size;

  /* cards -> tasks, grouped per list and ordered by pos */
  const cardsByList = new Map();
  json.cards.forEach((c) => {
    if (!c || !c.id) return;
    if (!listMap.has(c.idList)) { skipped.cardsInClosedLists += 1; return; }
    if (!cardsByList.has(c.idList)) cardsByList.set(c.idList, []);
    cardsByList.get(c.idList).push(c);
  });

  const tasks = [];
  const stats = { lists: lists.length, tasks: 0, archived: 0, done: 0, overdue: 0 };
  openLists.forEach((tl) => {
    const cards = (cardsByList.get(tl.id) || []).slice().sort(byPos);
    const listId = listMap.get(tl.id);
    cards.forEach((card, order) => {
      /* assignees */
      const assigneeIds = [];
      (Array.isArray(card.idMembers) ? card.idMembers : []).forEach((mid) => {
        const uidOf = memberMap.get(mid);
        if (!uidOf) { skipped.unmatchedAssignees += 1; return; }
        if (!assigneeIds.includes(uidOf)) assigneeIds.push(uidOf);
      });

      /* labels */
      const labelIds = [];
      (Array.isArray(card.idLabels) ? card.idLabels : []).forEach((lid) => {
        const m = labelMap.get(lid);
        if (m && !labelIds.includes(m)) labelIds.push(m);
      });

      /* dates */
      const start = parseDate(card.start);
      const due = parseDate(card.due);
      const dueDate = due ? localISODate(due) : null;
      const dueTime = due ? localHHMM(due) : null;

      /* completion */
      const done = card.dueComplete === true || listId === completionListId;
      let completedAt = null;
      if (done) {
        const last = parseDate(card.dateLastActivity);
        completedAt = last ? last.getTime() : now;
      }

      /* checklists */
      const checklists = (checklistsByCard.get(card.id) || []).slice().sort(byPos).map((c) => ({
        id: uid('cl'),
        title: typeof c.name === 'string' && c.name.trim() ? c.name : 'Checklist',
        items: (Array.isArray(c.checkItems) ? c.checkItems : []).slice().sort(byPos).map((it) => ({
          id: uid('ci'), text: typeof it.name === 'string' ? it.name : '', done: it.state === 'complete',
        })),
      }));

      /* attachments: files are skipped, links go into the description */
      let description = typeof card.desc === 'string' ? card.desc : '';
      const links = [];
      (Array.isArray(card.attachments) ? card.attachments : []).forEach((a) => {
        if (!a) return;
        if (a.isUpload === false && typeof a.url === 'string' && a.url) {
          const label = typeof a.name === 'string' && a.name.trim() && a.name.trim() !== a.url ? a.name.trim() : '';
          links.push(label ? '- [' + label.replace(/[[\]]/g, '\\$&') + '](' + a.url + ')' : '- <' + a.url + '>');
        } else {
          skipped.attachments += 1;
        }
      });
      if (links.length) {
        description = (description.trim() ? description.replace(/\s+$/, '') + '\n\n' : '') + '**Links**\n\n' + links.join('\n');
      }

      /* comments: count, don't import */
      const badgeComments = card.badges && Number(card.badges.comments) > 0 ? Number(card.badges.comments) : 0;
      skipped.comments += Math.max(commentActions.get(card.id) || 0, badgeComments);

      const archived = card.closed === true;
      const task = {
        id: uid('t'), key: nextKey(), boardId, listId, order,
        title: typeof card.name === 'string' && card.name.trim() ? card.name : 'Untitled card',
        description, assigneeIds, priority: 'none', labelIds,
        startDate: start ? localISODate(start) : null, dueDate, dueTime,
        done, completedAt,
        checklists, attachments: [], comments: [],
        activity: [{ id: uid('a'), userId: meId, text: 'imported this from Trello', at: now }],
        coverAttachmentId: null, seriesId: null, occurrenceDate: null, followers: [meId],
        archived, createdAt: now, createdBy: meId, updatedAt: now,
        estimate: null, timeLogs: [], timer: null, parentId: null, custom: {}, blockedBy: [], reminder: null,
      };
      tasks.push(task);
      stats.tasks += 1;
      if (archived) stats.archived += 1;
      if (done) stats.done += 1;
      if (!archived && !done && dueDate && dueDate < today) stats.overdue += 1;
    });
  });

  return { board, lists, tasks, skipped, stats, summary: buildSummary(board, stats, skipped) };
}

function buildSummary(board, stats, skipped) {
  let s = 'Imported "' + board.name + '": ' + plural(stats.lists, 'list') + ' and ' + plural(stats.tasks, 'task');
  const extra = [];
  if (stats.archived) extra.push(stats.archived + ' archived');
  if (stats.done) extra.push(stats.done + ' done');
  if (stats.overdue) extra.push(stats.overdue + ' overdue');
  if (extra.length) s += ' (' + extra.join(', ') + ')';
  s += '.';
  const left = [];
  if (skipped.attachments) left.push(plural(skipped.attachments, 'file attachment'));
  if (skipped.comments) left.push(plural(skipped.comments, 'comment'));
  if (skipped.customFields) left.push(plural(skipped.customFields, 'custom field'));
  if (skipped.powerUps) left.push(plural(skipped.powerUps, 'Power-Up'));
  if (skipped.closedLists) left.push(plural(skipped.closedLists, 'archived list'));
  if (skipped.cardsInClosedLists) left.push(plural(skipped.cardsInClosedLists, 'card') + ' in archived lists');
  if (skipped.unmatchedAssignees) left.push(plural(skipped.unmatchedAssignees, 'assignee') + ' with no matching workspace member');
  if (left.length) s += ' Not imported: ' + left.join(', ') + '.';
  return s;
}
