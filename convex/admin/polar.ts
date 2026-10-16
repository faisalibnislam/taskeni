import { ConvexError, v } from "convex/values";
import { action, env, internalQuery, query, type ActionCtx } from "../_generated/server";
import { internal } from "../_generated/api";
import { requireAdmin } from "../lib/admin";
import { loadCatalog, productInfo, type Catalog } from "../lib/catalog";
import { polar, PolarError, snapshotOf } from "../lib/polar";

/*
 * Admin → Billing: subscriptions, orders and refunds, discount codes and customers, read live from
 * Polar (nothing here is stored in Convex). Every action checks the caller is an admin first
 * (internal.admin.catalog.check) and every change is written to the audit log
 * (internal.admin.catalog.logAction) after Polar accepts it.
 *
 * Polar API (version 2026-10): lists take `page` (from 1) and `limit` (max 100) and answer
 * `{ items, pagination: { total_count, max_page } }`; array filters repeat the query key.
 */

const PAGE_SIZE = 25;
const LIVE_STATUSES = ["trialing", "active", "past_due"];
const REFUND_REASONS = ["duplicate", "fraudulent", "customer_request", "service_disruption", "satisfaction_guarantee", "other"] as const;

type Raw = Record<string, unknown>;
type ListPage<T> = { items: T[]; page: number; maxPage: number; total: number };

const str = (x: unknown) => (typeof x === "string" && x ? x : null);
const num = (x: unknown) => (typeof x === "number" && Number.isFinite(x) ? x : null);
const ms = (x: unknown) => (typeof x === "string" && x ? Date.parse(x) || null : null);
const obj = (x: unknown): Raw => (x && typeof x === "object" && !Array.isArray(x) ? (x as Raw) : {});
const usd = (cents: number) => `$${(cents / 100).toFixed(2)}`;

function qs(params: Record<string, string | number | boolean | string[] | null | undefined>) {
  const out = new URLSearchParams();
  for (const [k, val] of Object.entries(params)) {
    if (val === null || val === undefined || val === "") continue;
    if (Array.isArray(val)) for (const x of val) out.append(k, x);
    else out.append(k, String(val));
  }
  return out.toString();
}

/** Polar's own message as the error the admin sees. */
function fail(e: unknown): never {
  if (e instanceof ConvexError) throw e;
  if (e instanceof PolarError) throw new ConvexError(e.status === 404 ? "Polar: not found." : e.message);
  throw e;
}

function pageArg(page: number | undefined) {
  const p = page ?? 1;
  if (!Number.isInteger(p) || p < 1 || p > 10_000) throw new ConvexError("That page doesn't exist.");
  return p;
}

const uuid = (id: string, what: string) => {
  if (!/^[0-9a-f-]{36}$/i.test(id)) throw new ConvexError(`That isn't a Polar ${what} id.`);
  return id;
};

async function admin(ctx: ActionCtx) {
  await ctx.runQuery(internal.admin.catalog.check, {});
}

async function log(ctx: ActionCtx, action: string, detail: string, target?: string) {
  await ctx.runMutation(internal.admin.catalog.logAction, { action, detail, ...(target ? { target } : {}) });
}

function pageOf<T>(raw: Raw, items: T[], page: number): ListPage<T> {
  const p = obj(raw.pagination);
  return { items, page, maxPage: num(p.max_page) ?? 1, total: num(p.total_count) ?? items.length };
}

/** What a product sells, in words: "Pro · yearly", "5,000 Keni AI credits", or Polar's product name. */
function productLabel(catalog: Catalog, productId: string | null, name: unknown) {
  const info = productInfo(catalog, productId);
  if (info?.kind === "plan") return `${info.plan === "pro" ? "Pro" : "Business"} · ${info.interval === "year" ? "yearly" : "monthly"}`;
  if (info?.kind === "pack") return `${info.credits.toLocaleString("en-US")} Keni AI credits`;
  return str(name) ?? (productId ? "Unknown product" : "—");
}

/* ───────── lookups ───────── */

/** Workspace names for the cids on a page (null when the workspace no longer exists). */
export const workspaceNames = internalQuery({
  args: { cids: v.array(v.string()) },
  handler: async (ctx, { cids }) => {
    const out: Record<string, string | null> = {};
    for (const cid of [...new Set(cids)].slice(0, 200)) {
      const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", cid)).unique();
      out[cid] = ws?.name ?? null;
    }
    return out;
  },
});

