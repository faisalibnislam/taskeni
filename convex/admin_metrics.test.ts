// @vitest-environment edge-runtime
/// <reference types="vite/client" />
import { convexTest } from "convex-test";
import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import rateLimiterTest from "@convex-dev/rate-limiter/test";
import mcpTest from "@convex-dev/mcp/test";
import presenceTest from "@convex-dev/presence/test";
import { api } from "./_generated/api";
import schema from "./schema";
import { CREDIT_USD, PLANS } from "../src/shared/plans";

const modules = import.meta.glob("./**/*.ts");
const DAY = 86_400_000;

function makeT() {
  const t = convexTest(schema, modules);
  rateLimiterTest.register(t);
  mcpTest.register(t);
  presenceTest.register(t);
  return t;
}
type T = ReturnType<typeof makeT>;

async function person(t: T, name: string, { twoFactor = false } = {}) {
  const { userId, sessionId } = await t.run(async (ctx) => {
    const userId = await ctx.db.insert("users", { name, email: name.toLowerCase() + "@taskeni.test" });
    const sessionId = await ctx.db.insert("authSessions", { userId, expirationTime: Date.now() + 86400e3 });
    if (twoFactor) {
      await ctx.db.insert("userSecrets", { userId, totpSecret: "JBSWY3DPEHPK3PXP", totpEnabledAt: Date.now() });
      await ctx.db.insert("sessionMfa", { sessionId, verifiedAt: Date.now() });
    }
    return { userId, sessionId };
  });
  return { userId, sessionId, as: t.withIdentity({ subject: `${userId}|${sessionId}` }) };
}

type Billing = { plan?: string; interval?: string; status?: string; seats?: number; trialEnd?: number; trialUsed?: boolean; cancelAtPeriodEnd?: boolean };
async function workspace(t: T, cid: string, plan: string | undefined, billing?: Billing) {
  await t.run(async (ctx) => {
    await ctx.db.insert("workspaces", { cid, name: `WS ${cid}`, ownerId: "x", taskSeq: 0, plan, billing });
  });
}

beforeEach(() => {
  vi.stubEnv("ADMIN_EMAILS", "boss@taskeni.test");
});
afterEach(() => {
  vi.unstubAllEnvs();
  vi.unstubAllGlobals();
});

