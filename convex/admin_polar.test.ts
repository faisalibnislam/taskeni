// @vitest-environment edge-runtime
/// <reference types="vite/client" />
import { convexTest } from "convex-test";
import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import rateLimiterTest from "@convex-dev/rate-limiter/test";
import mcpTest from "@convex-dev/mcp/test";
import presenceTest from "@convex-dev/presence/test";
import { api } from "./_generated/api";
import schema from "./schema";

/*
 * Admin → Billing (convex/admin/polar.ts). Polar is never called for real: `fetch` is stubbed and
 * every request is recorded.
 */

const modules = import.meta.glob("./**/*.ts");

const PRODUCTS = {
  pro_month: "11111111-1111-4111-8111-111111111111",
  pro_year: "22222222-2222-4222-8222-222222222222",
  business_month: "33333333-3333-4333-8333-333333333333",
  business_year: "44444444-4444-4444-8444-444444444444",
  credits_1000: "55555555-5555-4555-8555-555555555555",
  credits_5000: "66666666-6666-4666-8666-666666666666",
  credits_10000: "77777777-7777-4777-8777-777777777777",
};
const ORDER_ID = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";
const SUB_ID = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb";
const DISCOUNT_ID = "cccccccc-cccc-4ccc-8ccc-cccccccccccc";

function makeT() {
  const t = convexTest(schema, modules);
  rateLimiterTest.register(t);
  mcpTest.register(t);
  presenceTest.register(t);
  return t;
}
type T = ReturnType<typeof makeT>;

async function person(t: T, name: string, opts: { admin?: boolean } = {}) {
  const { userId, sessionId } = await t.run(async (ctx) => {
    const userId = await ctx.db.insert("users", { name, email: name.toLowerCase() + "@taskeni.test" });
    const sessionId = await ctx.db.insert("authSessions", { userId, expirationTime: Date.now() + 86400e3 });
    if (opts.admin) {
      await ctx.db.insert("userSecrets", { userId, totpSecret: "JBSWY3DPEHPK3PXP", totpEnabledAt: Date.now() });
      await ctx.db.insert("sessionMfa", { sessionId, verifiedAt: Date.now() });
    }
    return { userId, sessionId };
  });
  return { userId, as: t.withIdentity({ subject: `${userId}|${sessionId}` }) };
}

const subscription = (over: Record<string, unknown> = {}) => ({
  id: SUB_ID,
  status: "active",
  product_id: PRODUCTS.pro_month,
  customer_id: "cus_1",
  customer: { id: "cus_1", email: "dana@taskeni.test", external_id: "user_x" },
  seats: 2,
  amount: 2400,
  currency: "usd",
  current_period_end: "2026-11-16T00:00:00Z",
  cancel_at_period_end: false,
  trial_end: null,
  ended_at: null,
  pending_update: null,
  modified_at: new Date().toISOString(),
  metadata: { wsId: "ws_a", kind: "plan" },
  ...over,
});

const order = (over: Record<string, unknown> = {}) => ({
  id: ORDER_ID,
  created_at: "2026-10-01T00:00:00Z",
  status: "paid",
  product_id: PRODUCTS.credits_5000,
  product: { id: PRODUCTS.credits_5000, name: "5,000 AI credits" },
  customer: { id: "cus_1", email: "dana@taskeni.test" },
  net_amount: 2000,
  tax_amount: 200,
  total_amount: 2200,
  refunded_amount: 0,
  refundable_amount: 2000,
  metadata: { wsId: "ws_a", kind: "topup", pack: "credits_5000" },
  ...over,
});

type Call = { method: string; url: string; body: Record<string, unknown> | null };

function mockPolar() {
  const calls: Call[] = [];
  vi.stubGlobal(
    "fetch",
    vi.fn(async (url: string, init: RequestInit = {}) => {
      const method = init.method ?? "GET";
      const body = init.body ? JSON.parse(String(init.body)) : null;
      calls.push({ method, url, body });
      const json = (x: unknown, status = 200) => new Response(JSON.stringify(x), { status });
      if (url.includes(`/v1/orders/${ORDER_ID}`)) return json(order());
      if (url.endsWith("/v1/refunds/") && method === "POST") return json({ id: "ref_1", status: "succeeded", reason: body?.reason, amount: body?.amount, tax_amount: 0, currency: "usd", order_id: ORDER_ID }, 201);
      if (url.endsWith("/v1/discounts/") && method === "POST") return json({ id: DISCOUNT_ID, ...body, redemptions_count: 0, products: [] }, 201);
      if (url.includes(`/v1/subscriptions/${SUB_ID}`)) return json(subscription(body?.revoke ? { status: "canceled", ended_at: new Date().toISOString() } : {}));
      if (url.includes("/v1/subscriptions/?")) return json({ items: [subscription()], pagination: { total_count: 1, max_page: 1 } });
      return json({ detail: "Not found" }, 404);
    }),
  );
  return calls;
}