async function names(ctx: ActionCtx, cids: (string | null)[]) {
  const list = cids.filter((c): c is string => !!c);
  if (!list.length) return {} as Record<string, string | null>;
  return await ctx.runQuery(internal.admin.polar.workspaceNames, { cids: list });
}

/** Whether Polar is connected, and the products the price list sells (for filters and discounts). */
export const info = query({
  args: {},
  handler: async (ctx) => {
    await requireAdmin(ctx);
    const c = await loadCatalog(ctx);
    const products: { id: string; label: string; kind: "plan" | "pack"; active: boolean }[] = [];
    for (const p of Object.values(c.plans)) {
      const name = p.key === "pro" ? "Pro" : "Business";
      if (p.polarMonth) products.push({ id: p.polarMonth, label: `${name} · monthly`, kind: "plan", active: true });
      if (p.polarYear) products.push({ id: p.polarYear, label: `${name} · yearly`, kind: "plan", active: true });
    }
    for (const p of c.packs) if (p.polarProduct) products.push({ id: p.polarProduct, label: `${p.credits.toLocaleString("en-US")} Keni AI credits`, kind: "pack", active: p.active });
    return { configured: !!env.POLAR_ACCESS_TOKEN, sandbox: env.POLAR_SERVER === "sandbox", products };
  },
});

/* ───────── subscriptions ───────── */

function subscriptionRow(s: Raw, catalog: Catalog, wsNames: Record<string, string | null>) {
  const customer = obj(s.customer);
  const product = obj(s.product);
  const meta = obj(s.metadata);
  const pending = obj(s.pending_update);
  const discount = obj(s.discount);
  const productId = str(s.product_id) ?? str(product.id);
  const info = productInfo(catalog, productId);
  const wsId = str(meta.wsId);
  const pendingProductId = str(pending.product_id);
  return {
    id: String(s.id),
    status: str(s.status) ?? "unknown",
    wsId,
    wsName: wsId ? (wsNames[wsId] ?? null) : null,
    customerId: str(s.customer_id) ?? str(customer.id),
    customerEmail: str(customer.email),
    customerName: str(customer.name),
    externalCustomerId: str(customer.external_id),
    productId,
    productLabel: productLabel(catalog, productId, product.name),
    plan: info?.kind === "plan" ? info.plan : null,
    interval: info?.kind === "plan" ? info.interval : (str(s.recurring_interval) ?? null),
    seats: num(s.seats),
    amount: num(s.amount),
    currency: str(s.currency) ?? "usd",
    createdAt: ms(s.created_at),
    startedAt: ms(s.started_at),
    currentPeriodStart: ms(s.current_period_start),
    currentPeriodEnd: ms(s.current_period_end),
    trialEnd: ms(s.trial_end),
    cancelAtPeriodEnd: s.cancel_at_period_end === true,
    canceledAt: ms(s.canceled_at),
    endsAt: ms(s.ends_at),
    endedAt: ms(s.ended_at),
    cancellationReason: str(s.customer_cancellation_reason),
    cancellationComment: str(s.customer_cancellation_comment),
    discountCode: str(discount.code) ?? str(discount.name),
    pendingLabel: pendingProductId || num(pending.seats) !== null
      ? [pendingProductId ? productLabel(catalog, pendingProductId, null) : null, num(pending.seats) !== null ? `${num(pending.seats)} seats` : null].filter(Boolean).join(", ") + (ms(pending.applies_at) ? ` from ${new Date(ms(pending.applies_at)!).toISOString().slice(0, 10)}` : "")
      : null,
    metadata: JSON.stringify(meta),
  };
}
export type SubscriptionRow = ReturnType<typeof subscriptionRow>;

