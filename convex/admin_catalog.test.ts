// @vitest-environment edge-runtime
/// <reference types="vite/client" />
import { convexTest } from "convex-test";
import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import rateLimiterTest from "@convex-dev/rate-limiter/test";
import mcpTest from "@convex-dev/mcp/test";
import presenceTest from "@convex-dev/presence/test";
import { api } from "./_generated/api";
import schema from "./schema";

const modules = import.meta.glob("./**/*.ts");

function makeT() {
  const t = convexTest(schema, modules);
  rateLimiterTest.register(t);
  mcpTest.register(t);
  presenceTest.register(t);
  return t;
}
type T = ReturnType<typeof makeT>;

/** A signed-in person; `admin` adds two-step verification (set up and passed for this session). */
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
  return { userId, as: t.withIdentity({ subject: `${userId}|${sessionId}` }) };
}

beforeEach(() => {
  vi.useFakeTimers();
  vi.stubEnv("ADMIN_EMAILS", "boss@taskeni.test, nofa@taskeni.test");
  vi.stubEnv("POLAR_ACCESS_TOKEN", "polar_oat_test");
  vi.stubEnv("POLAR_PRODUCTS", JSON.stringify({ pro_month: "pm", pro_year: "py", business_month: "bm", business_year: "by", credits_1000: "c1" }));
});
afterEach(() => {
  vi.useRealTimers();
  vi.unstubAllEnvs();
  vi.unstubAllGlobals();
});

function mockPolar() {
  const calls: { method: string; url: string; body: Record<string, unknown> | null }[] = [];
  vi.stubGlobal("fetch", vi.fn(async (url: string, init: RequestInit = {}) => {
    const body = init.body ? JSON.parse(String(init.body)) : null;
    calls.push({ method: init.method ?? "GET", url, body });
    if ((init.method ?? "GET") === "POST" && url.endsWith("/v1/products/")) return new Response(JSON.stringify({ id: "new_product" }), { status: 201 });
    return new Response(JSON.stringify({ id: url.split("/").pop(), prices: [] }), { status: 200 });
  }));
  return calls;
}

describe("admin access", () => {
  test("only listed emails with two-step verification get in", async () => {
    const t = makeT();
    const boss = await person(t, "Boss", { twoFactor: true });
    const noFa = await person(t, "Nofa");
    const stranger = await person(t, "Dana", { twoFactor: true });
    expect(await boss.as.query(api.admin.core.access, {})).toMatchObject({ ok: true, email: "boss@taskeni.test" });
    expect(await noFa.as.query(api.admin.core.access, {})).toEqual({ ok: false, reason: "needs-2fa" });
    expect(await stranger.as.query(api.admin.core.access, {})).toEqual({ ok: false, reason: "not-admin" });
    await expect(stranger.as.query(api.admin.catalog.get, {})).rejects.toThrow(/Not found/);
    await expect(noFa.as.query(api.admin.catalog.get, {})).rejects.toThrow(/two-step/);
  });
});

describe("prices", () => {
  test("a price under cost + 30% is refused unless overridden, and every save is audited", async () => {
    const t = makeT();
    const boss = await person(t, "Boss", { twoFactor: true });
    mockPolar();
    await expect(boss.as.mutation(api.admin.catalog.savePlan, { key: "pro", priceMonthly: 1, priceYearly: 6, trialDays: 14, override: false })).rejects.toThrow(/Below cost/);
    await boss.as.mutation(api.admin.catalog.savePlan, { key: "pro", priceMonthly: 1, priceYearly: 6, trialDays: 14, override: true });
    await t.finishAllScheduledFunctions(vi.runAllTimers);
    const audit = await t.run((ctx) => ctx.db.query("adminAudit").collect());
    expect(audit).toHaveLength(1);
    expect(audit[0]).toMatchObject({ action: "catalog.plan", target: "pro", adminEmail: "boss@taskeni.test" });
    expect(audit[0].detail).toContain("overridden");
  });

  test("saved prices reach the pricing page, the app and Polar", async () => {
    const t = makeT();
    const boss = await person(t, "Boss", { twoFactor: true });
    const calls = mockPolar();
    await boss.as.mutation(api.admin.catalog.savePlan, { key: "business", priceMonthly: 18, priceYearly: 14, trialDays: 0, override: false });
    expect((await t.query(api.pricing.current, {})).plans.business).toEqual({ priceMonthly: 18, priceYearly: 14, trialDays: 0 });
    await t.finishAllScheduledFunctions(vi.runAllTimers);
    const patches = calls.filter((c) => c.method === "PATCH");
    expect(patches.map((c) => c.url.split("/").pop())).toEqual(["bm", "by"]);
    expect(patches[0].body?.prices).toEqual([{ amount_type: "seat_based", price_currency: "usd", seat_tiers: { seat_tier_type: "volume", tiers: [{ min_seats: 1, max_seats: null, price_per_seat: 1800 }] } }]);
    expect((patches[1].body?.prices as { seat_tiers: { tiers: { price_per_seat: number }[] } }[])[0].seat_tiers.tiers[0].price_per_seat).toBe(14 * 12 * 100);
    const row = await t.run((ctx) => ctx.db.query("catalog").withIndex("by_key", (q) => q.eq("key", "business")).unique());
    expect(row?.polarSyncedAt).toBeGreaterThan(0);
  });

  test("a new credit pack is created in Polar and goes on sale", async () => {
    const t = makeT();
    const boss = await person(t, "Boss", { twoFactor: true });
    const calls = mockPolar();
    await expect(boss.as.mutation(api.admin.catalog.savePack, { credits: 2000, priceUsd: 2, active: true, override: false })).rejects.toThrow(/Below cost/);
    const key = await boss.as.mutation(api.admin.catalog.savePack, { credits: 2000, priceUsd: 8, active: true, override: false });
    expect(key).toBe("credits_2000");
    await t.finishAllScheduledFunctions(vi.runAllTimers);
    expect(calls.find((c) => c.method === "POST")?.body).toMatchObject({ name: "2,000 Keni AI credits", metadata: { taskeni_key: "credits_2000" } });
    const packs = (await t.query(api.pricing.current, {})).packs;
    expect(packs.find((p) => p.key === "credits_2000")).toEqual({ key: "credits_2000", credits: 2000, priceUsd: 8 });
    const row = await t.run((ctx) => ctx.db.query("catalog").withIndex("by_key", (q) => q.eq("key", "credits_2000")).unique());
    expect(row?.polarProduct).toBe("new_product");
  });

  test("withdrawing a pack takes it off sale and archives it in Polar", async () => {
    const t = makeT();
    const boss = await person(t, "Boss", { twoFactor: true });
    const calls = mockPolar();
    await boss.as.mutation(api.admin.catalog.savePack, { key: "credits_1000", credits: 1000, priceUsd: 4, active: false, override: false });
    await t.finishAllScheduledFunctions(vi.runAllTimers);
    expect((await t.query(api.pricing.current, {})).packs.some((p) => p.key === "credits_1000")).toBe(false);
    expect(calls.find((c) => c.method === "PATCH" && c.url.endsWith("/c1"))?.body).toMatchObject({ is_archived: true });
  });
});
