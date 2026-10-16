// @vitest-environment edge-runtime
/// <reference types="vite/client" />
import { convexTest } from "convex-test";
import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import rateLimiterTest from "@convex-dev/rate-limiter/test";
import mcpTest from "@convex-dev/mcp/test";
import presenceTest from "@convex-dev/presence/test";
import { api, internal } from "./_generated/api";
import schema from "./schema";
import { verifyWebhook } from "./lib/polar";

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
const SECRET = "whsec_" + btoa("test-signing-key-0123456789");

function makeT() {
  const t = convexTest(schema, modules);
  rateLimiterTest.register(t);
  mcpTest.register(t);
  presenceTest.register(t);
  return t;
}
type T = ReturnType<typeof makeT>;

async function person(t: T, name: string) {
  const { userId, sessionId } = await t.run(async (ctx) => {
    const userId = await ctx.db.insert("users", { name, email: name.toLowerCase() + "@taskeni.test" });
    const sessionId = await ctx.db.insert("authSessions", { userId, expirationTime: Date.now() + 86400e3 });
    return { userId, sessionId };
  });
  return { userId, as: t.withIdentity({ subject: `${userId}|${sessionId}` }) };
}

/** Owner, a member and a guest in ws_a. */
async function setup() {
  const t = makeT();
  const owner = await person(t, "Dana");
  const member = await person(t, "Priya");
  const guest = await person(t, "Sam");
  await owner.as.mutation(api.sync.apply, { ops: [{ c: "workspaces", id: "ws_a", op: "put", f: { name: "Team", timezone: "UTC" } }] as never });
  await t.run(async (ctx) => {
    await ctx.db.insert("members", { wsId: "ws_a", userId: member.userId, role: "member", joinedAt: Date.now() });
    await ctx.db.insert("members", { wsId: "ws_a", userId: guest.userId, role: "guest", joinedAt: Date.now() });
  });
  return { t, owner, member, guest };
}