export const listSubscriptions = action({
  args: {
    page: v.optional(v.number()),
    status: v.optional(v.string()),
    productId: v.optional(v.string()),
    customerId: v.optional(v.string()),
  },
  handler: async (ctx, a): Promise<ListPage<SubscriptionRow>> => {
    await admin(ctx);
    const page = pageArg(a.page);
    const status = a.status === "live" ? LIVE_STATUSES : a.status ? [a.status] : undefined;
    try {
      const raw = await polar<Raw>("GET", `/v1/subscriptions/?${qs({ page, limit: PAGE_SIZE, sorting: ["-started_at"], status, product_id: a.productId, customer_id: a.customerId })}`);
      const items = (Array.isArray(raw.items) ? raw.items : []).map(obj);
      const catalog: Catalog = await ctx.runQuery(internal.billing.catalog, {});
      const wsNames = await names(ctx, items.map((s) => str(obj(s.metadata).wsId)));
      return pageOf(raw, items.map((s) => subscriptionRow(s, catalog, wsNames)), page);
    } catch (e) {
      fail(e);
    }
  },
});

export const getSubscription = action({
  args: { id: v.string() },
  handler: async (ctx, { id }): Promise<SubscriptionRow> => {
    await admin(ctx);
    try {
      const s = await polar<Raw>("GET", `/v1/subscriptions/${uuid(id, "subscription")}`);
      const catalog: Catalog = await ctx.runQuery(internal.billing.catalog, {});
      return subscriptionRow(s, catalog, await names(ctx, [str(obj(s.metadata).wsId)]));
    } catch (e) {
      fail(e);
    }
  },
});

/** Stores Polar's answer on the workspace the subscription belongs to (if any). Returns that workspace. */
async function applyToTaskeni(ctx: ActionCtx, raw: unknown) {
  const snap = snapshotOf(raw);
  if (!snap?.metadataWsId) return null;
  await ctx.runMutation(internal.billing.applySubscription, { wsId: snap.metadataWsId, snap });
  return snap.metadataWsId;
}

/** Cancel at the end of the period, or undo that. */
export const setSubscriptionCancel = action({
  args: { id: v.string(), cancel: v.boolean() },
  handler: async (ctx, { id, cancel }): Promise<SubscriptionRow> => {
    await admin(ctx);
    try {
      const raw = await polar<Raw>("PATCH", `/v1/subscriptions/${uuid(id, "subscription")}`, { cancel_at_period_end: cancel });
      const wsId = await applyToTaskeni(ctx, raw);
      await log(ctx, cancel ? "polar.subscription.cancel" : "polar.subscription.uncancel", `${cancel ? "Set to cancel at period end" : "Undid cancel at period end"}: subscription ${id}`, wsId ?? id);
      const catalog: Catalog = await ctx.runQuery(internal.billing.catalog, {});
      return subscriptionRow(raw, catalog, await names(ctx, [wsId]));
    } catch (e) {
      fail(e);
    }
  },
});

/** Ends the subscription now (no refund; the workspace goes back to Free). */
export const revokeSubscription = action({
  args: { id: v.string() },
  handler: async (ctx, { id }): Promise<SubscriptionRow> => {
    await admin(ctx);
    try {
      const raw = await polar<Raw>("PATCH", `/v1/subscriptions/${uuid(id, "subscription")}`, { revoke: true });
      const wsId = await applyToTaskeni(ctx, raw);
      await log(ctx, "polar.subscription.revoke", `Revoked subscription ${id} now`, wsId ?? id);
      const catalog: Catalog = await ctx.runQuery(internal.billing.catalog, {});
      return subscriptionRow(raw, catalog, await names(ctx, [wsId]));
    } catch (e) {
      fail(e);
    }
  },
});

/** Reads the subscription from Polar and stores it on its workspace (for a missed webhook). */
export const resyncSubscription = action({
  args: { id: v.string() },
  handler: async (ctx, { id }): Promise<{ wsId: string | null }> => {
    await admin(ctx);
    try {
      const raw = await polar<Raw>("GET", `/v1/subscriptions/${uuid(id, "subscription")}`);
      const wsId = await applyToTaskeni(ctx, raw);
      if (!wsId) throw new ConvexError("This subscription isn't tied to a Taskeni workspace (no wsId in its metadata).");
      await log(ctx, "polar.subscription.resync", `Re-synced subscription ${id} (${str(obj(raw).status) ?? "unknown"}) to the workspace`, wsId);
      return { wsId };
    } catch (e) {
      fail(e);
    }
  },
});

/* ───────── orders and refunds ───────── */

