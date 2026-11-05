import { ConvexError, v } from "convex/values";
import { internalMutation, mutation, query } from "./_generated/server";
import type { MutationCtx } from "./_generated/server";
import type { Doc, Id } from "./_generated/dataModel";
import { internal } from "./_generated/api";
import { columnEnd } from "./lib/placements";
import { requireBoard, requireViewer, roleIn, workspaceByCid } from "./lib/viewer";
import { ACTION_TYPES, TRIGGER_TYPES, runRuleSafely, type Action, type Trigger } from "./lib/automations";
import { insertNotification } from "./lib/notify";
import { settledAtOf } from "./lib/settled";
import { DAY, enteredListAt, leaveList } from "../src/shared/stale";
import { markDirty } from "./lib/embed";
import { planFor, requireFeature } from "./lib/plan";
import { audit } from "./lib/audit";
import { addDays, PRIORITIES, todayInZone, uid } from "../src/shared/core";

/* ───────── rules: list, save, delete (anyone on the board except guests) ───────── */

export const list = query({
  args: { boardId: v.string() },
  handler: async (ctx, { boardId }) => {
    const me = await requireViewer(ctx);
    await requireBoard(ctx, boardId, me.userId);
    const rows = await ctx.db.query("automations").withIndex("by_board", (q) => q.eq("boardId", boardId)).take(100);
    return rows.map(({ _id, _creationTime, ...r }) => (void _id, void _creationTime, { ...r, id: r.cid }));
  },
});

const MAX_ACTIONS = 3;

function cleanTrigger(x: unknown, board: Doc<"boards">, listIds: Set<string>): Trigger {
  const t = (x ?? {}) as Record<string, unknown>;
  const type = String(t.type);
  if (!(TRIGGER_TYPES as readonly string[]).includes(type)) throw new ConvexError("Pick what starts the rule.");
  if (type === "moved_to_list" || type === "created_in_list") {
    if (!listIds.has(String(t.listId))) throw new ConvexError("Pick a list on this board.");
    return { type, listId: String(t.listId) };
  }
  if (type === "label_added") {
    if (!board.labels.some((l) => l.id === t.labelId)) throw new ConvexError("Pick a label on this board.");
    return { type, labelId: String(t.labelId) };
  }
  if (type === "idle_in_list") {
    if (!listIds.has(String(t.listId))) throw new ConvexError("Pick a list on this board.");
    const days = Math.round(Number(t.days));
    if (!Number.isFinite(days) || days < 1 || days > 365) throw new ConvexError("Idle days must be 1–365.");
    return { type, listId: String(t.listId), days };
  }
  return { type } as Trigger;
}

function cleanActions(x: unknown, board: Doc<"boards">, listIds: Set<string>, members: Set<string>): Action[] {
  if (!Array.isArray(x) || !x.length) throw new ConvexError("Add at least one action.");
  if (x.length > MAX_ACTIONS) throw new ConvexError(`A rule can do up to ${MAX_ACTIONS} things.`);
  return x.map((raw) => {
    const a = (raw ?? {}) as Record<string, unknown>;
    const type = String(a.type);
    if (!(ACTION_TYPES as readonly string[]).includes(type)) throw new ConvexError("One of the actions isn't supported.");
    switch (type) {
      case "assign":
      case "unassign":
        if (!members.has(String(a.userId))) throw new ConvexError("Pick someone in this workspace.");
        return { type, userId: String(a.userId) };
      case "add_label":
      case "remove_label":
        if (!board.labels.some((l) => l.id === a.labelId)) throw new ConvexError("Pick a label on this board.");
        return { type, labelId: String(a.labelId) };
      case "set_priority":
        if (!PRIORITIES.some((p) => p.value === a.priority)) throw new ConvexError("Pick a priority.");
        return { type, priority: String(a.priority) };
      case "set_due": {
        const days = Math.round(Number(a.days));
        if (!Number.isFinite(days) || days < 0 || days > 365) throw new ConvexError("Due date offset must be 0–365 days.");
        return { type, days };
      }
      case "move_to_list":
        if (!listIds.has(String(a.listId))) throw new ConvexError("Pick a list on this board.");
        return { type, listId: String(a.listId) };
      case "comment": {
        const text = String(a.text ?? "").trim().slice(0, 2000);
        if (!text) throw new ConvexError("Write the comment the rule should post.");
        return { type, text };
      }
      case "notify": {
        const who = String(a.who ?? "assignees");
        if (!["assignees", "followers", "creator"].includes(who) && !members.has(who)) throw new ConvexError("Pick who to notify.");
        return { type, who, text: String(a.text ?? "").trim().slice(0, 200) || undefined };
      }
      default:
        return { type } as Action;
    }
  });
}

