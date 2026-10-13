/* Taskeni prototype — shared data model, date + recurrence math, persistence, demo seed.
   Pure business logic. No DOM, no styling. */

export const STORE_KEY = 'taskeni.v5';
export const FILES_KEY = 'taskeni.files.v4';
export const LOOKAHEAD_DAYS = 7; // how far ahead the open-time scheduler materializes occurrences

/* ───────────────────────── ids ───────────────────────── */
let _n = 0;
export const uid = (p = 'x') => p + '_' + Date.now().toString(36) + '_' + (_n++).toString(36) + Math.random().toString(36).slice(2, 6);

/* ───────────────────────── dates (local, 'YYYY-MM-DD') ───────────────────────── */
const pad = (n) => String(n).padStart(2, '0');
export const toISO = (d) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
export const fromISO = (s) => { const [y, m, d] = String(s).split('-').map(Number); return new Date(y, m - 1, d); };
export const todayISO = () => toISO(new Date());
export const addDays = (s, n) => { const d = fromISO(s); d.setDate(d.getDate() + n); return toISO(d); };
export const lastDayOfMonth = (y, m) => new Date(y, m + 1, 0).getDate();
export function addMonthsClamped(s, n, preferDay) {
  const d = fromISO(s);
  const day = preferDay || d.getDate();
  const y = d.getFullYear(); const m = d.getMonth() + n;
  const ny = y + Math.floor(m / 12); const nm = ((m % 12) + 12) % 12;
  return `${ny}-${pad(nm + 1)}-${pad(Math.min(day, lastDayOfMonth(ny, nm)))}`;
}
export const MON = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
export const MON_LONG = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
export const DOW = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
export const DOW_LONG = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
export const fmtShort = (s) => { if (!s) return ''; const d = fromISO(s); return `${MON[d.getMonth()]} ${d.getDate()}`; };
export const fmtLong = (s) => { if (!s) return ''; const d = fromISO(s); return `${MON[d.getMonth()]} ${d.getDate()}, ${d.getFullYear()}`; };
export const fmtWeekdayLong = (s) => { if (!s) return ''; const d = fromISO(s); return `${DOW[d.getDay()]}, ${MON[d.getMonth()]} ${d.getDate()}`; };
export function fmtTime(hhmm) {
  if (!hhmm) return '';
  const [h, m] = hhmm.split(':').map(Number);
  const ap = h >= 12 ? 'PM' : 'AM'; const h12 = h % 12 === 0 ? 12 : h % 12;
  return `${h12}:${pad(m)} ${ap}`;
}
/** Relative label for board chips: Today / Tomorrow / Yesterday / Sep 18 */
export function dueLabel(iso, today) {
  if (!iso) return '';
  if (iso === today) return 'Today';
  if (iso === addDays(today, 1)) return 'Tomorrow';
  if (iso === addDays(today, -1)) return 'Yesterday';
  return fmtShort(iso);
}
export function dueStatus(iso, today, done) {
  if (!iso) return 'later';
  if (done) return 'done';
  if (iso < today) return 'overdue';
  if (iso === today) return 'today';
  if (iso <= addDays(today, 3)) return 'soon';
  return 'later';
}
/** Relative time from an epoch ms stamp, anchored to the demo clock. */
export function relTime(at, nowMs) {
  const now = nowMs || Date.now();
  const s = Math.max(1, Math.round((now - at) / 1000));
  if (s < 60) return 'just now';
  const m = Math.round(s / 60); if (m < 60) return m === 1 ? '1 minute ago' : `${m} minutes ago`;
  const h = Math.round(m / 60); if (h < 24) return h === 1 ? '1 hour ago' : `${h} hours ago`;
  const d = Math.round(h / 24); if (d < 7) return d === 1 ? 'yesterday' : `${d} days ago`;
  return fmtLong(toISO(new Date(at)));
}
export const monthGrid = (year, month) => {
  const first = new Date(year, month, 1);
  const startISO = addDays(toISO(first), -first.getDay());
  return Array.from({ length: 42 }, (_, i) => addDays(startISO, i));
};
export const weekGrid = (anchorISO) => {
  const start = addDays(anchorISO, -fromISO(anchorISO).getDay());
  return Array.from({ length: 7 }, (_, i) => addDays(start, i));
};

/* ───────────────────────── recurrence ───────────────────────── */
/* rule = { freq:'daily'|'weekdays'|'weekly'|'monthly'|'custom',
            interval:1, unit:'day'|'week'|'month', weekdays:[0-6], monthDay:31,
            startDate:'YYYY-MM-DD', time:'09:00',
            end:{ type:'never'|'on'|'after', date, count } } */

export function enumerateOccurrences(rule, { until, max = 600 } = {}) {
  const res = [];
  if (!rule || !rule.startDate) return res;
  const end = rule.end || { type: 'never' };
  const stopOn = (iso) => end.type === 'on' && iso > end.date;
  const countHit = () => end.type === 'after' && res.length >= (end.count || 1);
  const freq = rule.freq;
  const weeklyish = freq === 'weekly' || (freq === 'custom' && rule.unit === 'week');
  if (weeklyish) {
    const interval = Math.max(1, rule.interval || 1);
    const days = (rule.weekdays && rule.weekdays.length) ? [...rule.weekdays].sort((a, b) => a - b) : [fromISO(rule.startDate).getDay()];
    let weekStart = addDays(rule.startDate, -fromISO(rule.startDate).getDay());
    for (let guard = 0; guard < 520; guard++) {
      for (const wd of days) {
        const iso = addDays(weekStart, wd);
        if (iso < rule.startDate) continue;
        if (stopOn(iso)) return res;
        res.push(iso);
        if (countHit() || res.length >= max) return res;
      }
      if (until && weekStart > until) return res;
      weekStart = addDays(weekStart, 7 * interval);
    }
    return res;
  }
  let cur = rule.startDate;
  for (let guard = 0; guard < 1400; guard++) {
    let ok = true;
    if (freq === 'weekdays') { const wd = fromISO(cur).getDay(); ok = wd >= 1 && wd <= 5; }
    if (ok) {
      if (stopOn(cur)) return res;
      res.push(cur);
      if (countHit() || res.length >= max) return res;
    }
    if (until && cur > until) return res;
    if (freq === 'monthly') cur = addMonthsClamped(cur, Math.max(1, rule.interval || 1), rule.monthDay);
    else if (freq === 'custom' && rule.unit === 'month') cur = addMonthsClamped(cur, Math.max(1, rule.interval || 1), rule.monthDay);
    else if (freq === 'custom' && rule.unit === 'day') cur = addDays(cur, Math.max(1, rule.interval || 1));
    else cur = addDays(cur, 1);
  }
  return res;
}

