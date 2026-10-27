import { v } from "convex/values";
import { action, query, type QueryCtx } from "../_generated/server";
import { internal } from "../_generated/api";
import type { Id } from "../_generated/dataModel";
import { requireAdmin } from "../lib/admin";
import { loadCatalog, type PaidPlan } from "../lib/catalog";
import { monthKey } from "../lib/plan";
import { polar, PolarError } from "../lib/polar";
import { costPerPaidUser, CREDIT_USD, MIN_MARKUP, PLANS, planOf } from "../../src/shared/plans";

/*
 * Admin → Dashboard. One reactive query (`overview`) with the numbers the app itself knows —
 * users, workspaces, subscriptions as last reported by Polar, trials, AI use this month — and an
 * action (`revenue`) for Polar's own revenue history (GET /v1/metrics/).
 *
 * Money in `overview` is an estimate: each subscription's plan, interval and seats × today's list
 * price (convex/lib/catalog.ts). A subscription started before a price change keeps its old price
 * in Polar, and discounts aren't seen here. Polar's figures (`revenue`) are the real ones.
 *
 * Scans are bounded by a read budget (getTransactionMetrics) as well as a row cap; anything that
 * stopped early comes back in `capped` so the page can say "at least".
 */

const DAY = 86_400_000;
const PAYING = new Set(["trialing", "active", "past_due"]);

type Tier = "free" | "trial" | "comped" | "pro" | "business";
const TIERS: Tier[] = ["free", "trial", "comped", "pro", "business"];

/** Stop a scan while this much of the transaction's read budget is still left. */
const RESERVE_BYTES = 3 * 1024 * 1024;
const RESERVE_DOCS = 2_000;

async function budgetLeft(ctx: QueryCtx) {
  const m = await ctx.meta.getTransactionMetrics();
  return m.bytesRead.remaining > RESERVE_BYTES && m.documentsRead.remaining > RESERVE_DOCS;
}

/**
 * Walks `rows` until `cap` rows, the end, or the read budget runs low (checked every `every` rows;
 * keep it small for tables with big documents). `each` returns false to stop early on purpose.
 */
async function scan<T>(ctx: QueryCtx, rows: AsyncIterable<T>, cap: number, every: number, each: (row: T) => boolean | void) {
  let n = 0;
  for await (const row of rows) {
    if (n >= cap) return { n, capped: true };
    if (n > 0 && n % every === 0 && !(await budgetLeft(ctx))) return { n, capped: true };
    n++;
    if (each(row) === false) return { n, capped: false };
  }
  return { n, capped: false };
}

const round2 = (n: number) => Math.round(n * 100) / 100;
/** Gemini cost is often fractions of a cent per workspace, so it keeps 4 decimals. */
const round4 = (n: number) => Math.round(n * 10_000) / 10_000;

