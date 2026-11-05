import { ConvexError, v } from "convex/values";
import { query } from "./_generated/server";
import type { Doc } from "./_generated/dataModel";
import { requireViewer } from "./lib/viewer";
import { scopeFor } from "./lib/reads";
import { requireFeature } from "./lib/plan";
import { OPEN } from "./lib/settled";
import { zonedEpoch } from "./lib/time";
import { computeReport, timeInColumns, type ReportTask } from "../src/shared/reports";
import { computeTimesheet, weekStart } from "../src/shared/timesheet";
import { visiblePlacements } from "./lib/placements";
import type { QueryCtx } from "./_generated/server";
import type { Scope } from "./lib/reads";

/*
 * One task on several boards (lib/placements.ts): a report for one board counts the tasks placed on
 * it too, in the placement's column; a workspace-wide report counts each task once, including
 * tasks I see only through a placement (then without their home column, which is private to me).
 */
async function placedFor(ctx: QueryCtx, s: Scope, boardId: string | null) {
  const rows = await visiblePlacements(ctx, s.wsId, s.boards);
  return {
    any: new Set(rows.map((p) => p.taskId)),
    here: new Map(boardId ? rows.filter((p) => p.boardId === boardId).map((p) => [p.taskId, p] as const) : []),
  };
}

/*
 * Reports (Pro and Business): cycle time, throughput, the overdue trend, and time in each column for the boards the
 * viewer can see, over the last 4, 12, or 26 weeks. The math is in src/shared/reports.ts.
 *
 * Only tasks that can matter are read: everything that settled (was completed or archived) on or
 * after the period's first day, plus open work — one range of the `by_ws_and_settledAt` index
 * (open tasks sort last) — and rows written before `settledAt` existed. The app subscribes only
 * while the Reports page is open, and passes `now` (queries don't read the clock).
 */

const MAX_ROWS = 8000;
const MAX_LISTS = 400;
const DAY = 86400e3;

export const data = query({
  args: {
    wsId: v.string(),
    weeks: v.union(v.literal(4), v.literal(12), v.literal(26)),
    now: v.number(),
    boardId: v.union(v.string(), v.null()),
    assigneeId: v.union(v.string(), v.null()),
    label: v.union(v.string(), v.null()), // a label name; boards keep their own label ids
  },
  handler: async (ctx, a) => {
    const me = await requireViewer(ctx);
    const s = await scopeFor(ctx, me.userId, a.wsId);
    requireFeature(s.ws, "reports");
    // A day of slack covers time zones: the math drops anything outside the weeks.
    const from = a.now - (a.weeks * 7 + 1) * DAY;
    const legacy = await ctx.db.query("tasks").withIndex("by_ws_and_settledAt", (q) => q.eq("wsId", a.wsId).eq("settledAt", undefined)).take(MAX_ROWS);
    const recent = await ctx.db.query("tasks").withIndex("by_ws_and_settledAt", (q) => q.eq("wsId", a.wsId).gte("settledAt", from)).take(MAX_ROWS);
    const label = a.label?.trim().toLowerCase() || null;
    const placed = await placedFor(ctx, s, a.boardId);
    const keep = (t: Doc<"tasks">) => {
      if (t.deletedAt) return false;
      const home = s.boards.has(t.boardId);
      if (a.boardId ? !((home && t.boardId === a.boardId) || placed.here.has(t.cid)) : !home && !placed.any.has(t.cid)) return false;
      if (label && !home) return false; // label names are the home board's
      if (a.assigneeId && !t.assigneeIds.includes(a.assigneeId)) return false;
      if (label) {
        const board = s.boards.get(t.boardId)!;
        const ids = new Set(board.labels.filter((l) => l.name.trim().toLowerCase() === label).map((l) => l.id));
        if (!t.labelIds.some((id) => ids.has(id))) return false;
      }
      return true;
    };
    const rows: ReportTask[] = legacy.concat(recent).filter(keep).map((t) => {
      // Time in columns: a placed card's column on this board; a private home's columns stay out.
      const p = a.boardId && t.boardId !== a.boardId ? placed.here.get(t.cid) : null;
      const where = p ? { listId: p.listId, listEnteredAt: p.listEnteredAt ?? p.createdAt, listTime: null } : !s.boards.has(t.boardId) ? { listId: "", listEnteredAt: null, listTime: null } : null;
      return {
        createdAt: t.createdAt,
        startedAt: t.startedAt ?? null,
        startDate: t.startDate ?? null,
        dueDate: t.dueDate ?? null,
        done: t.done,
        completedAt: t.completedAt ?? null,
        archived: !!t.archived,
        archivedAt: t.archived ? (t.settledAt !== undefined && t.settledAt !== OPEN ? t.settledAt : t.updatedAt) : null,
        deletedAt: t.deletedAt ?? null,
        listId: where ? where.listId : t.listId,
        listEnteredAt: where ? where.listEnteredAt : t.listEnteredAt ?? null,
        listTime: where ? where.listTime : t.listTime ?? null,
      };
    });
    const opts = { now: a.now, tz: s.ws.timezone, weeks: a.weeks };
    const report = computeReport(rows, opts);
    // Names and board positions of the lists completed tasks passed through (read by id, capped).
    const ids = new Set<string>();
    for (const r of rows) if (r.done && r.completedAt && r.completedAt >= from) { if (r.listId) ids.add(r.listId); for (const id of Object.keys(r.listTime ?? {})) ids.add(id); }
    const lists = new Map<string, { name: string; rank: number }>();
    for (const id of [...ids].slice(0, MAX_LISTS)) {
      const l = await ctx.db.query("lists").withIndex("by_cid", (q) => q.eq("cid", id)).unique();
      const board = l && s.boards.get(l.boardId);
      if (l && board) lists.set(id, { name: l.name, rank: Math.max(0, board.listOrder.indexOf(id)) });
    }
    const columns = timeInColumns(rows, lists, opts);
    return { ...report, columns, tasks: rows.length, truncated: recent.length >= MAX_ROWS || legacy.length >= MAX_ROWS };
  },
});