/** True when a monthly rule's preferred day doesn't exist in that date's month. */
export function isClampedDate(rule, iso) {
  if (!rule) return false;
  const monthly = rule.freq === 'monthly' || (rule.freq === 'custom' && rule.unit === 'month');
  if (!monthly || !rule.monthDay) return false;
  const d = fromISO(iso);
  return rule.monthDay > lastDayOfMonth(d.getFullYear(), d.getMonth());
}

export function summarizeRule(rule) {
  if (!rule) return 'Does not repeat';
  const i = Math.max(1, rule.interval || 1);
  let base;
  if (rule.freq === 'daily') base = 'Daily';
  else if (rule.freq === 'weekdays') base = 'Every weekday';
  else if (rule.freq === 'weekly') {
    const days = (rule.weekdays && rule.weekdays.length ? rule.weekdays : [fromISO(rule.startDate).getDay()]).slice().sort((a, b) => a - b).map((d) => DOW[d]).join(', ');
    base = `Weekly on ${days}`;
  } else if (rule.freq === 'monthly') base = `Monthly on day ${rule.monthDay || fromISO(rule.startDate).getDate()}`;
  else if (rule.freq === 'custom') {
    const unit = rule.unit === 'month' ? 'month' : rule.unit === 'week' ? 'week' : 'day';
    base = i === 1 ? `Every ${unit}` : `Every ${i} ${unit}s`;
    if (rule.unit === 'week' && rule.weekdays && rule.weekdays.length) base += ` on ${rule.weekdays.slice().sort((a, b) => a - b).map((d) => DOW[d]).join(', ')}`;
  } else base = 'Custom';
  const end = rule.end || { type: 'never' };
  if (end.type === 'on' && end.date) base += `, until ${fmtLong(end.date)}`;
  if (end.type === 'after' && end.count) base += `, ${end.count} times`;
  return base;
}

export function shortCadence(rule) {
  if (!rule) return '';
  if (rule.freq === 'daily') return 'Daily';
  if (rule.freq === 'weekdays') return 'Weekdays';
  if (rule.freq === 'weekly') return 'Weekly';
  if (rule.freq === 'monthly') return 'Monthly';
  const i = Math.max(1, rule.interval || 1);
  return `Every ${i} ${rule.unit || 'day'}${i > 1 ? 's' : ''}`;
}

export function nextOccurrence(series, afterISO) {
  const all = enumerateOccurrences(series.rule, { max: 400 });
  const skipped = series.skipped || [];
  return all.find((d) => d > afterISO && !skipped.includes(d)) || null;
}
export function upcomingOccurrences(series, fromISO_, n = 5) {
  const all = enumerateOccurrences(series.rule, { max: 400 });
  const skipped = series.skipped || [];
  return all.filter((d) => d >= fromISO_ && !skipped.includes(d)).slice(0, n);
}

/* ───────────────────────── labels / priorities ───────────────────────── */
export const PRIORITIES = [
  { value: 'none', label: 'None' }, { value: 'low', label: 'Low' }, { value: 'medium', label: 'Medium' },
  { value: 'high', label: 'High' }, { value: 'urgent', label: 'Urgent' },
];
export const LABEL_TONES = ['blue', 'teal', 'lavender', 'amber', 'orange', 'danger', 'gray'];

/* ───────────────────────── file kinds ───────────────────────── */
export function fileKind(name, mime) {
  const ext = (name.split('.').pop() || '').toLowerCase();
  const m = mime || '';
  if (m.startsWith('image/') || ['png', 'jpg', 'jpeg', 'gif', 'webp', 'svg', 'avif'].includes(ext)) return 'image';
  if (ext === 'pdf' || m === 'application/pdf') return 'pdf';
  if (m.startsWith('video/') || ['mp4', 'webm', 'ogg', 'mov'].includes(ext)) return 'video';
  if (['txt', 'md', 'csv', 'json', 'js', 'jsx', 'ts', 'tsx', 'css', 'html', 'log', 'yml', 'yaml', 'py', 'rb', 'go', 'sh'].includes(ext) || m.startsWith('text/')) return 'text';
  if (['fig', 'sketch', 'xd'].includes(ext)) return 'design';
  if (['doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx'].includes(ext)) return 'office';
  return 'other';
}
export const TILE_KIND = { image: 'image', pdf: 'pdf', video: 'doc', text: 'doc', design: 'figma', office: 'sheet', other: 'link' };
export function fmtBytes(b) {
  if (b == null) return '';
  if (b < 1024) return b + ' B';
  if (b < 1024 * 1024) return (b / 1024).toFixed(b < 10240 ? 1 : 0) + ' KB';
  return (b / 1048576).toFixed(1) + ' MB';
}
export const previewable = (k) => ['image', 'pdf', 'video', 'text'].includes(k);


/* ── Five extra sample boards ──
   Shared by the seed and by upgradeState so an existing saved state picks them up. */