async function boardContext(ctx: MutationCtx, boardId: string, userId: Id<"users">) {
  const { board, role } = await requireBoard(ctx, boardId, userId);
  if (role === "guest") throw new ConvexError("Guests can't change board automations.");
  const lists = await ctx.db.query("lists").withIndex("by_board", (q) => q.eq("boardId", boardId)).take(500);
  const people = await ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", board.wsId)).take(1000);
  return { board, listIds: new Set(lists.filter((l) => !l.archived).map((l) => l.cid)), members: new Set<string>(people.map((p) => p.userId)) };
}

export const save = mutation({
  args: { id: v.optional(v.string()), boardId: v.string(), name: v.string(), enabled: v.boolean(), trigger: v.any(), actions: v.any() },
  handler: async (ctx, args) => {
    const me = await requireViewer(ctx);
    const { board, listIds, members } = await boardContext(ctx, args.boardId, me.userId);
    requireFeature(await workspaceByCid(ctx, board.wsId), "automations");
    const trigger = cleanTrigger(args.trigger, board, listIds);
    const actions = cleanActions(args.actions, board, listIds, members);
    const name = args.name.trim().slice(0, 120) || "Untitled rule";
    if (args.id) {
      const row = await ctx.db.query("automations").withIndex("by_cid", (q) => q.eq("cid", args.id!)).unique();
      if (!row || row.boardId !== args.boardId) throw new ConvexError("That rule no longer exists.");
      await ctx.db.patch(row._id, { name, enabled: args.enabled, trigger, actions, lastError: null });
      await audit(ctx, { wsId: board.wsId, actorId: me.userId, action: "automation.updated", targetId: board.cid, targetName: board.name, meta: { rule: name } });
      return { id: row.cid };
    }
    const existing = await ctx.db.query("automations").withIndex("by_board", (q) => q.eq("boardId", args.boardId)).take(51);
    if (existing.length >= 50) throw new ConvexError("A board can have up to 50 rules.");
    const cid = uid("au");
    await ctx.db.insert("automations", {
      cid, wsId: board.wsId, boardId: board.cid, name, enabled: args.enabled, trigger, actions,
      createdBy: me.userId, createdAt: Date.now(), runs: 0, lastError: null,
    });
    await audit(ctx, { wsId: board.wsId, actorId: me.userId, action: "automation.created", targetId: board.cid, targetName: board.name, meta: { rule: name } });
    return { id: cid };
  },
});

export const setEnabled = mutation({
  args: { id: v.string(), enabled: v.boolean() },
  handler: async (ctx, { id, enabled }) => {
    const me = await requireViewer(ctx);
    const row = await ctx.db.query("automations").withIndex("by_cid", (q) => q.eq("cid", id)).unique();
    if (!row) return null;
    const { board } = await boardContext(ctx, row.boardId, me.userId);
    if (enabled) requireFeature(await workspaceByCid(ctx, board.wsId), "automations");
    await ctx.db.patch(row._id, { enabled });
    if (row.enabled !== enabled) await audit(ctx, { wsId: board.wsId, actorId: me.userId, action: enabled ? "automation.enabled" : "automation.disabled", targetId: board.cid, targetName: board.name, meta: { rule: row.name } });
    return null;
  },
});