/*
 * Timesheet (Pro and Business, with Reports): hours logged per person per day for one week, Monday
 * to Sunday in the workspace's time zone, on the boards the viewer can see. The math is in
 * src/shared/timesheet.ts. Logs live on tasks, so the same ranges are read as above: open work,
 * anything settled since the week began, and rows from before settledAt. Time logged on a task that
 * was finished before the week began isn't read (rare: logging after the fact).
 */
export const timesheet = query({
  args: {
    wsId: v.string(),
    start: v.string(), // the week's Monday, YYYY-MM-DD in the workspace's time zone
    boardId: v.union(v.string(), v.null()),
  },
  handler: async (ctx, a) => {
    const me = await requireViewer(ctx);
    const s = await scopeFor(ctx, me.userId, a.wsId);
    requireFeature(s.ws, "reports");
    if (!/^\d{4}-\d{2}-\d{2}$/.test(a.start) || weekStart(a.start) !== a.start) throw new ConvexError("Pick a week that starts on a Monday.");
    // A day of slack covers time zones: the math drops anything outside the week.
    const from = zonedEpoch(a.start, "00:00", s.ws.timezone) - DAY;
    const legacy = await ctx.db.query("tasks").withIndex("by_ws_and_settledAt", (q) => q.eq("wsId", a.wsId).eq("settledAt", undefined)).take(MAX_ROWS);
    const recent = await ctx.db.query("tasks").withIndex("by_ws_and_settledAt", (q) => q.eq("wsId", a.wsId).gte("settledAt", from)).take(MAX_ROWS);
    const placed = await placedFor(ctx, s, a.boardId);
    const seen = (t: Doc<"tasks">) => (a.boardId ? (s.boards.has(t.boardId) && t.boardId === a.boardId) || placed.here.has(t.cid) : s.boards.has(t.boardId) || placed.any.has(t.cid));
    const rows = legacy.concat(recent).filter((t) => !t.deletedAt && seen(t) && Array.isArray(t.timeLogs) && t.timeLogs.length > 0);
    // Everyone in the workspace but guests gets a row, even with nothing logged (guests see only people with time).
    const members = s.role === "guest" ? [] : await ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", a.wsId)).take(2000);
    const sheet = computeTimesheet(
      rows.map((t) => ({ id: t.cid, key: t.key, title: t.title, boardId: a.boardId ?? t.boardId, estimate: t.estimate ?? null, timeLogs: t.timeLogs })),
      { start: a.start, tz: s.ws.timezone, people: members.filter((m) => m.role !== "guest").map((m) => m.userId as string) },
    );
    return { ...sheet, truncated: recent.length >= MAX_ROWS || legacy.length >= MAX_ROWS };
  },
});