export function addSampleBoards(s, wsId) {
  const ws = s.workspaces[wsId];
  if (!ws || s.boards.b_support) return false;
  const D = s.demoDate;
  const base = fromISO(D).getTime();
  const H = (h) => base - h * 3600e3;
  const mkBoard = (id, name, description, listNames, labels, opts) => {
    const o = opts || {};
    const listIds = listNames.map((n, i) => {
      const lid = id + '_l' + i;
      s.lists[lid] = { id: lid, boardId: id, name: n, order: i, archived: false };
      return lid;
    });
    s.boards[id] = {
      id, wsId, name, description,
      visibility: o.visibility || 'workspace',
      creatorId: o.creatorId || ws.ownerId,
      memberIds: o.memberIds || ws.memberIds.slice(),
      archived: false,
      labels: labels.map((l, i) => ({ id: id + '_lb' + i, name: l[0], tone: l[1] })),
      completionListId: listIds[listIds.length - 1],
      listOrder: listIds,
      createdAt: H(24 * 24),
    };
    return listIds;
  };
  let tSeq = 0;
  const ages = (t) => {
    const n = ++tSeq;
    const created = t.createdH || 60 + ((n * 7) % 26) * 24;
    const closed = Math.max(6, Math.min(t.doneH || 18 + ((n * 5) % 11) * 24, created - 12));
    return { created, closed };
  };
  const mkTask = (boardId, listIdx, t) => {
    const b = s.boards[boardId];
    const age = ages(t);
    const id = uid('t');
    const listId = b.listOrder[listIdx];
    const order = Object.values(s.tasks).filter((x) => x.listId === listId).length;
    ws.taskSeq = (ws.taskSeq || 200) + 1;
    s.tasks[id] = {
      id, key: 'TSK-' + ws.taskSeq, boardId, listId, order,
      title: t.title, description: t.description || '',
      assigneeIds: t.assignees || [], priority: t.priority || 'none',
      labelIds: (t.labels || []).map((i) => b.labels[i].id),
      startDate: null, dueDate: t.dueDate || null, dueTime: t.dueTime || null,
      done: !!t.done, completedAt: t.done ? H(age.closed) : null,
      checklists: t.checklists || [], attachments: [], comments: t.comments || [],
      activity: [{ id: uid('a'), userId: t.creator || ws.ownerId, text: 'created this task', at: H(age.created) }],
      coverAttachmentId: null, seriesId: null, occurrenceDate: null,
      followers: (t.assignees || []).slice(),
      archived: false, createdAt: H(age.created), createdBy: t.creator || ws.ownerId, updatedAt: H(3),
    };
    return id;
  };
  const cl = (title, items) => [{ id: uid('cl'), title, items: items.map((it) => ({ id: uid('ci'), text: it[0], done: !!it[1] })) }];
  const cm = (authorId, body, h) => ({ id: uid('c'), authorId, body, createdAt: H(h), editedAt: null });

  mkBoard('b_support', 'Customer support', 'Tickets that reach the team. Anything needing engineering moves to a product board.',
    ['Inbox', 'Working', 'Waiting on customer', 'Resolved'],
    [['Bug', 'danger'], ['Billing', 'amber'], ['How-to', 'teal'], ['Escalation', 'orange']], { creatorId: 'lena' });
  mkTask('b_support', 0, { title: 'Invoice shows the wrong tax region', assignees: ['lena'], priority: 'high', labels: [1], dueDate: addDays(D, -3), creator: 'lena', createdH: 90, comments: [cm('lena', 'Two accounts affected so far, both in the EU.', 18)] });
  mkTask('b_support', 0, { title: 'Export stalls on workspaces over 2k tasks', assignees: ['amara'], priority: 'medium', labels: [0], dueDate: addDays(D, 4) });
  mkTask('b_support', 1, { title: 'Walk Harbourline through board permissions', assignees: ['lena', 'marco'], labels: [2], dueDate: addDays(D, 1), checklists: cl('Call prep', [['Pull their workspace roles', true], ['Write the follow-up summary', false]]) });
  mkTask('b_support', 1, { title: 'Escalation: repeated sign-in loop', assignees: ['priya'], priority: 'urgent', labels: [3, 0], dueDate: addDays(D, -1), creator: 'priya', createdH: 40 });
  mkTask('b_support', 2, { title: 'Awaiting screenshots for the calendar drag report', assignees: ['lena'], labels: [0] });
  mkTask('b_support', 3, { title: 'Refund processed for duplicate seat', assignees: ['lena'], labels: [1], done: true, dueDate: addDays(D, -9) });
  mkTask('b_support', 3, { title: 'Explained recurring task occurrences', assignees: ['marco'], labels: [2], done: true, dueDate: addDays(D, -12) });

  mkBoard('b_sales', 'Sales pipeline', 'Deals in flight. One card per account, moved right as it progresses.',
    ['Leads', 'Qualified', 'Proposal', 'Won'],
    [['Inbound', 'blue'], ['Outbound', 'teal'], ['Enterprise', 'lavender']], { creatorId: 'marco' });
  mkTask('b_sales', 0, { title: 'Harbourline Studio — 12 seats', assignees: ['marco'], labels: [0], dueDate: addDays(D, 6), creator: 'marco' });
  mkTask('b_sales', 0, { title: 'Meridian Labs — trial started', assignees: ['marco'], labels: [1], priority: 'low' });
  mkTask('b_sales', 1, { title: 'Fieldnote Co — security review', assignees: ['marco', 'priya'], labels: [2], priority: 'high', dueDate: addDays(D, 2), checklists: cl('Review items', [['Send the data-handling summary', true], ['Answer the SSO question', false], ['Confirm retention window', false]]) });
  mkTask('b_sales', 2, { title: 'Ravel Type — proposal out', assignees: ['marco'], labels: [2, 0], priority: 'high', dueDate: addDays(D, -2) });
  mkTask('b_sales', 3, { title: 'Northlight Studio — 8 seats', assignees: ['marco'], labels: [0], done: true, dueDate: addDays(D, -15) });

  mkBoard('b_content', 'Content calendar', 'Everything published under the Taskeni name, from first idea to live.',
    ['Ideas', 'Drafting', 'Editing', 'Scheduled', 'Published'],
    [['Blog', 'blue'], ['Newsletter', 'amber'], ['Docs', 'teal']], { creatorId: 'lena' });
  mkTask('b_content', 0, { title: 'How teams actually use board templates', labels: [0], assignees: ['lena'] });
  mkTask('b_content', 0, { title: 'Recurring work without the noise', labels: [0], assignees: ['lena'], priority: 'low' });
  mkTask('b_content', 1, { title: 'September product notes', assignees: ['lena', 'marco'], labels: [1], priority: 'medium', dueDate: addDays(D, 3), checklists: cl('Sections', [['Calendar drag', true], ['Attachment previews', true], ['Recurring schedules', false]]) });
  mkTask('b_content', 2, { title: 'Permissions guide rewrite', assignees: ['jonas'], labels: [2], dueDate: addDays(D, -4), priority: 'high', comments: [cm('jonas', 'Rewrote the private-board section. Needs one more read.', 12)] });
  mkTask('b_content', 3, { title: 'Launch email for the calendar view', assignees: ['marco'], labels: [1], dueDate: addDays(D, 5) });
  mkTask('b_content', 4, { title: 'Getting started in ten minutes', assignees: ['lena'], labels: [2], done: true, dueDate: addDays(D, -20) });
  mkTask('b_content', 4, { title: 'Why we kept the board simple', assignees: ['dana'], labels: [0], done: true, dueDate: addDays(D, -26) });

  mkBoard('b_hiring', 'Hiring — product designer', 'One candidate per card. Notes stay on the card, not in email.',
    ['Applied', 'Screen', 'Interview', 'Offer', 'Closed'],
    [['Senior', 'lavender'], ['Contract', 'gray'], ['Referral', 'teal']], { creatorId: 'dana', visibility: 'private', memberIds: [ws.ownerId, 'priya'] });
  mkTask('b_hiring', 0, { title: 'Candidate — R. Okonjo', labels: [0], assignees: ['dana'] });
  mkTask('b_hiring', 0, { title: 'Candidate — S. Vance', labels: [1] });
  mkTask('b_hiring', 1, { title: 'Candidate — M. Bergström', labels: [0, 2], assignees: ['dana'], dueDate: addDays(D, 2), checklists: cl('Screen', [['Portfolio read', true], ['30-minute call', false]]) });
  mkTask('b_hiring', 2, { title: 'Candidate — A. Duarte', labels: [0], assignees: ['dana', 'priya'], priority: 'high', dueDate: addDays(D, 1) });
  mkTask('b_hiring', 3, { title: 'Candidate — J. Whitlock', labels: [0], assignees: ['dana'], priority: 'urgent', dueDate: addDays(D, -1) });
  mkTask('b_hiring', 4, { title: 'Candidate — T. Iyer (withdrew)', labels: [1], done: true, dueDate: addDays(D, -11) });

  mkBoard('b_ops', 'Team operations', 'Requests that keep the studio running. Small, recurring, and easy to lose.',
    ['Requests', 'Scheduled', 'Done'],
    [['Facilities', 'gray'], ['Finance', 'amber'], ['IT', 'teal']], { creatorId: 'priya' });
  mkTask('b_ops', 0, { title: 'Replace the meeting-room display', labels: [0], assignees: ['priya'], priority: 'low' });
  mkTask('b_ops', 0, { title: 'Q4 software budget review', labels: [1], assignees: ['dana'], dueDate: addDays(D, 9) });
  mkTask('b_ops', 1, { title: 'Laptop refresh for two designers', labels: [2], assignees: ['priya'], dueDate: addDays(D, 7), checklists: cl('Steps', [['Confirm specs', true], ['Place the order', false], ['Schedule handover', false]]) });
  mkTask('b_ops', 1, { title: 'Annual access review', labels: [2], assignees: ['priya', 'amara'], priority: 'medium', dueDate: addDays(D, -5) });
  mkTask('b_ops', 2, { title: 'Renewed the design tool licences', labels: [1], assignees: ['dana'], done: true, dueDate: addDays(D, -18) });
  return true;
}