function orderRow(o: Raw, catalog: Catalog, wsNames: Record<string, string | null>) {
  const customer = obj(o.customer);
  const product = obj(o.product);
  const meta = obj(o.metadata);
  const subMeta = obj(obj(o.subscription).metadata);
  const discount = obj(o.discount);
  const productId = str(o.product_id) ?? str(product.id);
  const info = productInfo(catalog, productId);
  const wsId = str(meta.wsId) ?? str(subMeta.wsId);
  return {
    id: String(o.id),
    createdAt: ms(o.created_at),
    status: str(o.status) ?? "unknown",
    paid: o.paid === true,
    billingReason: str(o.billing_reason),
    customerId: str(o.customer_id) ?? str(customer.id),
    customerEmail: str(customer.email),
    customerName: str(customer.name),
    externalCustomerId: str(customer.external_id),
    productId,
    productLabel: productLabel(catalog, productId, product.name ?? o.description),
    kind: info?.kind ?? (o.subscription_id ? "plan" : null),
    subtotalAmount: num(o.subtotal_amount) ?? 0,
    discountAmount: num(o.discount_amount) ?? 0,
    netAmount: num(o.net_amount) ?? 0,
    taxAmount: num(o.tax_amount) ?? 0,
    totalAmount: num(o.total_amount) ?? 0,
    refundedAmount: num(o.refunded_amount) ?? 0,
    refundedTaxAmount: num(o.refunded_tax_amount) ?? 0,
    refundableAmount: num(o.refundable_amount),
    refundableTaxAmount: num(o.refundable_tax_amount),
    currency: str(o.currency) ?? "usd",
    seats: num(o.seats),
    wsId,
    wsName: wsId ? (wsNames[wsId] ?? null) : null,
    subscriptionId: str(o.subscription_id),
    invoiceNumber: str(o.invoice_number),
    receiptNumber: str(o.receipt_number),
    invoiceReady: o.is_invoice_generated === true,
    discountCode: str(discount.code) ?? str(discount.name),
    pack: str(meta.pack),
  };
}
export type OrderRow = ReturnType<typeof orderRow>;

export const listOrders = action({
  args: {
    page: v.optional(v.number()),
    kind: v.optional(v.union(v.literal("plan"), v.literal("pack"))),
    email: v.optional(v.string()),
    customerId: v.optional(v.string()),
    subscriptionId: v.optional(v.string()),
  },
  handler: async (ctx, a): Promise<ListPage<OrderRow>> => {
    await admin(ctx);
    const page = pageArg(a.page);
    try {
      // Orders can't be searched by email: find the matching customers first.
      let customerIds: string[] | undefined = a.customerId ? [a.customerId] : undefined;
      const email = a.email?.trim();
      if (email && !a.customerId) {
        const found = await polar<Raw>("GET", `/v1/customers/?${qs({ query: email, limit: 50 })}`);
        customerIds = (Array.isArray(found.items) ? found.items : []).map((c) => String(obj(c).id));
        if (!customerIds.length) return { items: [], page: 1, maxPage: 1, total: 0 };
      }
      const raw = await polar<Raw>(
        "GET",
        `/v1/orders/?${qs({
          page,
          limit: PAGE_SIZE,
          sorting: ["-created_at"],
          product_billing_type: a.kind === "plan" ? "recurring" : a.kind === "pack" ? "one_time" : undefined,
          customer_id: customerIds,
          subscription_id: a.subscriptionId,
        })}`,
      );
      const items = (Array.isArray(raw.items) ? raw.items : []).map(obj);
      const catalog: Catalog = await ctx.runQuery(internal.billing.catalog, {});
      const wsNames = await names(ctx, items.map((o) => str(obj(o.metadata).wsId) ?? str(obj(obj(o.subscription).metadata).wsId)));
      return pageOf(raw, items.map((o) => orderRow(o, catalog, wsNames)), page);
    } catch (e) {
      fail(e);
    }
  },
});

function refundRow(r: Raw) {
  return {
    id: String(r.id),
    createdAt: ms(r.created_at),
    status: str(r.status) ?? "unknown",
    reason: str(r.reason),
    amount: num(r.amount) ?? 0,
    taxAmount: num(r.tax_amount) ?? 0,
    currency: str(r.currency) ?? "usd",
    revokeBenefits: r.revoke_benefits === true,
    disputed: !!r.dispute,
  };
}