export const remove = mutation({
  args: { id: v.string() },
  handler: async (ctx, { id }) => {
    const me = await requireViewer(ctx);
    const row = await ctx.db.query("automations").withIndex("by_cid", (q) => q.eq("cid", id)).unique();
    if (!row) return null;
    const { board } = await boardContext(ctx, row.boardId, me.userId);
    await ctx.db.delete(row._id);
    await audit(ctx, { wsId: board.wsId, actorId: me.userId, action: "automation.deleted", targetId: board.cid, targetName: board.name, meta: { rule: row.name } });
    return null;
  },
});

/* ───────── running a rule ───────── */

const PRIORITY_LABEL: Record<string, string> = Object.fromEntries(PRIORITIES.map((p) => [p.value, p.label]));

/** Runs one rule against one task. Nested mutation: on any error its writes roll back. */
export const execute = internalMutation({
  args: { ruleCid: v.string(), taskCid: v.string() },
  handler: async (ctx, { ruleCid, taskCid }) => {
    const rule = await ctx.db.query("automations").withIndex("by_cid", (q) => q.eq("cid", ruleCid)).unique();
    const task = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", taskCid)).unique();
    if (!rule || !rule.enabled || !task || task.deletedAt) return null;
    // A rule on a board the task is placed on (not its home) acts on that board's card: moves go to
    // the placement, and the board's own labels don't apply (labels belong to the home board).
    const placement = task.boardId === rule.boardId ? null : await ctx.db.query("placements").withIndex("by_task", (q) => q.eq("taskId", taskCid)).take(40).then((rows) => rows.find((p) => p.boardId === rule.boardId) ?? null);
    if (task.boardId !== rule.boardId && !placement) return null;
    const board = await ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", rule.boardId)).unique();
    if (!board) return null;
    const ws = await workspaceByCid(ctx, board.wsId);
    // The rule acts with its creator's access; if they've left the workspace it stops.
    if (!(await roleIn(ctx, board.wsId, rule.createdBy as Id<"users">))) throw new ConvexError("The person who made this rule left the workspace.");
    const patch: Partial<Doc<"tasks">> = {};
    const did: string[] = [];
    const cur = { ...task };
    const now = Date.now();
    const toNotify: { userId: string; kind: string; text: string }[] = [];
    for (const a of rule.actions as Action[]) {
      switch (a.type) {
        case "assign":
          if (!cur.assigneeIds.includes(a.userId) && (await roleIn(ctx, board.wsId, a.userId as Id<"users">))) {
            cur.assigneeIds = [...cur.assigneeIds, a.userId];
            patch.assigneeIds = cur.assigneeIds;
            if (!cur.followers.includes(a.userId)) patch.followers = cur.followers = [...cur.followers, a.userId];
            const u = await ctx.db.get(a.userId as Id<"users">);
            did.push(`assigned ${u?.name ?? "a teammate"}`);
            toNotify.push({ userId: a.userId, kind: "assigned", text: "assigned you (automation)" });
          }
          break;
        case "unassign":
          if (cur.assigneeIds.includes(a.userId)) {
            patch.assigneeIds = cur.assigneeIds = cur.assigneeIds.filter((x) => x !== a.userId);
            const u = await ctx.db.get(a.userId as Id<"users">);
            did.push(`unassigned ${u?.name ?? "a teammate"}`);
          }
          break;
        case "add_label":
          if (!placement && !cur.labelIds.includes(a.labelId)) {
            patch.labelIds = cur.labelIds = [...cur.labelIds, a.labelId];
            did.push(`added label ${board.labels.find((l) => l.id === a.labelId)?.name ?? ""}`.trim());
          }
          break;
        case "remove_label":
          if (!placement && cur.labelIds.includes(a.labelId)) {
            patch.labelIds = cur.labelIds = cur.labelIds.filter((x) => x !== a.labelId);
            did.push(`removed label ${board.labels.find((l) => l.id === a.labelId)?.name ?? ""}`.trim());
          }
          break;
        case "set_priority":
          if (cur.priority !== a.priority) {
            patch.priority = cur.priority = a.priority;
            did.push(`set priority to ${PRIORITY_LABEL[a.priority] ?? a.priority}`);
          }
          break;
        case "set_due": {
          const due = addDays(todayInZone(ws?.timezone), a.days);
          if (cur.dueDate !== due) {
            patch.dueDate = cur.dueDate = due;
            did.push(a.days === 0 ? "set the due date to today" : `set the due date to ${a.days} day${a.days === 1 ? "" : "s"} from now`);
          }
          break;
        }
        case "move_to_list":
          if (placement) {
            if (placement.listId === a.listId) break;
            const list = await ctx.db.query("lists").withIndex("by_cid", (q) => q.eq("cid", a.listId)).unique();
            if (!list || list.boardId !== board.cid) throw new ConvexError("The rule's list no longer exists.");
            await ctx.db.patch(placement._id, { listId: a.listId, order: await columnEnd(ctx, board.cid, a.listId), listEnteredAt: now });
            if (board.completionListId === a.listId && !cur.done) {
              patch.done = cur.done = true;
              patch.completedAt = now;
            }
            did.push(`moved it to ${list.name} on ${board.name}`);
          } else if (cur.listId !== a.listId) {
            const list = await ctx.db.query("lists").withIndex("by_cid", (q) => q.eq("cid", a.listId)).unique();
            if (!list || list.boardId !== board.cid) throw new ConvexError("The rule's list no longer exists.");
            const order = await columnEnd(ctx, board.cid, a.listId);
            Object.assign(patch, leaveList(cur, now));
            patch.listId = cur.listId = a.listId;
            patch.order = order;
            if (!task.startedAt && board.listOrder[0] !== a.listId) patch.startedAt = now;
            if (board.completionListId === a.listId && !cur.done) {
              patch.done = cur.done = true;
              patch.completedAt = now;
            }
            did.push(`moved it to ${list.name}`);
          }
          break;
        case "mark_done":
          if (!cur.done) {
            patch.done = cur.done = true;
            patch.completedAt = now;
            did.push("marked it done");
          }
          break;
        case "comment": {
          const commentId = uid("c");
          await ctx.db.insert("comments", {
            cid: commentId, wsId: task.wsId, boardId: task.boardId, taskId: task.cid, authorId: rule.createdBy,
            body: a.text, createdAt: now, editedAt: null, reactions: {},
          });
          await markDirty(ctx, task.wsId, "comment", commentId);
          did.push("posted a comment");
          break;
        }
        case "notify": {
          const who = a.who === "assignees" ? cur.assigneeIds : a.who === "followers" ? cur.followers : a.who === "creator" ? [task.createdBy ?? ""] : [a.who];
          for (const userId of new Set(who.filter(Boolean))) toNotify.push({ userId, kind: "automation", text: a.text || `“${rule.name}” ran on this task` });
          did.push("sent a notification");
          break;
        }
      }
    }
    if (Object.keys(patch).length) await ctx.db.patch(task._id, { ...patch, updatedAt: now, settledAt: settledAtOf({ ...task, ...patch, updatedAt: now }) });
    for (const n of toNotify) {
      if (!(await roleIn(ctx, board.wsId, n.userId as Id<"users">))) continue;
      await insertNotification(ctx, {
        cid: uid("n"), userId: n.userId, wsId: board.wsId, kind: n.kind, taskId: task.cid, boardId: board.cid,
        actorId: rule.createdBy, text: n.text, at: now, read: false,
      });
    }
    if (did.length) {
      await ctx.db.insert("activity", {
        cid: uid("a"), wsId: task.wsId, boardId: task.boardId, taskId: task.cid, userId: rule.createdBy,
        text: `Automation “${rule.name}”: ${did.join(", ")}`, at: now,
      });
    }
    await ctx.db.patch(rule._id, { runs: (rule.runs ?? 0) + 1, lastRunAt: now, lastError: null });
    return null;
  },
});