/* ───────────────────────── persistence ───────────────────────── */
export function loadState() {
  try {
    const raw = localStorage.getItem(STORE_KEY);
    if (!raw) return null;
    const s = JSON.parse(raw);
    return s && s.version === 4 ? s : null;
  } catch (e) { return null; }
}
/* Saved states from before multi-workspace support only have the one workspace.
   Top them up so the feature is visible without a demo reset. */
export function upgradeState(s) {
  if (!s || !s.workspaces) return false;
  let changed = false;
  (s.accounts || []).forEach((a) => { if (a.verified === undefined) { a.verified = true; changed = true; } });
  (s.invitations || []).forEach((i) => { if (!i.token) { i.token = randomToken(); changed = true; } });
  if (!s.outbox) { s.outbox = []; changed = true; }
  if (!s.resetTokens) { s.resetTokens = []; changed = true; }
  if (s.clean) return changed;
  if (!s.workspaces.ws_studio) {
    s.workspaces.ws_studio = {
      id: 'ws_studio', name: 'Northlight Studio', icon: 'N',
      timezone: 'Europe/London', defaultVisibility: 'workspace',
      ownerId: 'priya', roles: { priya: 'owner', dana: 'member' }, memberIds: ['priya', 'dana'], taskSeq: 12,
    };
    changed = true;
  }
  if (!s.workspaces.ws_guild) {
    s.workspaces.ws_guild = {
      id: 'ws_guild', name: 'Design Guild', icon: 'D',
      timezone: 'America/New_York', defaultVisibility: 'workspace',
      ownerId: 'marco', roles: { marco: 'owner' }, memberIds: ['marco'], taskSeq: 4,
    };
    changed = true;
  }
  if (addSampleBoards(s, 'ws_team')) changed = true;
  const dana = s.users && s.users.dana;
  if (dana && !s.invitations.some((i) => i.wsId === 'ws_guild' && i.email === dana.email)) {
    s.invitations.push({
      id: uid('inv'), wsId: 'ws_guild', email: dana.email, role: 'member', status: 'pending',
      sentAt: Date.now() - 30 * 3600e3, expiresAt: fromISO(addDays(s.demoDate, 5)).getTime(),
    });
    changed = true;
  }
  return changed;
}
export function saveState(s) {
  try { localStorage.setItem(STORE_KEY, JSON.stringify(s)); return true; }
  catch (e) { return false; }
}
export function clearState() {
  try { localStorage.removeItem(STORE_KEY); localStorage.removeItem(FILES_KEY); } catch (e) { /* ignore */ }
}
/* Uploaded file bodies live in their own bucket so the main state stays small.
   Small files (<1.5 MB) persist as data URLs; bigger ones stay in memory for the session. */
const memFiles = new Map();
export function readFileBucket() {
  try { return JSON.parse(localStorage.getItem(FILES_KEY) || '{}'); } catch (e) { return {}; }
}
export function putFileBody(id, dataUrl, size) {
  if (size != null && size > 1_500_000) { memFiles.set(id, dataUrl); return 'session'; }
  const bucket = readFileBucket();
  bucket[id] = dataUrl;
  try { localStorage.setItem(FILES_KEY, JSON.stringify(bucket)); return 'persisted'; }
  catch (e) { memFiles.set(id, dataUrl); return 'session'; }
}
export function getFileBody(id) {
  if (memFiles.has(id)) return memFiles.get(id);
  return readFileBucket()[id] || null;
}
export function dropFileBody(id) {
  memFiles.delete(id);
  const bucket = readFileBucket();
  if (bucket[id]) { delete bucket[id]; try { localStorage.setItem(FILES_KEY, JSON.stringify(bucket)); } catch (e) { /* ignore */ } }
}

