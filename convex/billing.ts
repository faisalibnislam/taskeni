import { ConvexError, v } from "convex/values";
import { action, env, httpAction, internalAction, internalMutation, internalQuery, query, type ActionCtx } from "./_generated/server";
import { internal } from "./_generated/api";
import { requireRole, requireViewer, workspaceByCid } from "./lib/viewer";
import { seatCount } from "./lib/plan";
import { audit } from "./lib/audit";
import { planOf, type BillingInterval } from "../src/shared/plans";
import { currentOf, PAID_STATUSES, polar, PolarError, snapshotOf, verifyWebhook, type SubscriptionSnapshot } from "./lib/polar";
import { getFlags } from "./lib/settings";
import { billingReady, loadCatalog, planOfProduct, productIdFor, productInfo, publicCatalog, type Catalog, type PaidPlan } from "./lib/catalog";

/*
 * Paid plans and AI top-ups through Polar (convex/lib/polar.ts).
 *
 * - The Polar customer is the person who pays; each subscription carries the workspace's id in its
 *   metadata (`wsId`), so one person can pay for several workspaces.
 * - Plans are seat-based: seats follow the workspace's non-guest members (lib/billing.ts).
 * - Polar's webhooks (/polar/events) keep `workspaces.billing` current; `refresh` reads Polar
 *   directly after a checkout, so the page updates even before a webhook lands.
 * - Owners and admins manage billing; everyone in the workspace can see the plan.
 */

const planArg = v.union(v.literal("pro"), v.literal("business"));
const intervalArg = v.union(v.literal("month"), v.literal("year"));
const RANK: Record<PaidPlan, number> = { pro: 1, business: 2 };

const snapshotValidator = v.object({
  subscriptionId: v.string(),
  customerId: v.union(v.string(), v.null()),
  externalCustomerId: v.union(v.string(), v.null()),
  productId: v.string(),
  status: v.string(),
  seats: v.union(v.number(), v.null()),
  currentPeriodEnd: v.union(v.number(), v.null()),
  cancelAtPeriodEnd: v.boolean(),
  trialEnd: v.union(v.number(), v.null()),
  endedAt: v.union(v.number(), v.null()),
  pendingProductId: v.union(v.string(), v.null()),
  modifiedAt: v.number(),
  metadataWsId: v.union(v.string(), v.null()),
});

const appUrl = () => (env.APP_URL || "http://localhost:3100").replace(/\/$/, "");

/** Polar's message for a failed call, as something the person can act on. */
function billingError(e: unknown): never {
  if (e instanceof ConvexError) throw e;
  if (e instanceof PolarError) {
    console.error(e.message);
    if (e.status === 503) throw new ConvexError(e.message);
    if (e.status === 409) throw new ConvexError("A billing change is already in progress. Try again in a minute.");
    throw new ConvexError("The billing service couldn't do that just now. Try again, or email support@taskeni.app.");
  }
  throw e;
}

/* ───────── what the app shows ───────── */

export const status = query({
  args: { wsId: v.string() },
  handler: async (ctx, { wsId }) => {
    const me = await requireViewer(ctx);
    const role = await requireRole(ctx, wsId, me.userId);
    const ws = await workspaceByCid(ctx, wsId);
    if (!ws) throw new ConvexError("That workspace doesn't exist.");
    const b = ws.billing;
    const plan = planOf(ws.plan);
    const catalog = await loadCatalog(ctx);
    const prices = publicCatalog(catalog);
    const pending = planOfProduct(catalog, b?.pendingProductId);
    const live = !!b?.subscriptionId && PAID_STATUSES.has(b.status ?? "");
    return {
      configured: billingReady(catalog),
      canManage: role === "owner" || role === "admin",
      plan: plan.id,
      planName: plan.name,
      members: await seatCount(ctx, wsId),
      subscription: live
        ? {
            plan: (b?.plan ?? null) as PaidPlan | null,
            interval: (b?.interval ?? null) as BillingInterval | null,
            status: b?.status ?? "active",
            seats: b?.seats ?? null,
            currentPeriodEnd: b?.currentPeriodEnd ?? null,
            cancelAtPeriodEnd: !!b?.cancelAtPeriodEnd,
            trialEnd: b?.status === "trialing" ? (b?.trialEnd ?? null) : null,
            pendingPlan: pending?.plan ?? null,
            pendingInterval: pending?.interval ?? null,
          }
        : null,
      // A plan set by the operator, not through Polar.
      complimentary: !live && plan.id !== "free",
      trialAvailable: !b?.trialUsed && catalog.plans.pro.trialDays > 0,
      trialDays: catalog.plans.pro.trialDays,
      prices: prices.plans,
      hasCustomer: !!b?.customerId,
      topupCredits: Math.max(0, ws.aiTopupCredits ?? 0),
      packs: prices.packs,
    };
  },
});