export const overview = query({
  args: {
    now: v.number(),
    /** The viewer's `Date#getTimezoneOffset()` in minutes, so signups are bucketed by their local day. */
    tzOffset: v.optional(v.number()),
  },
  handler: async (ctx, { now, tzOffset = 0 }) => {
    await requireAdmin(ctx);
    const catalog = await loadCatalog(ctx);
    const capped = { workspaces: false, aiUsage: false, sessions: false, users: false };

    /* ───────── workspaces & subscriptions ───────── */

    const zero = () => ({ trialing: 0, paid: 0, seats: 0, mrr: 0 });
    const byPlan: Record<`${PaidPlan}_${"month" | "year"}`, ReturnType<typeof zero>> = {
      pro_month: zero(),
      pro_year: zero(),
      business_month: zero(),
      business_year: zero(),
    };
    const revenueByTier: Record<Tier, number> = { free: 0, trial: 0, comped: 0, pro: 0, business: 0 };
    const seatsByTier: Record<Tier, number> = { free: 0, trial: 0, comped: 0, pro: 0, business: 0 };
    const wsInfo = new Map<string, { name: string; tier: Tier }>();
    const w = {
      total: 0,
      trialing: 0,
      active: 0,
      pastDue: 0,
      comped: 0,
      mrr: 0,
      trialMrr: 0,
      pastDueMrr: 0,
      cancelling: 0,
      cancellingMrr: 0,
    };
    const trials = { active: 0, started30d: 0, ended: 0, converted: 0 };
    const trialDays = catalog.plans.pro.trialDays || 14;

    const wsScan = await scan(ctx, ctx.db.query("workspaces"), 20_000, 100, (ws) => {
      w.total++;
      const b = ws.billing;
      const status = b?.status ?? "";
      const paying = PAYING.has(status);
      const planKey: PaidPlan | null = b?.plan === "business" || b?.plan === "pro" ? b.plan : ws.plan === "business" || ws.plan === "pro" ? ws.plan : null;

      let tier: Tier = planOf(ws.plan).id;
      if (paying && planKey) {
        const interval = b?.interval === "year" ? "year" : "month";
        const seats = Math.max(1, b?.seats ?? 1);
        const price = interval === "year" ? catalog.plans[planKey].priceYearly : catalog.plans[planKey].priceMonthly;
        const value = price * seats;
        const slot = byPlan[`${planKey}_${interval}`];
        slot.seats += seats;
        if (status === "trialing") {
          tier = "trial";
          w.trialing++;
          w.trialMrr += value;
          slot.trialing++;
        } else {
          tier = planKey;
          w.mrr += value;
          slot.paid++;
          slot.mrr += value;
          revenueByTier[planKey] += value;
          seatsByTier[planKey] += seats;
          if (status === "past_due") {
            w.pastDue++;
            w.pastDueMrr += value;
          } else w.active++;
          if (b?.cancelAtPeriodEnd) {
            w.cancelling++;
            w.cancellingMrr += value;
          }
        }
      } else if (tier !== "free") {
        // On a paid plan without a live subscription: set by the operator (or billing lagging).
        tier = "comped";
        w.comped++;
      }
      wsInfo.set(ws.cid, { name: ws.name, tier });

      // Trials. Polar doesn't tell us when a trial started, so it's trialEnd − trial length.
      if (status === "trialing") trials.active++;
      if (b?.trialUsed) {
        if (b.trialEnd && b.trialEnd - trialDays * DAY >= now - 30 * DAY) trials.started30d++;
        if (status !== "trialing") {
          trials.ended++;
          if (status === "active") trials.converted++;
        }
      }
    });
    capped.workspaces = wsScan.capped;

    /* ───────── AI this month ───────── */

    const month = monthKey(now);
    const d = new Date(now);
    const monthStart = Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), 1);
    const daysInMonth = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth() + 1, 0)).getUTCDate();
    const monthElapsed = Math.min(1, Math.max(1 / daysInMonth, (now - monthStart) / (daysInMonth * DAY)));
    const creditsByWs = new Map<string, number>();
    let aiCalls = 0;
    let aiDeclined = 0;
    const declinedByWs = new Map<string, number>();
    const aiScan = await scan(
      ctx,
      ctx.db.query("aiUsage").withIndex("by_creation_time", (q) => q.gte("_creationTime", monthStart)),
      50_000,
      1_000,
      (row) => {
        if (row.month !== month) return;
        aiCalls++;
        if (row.declined) { aiDeclined++; declinedByWs.set(row.wsId, (declinedByWs.get(row.wsId) ?? 0) + 1); }
        const credits = row.credits ?? row.tokens / 1000;
        creditsByWs.set(row.wsId, (creditsByWs.get(row.wsId) ?? 0) + credits);
      },
    );
    capped.aiUsage = aiScan.capped;

    const creditsByTier: Record<Tier, number> = { free: 0, trial: 0, comped: 0, pro: 0, business: 0 };
    const workspacesByTier: Record<Tier, number> = { free: 0, trial: 0, comped: 0, pro: 0, business: 0 };
    let aiCredits = 0;
    for (const [wsId, credits] of creditsByWs) {
      const tier = wsInfo.get(wsId)?.tier ?? "free";
      creditsByTier[tier] += credits;
      workspacesByTier[tier]++;
      aiCredits += credits;
    }
    const top = [...creditsByWs.entries()]
      .sort((a, b) => b[1] - a[1])
      .slice(0, 10)
      .map(([cid, credits]) => ({ cid, name: wsInfo.get(cid)?.name ?? null, tier: wsInfo.get(cid)?.tier ?? "free", credits: round2(credits), cost: round4(credits * CREDIT_USD), declined: declinedByWs.get(cid) ?? 0 }));

    const tiers = TIERS.map((tier) => ({
      tier,
      workspaces: workspacesByTier[tier],
      credits: round2(creditsByTier[tier]),
      cost: round4(creditsByTier[tier] * CREDIT_USD),
      revenue: round2(revenueByTier[tier]),
      seats: seatsByTier[tier],
      /** AI cost as a share of the tier's subscription revenue this month (null when no revenue). */
      costShare: revenueByTier[tier] > 0 ? (creditsByTier[tier] * CREDIT_USD) / revenueByTier[tier] : null,
    }));
    const paidSeats = seatsByTier.pro + seatsByTier.business;
    const paidAiCost = (creditsByTier.pro + creditsByTier.business) * CREDIT_USD;

    /* ───────── active users (7 days) ───────── */

    // Convex Auth mints a refresh token at sign-in and each time an open app renews its session
    // (about hourly while in use), so tokens created in the last 7 days ≈ sessions in use.
    const sessionIds = new Set<Id<"authSessions">>();
    const tokScan = await scan(
      ctx,
      ctx.db.query("authRefreshTokens").withIndex("by_creation_time", (q) => q.gte("_creationTime", now - 7 * DAY)),
      30_000,
      1_000,
      (t) => {
        sessionIds.add(t.sessionId);
      },
    );
    const activeIds = new Set<string>();
    let sessionsCapped = tokScan.capped;
    let seen = 0;
    for (const sid of sessionIds) {
      if (++seen % 500 === 0 && !(await budgetLeft(ctx))) {
        sessionsCapped = true;
        break;
      }
      const s = await ctx.db.get(sid);
      if (s) activeIds.add(s.userId);
    }
    capped.sessions = sessionsCapped;

    /* ───────── users & signups (newest first, so recent days are covered first) ───────── */

    const dayOf = (ms: number) => Math.floor((ms - tzOffset * 60_000) / DAY);
    const today = dayOf(now);
    const signups = Array.from({ length: 30 }, (_, i) => ({ start: (today - 29 + i) * DAY + tzOffset * 60_000, count: 0 }));
    const users = { total: 0, deleted: 0, suspended: 0, new7d: 0, new30d: 0 };
    let oldestSeen = now;
    const userScan = await scan(ctx, ctx.db.query("users").order("desc"), 20_000, 40, (u) => {
      oldestSeen = u._creationTime;
      if (u.deleted) {
        users.deleted++;
        return;
      }
      users.total++;
      if (u.suspendedAt) users.suspended++;
      if (u._creationTime >= now - 7 * DAY) users.new7d++;
      if (u._creationTime >= now - 30 * DAY) users.new30d++;
      const i = dayOf(u._creationTime) - (today - 29);
      if (i >= 0 && i < 30) signups[i].count++;
    });
    capped.users = userScan.capped;

    return {
      now,
      capped,
      /** False when the users scan stopped before reaching 30 days back (signups are then a floor). */
      signupsComplete: !userScan.capped || oldestSeen < now - 30 * DAY,
      users: { ...users, active7d: activeIds.size },
      signups,
      workspaces: {
        ...w,
        mrr: round2(w.mrr),
        arr: round2(w.mrr * 12),
        trialMrr: round2(w.trialMrr),
        pastDueMrr: round2(w.pastDueMrr),
        cancellingMrr: round2(w.cancellingMrr),
        paying: w.trialing + w.active + w.pastDue,
      },
      byPlan: (Object.keys(byPlan) as (keyof typeof byPlan)[]).map((key) => {
        const [plan, interval] = key.split("_") as [PaidPlan, "month" | "year"];
        return { key, plan, interval, ...byPlan[key], mrr: round2(byPlan[key].mrr), price: interval === "year" ? catalog.plans[plan].priceYearly : catalog.plans[plan].priceMonthly };
      }),
      trials: { ...trials, days: trialDays, conversion: trials.ended > 0 ? trials.converted / trials.ended : null },
      ai: {
        month,
        monthElapsed,
        calls: aiCalls,
        /** Chat questions Keni AI turned down (off-topic, unsafe, or crisis); counts only. */
        declined: aiDeclined,
        credits: round2(aiCredits),
        cost: round4(aiCredits * CREDIT_USD),
        creditUsd: CREDIT_USD,
        tiers,
        top,
        /** Paying seats only: actual AI cost this month per seat, and what the cost model assumes per member. */
        perSeat: {
          seats: paidSeats,
          actual: paidSeats > 0 ? paidAiCost / paidSeats : null,
          assumedPro: costPerPaidUser(PLANS.pro).ai,
          assumedBusiness: costPerPaidUser(PLANS.business).ai,
        },
        minMarkup: MIN_MARKUP,
      },
    };
  },
});