/** One order with its line items and refunds. */
export const getOrder = action({
  args: { id: v.string() },
  handler: async (ctx, { id }) => {
    await admin(ctx);
    try {
      const o = await polar<Raw>("GET", `/v1/orders/${uuid(id, "order")}`);
      const refunds = await polar<Raw>("GET", `/v1/refunds/?${qs({ order_id: id, limit: 100, sorting: ["-created_at"] })}`);
      const catalog: Catalog = await ctx.runQuery(internal.billing.catalog, {});
      const row = orderRow(o, catalog, await names(ctx, [str(obj(o.metadata).wsId) ?? str(obj(obj(o.subscription).metadata).wsId)]));
      return {
        ...row,
        billingName: str(o.billing_name),
        items: (Array.isArray(o.items) ? o.items : []).map(obj).map((i, n) => ({
          id: str(i.id) ?? String(n),
          label: str(i.label) ?? "—",
          amount: num(i.amount) ?? 0,
          taxAmount: num(i.tax_amount) ?? 0,
          proration: i.proration === true,
        })),
        refunds: (Array.isArray(refunds.items) ? refunds.items : []).map(obj).map(refundRow),
      };
    } catch (e) {
      fail(e);
    }
  },
});

/** The order's invoice PDF link (once Polar has generated it). */
export const orderInvoice = action({
  args: { id: v.string() },
  handler: async (ctx, { id }): Promise<{ url: string }> => {
    await admin(ctx);
    try {
      const r = await polar<Raw>("GET", `/v1/orders/${uuid(id, "order")}/invoice`);
      const url = str(r.url);
      if (!url) throw new ConvexError("Polar hasn't made an invoice for this order yet.");
      return { url };
    } catch (e) {
      if (e instanceof PolarError && e.status === 404) throw new ConvexError("Polar hasn't made an invoice for this order yet.");
      fail(e);
    }
  },
});

/**
 * Refunds part or all of an order (amount in cents, before tax; Polar refunds the matching tax).
 * A full refund of a credit-pack order takes the credits back through the order.refunded webhook;
 * refunding a plan order leaves the subscription running.
 */
export const refundOrder = action({
  args: {
    orderId: v.string(),
    amount: v.number(),
    reason: v.union(...REFUND_REASONS.map((r) => v.literal(r))),
    comment: v.optional(v.string()),
  },
  handler: async (ctx, a) => {
    await admin(ctx);
    const orderId = uuid(a.orderId, "order");
    if (!Number.isInteger(a.amount) || a.amount < 1) throw new ConvexError("Enter an amount of at least $0.01.");
    const comment = a.comment?.trim().slice(0, 500) || undefined;
    try {
      const o = await polar<Raw>("GET", `/v1/orders/${orderId}`);
      const refundable = num(o.refundable_amount) ?? Math.max(0, (num(o.net_amount) ?? 0) - (num(o.refunded_amount) ?? 0));
      if (refundable <= 0) throw new ConvexError("This order has nothing left to refund.");
      if (a.amount > refundable) throw new ConvexError(`At most ${usd(refundable)} can be refunded on this order.`);
      const r = await polar<Raw>("POST", "/v1/refunds/", { order_id: orderId, amount: a.amount, reason: a.reason, ...(comment ? { comment } : {}) });
      const customer = obj(o.customer);
      const catalog: Catalog = await ctx.runQuery(internal.billing.catalog, {});
      const product = productLabel(catalog, str(o.product_id), obj(o.product).name);
      const wsId = str(obj(o.metadata).wsId) ?? str(obj(obj(o.subscription).metadata).wsId);
      await log(
        ctx,
        "polar.refund",
        `Refunded ${usd(a.amount)}${a.amount === refundable ? " (full)" : ` of ${usd(refundable)}`} on order ${orderId} (${product}${str(customer.email) ? `, ${str(customer.email)}` : ""}), reason ${a.reason}${comment ? `: ${comment}` : ""}`,
        wsId ?? orderId,
      );
      return refundRow(r);
    } catch (e) {
      fail(e);
    }
  },
});

/* ───────── discount codes ───────── */