/** Who's asking, checked for every billing action (owners and admins manage billing). */
export const actor = internalQuery({
  args: { wsId: v.string() },
  handler: async (ctx, { wsId }) => {
    const me = await requireViewer(ctx);
    await requireRole(ctx, wsId, me.userId, ["owner", "admin"]);
    const ws = await workspaceByCid(ctx, wsId);
    if (!ws) throw new ConvexError("That workspace doesn't exist.");
    return {
      userId: me.userId as string,
      email: me.user.email ?? null,
      name: me.user.name ?? null,
      seats: Math.max(1, await seatCount(ctx, wsId)),
      billing: ws.billing ?? null,
      catalog: await loadCatalog(ctx),
      checkoutOpen: (await getFlags(ctx)).checkout,
    };
  },
});

/* ───────── checkout and changes ───────── */

/** A Polar checkout for a paid plan. The Pro trial applies once per workspace. */
export const checkout = action({
  args: { wsId: v.string(), plan: planArg, interval: intervalArg },
  handler: async (ctx, { wsId, plan, interval }): Promise<{ url: string }> => {
    const a = await ctx.runQuery(internal.billing.actor, { wsId });
    if (!a.checkoutOpen) throw new ConvexError("Checkout is paused for a little while. Please try again later.");
    if (a.billing?.subscriptionId && PAID_STATUSES.has(a.billing.status ?? "")) {
      throw new ConvexError("This workspace already has a plan. Change it from the billing page instead.");
    }
    const productId = productIdFor(a.catalog, plan, interval);
    if (!productId) throw new ConvexError("Billing isn't set up on this server yet.");
    const trialDays = a.catalog.plans[plan].trialDays;
    const trial = trialDays > 0 && !a.billing?.trialUsed;
    try {
      const c = await polar<{ url: string }>("POST", "/v1/checkouts/", {
        products: [productId],
        external_customer_id: a.userId,
        ...(a.email ? { customer_email: a.email } : {}),
        ...(a.name ? { customer_name: a.name } : {}),
        seats: a.seats,
        min_seats: a.seats,
        max_seats: a.seats,
        allow_trial: trial,
        ...(trial ? { trial_interval: "day", trial_interval_count: trialDays } : {}),
        metadata: { wsId, kind: "plan", plan, interval },
        success_url: `${appUrl()}/settings/billing?checkout={CHECKOUT_ID}`,
        return_url: `${appUrl()}/settings/billing`,
      });
      return { url: c.url };
    } catch (e) {
      billingError(e);
    }
  },
});

