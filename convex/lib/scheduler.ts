import type { MutationCtx } from "../_generated/server";
import { OPEN } from "./settled";
import { markDirty } from "./embed";
import { currentTaskSeq, setTaskSeq } from "./taskSeq";
import { addDays, enumerateOccurrences, LOOKAHEAD_DAYS, todayInZone, uid, type RecurrenceRule } from "../../src/shared/core";

type Template = {
  title?: string;
  description?: string;
  assigneeIds?: string[];
  priority?: string;
  labelIds?: string[];
  checklists?: { title: string; items: (string | { text: string })[] }[];
};

/**
 * Creates the occurrences of one recurring series that fall within the look-ahead window
 * (today in the workspace's time zone + 7 days) and haven't been generated or skipped.
 * Returns how many tasks were created.
 */
export async function materializeSeries(ctx: MutationCtx, seriesCid: string): Promise<number> {
  const s = await ctx.db.query("series").withIndex("by_cid", (q) => q.eq("cid", seriesCid)).unique();
  if (!s || s.paused || s.ended || !s.rule) return 0;
  const board = await ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", s.boardId)).unique();
  if (!board || board.archived) return 0;
  const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", board.wsId)).unique();
  if (!ws) return 0;
  const horizon = addDays(todayInZone(ws.timezone), LOOKAHEAD_DAYS);
  const rule = s.rule as RecurrenceRule;
  const dates = enumerateOccurrences(rule, { until: horizon, max: 400 }).filter((d) => d <= horizon);
  const generated: Record<string, string> = { ...((s.generated as Record<string, string>) || {}) };
  const skipped = s.skipped || [];
  const tpl = (s.template || {}) as Template;
  let seq = await currentTaskSeq(ctx, ws);
  let created = 0;
  const listId = s.listId && (await ctx.db.query("lists").withIndex("by_cid", (q) => q.eq("cid", s.listId!)).unique())
    ? s.listId
    : board.listOrder[0];
  if (!listId) return 0;
  for (const date of dates) {
    if (generated[date] || skipped.includes(date)) continue;
    const cid = uid("t");
    seq += 1;
    const at = Date.now();
    const order = (await ctx.db.query("tasks").withIndex("by_board", (q) => q.eq("boardId", board.cid)).take(4000)).filter((t) => t.listId === listId).length;
    await ctx.db.insert("tasks", {
      cid, wsId: board.wsId, boardId: board.cid, listId, order,
      key: "TSK-" + seq,
      title: tpl.title || "Recurring task",
      description: tpl.description || "",
      assigneeIds: (tpl.assigneeIds || []).slice(),
      priority: tpl.priority || "none",
      labelIds: (tpl.labelIds || []).slice(),
      startDate: null, dueDate: date, dueTime: rule.time || null,
      done: false, completedAt: null,
      checklists: (tpl.checklists || []).map((c) => ({
        id: uid("cl"), title: c.title,
        items: c.items.map((t) => ({ id: uid("ci"), text: typeof t === "string" ? t : t.text, done: false })),
      })),
      attachments: [], coverAttachmentId: null,
      seriesId: s.cid, occurrenceDate: date,
      followers: (tpl.assigneeIds || []).slice(),
      archived: false, createdAt: at, createdBy: s.createdBy, updatedAt: at,
      timeLogs: [], custom: {}, blockedBy: [], settledAt: OPEN,
      startedAt: board.listOrder[0] && board.listOrder[0] !== listId ? at : null,
    });
    await markDirty(ctx, board.wsId, "task", cid);
    await ctx.db.insert("activity", {
      cid: uid("a"), wsId: board.wsId, boardId: board.cid, taskId: cid,
      userId: s.createdBy || ws.ownerId, text: "generated this occurrence from the recurring schedule", at,
    });
    generated[date] = cid;
    created += 1;
  }
  if (created) {
    await ctx.db.patch(s._id, { generated });
    await setTaskSeq(ctx, ws, seq);
  }
  return created;
}
