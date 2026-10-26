import { ConvexError, v } from "convex/values";
import { paginationOptsValidator } from "convex/server";
import { mutation, query, type QueryCtx } from "../_generated/server";
import { internal } from "../_generated/api";
import type { Doc } from "../_generated/dataModel";
import { audit, requireAdmin } from "../lib/admin";
import { audit as workspaceAudit } from "../lib/audit";
import { aiBudget } from "../lib/plan";
import { PAID_STATUSES } from "../lib/polar";
import { deleteWorkspace } from "../lib/service";
import { PLANS, planOf } from "../../src/shared/plans";

/*
 * Admin → Workspaces. Metadata only: plan and billing, AI usage, how many boards, tasks and
 * people, and who's in it. Board names are fine; task titles, descriptions, comments and files
 * never leave the app. Every change is audit-logged.
 */

const planArg = v.union(v.literal("free"), v.literal("pro"), v.literal("business"));
const PAYING = [...PAID_STATUSES];

const isLive = (ws: Doc<"workspaces">) => !!ws.billing?.subscriptionId && PAID_STATUSES.has(ws.billing.status ?? "");

async function byCid(ctx: QueryCtx, cid: string) {
  return await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", cid)).unique();
}

async function owner(ctx: QueryCtx, ws: Doc<"workspaces">) {
  const id = ctx.db.normalizeId("users", ws.ownerId);
  const u = id ? await ctx.db.get(id) : null;
  return u ? { id: u._id, name: u.name ?? null, email: u.email ?? null, deleted: !!u.deleted } : null;
}

/** People in the workspace (counted up to 1,000). */
async function headcount(ctx: QueryCtx, cid: string) {
  const people = await ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", cid)).take(1001);
  const guests = people.filter((p) => p.role === "guest").length;
  return { members: people.length - guests, guests, more: people.length > 1000 };
}

async function row(ctx: QueryCtx, ws: Doc<"workspaces">) {
  const o = await owner(ctx, ws);
  return {
    cid: ws.cid,
    name: ws.name,
    ownerEmail: o?.email ?? null,
    ...(await headcount(ctx, ws.cid)),
    plan: planOf(ws.plan).id,
    billingStatus: ws.billing?.status ?? null,
    live: isLive(ws),
    createdAt: ws._creationTime,
  };
}

/** Every workspace, newest first, optionally one plan or only paying ones. */
export const list = query({
  args: { paginationOpts: paginationOptsValidator, plan: v.optional(planArg), paying: v.optional(v.boolean()) },
  handler: async (ctx, { paginationOpts, plan, paying }) => {
    await requireAdmin(ctx);
    let q = ctx.db.query("workspaces").order("desc");
    if (plan === "free") q = q.filter((f) => f.or(f.eq(f.field("plan"), undefined), f.eq(f.field("plan"), "free")));
    else if (plan) q = q.filter((f) => f.eq(f.field("plan"), plan));
    if (paying) q = q.filter((f) => f.and(f.neq(f.field("billing.subscriptionId"), undefined), f.or(...PAYING.map((s) => f.eq(f.field("billing.status"), s)))));
    const page = await q.paginate(paginationOpts);
    return { ...page, page: await Promise.all(page.page.map((ws) => row(ctx, ws))) };
  },
});

/** Find workspaces by id or by name (among the newest 2,000). */
export const search = query({
  args: { text: v.string() },
  handler: async (ctx, { text }) => {
    await requireAdmin(ctx);
    const s = text.trim().slice(0, 200);
    if (!s) return [];
    const exact = await byCid(ctx, s);
    const found: Doc<"workspaces">[] = exact ? [exact] : [];
    const needle = s.toLowerCase();
    for (const ws of await ctx.db.query("workspaces").order("desc").take(2000)) {
      if (found.length >= 25) break;
      if (ws.cid !== exact?.cid && ws.name.toLowerCase().includes(needle)) found.push(ws);
    }
    return await Promise.all(found.map((ws) => row(ctx, ws)));
  },
});

/** One workspace for the admin. `now` comes from the client (queries don't read the clock). */
export const get = query({
  args: { cid: v.string(), now: v.number() },
  handler: async (ctx, { cid, now }) => {
    await requireAdmin(ctx);
    const ws = await byCid(ctx, cid);
    if (!ws) return null;
    const b = ws.billing ?? {};
    const budget = await aiBudget(ctx, ws, now);
    const boards = await ctx.db.query("boards").withIndex("by_ws", (q) => q.eq("wsId", cid)).take(501);
    // Counting only: task contents are never returned.
    const tasks = await ctx.db.query("tasks").withIndex("by_ws", (q) => q.eq("wsId", cid)).take(2001);
    const people = await ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", cid)).take(500);
    const members = await Promise.all(
      people.map(async (m) => {
        const u = await ctx.db.get(m.userId);
        return { userId: m.userId, name: u?.name ?? null, email: u?.email ?? null, role: m.role, joinedAt: m.joinedAt, deleted: !!u?.deleted, suspended: !!u?.suspendedAt };
      }),
    );
    const order = { owner: 0, admin: 1, member: 2, guest: 3 } as const;
    members.sort((a, c) => order[a.role] - order[c.role] || a.joinedAt - c.joinedAt);
    return {
      cid: ws.cid,
      name: ws.name,
      createdAt: ws._creationTime,
      timezone: ws.timezone ?? null,
      owner: await owner(ctx, ws),
      plan: planOf(ws.plan).id,
      planName: planOf(ws.plan).name,
      live: isLive(ws),
      billing: {
        status: b.status ?? null,
        plan: b.plan ?? null,
        interval: b.interval ?? null,
        seats: b.seats ?? null,
        currentPeriodEnd: b.currentPeriodEnd ?? null,
        trialEnd: b.trialEnd ?? null,
        trialUsed: !!b.trialUsed,
        cancelAtPeriodEnd: !!b.cancelAtPeriodEnd,
        customerId: b.customerId ?? null,
        subscriptionId: b.subscriptionId ?? null,
      },
      ai: { enabled: !!ws.ai?.enabled, allowance: budget.allowance, used: budget.used, topup: budget.topup, left: budget.left },
      counts: {
        boards: Math.min(boards.length, 500),
        boardsMore: boards.length > 500,
        tasks: Math.min(tasks.length, 2000),
        tasksMore: tasks.length > 2000,
        members: members.filter((m) => m.role !== "guest").length,
        guests: members.filter((m) => m.role === "guest").length,
        peopleMore: people.length >= 500,
      },
      boards: boards.slice(0, 500).map((bd) => ({ cid: bd.cid, name: bd.name, visibility: bd.visibility, archived: !!bd.archived, people: bd.memberIds.length })),
      members,
    };
  },
});