/* ───────────────────────── demo seed ───────────────────────── */
export function seedState(demoDate = todayISO()) {
  const D = demoDate;
  const nowMs = fromISO(D).getTime() + 10 * 3600e3;
  const H = (h) => nowMs - h * 3600e3;

  const users = {
    dana: { id: 'dana', name: 'Dana Fisk', email: 'dana@taskeni.example', color: 'orange', title: 'Design lead', timezone: 'America/Los_Angeles' },
    priya: { id: 'priya', name: 'Priya Raman', email: 'priya@taskeni.example', color: 'teal', title: 'Engineering', timezone: 'America/New_York' },
    amara: { id: 'amara', name: 'Amara Cole', email: 'amara@taskeni.example', color: 'lavender', title: 'Engineering', timezone: 'Europe/Berlin' },
    jonas: { id: 'jonas', name: 'Jonas Weber', email: 'jonas@taskeni.example', color: 'amber', title: 'Product design', timezone: 'Europe/Berlin' },
    marco: { id: 'marco', name: 'Marco Ruiz', email: 'marco@taskeni.example', color: 'blue', title: 'Marketing', timezone: 'America/Chicago' },
    lena: { id: 'lena', name: 'Lena Osei', email: 'lena@taskeni.example', color: 'gray', title: 'Content', timezone: 'Europe/London' },
  };

  const ws = {
    id: 'ws_team',
    name: 'Taskeni Team',
    icon: 'T',
    timezone: 'America/Los_Angeles',
    defaultVisibility: 'workspace',
    ownerId: 'dana',
    roles: { dana: 'owner', priya: 'admin', amara: 'member', jonas: 'member', marco: 'member', lena: 'member' },
    memberIds: ['dana', 'priya', 'amara', 'jonas', 'marco', 'lena'],
    taskSeq: 240,
  };

  /* A second workspace Dana belongs to but does not own, and a third she has been
     invited to — the app supports many workspaces per person. */
  const ws2 = {
    id: 'ws_studio', name: 'Northlight Studio', icon: 'N',
    timezone: 'Europe/London', defaultVisibility: 'workspace',
    ownerId: 'priya', roles: { priya: 'owner', dana: 'member' }, memberIds: ['priya', 'dana'], taskSeq: 12,
  };
  const ws3 = {
    id: 'ws_guild', name: 'Design Guild', icon: 'D',
    timezone: 'America/New_York', defaultVisibility: 'workspace',
    ownerId: 'marco', roles: { marco: 'owner' }, memberIds: ['marco'], taskSeq: 4,
  };

  const boards = {}; const lists = {}; const tasks = {}; const series = {};
  const mkBoard = (id, name, description, listNames, labels, opts = {}) => {
    const listIds = listNames.map((n, i) => {
      const lid = `${id}_l${i}`;
      lists[lid] = { id: lid, boardId: id, name: n, order: i, archived: false };
      return lid;
    });
    boards[id] = {
      id, wsId: ws.id, name, description,
      visibility: opts.visibility || 'workspace',
      creatorId: opts.creatorId || 'dana',
      memberIds: opts.memberIds || ws.memberIds.slice(),
      starred: !!opts.starred, archived: false,
      labels: labels.map((l, i) => ({ id: `${id}_lb${i}`, name: l[0], tone: l[1] })),
      completionListId: listIds[listIds.length - 1],
      listOrder: listIds,
      createdAt: H(24 * 30),
    };
    return { listIds, labelIds: boards[id].labels.map((l) => l.id) };
  };

  const pd = mkBoard('b_prod', 'Product development', 'Sprint work for the web app. Anything shipping this quarter lives here.',
    ['Backlog', 'To do', 'In progress', 'In review', 'Done'],
    [['Frontend', 'blue'], ['Backend', 'teal'], ['Design', 'lavender'], ['Bug', 'danger'], ['Chore', 'gray']], { starred: true });
  const ds = mkBoard('b_design', 'Design studio', 'Design work in flight, from first idea through handoff.',
    ['Ideas', 'In design', 'Review', 'Shipped'],
    [['UX', 'lavender'], ['Visual', 'orange'], ['Research', 'teal'], ['Handoff', 'blue']], { starred: true, creatorId: 'dana' });
  const mk = mkBoard('b_mkt', 'Marketing campaigns', 'Launch campaigns, email, and social. Owned by marketing.',
    ['Planning', 'In progress', 'Needs review', 'Published'],
    [['Email', 'amber'], ['Social', 'blue'], ['Content', 'teal'], ['Launch', 'orange']], { creatorId: 'marco' });
  mkBoard('b_infra', 'Platform infrastructure', 'Private board. Only the members added here can see its tasks.',
    ['Triage', 'Doing', 'Done'], [['Ops', 'teal'], ['Security', 'danger']],
    { visibility: 'private', creatorId: 'priya', memberIds: ['priya', 'amara'] });

  let keySeq = ws.taskSeq;
  let tSeq = 0;
  const ages = (t) => {
    const n = ++tSeq;
    const created = t.createdH || 60 + ((n * 7) % 26) * 24;
    const closed = Math.max(6, Math.min(t.doneH || 18 + ((n * 5) % 11) * 24, created - 12));
    return { created, closed };
  };
  const mkTask = (boardId, listIdx, t) => {
    const b = boards[boardId];
    const age = ages(t);
    const id = uid('t');
    const listId = b.listOrder[listIdx];
    const order = Object.values(tasks).filter((x) => x.listId === listId).length;
    keySeq += 1;
    tasks[id] = {
      id, key: `TSK-${keySeq}`, boardId, listId, order,
      title: t.title, description: t.description || '',
      assigneeIds: t.assignees || [], priority: t.priority || 'none',
      labelIds: (t.labels || []).map((i) => b.labels[i].id),
      startDate: t.startDate || null, dueDate: t.dueDate || null, dueTime: t.dueTime || null,
      done: !!t.done, completedAt: t.done ? H(age.closed) : null,
      checklists: t.checklists || [], attachments: t.attachments || [], comments: t.comments || [],
      activity: [{ id: uid('a'), userId: t.creator || 'dana', text: 'created this task', at: H(age.created) }].concat(t.activity || []),
      coverAttachmentId: t.cover || null,
      seriesId: t.seriesId || null, occurrenceDate: t.occurrenceDate || null,
      followers: (t.assignees || []).concat(['dana']).filter((v, i, a) => a.indexOf(v) === i),
      archived: false, createdAt: H(age.created), createdBy: t.creator || 'dana', updatedAt: H(2),
    };
    return id;
  };
  const cl = (title, items) => [{ id: uid('cl'), title, items: items.map(([text, done]) => ({ id: uid('ci'), text, done: !!done })) }];
  const cm = (authorId, body, h, edited) => ({ id: uid('c'), authorId, body, createdAt: H(h), editedAt: edited ? H(h - 1) : null });

  const att = (name, url, mime, size, uploaderId, h) => ({
    id: uid('f'), name, url, mime, size, uploaderId, uploadedAt: H(h), seeded: true,
  });

  const shot = att('onboarding-empty-state.png', 'demo/onboarding-empty-state.png', 'image/png', 41200, 'dana', 30);
  const logFile = att('reset-redirect.log', 'demo/reset-redirect.log', 'text/plain', 1180, 'priya', 20);
  const auditFile = att('nav-component-audit.csv', 'demo/nav-component-audit.csv', 'text/csv', 940, 'jonas', 48);
  const briefFile = att('social-brief.md', 'demo/social-brief.md', 'text/markdown', 1420, 'marco', 26);
  const coverFile = att('campaign-key-visual.png', 'demo/campaign-key-visual.png', 'image/png', 38800, 'lena', 26);

  /* ── Product development ── */
  mkTask('b_prod', 2, {
    title: 'Fix the password-reset redirect',
    description: 'Reset links land on the sign-in screen instead of the new-password form when the token is still valid.\n\nThe redirect drops the token query param on the second hop. Reproduce with a link older than 10 minutes but inside the 24-hour window.',
    assignees: ['priya', 'amara'], priority: 'urgent', labels: [3, 1], dueDate: addDays(D, -2), dueTime: '17:00',
    checklists: cl('Fix plan', [['Reproduce with an aging token', true], ['Keep the token across the redirect', false], ['Add a regression test', false]]),
    attachments: [logFile],
    comments: [cm('priya', 'Reproduced it. The second redirect is the one dropping the param, not the first.', 20),
      cm('amara', '@Priya I can take the regression test once your fix is up.', 6)],
    creator: 'priya', createdH: 96,
  });
  mkTask('b_prod', 3, {
    title: 'Review the navigation component',
    description: 'Second pass on the collapsed sidebar and the floating mobile nav. Check the focus order and the active-state contrast.',
    assignees: ['dana', 'jonas'], priority: 'high', labels: [0, 2], dueDate: D,
    attachments: [auditFile],
    comments: [cm('jonas', 'Audit attached. Three items still hand-rolled instead of using the shared nav item.', 48),
      cm('dana', 'Agreed on all three. I would also drop the hover shadow on the collapsed rail.', 5, true),
      cm('priya', 'Once the markup settles I will wire the keyboard focus ring.', 2)],
    checklists: cl('Review checklist', [['Focus order', true], ['Active contrast', true], ['Collapsed rail', false]]),
    creator: 'dana', createdH: 120,
  });
  mkTask('b_prod', 1, {
    title: 'Add keyboard-accessible move controls',
    description: 'Dragging is not reachable by keyboard. Add a "Move to" menu on every card and list so a keyboard user can reorder without a pointer.',
    assignees: ['amara'], priority: 'medium', labels: [0], dueDate: addDays(D, 4),
    checklists: cl('Scope', [['Card move menu', false], ['List move menu', false], ['Announce the move', false], ['Docs note', false]]),
    creator: 'amara', createdH: 60,
  });
  mkTask('b_prod', 0, {
    title: 'Spike: offline queue for mobile edits',
    description: 'How much of the task model can we safely queue offline? One page of findings, no implementation.',
    assignees: ['priya'], priority: 'low', labels: [1], creator: 'priya', createdH: 200,
  });
  mkTask('b_prod', 4, {
    title: 'Ship the changelog entry for board filters',
    assignees: ['marco'], labels: [4], dueDate: addDays(D, -5), done: true, priority: 'low', creator: 'marco', createdH: 240,
  });
  mkTask('b_prod', 1, {
    title: 'Tighten the empty-board first run',
    description: 'New workspaces land on an empty board with no prompt. Add a first-run prompt in the leftmost list.',
    assignees: ['dana'], priority: 'medium', labels: [2, 0], startDate: addDays(D, 2), dueDate: addDays(D, 6),
    attachments: [shot], cover: shot.id, creator: 'dana', createdH: 40,
  });

  /* ── Design studio ── */
  mkTask('b_design', 1, {
    title: 'Design the onboarding screens',
    description: 'Sign-up, workspace creation, invite, and first board. Four screens, one flow, no dead ends.\n\nKeep the invite step skippable — most people land alone and add people later.',
    assignees: ['dana', 'jonas'], priority: 'high', labels: [0, 1], startDate: addDays(D, -1), dueDate: addDays(D, 2),
    checklists: cl('Screens', [['Sign-up', true], ['Workspace creation', true], ['Invite teammates', false], ['First board', false]]),
    attachments: [shot],
    comments: [cm('jonas', 'The invite step reads heavy. Two fields and a skip is enough.', 28)],
    creator: 'dana', createdH: 140,
  });
  mkTask('b_design', 0, {
    title: 'Audit color contrast across task detail',
    assignees: ['jonas'], priority: 'low', labels: [1], creator: 'jonas', createdH: 180,
  });
  mkTask('b_design', 2, {
    title: 'Empty-state pass for board, list, and calendar',
    description: 'One sentence each: what belongs here, and how to start.',
    assignees: ['dana'], priority: 'medium', labels: [0, 3], dueDate: addDays(D, 6), creator: 'dana', createdH: 90,
  });
  mkTask('b_design', 0, {
    title: 'Component audit: which chips are still hand-rolled?',
    assignees: ['jonas'], labels: [3], priority: 'none',
    comments: [cm('dana', 'Start with the label chips on the board card.', 70)],
    creator: 'dana', createdH: 150,
  });
  mkTask('b_design', 3, {
    title: 'Ship the avatar tint set', assignees: ['jonas'], labels: [1], done: true, dueDate: addDays(D, -8), creator: 'jonas', createdH: 300,
  });

  /* ── Marketing campaigns ── */
  mkTask('b_mkt', 1, {
    title: 'Prepare social campaign assets',
    description: 'Six posts for launch week. Two carousels, three stills, one short video cut.',
    assignees: ['marco', 'lena'], priority: 'high', labels: [1, 3], dueDate: addDays(D, 1), dueTime: '12:00',
    checklists: cl('Assets', [['Carousel 1', true], ['Carousel 2', true], ['Still set', false], ['Video cut', false], ['Alt text', false]]),
    attachments: [briefFile, coverFile], cover: coverFile.id,
    comments: [cm('lena', 'Brief is attached. Holding the key visual until the nav review lands.', 26)],
    creator: 'marco', createdH: 100,
  });
  mkTask('b_mkt', 2, {
    title: 'Review the launch email',
    description: 'Subject line, preview text, and the two links in the body. Copy is final once this is approved.',
    assignees: ['lena', 'marco'], priority: 'urgent', labels: [0, 3], dueDate: addDays(D, -1),
    comments: [cm('marco', 'Subject is long at 74 characters. Cut it to under 60.', 40),
      cm('lena', 'Trimmed to 52. Preview text now carries the second half.', 22),
      cm('dana', 'Link styling should use the accent, not the default blue.', 10),
      cm('lena', 'Fixed.', 4, true)],
    creator: 'marco', createdH: 110,
  });
  mkTask('b_mkt', 0, {
    title: 'Q4 newsletter calendar', assignees: ['lena'], priority: 'medium', labels: [0, 2], dueDate: addDays(D, 9), creator: 'lena', createdH: 80,
  });
  mkTask('b_mkt', 3, {
    title: 'Publish the launch blog post', assignees: ['marco'], labels: [2], done: true, dueDate: addDays(D, -4), creator: 'marco', createdH: 260,
  });

  /* ── private board content (Dana cannot see this) ── */
  mkTask('b_infra', 1, { title: 'Rotate the staging credentials', assignees: ['priya'], priority: 'high', labels: [1], dueDate: addDays(D, 3), creator: 'priya', createdH: 50 });
  mkTask('b_infra', 0, { title: 'Move the build cache to the new bucket', assignees: ['amara'], labels: [0], priority: 'medium', creator: 'priya', createdH: 70 });

  /* ── recurring series ── */
  const mkSeries = (id, boardId, listIdx, rule, tpl) => {
    const b = boards[boardId];
    series[id] = {
      id, boardId, listId: b.listOrder[listIdx], rule,
      template: {
        title: tpl.title, description: tpl.description || '', assigneeIds: tpl.assignees || [],
        labelIds: (tpl.labels || []).map((i) => b.labels[i].id), priority: tpl.priority || 'none',
        checklists: (tpl.checklist || []).length ? [{ title: tpl.checklistTitle || 'Steps', items: tpl.checklist }] : [],
      },
      paused: false, ended: false, skipped: [], generated: {}, createdAt: H(400), createdBy: tpl.creator || 'dana',
    };
  };
  const wedISO = (() => { let d = addDays(D, -28); while (fromISO(d).getDay() !== 3) d = addDays(d, 1); return d; })();
  mkSeries('s_triage', 'b_prod', 1, { freq: 'weekly', interval: 1, weekdays: [3], startDate: wedISO, time: '10:00', end: { type: 'never' } }, {
    title: 'Complete the weekly bug triage',
    description: 'Walk the Bug label, close what is fixed, and assign anything older than a week.',
    assignees: ['priya', 'amara'], labels: [3], priority: 'medium',
    checklistTitle: 'Triage steps', checklist: ['Sort by age', 'Close fixed bugs', 'Assign the rest'],
    creator: 'priya',
  });
  mkSeries('s_a11y', 'b_design', 1, { freq: 'monthly', interval: 1, monthDay: 31, startDate: addMonthsClamped(addDays(D, -1), -2, 31), end: { type: 'never' } }, {
    title: 'Run the monthly accessibility review',
    description: 'Keyboard path, focus visibility, contrast, and reduced motion across the three main views.',
    assignees: ['jonas'], labels: [0], priority: 'high',
    checklistTitle: 'Review', checklist: ['Keyboard path', 'Focus visibility', 'Contrast', 'Reduced motion'],
    creator: 'jonas',
  });
  mkSeries('s_digest', 'b_mkt', 1, { freq: 'custom', unit: 'week', interval: 2, weekdays: [1], startDate: (() => { let d = addDays(D, -14); while (fromISO(d).getDay() !== 1) d = addDays(d, 1); return d; })(), end: { type: 'after', count: 12 } }, {
    title: 'Send the campaign metrics digest',
    description: 'Opens, clicks, and top three posts. Two paragraphs, no deck.',
    assignees: ['lena'], labels: [0], priority: 'low', creator: 'marco',
  });

  ws.taskSeq = keySeq;
  const state = {
    version: 4,
    demoDate: D,
    demoDateShifted: false,
    session: { userId: null },
    users, workspaces: { [ws.id]: ws, [ws2.id]: ws2, [ws3.id]: ws3 }, currentWorkspaceId: ws.id,
    boards, lists, tasks, series,
    invitations: [
      { id: uid('inv'), wsId: ws.id, email: 'rowan@example.com', role: 'member', status: 'pending', sentAt: H(40), expiresAt: fromISO(addDays(D, 6)).getTime() },
      { id: uid('inv'), wsId: ws.id, email: 'sam@example.com', role: 'member', status: 'expired', sentAt: H(24 * 20), expiresAt: fromISO(addDays(D, -6)).getTime() },
      { id: uid('inv'), wsId: ws.id, email: 'kit@example.com', role: 'admin', status: 'revoked', sentAt: H(24 * 12), expiresAt: fromISO(addDays(D, -2)).getTime() },
      { id: uid('inv'), wsId: ws3.id, email: users.dana.email, role: 'member', status: 'pending', sentAt: H(30), expiresAt: fromISO(addDays(D, 5)).getTime() },
    ],
    notifications: [],
    archive: [],
    prefs: { sidebarCollapsed: false, notify: { assigned: true, mentions: true, comments: true, deadlines: true } },
    accounts: [{ email: users.dana.email, userId: 'dana' }],
  };

  /* notifications reference real tasks */
  const byTitle = (t) => Object.values(state.tasks).find((x) => x.title === t);
  const nReset = byTitle('Fix the password-reset redirect');
  const nNav = byTitle('Review the navigation component');
  const nEmail = byTitle('Review the launch email');
  const nSocial = byTitle('Prepare social campaign assets');
  state.notifications = [
    { id: uid('n'), userId: 'dana', kind: 'mention', taskId: nNav.id, boardId: 'b_prod', actorId: 'priya', text: 'mentioned you on', at: H(2), read: false },
    { id: uid('n'), userId: 'dana', kind: 'comment', taskId: nEmail.id, boardId: 'b_mkt', actorId: 'lena', text: 'commented on', at: H(4), read: false },
    { id: uid('n'), userId: 'dana', kind: 'deadline', taskId: nNav.id, boardId: 'b_prod', actorId: null, text: 'is due today', at: H(9), read: false },
    { id: uid('n'), userId: 'dana', kind: 'assigned', taskId: nSocial.id, boardId: 'b_mkt', actorId: 'marco', text: 'assigned you to', at: H(26), read: true },
    { id: uid('n'), userId: 'dana', kind: 'comment', taskId: nReset.id, boardId: 'b_prod', actorId: 'amara', text: 'commented on', at: H(6), read: true },
  ];
  addSampleBoards(state, ws.id);
  return state;
}

