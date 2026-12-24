/*
 * What the demo answers when a screen asks the server something. Reports, the timesheet and the team
 * records are worked out from the sample workspace with the same shared code the server uses, so
 * those pages show real numbers; connections answer "nothing connected yet".
 */
import { PLANS, TOPUP_PACKS, TRIAL_DAYS } from '@/shared/plans';
import { computeReport, timeInColumns } from '@/shared/reports';
import { rankPeople } from '@/shared/team';
import { computeTimesheet } from '@/shared/timesheet';

const HOUR = 3600e3;
const DAY = 24 * HOUR;
const EMPTY_PAGE = { page: [], isDone: true, continueCursor: '', splitCursor: null, pageStatus: null };
const price = (key) => ({ priceMonthly: PLANS[key].priceMonthly, priceYearly: PLANS[key].priceYearly, trialDays: key === 'pro' ? TRIAL_DAYS : 0 });

export function demoAnswers(snap) {
  const people = Object.keys(snap.boot.users || {});
  const lists = new Map((snap.core.lists || []).map((l) => [l.id, l]));
  const logged = (t) => (t.timeLogs || []).map((l, i) => ({ id: t.id + '_' + i, ...l }));
  const tasks = snap.tasks.map((t) => ({ ...t, assigneeIds: t.assigneeIds || [], timeLogs: logged(t) }));
  const onBoards = (ids) => (ids && ids.length ? tasks.filter((t) => ids.includes(t.boardId)) : tasks);
  const labelled = (t, name) => {
    const board = (snap.core.boards || []).find((b) => b.id === t.boardId);
    const ids = board ? board.labels.filter((l) => l.name === name).map((l) => l.id) : [];
    return (t.labelIds || []).some((id) => ids.includes(id));
  };

  const ANSWERS = {
    'ai:status': () => ({ configured: true, enabled: true, plan: 'business', planName: 'Business', exhausted: false, allowance: 8000, used: 124, topup: 0, canManage: true }),
    'smartSearch:enabled': () => false,
    // One pretend nightly backup; Download and Restore build it from the sample (features/dataTransfer).
    'dataExport:backups': () => ({ business: true, canManage: true, rows: [{ id: 'demo', createdAt: Date.now() - 6 * HOUR, size: 182000, counts: { boards: 6, tasks: 87, comments: 30 }, boards: [] }] }),
    'reports:data': (a) => {
      const rows = onBoards(a.boardId ? [a.boardId] : null)
        .filter((t) => (!a.assigneeId || t.assigneeIds.includes(a.assigneeId)) && (!a.label || labelled(t, a.label)))
        .map((t) => ({ ...t, archived: !!t.archived, listTime: t.listTime || null, listEnteredAt: t.listEnteredAt || t.startedAt || t.createdAt }));
      const o = { now: a.now, tz: undefined, weeks: a.weeks };
      return { ...computeReport(rows, o), columns: timeInColumns(rows, lists, o), tasks: rows.length, truncated: false };
    },
    'reports:timesheet': (a) => ({ ...computeTimesheet(onBoards(a.boardId ? [a.boardId] : null).filter((t) => t.timeLogs.length), { start: a.start, people }), truncated: false }),
    'team:ranking': (a) => ({ records: rankPeople(onBoards(a.boardIds), people, { now: a.now, days: a.days }), truncated: false }),
    'team:notes': () => [],
    'billing:status': () => ({
      configured: true, canManage: true, plan: 'business', planName: 'Business', members: people.length,
      subscription: { plan: 'business', interval: 'year', status: 'active', seats: people.length, currentPeriodEnd: Date.now() + 212 * DAY, cancelAtPeriodEnd: false, trialEnd: null, pendingPlan: null, pendingInterval: null },
      complimentary: false, trialAvailable: false, trialDays: TRIAL_DAYS, prices: { pro: price('pro'), business: price('business') },
      hasCustomer: true, topupCredits: 0, packs: TOPUP_PACKS,
    }),
    'slack:status': () => ({ slackAvailable: true, slack: null, slackEvents: [], github: null, siteUrl: 'https://taskeni.app' }),
    'platform:icalStatus': () => ({ enabled: false }),
    'platform:search': () => [],
    'platform:trash': () => [],
    'webhooks:list': () => ({ hooks: [], events: [] }),
    'rest:listTokens': () => [],
    'mcp:listConnections': () => [],
    'automations:list': () => [],
    'inbound:address': () => ({ available: false, address: null }),
    'inbox:reminders': () => [],
    'share:list': () => ({ allowed: true, planName: 'Business', privateBoard: false, links: [], hasGuide: false }),
  };

  // The same question gets the same object back, as from the real client, so a screen never redraws in a loop.
  const kept = new Map();
  return (name, args) => {
    // Paginated lists (Keni's chats, the audit log) are one empty, finished page.
    if (args && args.paginationOpts) return EMPTY_PAGE;
    if (!ANSWERS[name]) return null;
    const key = name + JSON.stringify(args || {});
    if (!kept.has(key)) kept.set(key, ANSWERS[name](args || {}));
    return kept.get(key);
  };
}