describe("admin dashboard", () => {
  test("only admins can read it", async () => {
    const t = makeT();
    const dana = await person(t, "Dana", { twoFactor: true });
    await expect(dana.as.query(api.admin.metrics.overview, { now: Date.now() })).rejects.toThrow(/Not found/);
    await expect(dana.as.action(api.admin.metrics.revenue, {})).rejects.toThrow(/Not found/);
    await expect(t.query(api.admin.metrics.overview, { now: Date.now() })).rejects.toThrow();
  });

  test("MRR, paying split, trials and conversion come from billing × live prices", async () => {
    const t = makeT();
    const boss = await person(t, "Boss", { twoFactor: true });
    const now = Date.now();
    // Live catalog: Pro $10 monthly / $8 yearly, Business $20 / $16 (rows override the defaults).
    await t.run(async (ctx) => {
      await ctx.db.insert("catalog", { key: "pro", kind: "plan", priceMonthly: 10, priceYearly: 8, trialDays: 14, active: true, updatedAt: now });
      await ctx.db.insert("catalog", { key: "business", kind: "plan", priceMonthly: 20, priceYearly: 16, trialDays: 0, active: true, updatedAt: now });
    });
    await workspace(t, "ws_free", undefined);
    await workspace(t, "ws_pm", "pro", { plan: "pro", interval: "month", status: "active", seats: 3, trialUsed: true, trialEnd: now - 20 * DAY }); // 30, converted trial
    await workspace(t, "ws_py", "pro", { plan: "pro", interval: "year", status: "active", seats: 5, cancelAtPeriodEnd: true }); // 40, cancelling
    await workspace(t, "ws_bm", "business", { plan: "business", interval: "month", status: "past_due", seats: 2 }); // 40, past due
    await workspace(t, "ws_by", "business", { plan: "business", interval: "year", status: "active", seats: 1 }); // 16
    await workspace(t, "ws_trial", "pro", { plan: "pro", interval: "month", status: "trialing", seats: 4, trialUsed: true, trialEnd: now + 10 * DAY }); // 40 in trial
    await workspace(t, "ws_lapsed", undefined, { plan: "pro", interval: "month", status: "canceled", seats: 2, trialUsed: true, trialEnd: now - 3 * DAY }); // trial ended, not converted
    await workspace(t, "ws_comp", "business"); // operator-set, no subscription

    const o = await boss.as.query(api.admin.metrics.overview, { now });
    expect(o.workspaces).toMatchObject({ total: 8, paying: 5, trialing: 1, active: 3, pastDue: 1, comped: 1, mrr: 126, arr: 1512, trialMrr: 40, pastDueMrr: 40, cancelling: 1, cancellingMrr: 40 });
    const slot = Object.fromEntries(o.byPlan.map((p) => [p.key, p]));
    expect(slot.pro_month).toMatchObject({ paid: 1, trialing: 1, seats: 7, mrr: 30, price: 10 });
    expect(slot.pro_year).toMatchObject({ paid: 1, trialing: 0, seats: 5, mrr: 40, price: 8 });
    expect(slot.business_month).toMatchObject({ paid: 1, mrr: 40 });
    expect(slot.business_year).toMatchObject({ paid: 1, mrr: 16 });
    // Trials: one running; ws_trial (started 4 days ago) and ws_lapsed (started 17 days ago) are within 30 days, ws_pm (34 days) isn't.
    expect(o.trials).toMatchObject({ active: 1, started30d: 2, ended: 2, converted: 1, conversion: 0.5 });
    expect(o.capped).toEqual({ workspaces: false, aiUsage: false, sessions: false, users: false });
  });

  test("signups are bucketed by the viewer's day and deleted users don't count", async () => {
    const t = makeT();
    const boss = await person(t, "Boss", { twoFactor: true });
    const now = Date.now();
    await t.run(async (ctx) => {
      await ctx.db.insert("users", { name: "Gone", deleted: true });
    });
    const o = await boss.as.query(api.admin.metrics.overview, { now, tzOffset: 0 });
    expect(o.users).toMatchObject({ total: 1, deleted: 1, new7d: 1, new30d: 1 });
    expect(o.signups).toHaveLength(30);
    // Users are created "now" in the test, so everything lands in today's bucket (deleted ones excluded).
    expect(o.signups[29].count).toBe(1);
    expect(o.signups.slice(0, 29).every((d) => d.count === 0)).toBe(true);
    expect(o.signups[29].start).toBe(Math.floor(now / DAY) * DAY);
    expect(o.signupsComplete).toBe(true);
    // Active in 7 days: the admin's session has a refresh token created now.
    await t.run(async (ctx) => {
      const sessionId = (await ctx.db.query("authSessions").first())!._id;
      await ctx.db.insert("authRefreshTokens", { sessionId, expirationTime: now + 30 * DAY });
    });
    expect((await boss.as.query(api.admin.metrics.overview, { now })).users.active7d).toBe(1);
  });

  test("AI this month: credits by tier, Gemini cost, top workspaces, margin per tier", async () => {
    const t = makeT();
    const boss = await person(t, "Boss", { twoFactor: true });
    const now = Date.now();
    const month = new Date(now).toISOString().slice(0, 7);
    await workspace(t, "ws_free", undefined);
    await workspace(t, "ws_pro", "pro", { plan: "pro", interval: "month", status: "active", seats: 2 });
    await workspace(t, "ws_trial", "pro", { plan: "pro", interval: "month", status: "trialing", seats: 1, trialUsed: true, trialEnd: now + DAY });
    await t.run(async (ctx) => {
      const row = { userId: "u", feature: "assist", model: "gemini-3.8-flash", at: now, month };
      await ctx.db.insert("aiUsage", { ...row, wsId: "ws_pro", tokens: 0, credits: 300 });
      await ctx.db.insert("aiUsage", { ...row, wsId: "ws_pro", tokens: 200_000 }); // old row: tokens / 1000 = 200
      await ctx.db.insert("aiUsage", { ...row, wsId: "ws_free", tokens: 0, credits: 100 });
      await ctx.db.insert("aiUsage", { ...row, wsId: "ws_trial", tokens: 0, credits: 50 });
      await ctx.db.insert("aiUsage", { ...row, wsId: "ws_free", tokens: 0, credits: 999, month: "2000-01" }); // another month's key
    });
    const o = await boss.as.query(api.admin.metrics.overview, { now });
    expect(o.ai.credits).toBe(650);
    expect(o.ai.cost).toBeCloseTo(650 * CREDIT_USD, 2);
    const tier = Object.fromEntries(o.ai.tiers.map((x) => [x.tier, x]));
    expect(tier.free).toMatchObject({ credits: 100, revenue: 0, costShare: null, workspaces: 1 });
    expect(tier.trial).toMatchObject({ credits: 50, revenue: 0 });
    const proPrice = PLANS.pro.priceMonthly!;
    expect(tier.pro).toMatchObject({ credits: 500, revenue: proPrice * 2, seats: 2 });
    expect(tier.pro.costShare).toBeCloseTo((500 * CREDIT_USD) / (proPrice * 2), 6);
    expect(o.ai.top.map((x) => x.cid)).toEqual(["ws_pro", "ws_free", "ws_trial"]);
    expect(o.ai.top[0]).toMatchObject({ name: "WS ws_pro", tier: "pro", credits: 500 });
    expect(o.ai.perSeat.actual).toBeCloseTo((500 * CREDIT_USD) / 2, 6);
  });

  test("revenue comes from Polar's monthly metrics, in dollars", async () => {
    vi.stubEnv("POLAR_ACCESS_TOKEN", "polar_oat_test");
    const urls: string[] = [];
    vi.stubGlobal("fetch", vi.fn(async (url: string) => {
      urls.push(url);
      return new Response(JSON.stringify({ periods: [{ timestamp: "2026-09-01T00:00:00Z", revenue: 12345, net_revenue: 11000, orders: 3, monthly_recurring_revenue: 9900, active_subscriptions: 2 }], totals: {}, metrics: {} }), { status: 200 });
    }));
    const t = makeT();
    const boss = await person(t, "Boss", { twoFactor: true });
    const r = await boss.as.action(api.admin.metrics.revenue, {});
    expect(r).toEqual({ ok: true, months: [{ month: "2026-09", revenue: 123.45, netRevenue: 110, orders: 3, mrr: 99, activeSubscriptions: 2 }] });
    expect(urls[0]).toMatch(/\/v1\/metrics\/\?start_date=\d{4}-\d{2}-01&end_date=\d{4}-\d{2}-\d{2}&interval=month/);
    expect(urls[0]).toContain("metrics=revenue");

    vi.stubGlobal("fetch", vi.fn(async () => new Response(JSON.stringify({ detail: "Insufficient scope" }), { status: 403 })));
    expect(await boss.as.action(api.admin.metrics.revenue, {})).toEqual({ ok: false, reason: "Polar: Insufficient scope" });
  });
});