/** Move between Pro and Business or monthly and yearly. Upgrades bill the difference now; downgrades start next period. */
export const changePlan = action({
  args: { wsId: v.string(), plan: planArg, interval: intervalArg },
  handler: async (ctx, { wsId, plan, interval }): Promise<null> => {
    const a = await ctx.runQuery(internal.billing.actor, { wsId });
    const b = a.billing;
    if (!b?.subscriptionId || !PAID_STATUSES.has(b.status ?? "")) throw new ConvexError("This workspace has no plan to change yet.");
    const productId = productIdFor(a.catalog, plan, interval);
    if (!productId) throw new ConvexError("Billing isn't set up on this server yet.");
    if (productId === b.productId && !b.pendingProductId) return null;
    const current = planOfProduct(a.catalog, b.productId);
    const upgrade = !current || RANK[plan] > RANK[current.plan] || (plan === current.plan && interval === "year" && current.interval === "month");
    try {
      const raw = await polar("PATCH", `/v1/subscriptions/${b.subscriptionId}`, { product_id: productId, proration_behavior: upgrade ? "invoice" : "next_period" });
      await apply(ctx, wsId, raw);
    } catch (e) {
      billingError(e);
    }
    return null;
  },
});

/** Cancel at the end of the paid period (or the trial), or undo that. */
export const setCancel = action({
  args: { wsId: v.string(), cancel: v.boolean() },
  handler: async (ctx, { wsId, cancel }): Promise<null> => {
    const a = await ctx.runQuery(internal.billing.actor, { wsId });
    const b = a.billing;
    if (!b?.subscriptionId || !PAID_STATUSES.has(b.status ?? "")) throw new ConvexError("This workspace has no plan to cancel.");
    try {
      const raw = await polar("PATCH", `/v1/subscriptions/${b.subscriptionId}`, { cancel_at_period_end: cancel });
      await apply(ctx, wsId, raw);
    } catch (e) {
      billingError(e);
    }
    return null;
  },
});

/** Polar's customer portal: invoices, receipts, payment method. */
export const portal = action({
  args: { wsId: v.string() },
  handler: async (ctx, { wsId }): Promise<{ url: string }> => {
    const a = await ctx.runQuery(internal.billing.actor, { wsId });
    const customerId = a.billing?.customerId;
    try {
      const s = await polar<{ customer_portal_url: string }>(
        "POST",
        "/v1/customer-sessions/",
        customerId ? { customer_id: customerId, return_url: `${appUrl()}/settings/billing` } : { external_customer_id: a.userId, return_url: `${appUrl()}/settings/billing` },
      );
      return { url: s.customer_portal_url };
    } catch (e) {
      if (e instanceof PolarError && e.status === 404) throw new ConvexError("There's no billing history for this workspace yet.");
      billingError(e);
    }
  },
});

/** A checkout for a pack of AI credits, added to the workspace once paid. */
export const buyCredits = action({
  args: { wsId: v.string(), pack: v.string() },
  handler: async (ctx, { wsId, pack }): Promise<{ url: string }> => {
    const a = await ctx.runQuery(internal.billing.actor, { wsId });
    if (!a.checkoutOpen) throw new ConvexError("Checkout is paused for a little while. Please try again later.");
    const p = a.catalog.packs.find((x) => x.key === pack && x.active);
    const productId = p?.polarProduct;
    if (!p || !productId) throw new ConvexError("That pack isn't on sale right now.");
    try {
      const c = await polar<{ url: string }>("POST", "/v1/checkouts/", {
        products: [productId],
        external_customer_id: a.userId,
        ...(a.email ? { customer_email: a.email } : {}),
        ...(a.name ? { customer_name: a.name } : {}),
        metadata: { wsId, kind: "topup", pack: p.key },
        success_url: `${appUrl()}/settings/billing?checkout={CHECKOUT_ID}`,
        return_url: `${appUrl()}/settings/billing`,
      });
      return { url: c.url };
    } catch (e) {
      billingError(e);
    }
  },
});