/*
 * Hourly sweep for the time-based triggers:
 *  - "due date passed" fires once per task per due date (overdueFiredFor);
 *  - "idle in column for N days" fires once per stay in that list (idleFiredFor: rule → the
 *    listEnteredAt it fired for; a move starts a new stay).
 *
 * Nothing here reads a whole workspace or board in one transaction. dueSweep walks the rules a
 * page at a time and schedules one sweepBoard job per board that has an enabled time-based rule;
 * sweepBoard reads that board's tasks a page at a time and schedules itself for the next page.
 * Rules run inside each page's transaction (runRuleSafely), so a page is kept small.
 */
const isTimed = (r: Doc<"automations">) => r.enabled && ["due_passed", "idle_in_list"].includes((r.trigger as Trigger).type);
const RULE_PAGE = 500;
export const SWEEP_PAGE = 100;

export const dueSweep = internalMutation({
  args: { cursor: v.optional(v.union(v.string(), v.null())), last: v.optional(v.string()) },
  handler: async (ctx, { cursor, last }) => {
    // by_board keeps a board's rules together, so each board is scheduled once (`last` carries over a page break).
    const page = await ctx.db.query("automations").withIndex("by_board").paginate({ numItems: RULE_PAGE, cursor: cursor ?? null });
    let prev = last ?? "";
    for (const r of page.page) {
      if (!isTimed(r) || r.boardId === prev) continue;
      prev = r.boardId;
      await ctx.scheduler.runAfter(0, internal.automations.sweepBoard, { boardId: r.boardId, cursor: null });
    }
    if (!page.isDone) await ctx.scheduler.runAfter(0, internal.automations.dueSweep, { cursor: page.continueCursor, last: prev });
    return null;
  },
});