/* ───────── revenue history from Polar ───────── */

type PolarPeriod = {
  timestamp: string;
  revenue?: number | null;
  net_revenue?: number | null;
  orders?: number | null;
  monthly_recurring_revenue?: number | null;
  active_subscriptions?: number | null;
};

export type RevenueMonth = { month: string; revenue: number; netRevenue: number; orders: number; mrr: number; activeSubscriptions: number };
export type RevenueResult = { ok: true; months: RevenueMonth[] } | { ok: false; reason: string };

const METRICS = ["revenue", "net_revenue", "orders", "monthly_recurring_revenue", "active_subscriptions"];

/** The last `months` calendar months (UTC, this one included) of Polar's metrics. Polar money is in cents. */
async function polarMonths(months: number, now = Date.now()): Promise<RevenueResult> {
  const d = new Date(now);
  const start = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth() - (months - 1), 1)).toISOString().slice(0, 10);
  const end = d.toISOString().slice(0, 10);
  const qs = new URLSearchParams({ start_date: start, end_date: end, interval: "month", timezone: "UTC" });
  for (const m of METRICS) qs.append("metrics", m);
  try {
    const r = await polar<{ periods?: PolarPeriod[] }>("GET", `/v1/metrics/?${qs.toString()}`);
    const usd = (c: number | null | undefined) => round2((c ?? 0) / 100);
    return {
      ok: true,
      months: (r.periods ?? []).map((p) => ({
        month: p.timestamp.slice(0, 7),
        revenue: usd(p.revenue),
        netRevenue: usd(p.net_revenue),
        orders: p.orders ?? 0,
        mrr: usd(p.monthly_recurring_revenue),
        activeSubscriptions: p.active_subscriptions ?? 0,
      })),
    };
  } catch (err) {
    return { ok: false, reason: err instanceof PolarError || err instanceof Error ? err.message : "Polar didn't answer." };
  }
}

/** Revenue per month for the last 12 months, straight from Polar. Never throws for Polar trouble. */
export const revenue = action({
  args: {},
  handler: async (ctx): Promise<RevenueResult> => {
    await ctx.runQuery(internal.admin.catalog.check, {});
    return await polarMonths(12);
  },
});