function discountRow(d: Raw) {
  const amounts = obj(d.amounts);
  return {
    id: String(d.id),
    name: str(d.name) ?? "—",
    code: str(d.code),
    type: str(d.type) === "fixed" ? ("fixed" as const) : ("percentage" as const),
    basisPoints: num(d.basis_points),
    amount: num(amounts.usd) ?? num(d.amount),
    currency: str(d.currency) ?? "usd",
    duration: str(d.duration) ?? "once",
    durationInMonths: num(d.duration_in_months),
    redemptions: num(d.redemptions_count) ?? 0,
    maxRedemptions: num(d.max_redemptions),
    startsAt: ms(d.starts_at),
    endsAt: ms(d.ends_at),
    createdAt: ms(d.created_at),
    products: (Array.isArray(d.products) ? d.products : []).map(obj).map((p) => ({ id: String(p.id), name: str(p.name) ?? "Product" })),
  };
}
export type DiscountRow = ReturnType<typeof discountRow>;

export const listDiscounts = action({
  args: { page: v.optional(v.number()), query: v.optional(v.string()) },
  handler: async (ctx, a): Promise<ListPage<DiscountRow>> => {
    await admin(ctx);
    const page = pageArg(a.page);
    try {
      const raw = await polar<Raw>("GET", `/v1/discounts/?${qs({ page, limit: PAGE_SIZE, sorting: ["-created_at"], query: a.query?.trim() })}`);
      return pageOf(raw, (Array.isArray(raw.items) ? raw.items : []).map(obj).map(discountRow), page);
    } catch (e) {
      fail(e);
    }
  },
});

/**
 * A discount: `percent` (e.g. 25 or 12.5, sent as basis points) or `amountCents` off in USD, once,
 * forever or for `months` months. Without a code it can only be applied through the API.
 */
export const createDiscount = action({
  args: {
    name: v.string(),
    code: v.optional(v.string()),
    type: v.union(v.literal("percentage"), v.literal("fixed")),
    percent: v.optional(v.number()),
    amountCents: v.optional(v.number()),
    duration: v.union(v.literal("once"), v.literal("forever"), v.literal("repeating")),
    months: v.optional(v.number()),
    maxRedemptions: v.optional(v.number()),
    startsAt: v.optional(v.number()),
    endsAt: v.optional(v.number()),
    products: v.optional(v.array(v.string())),
  },
  handler: async (ctx, a): Promise<DiscountRow> => {
    await admin(ctx);
    const name = a.name.trim();
    if (!name || name.length > 200) throw new ConvexError("Give the discount a name (up to 200 characters).");
    const code = a.code?.trim().toUpperCase() || undefined;
    if (code && !/^[A-Z0-9]{3,64}$/.test(code)) throw new ConvexError("A code is 3 to 64 letters and digits, no spaces or symbols.");
    const body: Record<string, unknown> = { name, duration: a.duration, type: a.type, ...(code ? { code } : {}) };
    let what: string;
    if (a.type === "percentage") {
      const bp = Math.round((a.percent ?? 0) * 100);
      if (!Number.isFinite(a.percent) || bp < 1 || bp > 10_000) throw new ConvexError("A percentage is between 0.01% and 100%.");
      body.basis_points = bp;
      what = `${bp / 100}% off`;
    } else {
      const cents = a.amountCents ?? 0;
      if (!Number.isInteger(cents) || cents < 1 || cents > 100_000_00) throw new ConvexError("A fixed discount is between $0.01 and $100,000.");
      body.amounts = { usd: cents };
      what = `${usd(cents)} off`;
    }
    if (a.duration === "repeating") {
      if (!Number.isInteger(a.months) || a.months! < 1 || a.months! > 999) throw new ConvexError("Repeating discounts last 1 to 999 months.");
      body.duration_in_months = a.months;
    }
    if (a.maxRedemptions !== undefined) {
      if (!Number.isInteger(a.maxRedemptions) || a.maxRedemptions < 1) throw new ConvexError("Maximum redemptions is a whole number of at least 1.");
      body.max_redemptions = a.maxRedemptions;
    }
    if (a.startsAt !== undefined) body.starts_at = new Date(a.startsAt).toISOString();
    if (a.endsAt !== undefined) body.ends_at = new Date(a.endsAt).toISOString();
    if (a.startsAt !== undefined && a.endsAt !== undefined && a.endsAt <= a.startsAt) throw new ConvexError("The end date must be after the start date.");
    let productNames: string[] = [];
    if (a.products?.length) {
      const catalog: Catalog = await ctx.runQuery(internal.billing.catalog, {});
      const unknown = a.products.filter((id) => !productInfo(catalog, id));
      if (unknown.length) throw new ConvexError("Only products from the price list can be chosen.");
      body.products = [...new Set(a.products)];
      productNames = a.products.map((id) => productLabel(catalog, id, null));
    }
    try {
      const d = await polar<Raw>("POST", "/v1/discounts/", body);
      const row = discountRow(d);
      await log(
        ctx,
        "polar.discount.create",
        `Created discount "${name}"${code ? ` (code ${code})` : " (no code)"}: ${what}, ${a.duration === "repeating" ? `for ${a.months} months` : a.duration}${a.maxRedemptions ? `, max ${a.maxRedemptions} uses` : ""}${productNames.length ? `, only ${productNames.join(", ")}` : ""}`,
        row.id,
      );
      return row;
    } catch (e) {
      fail(e);
    }
  },
});