/* ───────────────────────── scheduler (runs on open) ───────────────────────── */
export function runScheduler(state) {
  const horizon = addDays(state.demoDate, LOOKAHEAD_DAYS);
  let created = 0;
  Object.values(state.series).forEach((s) => {
    if (s.paused || s.ended) return;
    const board = state.boards[s.boardId];
    if (!board || board.archived) return;
    const dates = enumerateOccurrences(s.rule, { until: horizon, max: 400 }).filter((d) => d <= horizon);
    dates.forEach((date) => {
      if (s.generated[date] || (s.skipped || []).includes(date)) return;
      const listId = s.listId && state.lists[s.listId] ? s.listId : board.listOrder[0];
      const id = uid('t');
      const wsRef = state.workspaces[board.wsId];
      wsRef.taskSeq = (wsRef.taskSeq || 300) + 1;
      state.tasks[id] = {
        id, key: `TSK-${wsRef.taskSeq}`, boardId: s.boardId, listId,
        order: Object.values(state.tasks).filter((t) => t.listId === listId).length,
        title: s.template.title, description: s.template.description,
        assigneeIds: s.template.assigneeIds.slice(), priority: s.template.priority,
        labelIds: s.template.labelIds.slice(),
        startDate: null, dueDate: date, dueTime: s.rule.time || null,
        done: false, completedAt: null,
        checklists: (s.template.checklists || []).map((c) => ({ id: uid('cl'), title: c.title, items: c.items.map((t) => ({ id: uid('ci'), text: typeof t === 'string' ? t : t.text, done: false })) })),
        attachments: [], comments: [],
        activity: [{ id: uid('a'), userId: s.createdBy || 'dana', text: 'generated this occurrence from the recurring schedule', at: fromISO(date).getTime() }],
        coverAttachmentId: null, seriesId: s.id, occurrenceDate: date,
        followers: s.template.assigneeIds.slice(),
        archived: false, createdAt: fromISO(date).getTime(), createdBy: s.createdBy || 'dana', updatedAt: fromISO(date).getTime(),
      };
      s.generated[date] = id;
      created += 1;
    });
  });
  return created;
}