/** One board's time-based rules against one page of its tasks; the next page is its own job. */
export const sweepBoard = internalMutation({
  args: { boardId: v.string(), cursor: v.union(v.string(), v.null()) },
  handler: async (ctx, { boardId, cursor }) => {
    const rules = (await ctx.db.query("automations").withIndex("by_board", (q) => q.eq("boardId", boardId)).take(100)).filter(isTimed);
    if (!rules.length) return null;
    const ws = await workspaceByCid(ctx, rules[0].wsId);
    if (!planFor(ws).features.automations) return null;
    const now = Date.now();
    const today = todayInZone(ws?.timezone);
    const due = rules.filter((r) => (r.trigger as Trigger).type === "due_passed");
    const idle = rules.filter((r) => (r.trigger as Trigger).type === "idle_in_list");
    const page = await ctx.db.query("tasks").withIndex("by_board", (q) => q.eq("boardId", boardId)).paginate({ numItems: SWEEP_PAGE, cursor });
    for (const t of page.page) {
      if (t.done || t.archived || t.deletedAt) continue;
      if (due.length && t.dueDate && t.dueDate < today && t.overdueFiredFor !== t.dueDate) {
        await ctx.db.patch(t._id, { overdueFiredFor: t.dueDate });
        for (const r of due) await runRuleSafely(ctx, r.cid, t.cid);
      }
      if (!idle.length) continue;
      // Re-read: a due-date rule may have just moved or completed it.
      const cur = due.length ? await ctx.db.get(t._id) : t;
      if (!cur || cur.done || cur.deletedAt || cur.boardId !== boardId) continue;
      const entered = enteredListAt(cur);
      const fired = { ...(cur.idleFiredFor ?? {}) };
      const ready = idle.filter((r) => {
        const tr = r.trigger as Extract<Trigger, { type: "idle_in_list" }>;
        return cur.listId === tr.listId && now - entered >= tr.days * DAY && fired[r.cid] !== entered;
      });
      if (!ready.length) continue;
      for (const r of ready) fired[r.cid] = entered;
      // Marked before the rules run, so a rule that fails (or a page that's retried) never fires twice for one stay.
      // A row from before listEnteredAt keeps the stay it was judged by, so it fires once.
      await ctx.db.patch(t._id, { idleFiredFor: fired, ...(cur.listEnteredAt ? {} : { listEnteredAt: entered }) });
      for (const r of ready) await runRuleSafely(ctx, r.cid, t.cid);
    }
    if (!page.isDone) await ctx.scheduler.runAfter(0, internal.automations.sweepBoard, { boardId, cursor: page.continueCursor });
    return null;
  },
});