/* ───────── actions ───────── */

async function mustGet(ctx: QueryCtx, cid: string) {
  const ws = await byCid(ctx, cid);
  if (!ws) throw new ConvexError("That workspace doesn't exist.");
  return ws;
}

/** A complimentary plan. Workspaces paying through Polar change plan in Billing instead. */
export const setPlan = mutation({
  args: { cid: v.string(), plan: planArg },
  handler: async (ctx, { cid, plan }) => {
    const admin = await requireAdmin(ctx);
    const ws = await mustGet(ctx, cid);
    if (isLive(ws)) throw new ConvexError("This workspace pays through Polar, so its plan follows the subscription. Change or cancel the subscription in Billing instead.");
    const before = planOf(ws.plan);
    if (before.id === plan) return null;
    await ctx.db.patch(ws._id, { plan: plan === "free" ? undefined : plan });
    await workspaceAudit(ctx, { wsId: ws.cid, actorId: null, action: "plan.changed", source: "operator", meta: { from: before.id, to: plan } });
    await audit(ctx, admin, "workspace.plan", ws.cid, `${ws.name}: ${before.name} → ${PLANS[plan].name}${plan === "free" ? "" : " (complimentary)"}`);
    return null;
  },
});

/** Adds (positive) or removes (negative) AI top-up credits. The balance never goes below zero. */
export const adjustCredits = mutation({
  args: { cid: v.string(), amount: v.number(), reason: v.string() },
  handler: async (ctx, { cid, amount, reason }) => {
    const admin = await requireAdmin(ctx);
    if (!Number.isInteger(amount) || amount === 0 || Math.abs(amount) > 1_000_000) throw new ConvexError("Enter a whole number of credits between -1,000,000 and 1,000,000, not zero.");
    const why = reason.trim().slice(0, 300);
    if (!why) throw new ConvexError("Add a reason. It's kept in the audit log.");
    const ws = await mustGet(ctx, cid);
    const before = Math.max(0, ws.aiTopupCredits ?? 0);
    const after = Math.max(0, before + amount);
    await ctx.db.patch(ws._id, { aiTopupCredits: after });
    const n = (x: number) => x.toLocaleString("en-US");
    await audit(ctx, admin, amount > 0 ? "workspace.credits.grant" : "workspace.credits.remove", ws.cid, `${ws.name}: ${amount > 0 ? "+" : ""}${n(amount)} credits (${why}). Balance ${n(before)} → ${n(after)}`);
    return after;
  },
});

/** Ends the Polar subscription now, without another charge. Polar's webhook then moves the workspace to Free. */
export const cancelSubscription = mutation({
  args: { cid: v.string() },
  handler: async (ctx, { cid }) => {
    const admin = await requireAdmin(ctx);
    const ws = await mustGet(ctx, cid);
    const subscriptionId = ws.billing?.subscriptionId;
    if (!subscriptionId || !isLive(ws)) throw new ConvexError("This workspace has no live subscription.");
    await ctx.scheduler.runAfter(0, internal.billing.revoke, { subscriptionId });
    await audit(ctx, admin, "workspace.subscription.cancel", ws.cid, `${ws.name}: revoked ${planOf(ws.billing?.plan).name} subscription ${subscriptionId} (${ws.billing?.status})`);
    return null;
  },
});

/** Deletes the workspace and everything in it, ending its subscription first. */
export const remove = mutation({
  args: { cid: v.string(), confirmName: v.string() },
  handler: async (ctx, { cid, confirmName }) => {
    const admin = await requireAdmin(ctx);
    const ws = await mustGet(ctx, cid);
    if (confirmName.trim() !== ws.name.trim()) throw new ConvexError("That doesn't match the workspace's name.");
    const people = await ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", ws.cid)).take(1000);
    const guests = people.filter((p) => p.role === "guest").length;
    const members = people.length - guests;
    // Ends billing, removes boards, tasks, comments, files, integrations and memberships.
    await deleteWorkspace(ctx, ws.cid);
    await ctx.db.delete(ws._id);
    // Anyone who had it open lands on another workspace next time.
    for (const p of people) {
      const u = await ctx.db.get(p.userId);
      if (u && u.currentWorkspaceId === ws.cid) await ctx.db.patch(p.userId, { currentWorkspaceId: null });
    }
    await audit(ctx, admin, "workspace.delete", ws.cid, `${ws.name}: deleted (${members} members, ${guests} guests${isLive(ws) ? ", subscription revoked" : ""})`);
    return null;
  },
});