/* ───────────────────────── access ───────────────────────── */
export function canSeeBoard(state, board, userId) {
  if (!board) return false;
  const wsG = state.workspaces[board.wsId];
  if (wsG && wsG.roles && wsG.roles[userId] === 'guest') return board.memberIds.includes(userId);
  if (board.visibility === 'workspace') {
    const ws = state.workspaces[board.wsId];
    return !!ws && ws.memberIds.includes(userId);
  }
  return board.memberIds.includes(userId);
}
export function visibleBoards(state, userId) {
  return Object.values(state.boards)
    .filter((b) => b.wsId === state.currentWorkspaceId && canSeeBoard(state, b, userId))
    .sort((a, b) => a.name.localeCompare(b.name));
}
export function visibleTasks(state, userId) {
  const ok = new Set(visibleBoards(state, userId).filter((b) => !b.archived).map((b) => b.id));
  return Object.values(state.tasks).filter((t) => !t.archived && ok.has(t.boardId));
}
export const roleOf = (state, userId) => (state.workspaces[state.currentWorkspaceId] || {}).roles?.[userId] || 'member';

/* ───────────────────────── templates for a first board ───────────────────────── */
export const BOARD_TEMPLATES = [
  { id: 'blank', name: 'Blank board', description: 'Start with three empty lists.', icon: 'columns-3',
    lists: ['To do', 'In progress', 'Done'], labels: [['Priority', 'orange'], ['Follow-up', 'gray']], tasks: [] },
  { id: 'sprint', name: 'Development sprint', description: 'Backlog through release, with a review step.', icon: 'columns-3',
    lists: ['Backlog', 'To do', 'In progress', 'In review', 'Done'],
    labels: [['Frontend', 'blue'], ['Backend', 'teal'], ['Bug', 'danger'], ['Chore', 'gray']],
    tasks: [[1, 'Set the sprint goal'], [1, 'Break down the top backlog item'], [0, 'Collect bugs from last release']] },
  { id: 'design', name: 'Design workflow', description: 'Ideas through handoff, with a review gate.', icon: 'layout-grid',
    lists: ['Ideas', 'In design', 'Review', 'Shipped'],
    labels: [['UX', 'lavender'], ['Visual', 'orange'], ['Research', 'teal'], ['Handoff', 'blue']],
    tasks: [[0, 'Collect reference screens'], [1, 'Draft the first flow'], [2, 'Book a critique']] },
  { id: 'campaign', name: 'Marketing campaign', description: 'Planning through published, with an approval step.', icon: 'folder',
    lists: ['Planning', 'In progress', 'Needs review', 'Published'],
    labels: [['Email', 'amber'], ['Social', 'blue'], ['Content', 'teal'], ['Launch', 'orange']],
    tasks: [[0, 'Write the campaign brief'], [0, 'Pick the launch date'], [1, 'Draft the announcement email']] },
  { id: 'general', name: 'General team project', description: 'A simple three-stage board for any team.', icon: 'list',
    lists: ['To do', 'Doing', 'Done'], labels: [['Urgent', 'danger'], ['Waiting', 'amber'], ['Nice to have', 'gray']],
    tasks: [[0, 'Agree on the goal'], [0, 'List the first three steps'], [1, 'Pick an owner']] },
];