export const deleteDiscount = action({
  args: { id: v.string() },
  handler: async (ctx, { id }): Promise<null> => {
    await admin(ctx);
    try {
      const d = discountRow(await polar<Raw>("GET", `/v1/discounts/${uuid(id, "discount")}`));
      await polar("DELETE", `/v1/discounts/${id}`);
      await log(ctx, "polar.discount.delete", `Deleted discount "${d.name}"${d.code ? ` (code ${d.code})` : ""}, used ${d.redemptions} times`, id);
      return null;
    } catch (e) {
      fail(e);
    }
  },
});

/* ───────── customers ───────── */

function customerRow(c: Raw, activeSubs: number | null) {
  const addr = obj(c.billing_address);
  return {
    id: String(c.id),
    email: str(c.email),
    name: str(c.name),
    externalId: str(c.external_id),
    createdAt: ms(c.created_at),
    deletedAt: ms(c.deleted_at),
    emailVerified: c.email_verified === true,
    billingName: str(c.billing_name),
    country: str(addr.country),
    activeSubs,
  };
}
export type CustomerRow = ReturnType<typeof customerRow>;

/** Live (trialing, active, past due) subscriptions per customer, in one call. */
async function liveCounts(customerIds: string[]) {
  const counts: Record<string, number> = {};
  if (!customerIds.length) return counts;
  const raw = await polar<Raw>("GET", `/v1/subscriptions/?${qs({ customer_id: customerIds, status: LIVE_STATUSES, limit: 100 })}`);
  for (const s of Array.isArray(raw.items) ? raw.items : []) {
    const id = str(obj(s).customer_id);
    if (id) counts[id] = (counts[id] ?? 0) + 1;
  }
  return counts;
}

export const listCustomers = action({
  args: { page: v.optional(v.number()), query: v.optional(v.string()) },
  handler: async (ctx, a): Promise<ListPage<CustomerRow>> => {
    await admin(ctx);
    const page = pageArg(a.page);
    try {
      const raw = await polar<Raw>("GET", `/v1/customers/?${qs({ page, limit: PAGE_SIZE, sorting: ["-created_at"], query: a.query?.trim() })}`);
      const items = (Array.isArray(raw.items) ? raw.items : []).map(obj);
      const counts = await liveCounts(items.map((c) => String(c.id)));
      return pageOf(raw, items.map((c) => customerRow(c, counts[String(c.id)] ?? 0)), page);
    } catch (e) {
      fail(e);
    }
  },
});

export const getCustomer = action({
  args: { id: v.string() },
  handler: async (ctx, { id }): Promise<CustomerRow> => {
    await admin(ctx);
    try {
      const c = await polar<Raw>("GET", `/v1/customers/${uuid(id, "customer")}`);
      const counts = await liveCounts([id]);
      return customerRow(c, counts[id] ?? 0);
    } catch (e) {
      fail(e);
    }
  },
});

/** A customer-portal link signed in as this customer (to see what they see). Logged. */
export const customerPortal = action({
  args: { customerId: v.string() },
  handler: async (ctx, { customerId }): Promise<{ url: string }> => {
    await admin(ctx);
    try {
      const s = await polar<Raw>("POST", "/v1/customer-sessions/", { customer_id: uuid(customerId, "customer") });
      const url = str(s.customer_portal_url);
      if (!url) throw new ConvexError("Polar didn't return a portal link.");
      const c = obj(s.customer);
      await log(ctx, "polar.customer.portal", `Opened the customer portal for ${str(c.email) ?? customerId}`, str(c.external_id) ?? customerId);
      return { url };
    } catch (e) {
      fail(e);
    }
  },
});
