/*
 * The Team page's numbers that come straight from the tasks in the app (open work and the last 60
 * days): standups, deadlines, blocked and in-review work, missing details, people × boards, and
 * the all-boards table. Each is worked out once per data change on the controller's Home index
 * (scoped to the boards picked in the filter). The track record over longer periods comes from the
 * server (convex/team.ts → ranking), because older finished work isn't in the app.
 */
import { loadOf } from '@/shared/team';
import { cached, boardHealth, enteredStage } from '../home/HomeExtras';

const DAY = 86400e3;
// Lists where work waits for someone else's sign-off.
const REVIEW_RE = /review|verif|approv|\bqa\b|testing/i;

const startOf = (iso) => new Date(iso + 'T00:00:00').getTime();

/** Everyone on the workspace (not removed), with their role. */
export function teamPeople(app) {
  const S = app.S;
  const ws = S.workspaces[S.currentWorkspaceId];
  return (ws ? ws.memberIds : []).map((id) => S.users[id]).filter((u) => u && !u.deleted)
    .map((u) => ({ ...u, role: app.T.roleOf(S, u.id) }))
    .sort((a, b) => (a.name || '').localeCompare(b.name || ''));
}

/** Open tasks that wait on another open task, and tasks waiting in a review list. */
export function stuckWork(app) {
  return cached(app, 'team:stuck', (idx) => {
    const S = app.S;
    const now = Date.now();
    const open = idx.all.filter((t) => !t.done);
    const blocked = open
      .map((t) => ({ t, on: (t.blockedBy || []).map((id) => S.tasks[id]).filter((x) => x && !x.done && !x.archived) }))
      .filter((x) => x.on.length)
      .map((x) => {
        const mark = (x.t.activity || []).filter((a) => /blocked by/.test(a.text || '')).pop();
        return { ...x, since: mark ? mark.at : x.t.updatedAt || x.t.createdAt };
      })
      .sort((a, b) => a.since - b.since);
    const review = open
      .filter((t) => S.lists[t.listId] && REVIEW_RE.test(S.lists[t.listId].name))
      .map((t) => ({ t, since: enteredStage(t, S.lists[t.listId].name) }))
      .map((x) => ({ ...x, days: Math.max(0, Math.floor((now - x.since) / DAY)) }))
      .sort((a, b) => a.since - b.since);
    return { blocked, review };
  });
}

/** Per person: done since the last working day began, due today, overdue, blocked. */
export function standups(app) {
  return cached(app, 'team:standup', (idx) => {
    const S = app.S, T = app.T, today = S.demoDate;
    const dow = new Date(today + 'T12:00:00').getDay();
    // On Monday "yesterday" is Friday; on Sunday, also Friday.
    const back = dow === 1 ? 3 : dow === 0 ? 2 : 1;
    const since = startOf(T.addDays(today, -back));
    const blockedIds = new Set(stuckWork(app).blocked.map((x) => x.t.id));
    const rows = teamPeople(app).map((u) => {
      const mine = idx.byPerson.get(u.id) || [];
      const done = mine.filter((t) => t.done && (t.completedAt || 0) >= since).sort((a, b) => b.completedAt - a.completedAt);
      const open = mine.filter((t) => !t.done);
      const dueToday = open.filter((t) => t.dueDate === today);
      const overdue = open.filter((t) => t.dueDate && t.dueDate < today).sort((a, b) => a.dueDate.localeCompare(b.dueDate));
      const blocked = open.filter((t) => blockedIds.has(t.id));
      return { u, done, dueToday, overdue, blocked, open };
    });
    return { rows, sinceLabel: back === 1 ? 'Yesterday' : 'Since Friday' };
  });
}

/** Open work due each day for the next 14 days (from today), plus what's already overdue. */
export function deadlines(app) {
  return cached(app, 'team:deadlines', (idx) => {
    const S = app.S, T = app.T, today = S.demoDate;
    const open = idx.all.filter((t) => !t.done && t.dueDate);
    const days = Array.from({ length: 14 }, (_, i) => {
      const iso = T.addDays(today, i);
      const d = new Date(iso + 'T12:00:00');
      return { iso, dow: T.DOW[d.getDay()], day: d.getDate(), weekend: d.getDay() === 0 || d.getDay() === 6, tasks: open.filter((t) => t.dueDate === iso) };
    });
    return { days, overdue: open.filter((t) => t.dueDate < today), max: Math.max(1, ...days.map((d) => d.tasks.length)) };
  });
}