/** Reads the workspace's billing from Polar: after a checkout (with its id) or on demand. */
export const refresh = action({
  args: { wsId: v.string(), checkoutId: v.optional(v.string()) },
  handler: async (ctx, { wsId, checkoutId }): Promise<{ credited: number }> => {
    const a = await ctx.runQuery(internal.billing.actor, { wsId });
    let customerId = a.billing?.customerId ?? null;
    let credited = 0;
    try {
      if (checkoutId && /^[0-9a-f-]{36}$/i.test(checkoutId)) {
        const c = await polar<Record<string, unknown>>("GET", `/v1/checkouts/${checkoutId}`);
        const meta = (c.metadata ?? {}) as Record<string, unknown>;
        if (meta.wsId === wsId) {
          if (typeof c.customer_id === "string") customerId = c.customer_id;
          const credits = packCredits(a.catalog, c.product_id);
          if (meta.kind === "topup" && c.status === "succeeded" && credits) {
            const added: boolean = await ctx.runMutation(internal.billing.creditOrder, { key: `checkout:${checkoutId}`, wsId, credits });
            if (added) credited = credits;
          }
        }
      }
      if (customerId) await syncFromPolar(ctx, wsId, customerId, a.catalog);
    } catch (e) {
      billingError(e);
    }
    return { credited };
  },
});

/* ───────── keeping state in step ───────── */

function packCredits(catalog: Catalog, productId: unknown) {
  const info = productInfo(catalog, typeof productId === "string" ? productId : null);
  return info?.kind === "pack" ? info.credits : 0;
}

/** The live price list, for actions (which can't read the database themselves). */
export const catalog = internalQuery({
  args: {},
  handler: async (ctx) => await loadCatalog(ctx),
});

async function apply(ctx: ActionCtx, wsId: string, raw: unknown) {
  const snap = snapshotOf(raw);
  if (snap) await ctx.runMutation(internal.billing.applySubscription, { wsId, snap });
}

/** The customer's subscriptions for this workspace → the one that decides the plan. */
async function syncFromPolar(ctx: ActionCtx, wsId: string, customerId: string, catalog: Catalog) {
  const page = await polar<{ items?: unknown[] }>("GET", `/v1/subscriptions/?customer_id=${encodeURIComponent(customerId)}&limit=50&sorting=-started_at`);
  const mine = (page.items ?? []).map(snapshotOf).filter((s): s is SubscriptionSnapshot => !!s && s.metadataWsId === wsId);
  const current = currentOf(mine, catalog);
  if (current) await ctx.runMutation(internal.billing.applySubscription, { wsId, snap: current });
}

/** Stores a subscription's state on the workspace and sets the plan from it. Never goes backwards in time. */
export const applySubscription = internalMutation({
  args: { wsId: v.string(), snap: snapshotValidator },
  handler: async (ctx, { wsId, snap }) => {
    const ws = await workspaceByCid(ctx, wsId);
    if (!ws) return null;
    const b = ws.billing ?? {};
    const paid = PAID_STATUSES.has(snap.status);
    const sameSub = b.subscriptionId === snap.subscriptionId;
    if (sameSub && (b.modifiedAt ?? 0) > snap.modifiedAt) return null; // an older event arriving late
    // Another subscription for the same workspace (e.g. an old cancelled one) never replaces a live one.
    if (!sameSub && b.subscriptionId && PAID_STATUSES.has(b.status ?? "") && !paid) return null;
    const p = planOfProduct(await loadCatalog(ctx), snap.productId);
    const billing = {
      ...b,
      customerId: snap.customerId ?? b.customerId,
      subscriptionId: snap.subscriptionId,
      productId: snap.productId,
      plan: p?.plan,
      interval: p?.interval,
      status: snap.status,
      seats: snap.seats ?? undefined,
      currentPeriodEnd: snap.currentPeriodEnd ?? undefined,
      cancelAtPeriodEnd: snap.cancelAtPeriodEnd,
      trialEnd: snap.trialEnd ?? undefined,
      trialUsed: !!b.trialUsed || snap.trialEnd !== null || snap.status === "trialing",
      pendingProductId: snap.pendingProductId ?? undefined,
      modifiedAt: snap.modifiedAt,
    };
    const nextPlan = paid && p ? p.plan : undefined;
    await ctx.db.patch(ws._id, { billing, plan: nextPlan });
    if ((ws.plan ?? "free") !== (nextPlan ?? "free")) await audit(ctx, { wsId, actorId: null, action: "plan.changed", source: "billing", meta: { from: ws.plan ?? "free", to: nextPlan ?? "free" } });
    // Seats drifted (members changed while a checkout was open, or a sync failed): fix them.
    if (paid && snap.seats !== null && snap.seats !== Math.max(1, await seatCount(ctx, wsId)) && !(b.seatSyncAt && b.seatSyncAt > Date.now())) {
      const at = Date.now() + 5_000;
      await ctx.db.patch(ws._id, { billing: { ...billing, seatSyncAt: at } });
      await ctx.scheduler.runAt(at, internal.billing.syncSeats, { wsId });
    }
    return null;
  },
});