const ws = (t: T) => t.run((ctx) => ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", "ws_a")).unique());

async function signed(body: string, secret = SECRET, at = Math.floor(Date.now() / 1000)) {
  const id = "msg_" + Math.random().toString(36).slice(2);
  const key = await crypto.subtle.importKey("raw", Uint8Array.from(atob(secret.slice(6)), (c) => c.charCodeAt(0)), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const sig = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(`${id}.${at}.${body}`));
  const b64 = btoa(String.fromCharCode(...new Uint8Array(sig)));
  return { "webhook-id": id, "webhook-timestamp": String(at), "webhook-signature": `v1,${b64}`, "content-type": "application/json" };
}

async function deliver(t: T, type: string, data: unknown) {
  const body = JSON.stringify({ type, timestamp: new Date().toISOString(), data });
  return t.fetch("/polar/events", { method: "POST", headers: await signed(body), body });
}

const subscription = (over: Record<string, unknown> = {}) => ({
  id: "sub_1",
  status: "active",
  product_id: PRODUCTS.pro_month,
  customer_id: "cus_1",
  customer: { id: "cus_1", external_id: "user_x" },
  seats: 2,
  current_period_end: "2026-11-16T00:00:00Z",
  cancel_at_period_end: false,
  trial_end: null,
  ended_at: null,
  pending_update: null,
  modified_at: new Date(Date.now() - 3600e3).toISOString(),
  metadata: { wsId: "ws_a", kind: "plan" },
  ...over,
});

beforeEach(() => {
  vi.stubEnv("POLAR_ACCESS_TOKEN", "polar_oat_test");
  vi.stubEnv("POLAR_PRODUCTS", JSON.stringify(PRODUCTS));
  vi.stubEnv("POLAR_WEBHOOK_SECRET", SECRET);
  vi.stubEnv("APP_URL", "https://app.taskeni.test");
});
afterEach(() => {
  vi.unstubAllEnvs();
  vi.unstubAllGlobals();
});

describe("Polar webhook signatures", () => {
  test("accepts a correctly signed delivery and refuses tampering, other secrets and old deliveries", async () => {
    const body = '{"type":"x"}';
    expect(await verifyWebhook(SECRET, new Headers(await signed(body)), body)).toBe(true);
    expect(await verifyWebhook(SECRET, new Headers(await signed(body)), body + " ")).toBe(false);
    expect(await verifyWebhook(SECRET, new Headers(await signed(body, "whsec_" + btoa("another-key"))), body)).toBe(false);
    expect(await verifyWebhook(SECRET, new Headers(await signed(body, SECRET, Math.floor(Date.now() / 1000) - 600)), body)).toBe(false);
  });

  test("the endpoint refuses unsigned deliveries", async () => {
    const { t } = await setup();
    const r = await t.fetch("/polar/events", { method: "POST", body: JSON.stringify({ type: "subscription.active", data: subscription() }) });
    expect(r.status).toBe(403);
    expect((await ws(t))?.plan).toBeUndefined();
  });
});

describe("subscriptions set the plan", () => {
  test("an active Pro subscription puts the workspace on Pro; revoking it returns it to Free", async () => {
    const { t, owner } = await setup();
    expect((await deliver(t, "subscription.active", subscription())).status).toBe(202);
    let w = await ws(t);
    expect(w?.plan).toBe("pro");
    expect(w?.billing).toMatchObject({ subscriptionId: "sub_1", customerId: "cus_1", plan: "pro", interval: "month", status: "active", seats: 2 });
    const s = await owner.as.query(api.billing.status, { wsId: "ws_a" });
    expect(s.subscription).toMatchObject({ plan: "pro", interval: "month", status: "active" });

    await deliver(t, "subscription.revoked", subscription({ status: "canceled", ended_at: "2026-10-17T00:00:00Z", modified_at: new Date(Date.now() - 1e3).toISOString() }));
    w = await ws(t);
    expect(w?.plan).toBeUndefined();
    expect((await owner.as.query(api.billing.status, { wsId: "ws_a" })).subscription).toBeNull();
  });

  test("a trial counts as Pro and uses up the workspace's trial", async () => {
    const { t, owner } = await setup();
    await deliver(t, "subscription.created", subscription({ status: "trialing", trial_end: "2026-10-30T00:00:00Z" }));
    expect((await ws(t))?.plan).toBe("pro");
    const s = await owner.as.query(api.billing.status, { wsId: "ws_a" });
    expect(s.trialAvailable).toBe(false);
    expect(s.subscription?.trialEnd).toBe(Date.parse("2026-10-30T00:00:00Z"));
  });

  test("an older event arriving late doesn't undo a newer one", async () => {
    const { t } = await setup();
    await deliver(t, "subscription.updated", subscription({ product_id: PRODUCTS.business_year, modified_at: new Date(Date.now() - 60e3).toISOString() }));
    await deliver(t, "subscription.updated", subscription({ product_id: PRODUCTS.pro_month, modified_at: new Date(Date.now() - 120e3).toISOString() }));
    expect((await ws(t))?.billing).toMatchObject({ plan: "business", interval: "year" });
    expect((await ws(t))?.plan).toBe("business");
  });

  test("an old cancelled subscription doesn't replace the live one", async () => {
    const { t } = await setup();
    await deliver(t, "subscription.active", subscription());
    await deliver(t, "subscription.updated", subscription({ id: "sub_old", status: "canceled", modified_at: new Date(Date.now() - 1e3).toISOString() }));
    expect((await ws(t))?.billing?.subscriptionId).toBe("sub_1");
    expect((await ws(t))?.plan).toBe("pro");
  });

  test("events for unknown workspaces or products change nothing", async () => {
    const { t } = await setup();
    await deliver(t, "subscription.active", subscription({ metadata: { wsId: "ws_nope" } }));
    await deliver(t, "subscription.active", subscription({ product_id: "99999999-9999-4999-8999-999999999999" }));
    expect((await ws(t))?.plan).toBeUndefined();
  });
});

describe("AI credit packs", () => {
  const order = (over: Record<string, unknown> = {}) => ({ id: "ord_1", checkout_id: "chk_1", product_id: PRODUCTS.credits_5000, total_amount: 2000, refunded_amount: 0, metadata: { wsId: "ws_a", kind: "topup", pack: "credits_5000" }, ...over });

  test("a paid order adds the pack's credits once, however often Polar delivers it", async () => {
    const { t } = await setup();
    await deliver(t, "order.paid", order());
    await deliver(t, "order.paid", order());
    expect((await ws(t))?.aiTopupCredits).toBe(5000);
  });

  test("credits follow the product bought, not what the metadata claims", async () => {
    const { t } = await setup();
    await deliver(t, "order.paid", order({ product_id: PRODUCTS.credits_1000, metadata: { wsId: "ws_a", kind: "topup", pack: "credits_10000" } }));
    expect((await ws(t))?.aiTopupCredits).toBe(1000);
  });

  test("a full refund of a taxed order takes the credits back (refunds exclude tax)", async () => {
    const { t } = await setup();
    await deliver(t, "order.paid", order({ id: "ord_tax", checkout_id: "chk_tax", net_amount: 2000, tax_amount: 400, total_amount: 2400 }));
    await deliver(t, "order.refunded", order({ id: "ord_tax", checkout_id: "chk_tax", net_amount: 2000, tax_amount: 400, total_amount: 2400, refunded_amount: 2000, refunded_tax_amount: 400 }));
    expect((await ws(t))?.aiTopupCredits).toBe(0);
  });

  test("a full refund takes the credits back; a partial one doesn't", async () => {
    const { t } = await setup();
    await deliver(t, "order.paid", order());
    await deliver(t, "order.refunded", order({ refunded_amount: 500 }));
    expect((await ws(t))?.aiTopupCredits).toBe(5000);
    await deliver(t, "order.refunded", order({ refunded_amount: 2000 }));
    await deliver(t, "order.refunded", order({ refunded_amount: 2000 }));
    expect((await ws(t))?.aiTopupCredits).toBe(0);
  });
});

describe("checkout and seats", () => {
  function mockPolar() {
    const calls: { method: string; url: string; body: Record<string, unknown> | null }[] = [];
    vi.stubGlobal("fetch", vi.fn(async (url: string, init: RequestInit = {}) => {
      const body = init.body ? JSON.parse(String(init.body)) : null;
      calls.push({ method: init.method ?? "GET", url, body });
      if (url.includes("/v1/checkouts/")) return new Response(JSON.stringify({ id: "chk_1", url: "https://polar.sh/checkout/chk_1" }), { status: 201 });
      if (url.includes("/v1/subscriptions/")) return new Response(JSON.stringify(subscription({ seats: body?.seats ?? 2, modified_at: new Date().toISOString() })), { status: 200 });
      return new Response("{}", { status: 404 });
    }));
    return calls;
  }

  test("checkout bills the non-guest members, offers the Pro trial once, and ties the subscription to the workspace", async () => {
    const { t, owner } = await setup();
    const calls = mockPolar();
    const r = await owner.as.action(api.billing.checkout, { wsId: "ws_a", plan: "pro", interval: "year" });
    expect(r.url).toBe("https://polar.sh/checkout/chk_1");
    const body = calls[0].body!;
    expect(body).toMatchObject({ products: [PRODUCTS.pro_year], seats: 2, allow_trial: true, trial_interval_count: 14, external_customer_id: owner.userId, customer_email: "dana@taskeni.test" });
    expect(body.metadata).toMatchObject({ wsId: "ws_a", kind: "plan", plan: "pro", interval: "year" });
    expect(String(body.success_url)).toContain("https://app.taskeni.test/settings/billing?checkout=");

    await t.run(async (ctx) => {
      const w = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", "ws_a")).unique();
      await ctx.db.patch(w!._id, { billing: { trialUsed: true } });
    });
    await owner.as.action(api.billing.checkout, { wsId: "ws_a", plan: "pro", interval: "month" });
    expect(calls[1].body).toMatchObject({ allow_trial: false });
    expect(calls[1].body).not.toHaveProperty("trial_interval");
  });

  test("only owners and admins can start a checkout", async () => {
    const { member } = await setup();
    mockPolar();
    await expect(member.as.action(api.billing.checkout, { wsId: "ws_a", plan: "pro", interval: "month" })).rejects.toThrow(/owner or an admin/);
  });

  test("a member leaving schedules a seat sync, which lowers the seats with a credit", async () => {
    const { t, owner, member } = await setup();
    await deliver(t, "subscription.active", subscription());
    await owner.as.mutation(api.sync.apply, { ops: [{ c: "members", id: `ws_a:${member.userId}`, op: "del" }] as never });
    expect((await ws(t))?.billing?.seatSyncAt).toBeGreaterThan(Date.now());
    const calls = mockPolar();
    await t.action(internal.billing.syncSeats, { wsId: "ws_a" });
    expect(calls).toHaveLength(1);
    expect(calls[0]).toMatchObject({ method: "PATCH", body: { seats: 1, proration_behavior: "prorate" } });
    expect((await ws(t))?.billing).toMatchObject({ seats: 1 });
    expect((await ws(t))?.billing?.seatSyncAt).toBeUndefined();
  });

  test("guests coming and going never touch the seat count", async () => {
    const { t, owner, guest } = await setup();
    await deliver(t, "subscription.active", subscription());
    await owner.as.mutation(api.sync.apply, { ops: [{ c: "members", id: `ws_a:${guest.userId}`, op: "del" }] as never });
    expect((await ws(t))?.billing?.seatSyncAt).toBeUndefined();
  });

  test("deleting a workspace ends its subscription", async () => {
    vi.useFakeTimers();
    const { t, owner } = await setup();
    await deliver(t, "subscription.active", subscription());
    const calls = mockPolar();
    await owner.as.mutation(api.sync.apply, { ops: [{ c: "workspaces", id: "ws_a", op: "del" }] as never });
    await t.finishAllScheduledFunctions(vi.runAllTimers);
    expect(calls.some((c) => c.method === "PATCH" && c.url.endsWith("/v1/subscriptions/sub_1") && c.body?.revoke === true)).toBe(true);
    vi.useRealTimers();
  });
});