/** Open work missing an owner or a date, most urgent first. */
export function missingDetails(app) {
  return cached(app, 'team:missing', (idx) => {
    const rank = { urgent: 0, high: 1, medium: 2, low: 3, none: 4 };
    const sort = (a, b) => rank[a.priority || 'none'] - rank[b.priority || 'none'] || (a.createdAt || 0) - (b.createdAt || 0);
    const open = idx.all.filter((t) => !t.done && !t.parentId);
    return {
      unassigned: open.filter((t) => !(t.assigneeIds || []).length).sort(sort),
      noDue: open.filter((t) => !t.dueDate && (t.assigneeIds || []).length).sort(sort),
    };
  });
}

/** Open tasks per person per board, for the grid. Only boards and people with open work. */
export function peopleBoards(app) {
  return cached(app, 'team:grid', (idx) => {
    const today = app.S.demoDate;
    const boards = idx.boards.filter((b) => (idx.byBoard.get(b.id) || []).some((t) => !t.done));
    const rows = teamPeople(app).map((u) => {
      const open = (idx.byPerson.get(u.id) || []).filter((t) => !t.done);
      const cells = {};
      for (const t of open) {
        const c = cells[t.boardId] || (cells[t.boardId] = { tasks: [], overdue: 0 });
        c.tasks.push(t);
        if (t.dueDate && t.dueDate < today) c.overdue++;
      }
      return { u, open: open.length, cells };
    }).filter((r) => r.open);
    const max = Math.max(1, ...rows.flatMap((r) => Object.values(r.cells).map((c) => c.tasks.length)));
    return { boards, rows, max };
  });
}

/** Every board in one table: health, open, overdue, done in 14 days, blocked, in review, unassigned. */
export function boardsTable(app) {
  return cached(app, 'team:boards', () => {
    const stuck = stuckWork(app);
    const count = (list) => list.reduce((m, x) => m.set(x.t.boardId, (m.get(x.t.boardId) || 0) + 1), new Map());
    const blocked = count(stuck.blocked);
    const review = count(stuck.review);
    return boardHealth(app).map((h) => ({
      ...h,
      blocked: blocked.get(h.b.id) || 0,
      review: review.get(h.b.id) || 0,
      unassigned: (app.homeIdx().byBoard.get(h.b.id) || []).filter((t) => !t.done && !(t.assigneeIds || []).length).length,
    }));
  });
}

/** Plain facts for Keni's briefing, one line per person and board, each starting with its id. */
export function briefingFacts(app, records) {
  const S = app.S;
  const st = standups(app).rows;
  const stuck = stuckWork(app);
  const lines = [];
  for (const r of records) {
    const u = S.users[r.userId];
    if (!u) continue;
    const s = st.find((x) => x.u.id === r.userId);
    lines.push(`[${r.userId}] ${u.name}${u.title ? ' (' + u.title + ')' : ''}: ${r.band === 'new' ? 'too little due to judge' : Math.round((r.rate || 0) * 100) + '% on time (' + r.onTime + ' of ' + r.due + ')'}, ${r.overdueNow} overdue now, ${r.open} open, ${s ? s.blocked.length : 0} blocked`);
  }
  for (const h of boardsTable(app)) {
    lines.push(`[${h.b.id}] Board ${h.b.name}: ${h.status === 'risk' ? 'at risk' : h.status === 'attention' ? 'needs attention' : 'on track'}, ${h.open} open, ${h.overdue.length} overdue, ${h.doneRecent.length} done in 14 days, ${h.blocked} blocked, ${h.review} waiting in review, ${h.unassigned} with no one assigned`);
  }
  const old = stuck.review.filter((x) => x.days >= 5).length;
  if (old) lines.push(`${old} tasks have waited in review for 5 days or more.`);
  // A summary first, so the briefing never has to infer a status the page didn't give.
  const named = (rs) => rs.map((r) => (S.users[r.userId] || {}).name).filter(Boolean).join(', ') || 'no one';
  const boards = boardsTable(app);
  const avg = records.length ? records.reduce((n, r) => n + r.open, 0) / records.length : 0;
  const summary = [
    `Summary. Needs support: ${named(records.filter((r) => r.band === 'support'))}.`,
    `Doing great: ${records.filter((r) => r.band === 'great').length} people. Too little due to judge: ${named(records.filter((r) => r.band === 'new'))}.`,
    `Boards at risk: ${boards.filter((h) => h.status === 'risk').map((h) => h.b.name).join(', ') || 'none'}. Boards that need attention (not at risk): ${boards.filter((h) => h.status === 'attention').map((h) => h.b.name).join(', ') || 'none'}.`,
    `Has room for more work (half the team's average of ${Math.round(avg)} open tasks or less): ${named(records.filter((r) => r.band !== 'new' && loadOf(r.open, avg) === 'room'))}.`,
    `High load: ${named(records.filter((r) => loadOf(r.open, avg) === 'high'))}.`,
  ];
  return summary.concat(lines).join('\n');
}
