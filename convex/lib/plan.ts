import { ConvexError } from "convex/values";
import type { QueryCtx } from "../_generated/server";
import type { Doc } from "../_generated/dataModel";
import { monthlyCredits, planOf, PLAN_ORDER, PLANS, type Plan } from "../../src/shared/plans";

/*
 * What a workspace's plan allows (src/shared/plans.ts). `plan` follows the workspace's Polar
 * subscription (convex/billing.ts), or is set by the operator (convex/plans.ts); missing = Free.
 */

export const monthKey = (at: number) => new Date(at).toISOString().slice(0, 7);

export async function seatCount(ctx: QueryCtx, wsId: string) {
  const people = await ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(2000);
  return people.filter((p) => p.role !== "guest").length;
}

export function planFor(ws: Pick<Doc<"workspaces">, "plan"> | null | undefined): Plan {
  return planOf(ws?.plan);
}

export type PlanFeature = keyof Plan["features"];

const FEATURE_NAMES: Record<PlanFeature, string> = {
  automations: "Automations",
  reports: "Reports",
  shareLinks: "Client share links",
  assistant: "Keni AI",
  semanticSearch: "Keni AI search",
  auditLog: "The audit log",
  prioritySupport: "Priority support",
};

export function requireFeature(ws: Pick<Doc<"workspaces">, "plan"> | null | undefined, feature: PlanFeature) {
  const plan = planFor(ws);
  if (!plan.features[feature]) {
    // Named after the cheapest plan that has it (Pro for most features, Business for the audit log).
    const from = PLAN_ORDER.map((id) => PLANS[id]).find((p) => p.features[feature]);
    throw new ConvexError(`${FEATURE_NAMES[feature]} ${feature === "automations" || feature === "reports" ? "are" : "is"} part of the ${from ? from.name : "Pro"} plan. This workspace is on ${plan.name}; an owner or admin can upgrade in Settings → Plan & billing.`);
  }
  return plan;
}

/** AI credits used this month (rows from before credits count 1 per 1,000 tokens). */
export async function creditsUsed(ctx: QueryCtx, wsId: string, at: number) {
  const rows = await ctx.db.query("aiUsage").withIndex("by_ws_and_month", (q) => q.eq("wsId", wsId).eq("month", monthKey(at))).take(20000);
  return rows.reduce((n, r) => n + (r.credits ?? r.tokens / 1000), 0);
}

/** This month's Keni AI budget: the plan's allowance, what's used, and top-up credits on top. */
export async function aiBudget(ctx: QueryCtx, ws: Doc<"workspaces">, at: number) {
  const plan = planFor(ws);
  const allowance = monthlyCredits(plan, await seatCount(ctx, ws.cid));
  const used = await creditsUsed(ctx, ws.cid, at);
  const topup = Math.max(0, ws.aiTopupCredits ?? 0);
  return { plan, allowance, used, topup, left: Math.max(0, allowance - used) + topup };
}

/** Throws when adding one more non-guest member would pass the plan's member limit. */
export async function assertSeatFree(ctx: QueryCtx, ws: Doc<"workspaces">, role: string, pendingToo = false) {
  if (role === "guest") return;
  const plan = planFor(ws);
  if (plan.memberLimit === null) return;
  let taken = await seatCount(ctx, ws.cid);
  if (pendingToo) {
    const pending = await ctx.db.query("invitations").withIndex("by_ws", (q) => q.eq("wsId", ws.cid)).take(500);
    taken += pending.filter((i) => i.status === "pending" && i.role !== "guest" && i.expiresAt > Date.now()).length;
  }
  if (taken >= plan.memberLimit) {
    throw new ConvexError(`The ${plan.name} plan has room for ${plan.memberLimit} members${pendingToo ? ", counting pending invitations" : ""}. Invite them as guests, or move to Pro for unlimited members.`);
  }
}

/** Throws when a board would have more guests than the plan allows. */
export async function assertGuestRoom(ctx: QueryCtx, ws: Doc<"workspaces">, memberIds: string[]) {
  const plan = planFor(ws);
  if (plan.guestsPerBoard === null) return;
  const people = await ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", ws.cid)).take(2000);
  const guests = new Set(people.filter((p) => p.role === "guest").map((p) => p.userId as string));
  const count = memberIds.filter((id) => guests.has(id)).length;
  if (count > plan.guestsPerBoard) throw new ConvexError(`The ${plan.name} plan allows ${plan.guestsPerBoard} guests per board. Move to Pro for unlimited guests.`);
}
