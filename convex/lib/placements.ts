import { ConvexError } from "convex/values";
import type { MutationCtx, QueryCtx } from "../_generated/server";
import type { Doc, Id } from "../_generated/dataModel";
import { boardByCid, roleIn } from "./viewer";
import { canSeeBoardWith, type Role } from "../../src/shared/core";
import { MAX_PLACEMENTS } from "../../src/shared/placements";

/*
 * Placements: one task shown on several boards (src/shared/placements.ts). Server helpers for the
 * write path (lib/service.ts) and the read side (app.ts, reads.ts, dataExport.ts).
 *
 * Visibility: someone who can see board B sees the tasks placed on B, even when the task's home
 * board is private to them. Then the read side sends the task "masked" (maskTask): no home column,
 * no column history, and the home board's name and lists never leave the server. Placements on
 * archived boards are hidden and grant nothing.
 */

type Ctx = QueryCtx | MutationCtx;
const MAX_WS_PLACEMENTS = 8000;

export async function placementsOfTask(ctx: Ctx, taskCid: string) {
  return await ctx.db.query("placements").withIndex("by_task", (q) => q.eq("taskId", taskCid)).take(MAX_PLACEMENTS * 2);
}

export async function placementsOnBoard(ctx: Ctx, boardCid: string) {
  return await ctx.db.query("placements").withIndex("by_board", (q) => q.eq("boardId", boardCid)).take(4000);
}

/** The placements on boards in `visible` (cid → board) that aren't archived. */
export async function visiblePlacements(ctx: Ctx, wsId: string, visible: Map<string, Pick<Doc<"boards">, "archived">>) {
  const rows = await ctx.db.query("placements").withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(MAX_WS_PLACEMENTS);
  return rows.filter((p) => {
    const b = visible.get(p.boardId);
    return !!b && !b.archived;
  });
}

/**
 * The home board's fields as a masked task carries them: blank, never the real values. The write
 * path (lib/service.ts) drops these blanks when such a viewer saves the task back.
 */
export const MASKED = { listId: "", labelIds: [] as string[], custom: {}, blockedBy: [] as string[], seriesId: null, occurrenceDate: null, archivedWithList: null } as const;

/**
 * A task as sent to someone who sees it only through a placement: everything that belongs to its
 * home board (column and column history, labels, custom fields, blockers, schedule, when work
 * started there) is left out. `homeHidden` tells the app.
 */
export function maskTask<T extends { listId: string }>(t: T): T & { homeHidden: true } {
  return {
    ...t,
    ...MASKED,
    labelIds: [],
    blockedBy: [],
    custom: {},
    listTime: {},
    listEnteredAt: null,
    startedAt: null,
    idleFiredFor: undefined,
    overdueFiredFor: undefined,
    homeHidden: true as const,
  };
}

export type TaskAccess = {
  /** The task's home board. */
  home: Doc<"boards">;
  role: Role;
  /** True when the actor can see the home board; false when only a placement lets them in. */
  viaHome: boolean;
  /** The board whose placement lets them in (when viaHome is false). */
  via: Doc<"boards"> | null;
};

/**
 * Who may read and edit a task: anyone who can see its home board, or a board it's placed on
 * (that isn't archived). Throws the same error as requireBoard otherwise.
 */
export async function taskAccess(ctx: Ctx, task: Doc<"tasks">, userId: Id<"users">): Promise<TaskAccess> {
  const home = await boardByCid(ctx, task.boardId);
  if (!home) throw new ConvexError("That board no longer exists.");
  const role = await roleIn(ctx, home.wsId, userId);
  if (canSeeBoardWith(home, role, userId)) return { home, role: role as Role, viaHome: true, via: null };
  if (role) {
    for (const p of await placementsOfTask(ctx, task.cid)) {
      const b = await boardByCid(ctx, p.boardId);
      if (b && !b.archived && b.wsId === home.wsId && canSeeBoardWith(b, role, userId)) return { home, role, viaHome: false, via: b };
    }
  }
  throw new ConvexError("You don't have access to this board.");
}

/** The boards (that the person can see) where a task also shows, for MCP/REST `also_on`. */
export async function alsoOn(ctx: Ctx, taskCid: string, visible: Map<string, Pick<Doc<"boards">, "archived">>) {
  const out: { board_id: string; list_id: string }[] = [];
  for (const p of await placementsOfTask(ctx, taskCid)) {
    const b = visible.get(p.boardId);
    if (b && !b.archived) out.push({ board_id: p.boardId, list_id: p.listId });
  }
  return out;
}

/**
 * The order that puts a card at the end of a column. Home cards and placed cards share a column's
 * order space, so it's past the last of either: two index reads, however full the column is.
 */
export async function columnEnd(ctx: Ctx, boardId: string, listId: string) {
  const task = await ctx.db.query("tasks").withIndex("by_board_and_listId_and_order", (q) => q.eq("boardId", boardId).eq("listId", listId)).order("desc").first();
  const placed = await ctx.db.query("placements").withIndex("by_board_and_listId_and_order", (q) => q.eq("boardId", boardId).eq("listId", listId)).order("desc").first();
  const last = Math.max(task?.order ?? -1, placed?.order ?? -1);
  return Math.floor(last) + 1;
}

export async function deletePlacements(ctx: MutationCtx, rows: Doc<"placements">[]) {
  for (const r of rows) await ctx.db.delete(r._id);
}
