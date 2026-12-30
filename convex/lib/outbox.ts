import type { MutationCtx } from "../_generated/server";
import type { Doc, Id } from "../_generated/dataModel";
import { internal } from "../_generated/api";
import type { AppEvent } from "./service";
import { appUrl } from "./email";
import { notifyVoters } from "./votes";
import { publicApproval, type ApprovalChange } from "./approval";
import { hookOwner, hookSees, type HookOwner } from "./webhookAccess";
import { namer, bumpTaskVersion, publicEntry, type TimeChange } from "./timeEntries";
import { uid } from "../../src/shared/core";

/*
 * Fan-out of change events to the outside world, queued inside the same transaction as the change:
 * signed webhooks (one delivery row each, retried with backoff) and Slack channel posts.
 * Nothing here can fail the user's change; delivery happens in scheduled actions.
 */

export const WEBHOOK_EVENTS = ["task.created", "task.updated", "task.moved", "task.completed", "task.reopened", "task.deleted", "comment.created", "time.changed", "task.approval"] as const;
export const SLACK_EVENTS = ["task.created", "task.moved", "task.completed", "comment.created"] as const;

export function publicTask(t: Doc<"tasks">, board?: Doc<"boards"> | null, list?: Doc<"lists"> | null) {
  return {
    id: t.cid,
    key: t.key,
    title: t.title,
    description: t.description ?? "",
    board: board ? { id: board.cid, name: board.name } : { id: t.boardId, name: null },
    list: list ? { id: list.cid, name: list.name } : { id: t.listId, name: null },
    assignee_ids: t.assigneeIds,
    label_ids: t.labelIds,
    priority: t.priority ?? "none",
    start_date: t.startDate ?? null,
    due_date: t.dueDate ?? null,
    due_time: t.dueTime ?? null,
    done: t.done,
    completed_at: t.completedAt ? new Date(t.completedAt).toISOString() : null,
    archived: !!t.archived,
    url: appUrl(`/b/${t.boardId}/t/${t.cid}`),
    created_at: new Date(t.createdAt).toISOString(),
    updated_at: new Date(t.updatedAt).toISOString(),
  };
}

export const taskLink = (t: Doc<"tasks">) => appUrl(`/b/${t.boardId}/t/${t.cid}`);

async function slackText(ctx: MutationCtx, e: AppEvent, task: Doc<"tasks">, board: Doc<"boards"> | null, list: Doc<"lists"> | null, actorName: string) {
  const link = `<${taskLink(task)}|${task.key} ${task.title.replace(/[<>|]/g, "")}>`;
  const where = board ? ` on *${board.name}*` : "";
  switch (e.type) {
    case "task.created": return `*${actorName}* created ${link}${where}${list ? ` in ${list.name}` : ""}`;
    case "task.moved": return `*${actorName}* moved ${link} to *${list?.name ?? "another list"}*${where}`;
    case "task.completed": return `:white_check_mark: *${actorName}* completed ${link}${where}`;
    case "comment.created": {
      const body = String(e.data?.body ?? "").slice(0, 280);
      return `*${actorName}* commented on ${link}: ${body.replace(/\n+/g, " ")}`;
    }
    default: return null;
  }
}

type Hook = { row: Doc<"webhooks">; owner: HookOwner | "workspace" };

async function queue(ctx: MutationCtx, h: Doc<"webhooks">, event: string, payload: string) {
  const id = await ctx.db.insert("webhookDeliveries", { wsId: h.wsId, webhookId: h._id, event, payload, status: "pending", attempts: 0, at: Date.now() });
  await ctx.scheduler.runAfter(0, internal.webhooks.deliver, { deliveryId: id });
}

/** One time.changed event holds what one save did, up to this many entries; a bigger save sends several. */
const ENTRIES_PER_EVENT = 200;

async function dispatchTime(ctx: MutationCtx, hooks: Hook[], e: AppEvent, source?: string) {
  const listening = hooks.filter((h) => h.row.events.includes(e.type));
  if (!listening.length) return;
  const nameOf = namer(ctx);
  const actor = { id: e.actorId, name: await nameOf(e.actorId) };
  for (const h of listening) {
    const entries = [];
    for (const c of e.data!.changes as TimeChange[]) {
      const seesNow = hookSees(h.owner, c.board);
      const saw = c.from ? hookSees(h.owner, c.from) : seesNow;
      if (!seesNow && !saw) continue;
      // A task that moves to a board this webhook can't see is gone for it, under the board it knew.
      const change = seesNow ? (saw ? c.change : "added") : "removed";
      entries.push({ change, ...(await publicEntry(nameOf, seesNow ? c : { ...c, board: c.from! })) });
    }
    for (let i = 0; i < entries.length; i += ENTRIES_PER_EVENT) {
      const part = entries.slice(i, i + ENTRIES_PER_EVENT);
      await queue(ctx, h.row, e.type, JSON.stringify({
        id: uid("evt"),
        type: e.type,
        created_at: new Date(e.at).toISOString(),
        version: Math.max(...part.map((x) => x.version)),
        workspace_id: e.wsId,
        source: source ?? "app",
        actor,
        data: { entries: part },
      }));
    }
  }
}

