import { ConvexError, v } from "convex/values";
import { internalMutation, internalQuery } from "./_generated/server";
import { PLANS, type PlanId } from "../src/shared/plans";
import { audit } from "./lib/audit";

/*
 * Operator commands (run from a terminal with the deployment's key). Paying workspaces get their
 * plan from Polar (convex/billing.ts); these are for complimentary plans and goodwill credits:
 *   npx convex run plans:setPlan '{"wsId":"ws_…","plan":"pro"}'
 *   npx convex run plans:addCredits '{"wsId":"ws_…","credits":1000}'
 * Not callable from the app.
 */

export const setPlan = internalMutation({
  args: { wsId: v.string(), plan: v.string() },
  handler: async (ctx, { wsId, plan }) => {
    if (!(plan in PLANS)) throw new ConvexError(`Unknown plan "${plan}". Use one of: ${Object.keys(PLANS).join(", ")}.`);
    const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", wsId)).unique();
    if (!ws) throw new ConvexError("No workspace with that id.");
    await ctx.db.patch(ws._id, { plan: plan as PlanId });
    if ((ws.plan ?? "free") !== plan) await audit(ctx, { wsId, actorId: null, action: "plan.changed", source: "operator", meta: { from: ws.plan ?? "free", to: plan } });
    return { workspace: ws.name, plan };
  },
});

export const addCredits = internalMutation({
  args: { wsId: v.string(), credits: v.number() },
  handler: async (ctx, { wsId, credits }) => {
    const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", wsId)).unique();
    if (!ws) throw new ConvexError("No workspace with that id.");
    const next = Math.max(0, (ws.aiTopupCredits ?? 0) + credits);
    await ctx.db.patch(ws._id, { aiTopupCredits: next });
    return { workspace: ws.name, topupCredits: next };
  },
});

/** Workspaces by name, so the operator can find an id. */
export const find = internalQuery({
  args: { name: v.string() },
  handler: async (ctx, { name }) => {
    const rows = await ctx.db.query("workspaces").take(5000);
    return rows.filter((w) => w.name.toLowerCase().includes(name.toLowerCase())).slice(0, 20).map((w) => ({ wsId: w.cid, name: w.name, plan: w.plan ?? "free" }));
  },
});