/** Adds (or, for a refund, removes) top-up credits once per key. Returns whether anything changed. */
export const creditOrder = internalMutation({
  args: { key: v.string(), wsId: v.string(), credits: v.number() },
  handler: async (ctx, { key, wsId, credits }) => {
    const seen = await ctx.db.query("billingEvents").withIndex("by_key", (q) => q.eq("key", key)).unique();
    if (seen) return false;
    const ws = await workspaceByCid(ctx, wsId);
    if (!ws) return false;
    await ctx.db.insert("billingEvents", { key, wsId, at: Date.now() });
    await ctx.db.patch(ws._id, { aiTopupCredits: Math.max(0, (ws.aiTopupCredits ?? 0) + credits) });
    return true;
  },
});

/** The subscription and the seats it should have; clears the pending-sync marker. */
export const takeSeatSync = internalMutation({
  args: { wsId: v.string() },
  handler: async (ctx, { wsId }) => {
    const ws = await workspaceByCid(ctx, wsId);
    const b = ws?.billing;
    if (!ws || !b) return null;
    await ctx.db.patch(ws._id, { billing: { ...b, seatSyncAt: undefined } });
    if (!b.subscriptionId || !PAID_STATUSES.has(b.status ?? "")) return null;
    return { subscriptionId: b.subscriptionId, seats: b.seats ?? null, want: Math.max(1, await seatCount(ctx, wsId)) };
  },
});

/** Brings the subscription's seats in line with the members: added seats bill now, removed ones credit the next invoice. */
export const syncSeats = internalAction({
  args: { wsId: v.string() },
  handler: async (ctx, { wsId }): Promise<null> => {
    const s = await ctx.runMutation(internal.billing.takeSeatSync, { wsId });
    if (!s || s.seats === s.want) return null;
    try {
      const raw = await polar("PATCH", `/v1/subscriptions/${s.subscriptionId}`, {
        seats: s.want,
        proration_behavior: s.want > (s.seats ?? 0) ? "invoice" : "prorate",
      });
      await apply(ctx, wsId, raw);
    } catch (e) {
      // Busy with another change: try again shortly. Anything else is logged and retried by the daily check.
      if (e instanceof PolarError && e.status === 409) await ctx.scheduler.runAfter(60_000, internal.billing.syncSeats, { wsId });
      else console.error(`Seat sync for ${wsId} failed:`, e instanceof Error ? e.message : e);
    }
    return null;
  },
});

/** Ends a deleted workspace's subscription now. */
export const revoke = internalAction({
  args: { subscriptionId: v.string() },
  handler: async (ctx, { subscriptionId }): Promise<null> => {
    try {
      // Polar answers with the ended subscription: apply it now rather than waiting for the webhook.
      const raw = await polar("PATCH", `/v1/subscriptions/${subscriptionId}`, { revoke: true });
      const snap = snapshotOf(raw);
      if (snap?.metadataWsId) await ctx.runMutation(internal.billing.applySubscription, { wsId: snap.metadataWsId, snap });
    } catch (e) {
      console.error(`Couldn't revoke subscription ${subscriptionId}:`, e instanceof Error ? e.message : e);
    }
    return null;
  },
});