/** task.approval: its `data` is made to be shown to a client, so it carries nothing internal (lib/approval.ts). */
async function dispatchApproval(ctx: MutationCtx, hooks: Hook[], e: AppEvent, source?: string) {
  const c = e.data!.change as ApprovalChange;
  const nameOf = namer(ctx);
  for (const h of hooks) {
    if (!h.row.events.includes(e.type)) continue;
    const seesNow = hookSees(h.owner, c.board);
    // Moved to a board this webhook can't see: for it, the request is over, under the board it knew.
    if (!seesNow && !(c.from && hookSees(h.owner, c.from))) continue;
    const told = seesNow ? c : { ...c, board: c.from!, approval: { ...c.approval, state: "cancelled" as const } };
    await queue(ctx, h.row, e.type, JSON.stringify({
      id: uid("evt"),
      type: e.type,
      created_at: new Date(e.at).toISOString(),
      version: c.version,
      workspace_id: e.wsId,
      source: source ?? "app",
      actor: { id: e.actorId, name: await nameOf(e.actorId) },
      data: await publicApproval(nameOf, told),
    }));
  }
}

export async function dispatchEvents(ctx: MutationCtx, events: AppEvent[], source?: string) {
  // Requests that came in through a board's form: tell the requester when they're done.
  for (const e of events) {
    if (e.type !== "task.completed") continue;
    const form = await ctx.db.query("forms").withIndex("by_board", (q) => q.eq("boardId", e.boardId)).first();
    if (!form) continue;
    await ctx.scheduler.runAfter(0, internal.forms.sendDone, { taskCid: e.taskId });
    // Visitors who voted for it on the request page hear once too (lib/votes.ts).
    const task = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", e.taskId)).unique();
    const board = task && await ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", task.boardId)).unique();
    if (task && board?.votes) {
      const field = ((board.fields ?? []) as { id: string; name: string }[]).find((f) => f.name === "Requester email");
      const requester = field ? (task.custom as Record<string, unknown> | undefined)?.[field.id] : null;
      await notifyVoters(ctx, task, form, typeof requester === "string" ? requester : null);
    }
  }
  const wsIds = new Set(events.map((e) => e.wsId));
  for (const wsId of wsIds) {
    const hooks: Hook[] = [];
    for (const row of await ctx.db.query("webhooks").withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(20)) {
      if (!row.active) continue;
      const owner = await hookOwner(ctx, row);
      if (owner) hooks.push({ row, owner });
    }
    const slack = await ctx.db.query("integrations").withIndex("by_ws_and_kind", (q) => q.eq("wsId", wsId).eq("kind", "slack")).first();
    const slackCfg = (slack?.config ?? {}) as { events?: string[]; boardIds?: string[] };
    if (!hooks.length && !slack) continue;
    for (const e of events) {
      if (e.wsId !== wsId) continue;
      if (e.type === "time.changed") {
        await dispatchTime(ctx, hooks, e, source);
        continue;
      }
      if (e.type === "task.approval") {
        await dispatchApproval(ctx, hooks, e, source);
        continue;
      }
      const task = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", e.taskId)).unique();
      if (!task) continue;
      const board = await ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", task.boardId)).unique();
      const list = await ctx.db.query("lists").withIndex("by_cid", (q) => q.eq("cid", task.listId)).unique();
      const actor = await ctx.db.get(e.actorId as Id<"users">);
      const actorName = actor?.name ?? "Someone";
      const listening = hooks.filter((h) => h.row.events.includes(e.type) && hookSees(h.owner, board));
      const version = listening.length ? await bumpTaskVersion(ctx, wsId, task.cid, false) : 0;
      for (const { row: h } of listening) {
        const payload = JSON.stringify({
          id: uid("evt"),
          type: e.type,
          created_at: new Date(e.at).toISOString(),
          version,
          workspace_id: wsId,
          source: source ?? "app",
          actor: { id: e.actorId, name: actorName },
          data: { task: publicTask(task, board, list), ...(e.data ? { details: e.data } : {}) },
        });
        await queue(ctx, h, e.type, payload);
      }
      // Slack: only boards the workspace chose (default: all non-private boards), only announced kinds.
      // A move on another board the task shows on (a placement) is told as that board's move.
      const placed = typeof e.data?.placement === "string" && e.boardId !== task.boardId;
      const where = placed ? await ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", e.boardId)).unique() : board;
      const column = placed ? await ctx.db.query("lists").withIndex("by_cid", (q) => q.eq("cid", String(e.data?.to ?? ""))).unique() : list;
      if (slack && where && (slackCfg.events ?? (SLACK_EVENTS as readonly string[])).includes(e.type)) {
        const chosen = slackCfg.boardIds && slackCfg.boardIds.length ? slackCfg.boardIds.includes(where.cid) : where.visibility !== "private";
        if (!chosen) continue;
        const text = await slackText(ctx, e, task, where, column, actorName);
        if (text) await ctx.scheduler.runAfter(0, internal.slack.post, { integrationId: slack._id, text });
      }
    }
  }
}
