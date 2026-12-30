import type { MutationCtx, QueryCtx } from "../_generated/server";
import type { Doc } from "../_generated/dataModel";
import { logsOf, type TimeLog } from "../../src/shared/timesheet";

/*
 * Time entries as other services see them (GET /api/v1/time-entries and the time.changed webhook).
 * Entries live on their task (tasks.timeLogs); a save replaces the whole array, so what changed is
 * worked out here by comparing it before and after.
 *
 * Order: every task has a number that only goes up (taskVersions), kept apart from the task so the
 * apps never see it. It is a time in ms, or one more than the last when two changes share one, so it
 * keeps rising even for a task that was deleted and came back.
 */

type Ctx = QueryCtx | MutationCtx;
type BoardRef = Pick<Doc<"boards">, "cid" | "wsId" | "name" | "visibility" | "memberIds">;
type TaskRef = Pick<Doc<"tasks">, "cid" | "key" | "title">;

export type TimeChange = {
  change: "added" | "changed" | "removed";
  log: ValidLog;
  key: string;
  task: { id: string; key: string; title: string };
  board: BoardRef;
  /** The board the task was on, when this change is the task moving to another one. */
  from?: BoardRef;
  version: number;
};
type ValidLog = { userId: string; minutes: number; at: number; billable: boolean };

const MAX_DATE = 8.64e15;

/** The entries worth reporting (someone's, with time on them), by an id that is unique in the workspace. */
export function entriesOf(taskCid: string, timeLogs: unknown) {
  const out = new Map<string, ValidLog>();
  for (const [n, l] of (logsOf(timeLogs) as TimeLog[]).entries()) {
    const { userId, minutes, at } = l;
    if (typeof userId !== "string" || typeof minutes !== "number" || !(minutes > 0) || typeof at !== "number" || !(Math.abs(at) <= MAX_DATE)) continue;
    // An imported or copied task can carry another task's entry ids, so the task is part of the id.
    out.set(`${taskCid}:${typeof l.id === "string" && l.id ? l.id : n}`, { userId, minutes, at, billable: l.billable === true });
  }
  return out;
}

/** The next number for a task. `time` marks it as a change to the task's time. */
export async function bumpTaskVersion(ctx: MutationCtx, wsId: string, taskId: string, time: boolean) {
  const row = await ctx.db.query("taskVersions").withIndex("by_taskId", (q) => q.eq("taskId", taskId)).unique();
  const n = Math.max((row?.n ?? 0) + 1, Date.now());
  if (row) await ctx.db.patch(row._id, { n, ...(time ? { timeN: n } : {}) });
  else await ctx.db.insert("taskVersions", { wsId, taskId, n, ...(time ? { timeN: n } : {}) });
  return n;
}

/** The version a task's entries have now. Tasks whose time never changed since versions exist use their last edit. */
export async function timeVersion(ctx: Ctx, t: Doc<"tasks">) {
  const row = await ctx.db.query("taskVersions").withIndex("by_taskId", (q) => q.eq("taskId", t.cid)).unique();
  return row?.timeN ?? t.updatedAt;
}

export async function dropVersion(ctx: MutationCtx, taskId: string) {
  const row = await ctx.db.query("taskVersions").withIndex("by_taskId", (q) => q.eq("taskId", taskId)).unique();
  if (row) await ctx.db.delete(row._id);
}

/**
 * What one write did to a task's time. `before` or `after` is null when the task wasn't there (new,
 * in Trash, deleted). A task that moves board takes its hours along, so all its entries change.
 */
export async function timeChanges(
  ctx: MutationCtx,
  wsId: string,
  task: TaskRef,
  before: { logs: unknown; board: BoardRef } | null,
  after: { logs: unknown; board: BoardRef } | null,
): Promise<TimeChange[]> {
  const was = before ? entriesOf(task.cid, before.logs) : new Map<string, ValidLog>();
  const now = after ? entriesOf(task.cid, after.logs) : new Map<string, ValidLog>();
  const moved = !!before && !!after && before.board.cid !== after.board.cid;
  const found: Omit<TimeChange, "version" | "task">[] = [];
  for (const [key, log] of now) {
    const old = was.get(key);
    const board = after!.board;
    if (!old) found.push({ change: "added", key, log, board });
    else if (moved) found.push({ change: "changed", key, log, board, from: before!.board });
    else if (old.userId !== log.userId || old.minutes !== log.minutes || old.at !== log.at || old.billable !== log.billable) found.push({ change: "changed", key, log, board });
  }
  for (const [key, log] of was) if (!now.has(key)) found.push({ change: "removed", key, log, board: before!.board });
  if (!found.length) return [];
  const version = await bumpTaskVersion(ctx, wsId, task.cid, true);
  return found.map((c) => ({ ...c, task: { id: task.cid, key: task.key, title: task.title }, version }));
}

/** A lookup of people's names that also copes with ids that aren't anyone's. */
export function namer(ctx: Ctx) {
  const names = new Map<string, string>();
  return async (userId: string) => {
    if (!names.has(userId)) {
      const id = ctx.db.normalizeId("users", userId);
      const u = id ? await ctx.db.get(id) : null;
      names.set(userId, !u ? "Someone" : u.deleted ? "Deleted user" : u.name || "Teammate");
    }
    return names.get(userId)!;
  };
}

/** A time entry as the API and webhooks give it. Notes, estimates and email addresses stay in Taskeni. */
export async function publicEntry(nameOf: (id: string) => Promise<string>, e: Pick<TimeChange, "key" | "log" | "task" | "version"> & { board: Pick<BoardRef, "cid" | "name"> }) {
  return {
    id: e.key,
    task: e.task,
    board: { id: e.board.cid, name: e.board.name },
    person: { id: e.log.userId, name: await nameOf(e.log.userId) },
    minutes: e.log.minutes,
    billable: e.log.billable,
    logged_at: new Date(e.log.at).toISOString(),
    version: e.version,
  };
}
