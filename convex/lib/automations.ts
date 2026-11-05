import type { MutationCtx } from "../_generated/server";
import { internal } from "../_generated/api";
import type { AppEvent } from "./service";
import { planFor } from "./plan";

/*
 * Board automations: "when <trigger>, do <up to three actions>".
 *
 * Rules run right after the change that triggered them, in the same mutation. Each rule runs as
 * a nested mutation, so a failing rule rolls back only its own writes: the person's change still
 * saves and the error is recorded on the rule. Rule actions write directly and emit no events,
 * so a rule can never trigger another rule (or itself).
 */

export type Trigger =
  | { type: "moved_to_list"; listId: string }
  | { type: "created_in_list"; listId: string }
  | { type: "label_added"; labelId: string }
  | { type: "completed" }
  | { type: "checklist_completed" }
  | { type: "due_passed" }
  | { type: "idle_in_list"; listId: string; days: number };

export type Action =
  | { type: "assign"; userId: string }
  | { type: "unassign"; userId: string }
  | { type: "add_label"; labelId: string }
  | { type: "remove_label"; labelId: string }
  | { type: "set_priority"; priority: string }
  | { type: "set_due"; days: number }
  | { type: "move_to_list"; listId: string }
  | { type: "mark_done" }
  | { type: "comment"; text: string }
  | { type: "notify"; who: "assignees" | "followers" | "creator" | string; text?: string };

export const TRIGGER_TYPES = ["moved_to_list", "created_in_list", "label_added", "completed", "checklist_completed", "due_passed", "idle_in_list"] as const;
export const ACTION_TYPES = ["assign", "unassign", "add_label", "remove_label", "set_priority", "set_due", "move_to_list", "mark_done", "comment", "notify"] as const;

export function matches(trigger: Trigger, e: AppEvent): boolean {
  switch (trigger.type) {
    case "moved_to_list": return e.type === "task.moved" && e.data?.to === trigger.listId;
    case "created_in_list": return e.type === "task.created" && e.data?.listId === trigger.listId;
    case "label_added": return e.type === "task.labeled" && Array.isArray(e.data?.added) && (e.data!.added as string[]).includes(trigger.labelId);
    case "completed": return e.type === "task.completed";
    case "checklist_completed": return e.type === "checklist.completed";
    default: return false; // due_passed and idle_in_list run from the hourly sweep
  }
}

export async function runAutomations(ctx: MutationCtx, events: AppEvent[]) {
  const boardIds = new Set(events.filter((e) => e.type !== "task.deleted").map((e) => e.boardId));
  const allowed = new Map<string, boolean>();
  for (const boardId of boardIds) {
    const rules = (await ctx.db.query("automations").withIndex("by_board", (q) => q.eq("boardId", boardId)).take(100)).filter((r) => r.enabled);
    if (!rules.length) continue;
    // Rules only run on plans that include automations (saved rules stay, ready for an upgrade).
    const wsId = events.find((e) => e.boardId === boardId)!.wsId;
    if (!allowed.has(wsId)) allowed.set(wsId, planFor(await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", wsId)).unique()).features.automations);
    if (!allowed.get(wsId)) continue;
    for (const e of events) {
      if (e.boardId !== boardId) continue;
      for (const rule of rules) {
        if (!matches(rule.trigger as Trigger, e)) continue;
        await runRuleSafely(ctx, rule.cid, e.taskId);
      }
    }
  }
}

export async function runRuleSafely(ctx: MutationCtx, ruleCid: string, taskCid: string) {
  try {
    await ctx.runMutation(internal.automations.execute, { ruleCid, taskCid });
  } catch (err) {
    const rule = await ctx.db.query("automations").withIndex("by_cid", (q) => q.eq("cid", ruleCid)).unique();
    const message = (err as { data?: unknown })?.data ?? (err instanceof Error ? err.message : "The rule failed.");
    if (rule) await ctx.db.patch(rule._id, { lastError: String(message).slice(0, 300), lastRunAt: Date.now() });
  }
}