async function setup() {
  const t = makeT();
  const boss = await person(t, "Ada", { admin: true });
  const owner = await person(t, "Dana");
  await owner.as.mutation(api.sync.apply, { ops: [{ c: "workspaces", id: "ws_a", op: "put", f: { name: "Team", timezone: "UTC" } }] as never });
  return { t, boss, owner };
}

const auditRows = (t: T) => t.run((ctx) => ctx.db.query("adminAudit").take(50));
const ws = (t: T) => t.run((ctx) => ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", "ws_a")).unique());

beforeEach(() => {
  vi.stubEnv("POLAR_ACCESS_TOKEN", "polar_oat_test");
  vi.stubEnv("POLAR_PRODUCTS", JSON.stringify(PRODUCTS));
  vi.stubEnv("ADMIN_EMAILS", "ada@taskeni.test");
});
afterEach(() => {
  vi.unstubAllEnvs();
  vi.unstubAllGlobals();
});

describe("admin billing access", () => {
  test("people who aren't admins are refused before Polar is called", async () => {
    const { owner } = await setup();
    const calls = mockPolar();
    await expect(owner.as.action(api.admin.polar.listSubscriptions, {})).rejects.toThrow(/Not found/);
    await expect(owner.as.action(api.admin.polar.refundOrder, { orderId: ORDER_ID, amount: 100, reason: "other" })).rejects.toThrow(/Not found/);
    await expect(owner.as.query(api.admin.polar.info, {})).rejects.toThrow(/Not found/);
    expect(calls).toHaveLength(0);
  });

  test("an admin on the list but without two-step verification is refused", async () => {
    const { t } = await setup();
    const dana = await person(t, "Dana2");
    vi.stubEnv("ADMIN_EMAILS", "ada@taskeni.test,dana2@taskeni.test");
    const calls = mockPolar();
    await expect(dana.as.action(api.admin.polar.listCustomers, {})).rejects.toThrow(/two-step/);
    expect(calls).toHaveLength(0);
  });
});

describe("subscriptions", () => {
  test("the list resolves the workspace and the plan", async () => {
    const { boss } = await setup();
    mockPolar();
    const r = await boss.as.action(api.admin.polar.listSubscriptions, { status: "live" });
    expect(r.total).toBe(1);
    expect(r.items[0]).toMatchObject({ wsId: "ws_a", wsName: "Team", plan: "pro", interval: "month", productLabel: "Pro · monthly", seats: 2, customerEmail: "dana@taskeni.test" });
  });

  test("revoking needs an admin, ends the subscription in Polar and updates the workspace", async () => {
    const { t, boss, owner } = await setup();
    const calls = mockPolar();
    await expect(owner.as.action(api.admin.polar.revokeSubscription, { id: SUB_ID })).rejects.toThrow(/Not found/);
    expect(calls).toHaveLength(0);

    await boss.as.action(api.admin.polar.resyncSubscription, { id: SUB_ID });
    expect((await ws(t))?.plan).toBe("pro");

    await boss.as.action(api.admin.polar.revokeSubscription, { id: SUB_ID });
    const patch = calls.find((c) => c.method === "PATCH");
    expect(patch?.url).toMatch(new RegExp(`/v1/subscriptions/${SUB_ID}$`));
    expect(patch?.body).toEqual({ revoke: true });
    expect((await ws(t))?.plan).toBeUndefined();
    expect((await ws(t))?.billing?.status).toBe("canceled");
    const rows = await auditRows(t);
    expect(rows.map((r) => r.action)).toEqual(["polar.subscription.resync", "polar.subscription.revoke"]);
    expect(rows[1]).toMatchObject({ target: "ws_a", adminEmail: "ada@taskeni.test" });
  });

  test("cancel at period end sends only that flag", async () => {
    const { boss } = await setup();
    const calls = mockPolar();
    await boss.as.action(api.admin.polar.setSubscriptionCancel, { id: SUB_ID, cancel: true });
    expect(calls.find((c) => c.method === "PATCH")?.body).toEqual({ cancel_at_period_end: true });
  });
});

describe("refunds", () => {
  test("a refund sends the order, amount in cents, reason and comment, and is audit-logged", async () => {
    const { t, boss } = await setup();
    const calls = mockPolar();
    const r = await boss.as.action(api.admin.polar.refundOrder, { orderId: ORDER_ID, amount: 1500, reason: "customer_request", comment: "  Bought twice by mistake " });
    expect(r).toMatchObject({ status: "succeeded", amount: 1500 });
    const post = calls.find((c) => c.method === "POST");
    expect(post?.url).toMatch(/\/v1\/refunds\/$/);
    expect(post?.body).toEqual({ order_id: ORDER_ID, amount: 1500, reason: "customer_request", comment: "Bought twice by mistake" });
    const rows = await auditRows(t);
    expect(rows).toHaveLength(1);
    expect(rows[0]).toMatchObject({ action: "polar.refund", target: "ws_a" });
    expect(rows[0].detail).toContain("$15.00 of $20.00");
    expect(rows[0].detail).toContain("customer_request");
  });

  test("more than the refundable amount is refused without calling Polar's refund", async () => {
    const { t, boss } = await setup();
    const calls = mockPolar();
    await expect(boss.as.action(api.admin.polar.refundOrder, { orderId: ORDER_ID, amount: 2001, reason: "other" })).rejects.toThrow(/At most \$20\.00/);
    await expect(boss.as.action(api.admin.polar.refundOrder, { orderId: ORDER_ID, amount: 0, reason: "other" })).rejects.toThrow(/at least/);
    expect(calls.some((c) => c.method === "POST")).toBe(false);
    expect(await auditRows(t)).toHaveLength(0);
  });
});

describe("discount codes", () => {
  test("a percentage becomes basis points; repeating sends the months; the code is uppercased", async () => {
    const { t, boss } = await setup();
    const calls = mockPolar();
    await boss.as.action(api.admin.polar.createDiscount, { name: "Launch", code: "launch25", type: "percentage", percent: 12.5, duration: "repeating", months: 3, maxRedemptions: 100, products: [PRODUCTS.pro_month, PRODUCTS.pro_year] });
    expect(calls[0]).toMatchObject({ method: "POST" });
    expect(calls[0].body).toEqual({ name: "Launch", code: "LAUNCH25", type: "percentage", basis_points: 1250, duration: "repeating", duration_in_months: 3, max_redemptions: 100, products: [PRODUCTS.pro_month, PRODUCTS.pro_year] });
    const rows = await auditRows(t);
    expect(rows[0]).toMatchObject({ action: "polar.discount.create", target: DISCOUNT_ID });
    expect(rows[0].detail).toContain("12.5% off");
  });

  test("a fixed amount is sent in USD cents, without months or a code", async () => {
    const { boss } = await setup();
    const calls = mockPolar();
    await boss.as.action(api.admin.polar.createDiscount, { name: "Five off", type: "fixed", amountCents: 500, duration: "once" });
    expect(calls[0].body).toEqual({ name: "Five off", type: "fixed", amounts: { usd: 500 }, duration: "once" });
  });

  test("bad input never reaches Polar", async () => {
    const { boss } = await setup();
    const calls = mockPolar();
    await expect(boss.as.action(api.admin.polar.createDiscount, { name: "X", code: "no spaces", type: "percentage", percent: 10, duration: "once" })).rejects.toThrow(/letters and digits/);
    await expect(boss.as.action(api.admin.polar.createDiscount, { name: "X", type: "percentage", percent: 150, duration: "once" })).rejects.toThrow(/100%/);
    await expect(boss.as.action(api.admin.polar.createDiscount, { name: "X", type: "fixed", amountCents: 500, duration: "repeating" })).rejects.toThrow(/months/);
    await expect(boss.as.action(api.admin.polar.createDiscount, { name: "X", type: "fixed", amountCents: 500, duration: "once", products: ["99999999-9999-4999-8999-999999999999"] })).rejects.toThrow(/price list/);
    expect(calls).toHaveLength(0);
  });
});