/* ───────────────────────── security helpers ───────────────────────── */
const _enc = new TextEncoder();
const _hex = (buf) => Array.from(new Uint8Array(buf)).map((b) => b.toString(16).padStart(2, '0')).join('');
export function randomToken(n = 24) { return _hex(crypto.getRandomValues(new Uint8Array(n))); }
export function legacyHash(p) { let h = 2166136261; const s = 'tk:' + p; for (let i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 16777619) >>> 0; } return 'f' + h.toString(16); }
const PBKDF2_ITER = 210000;
async function _derive(pw, salt, iter) {
  const key = await crypto.subtle.importKey('raw', _enc.encode(pw), 'PBKDF2', false, ['deriveBits']);
  return _hex(await crypto.subtle.deriveBits({ name: 'PBKDF2', salt: _enc.encode(salt), iterations: iter, hash: 'SHA-256' }, key, 256));
}
export async function hashPassword(pw) { const salt = randomToken(16); return 'pbkdf2$' + PBKDF2_ITER + '$' + salt + '$' + (await _derive(pw, salt, PBKDF2_ITER)); }
function _same(a, b) { if (a.length !== b.length) return false; let d = 0; for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i); return d === 0; }
export async function verifyPassword(pw, stored) {
  if (!stored) return false;
  if (stored.indexOf('pbkdf2$') === 0) { const p = stored.split('$'); return _same(await _derive(pw, p[2], Number(p[1])), p[3]); }
  return _same(legacyHash(pw), stored);
}
export const needsRehash = (stored) => !stored || stored.indexOf('pbkdf2$') !== 0;
export async function sha256(str) { return _hex(await crypto.subtle.digest('SHA-256', _enc.encode(String(str)))); }
export function queueEmail(s, to, kind, subject, link) {
  (s.outbox || (s.outbox = [])).unshift({ id: uid('mail'), to, kind, subject, link, at: Date.now(), status: 'queued' });
  s.outbox = s.outbox.slice(0, 50);
}
/* A brand-new install: same shape as the seed, no people, workspaces, or content. */
export function emptyState() {
  const s = seedState();
  Object.keys(s).forEach((k) => {
    if (k === 'prefs' || k === 'session') return;
    if (Array.isArray(s[k])) s[k] = [];
    else if (s[k] && typeof s[k] === 'object') s[k] = {};
  });
  s.session = { userId: null, signedOut: true };
  s.currentWorkspaceId = null;
  s.accounts = []; s.outbox = []; s.resetTokens = [];
  s.clean = true;
  return s;
}