/** Workspaces whose billing should be checked against Polar: a period has ended, or seats may be off. */
export const dueForCheck = internalQuery({
  args: { now: v.number() },
  handler: async (ctx, { now }) => {
    const out: { wsId: string; customerId: string }[] = [];
    for await (const ws of ctx.db.query("workspaces")) {
      const b = ws.billing;
      if (!b?.customerId || !b.subscriptionId) continue;
      const lapsed = b.currentPeriodEnd !== undefined && b.currentPeriodEnd < now;
      if (lapsed || PAID_STATUSES.has(b.status ?? "")) out.push({ wsId: ws.cid, customerId: b.customerId });
      if (out.length >= 500) break;
    }
    return out;
  },
});

/** Daily safety net for missed webhooks: re-reads each paying workspace's subscription. */
export const reconcile = internalAction({
  args: {},
  handler: async (ctx): Promise<null> => {
    const catalog: Catalog = await ctx.runQuery(internal.billing.catalog, {});
    if (!billingReady(catalog)) return null;
    const due = await ctx.runQuery(internal.billing.dueForCheck, { now: Date.now() });
    for (const { wsId, customerId } of due) {
      try {
        await syncFromPolar(ctx, wsId, customerId, catalog);
      } catch (e) {
        console.error(`Billing check for ${wsId} failed:`, e instanceof Error ? e.message : e);
      }
    }
    return null;
  },
});

/* ───────── webhooks ───────── */

/** Polar's signed webhook: subscription changes and paid or refunded top-up orders. */
export const webhook = httpAction(async (ctx, req) => {
  const secret = env.POLAR_WEBHOOK_SECRET;
  if (!secret) return new Response("Billing isn't configured.", { status: 503 });
  const body = await req.text();
  if (!(await verifyWebhook(secret, req.headers, body))) return new Response("Invalid signature.", { status: 403 });
  let event: unknown;
  try {
    event = JSON.parse(body);
  } catch {
    return new Response("Invalid JSON.", { status: 400 });
  }
  const type = (event as { type?: unknown })?.type;
  const data = (event as { data?: unknown })?.data;
  if (typeof type !== "string" || !data || typeof data !== "object") return new Response("Unexpected payload.", { status: 400 });

  if (type.startsWith("subscription.")) {
    const snap = snapshotOf(data);
    if (snap?.metadataWsId) await ctx.runMutation(internal.billing.applySubscription, { wsId: snap.metadataWsId, snap });
  } else if (type === "order.paid" || type === "order.refunded") {
    const o = data as Record<string, unknown>;
    const meta = (o.metadata ?? {}) as Record<string, unknown>;
    const catalog: Catalog = await ctx.runQuery(internal.billing.catalog, {});
    const credits = packCredits(catalog, o.product_id);
    if (meta.kind === "topup" && typeof meta.wsId === "string" && credits) {
      if (type === "order.paid") {
        const key = typeof o.checkout_id === "string" ? `checkout:${o.checkout_id}` : `order:${String(o.id)}`;
        await ctx.runMutation(internal.billing.creditOrder, { key, wsId: meta.wsId, credits });
      } else {
        // A full refund takes the pack's credits back (what's left of them). Partial refunds keep them.
        // Polar's refunded_amount excludes tax, so compare it with the pre-tax net_amount.
        const total = typeof o.net_amount === "number" ? o.net_amount : typeof o.total_amount === "number" ? o.total_amount : 0;
        const refunded = typeof o.refunded_amount === "number" ? o.refunded_amount : 0;
        if (total > 0 && refunded >= total) await ctx.runMutation(internal.billing.creditOrder, { key: `refund:${String(o.id)}`, wsId: meta.wsId, credits: -credits });
      }
    }
  }
  return new Response(null, { status: 202 });
});
