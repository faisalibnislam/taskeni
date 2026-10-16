import { ConvexError, v } from "convex/values";
import { action, env, internalAction, internalMutation, internalQuery, mutation, query, type ActionCtx, type MutationCtx } from "../_generated/server";
import { internal } from "../_generated/api";
import { audit, requireAdmin } from "../lib/admin";
import { loadCatalog, type Catalog, type PaidPlan } from "../lib/catalog";
import { polar } from "../lib/polar";
import { costPerPaidUser, CREDIT_USD, floorPackPrice, floorPrice, markupAt, MIN_MARKUP, PLANS, topupMarkup } from "../../src/shared/plans";

/*
 * Admin → Billing → Products & prices. The live price list (convex/lib/catalog.ts) and the Polar
 * products behind it. Saving a price checks it against cost + MIN_MARKUP (src/shared/plans.ts)
 * and refuses anything lower unless the admin overrides, then pushes it to Polar: new checkouts
 * get the new price; existing subscriptions keep theirs (Polar keeps the old price for them).
 */

const round2 = (n: number) => Math.round(n * 100) / 100;
const cents = (usd: number) => Math.round(usd * 100);
const priceOk = (n: number) => Number.isFinite(n) && n > 0 && n <= 10_000 && Math.round(n * 100) === n * 100;

export const get = query({
  args: {},
  handler: async (ctx) => {
    await requireAdmin(ctx);
    const c = await loadCatalog(ctx);
    const rows = await ctx.db.query("catalog").take(100);
    const row = (key: string) => rows.find((r) => r.key === key);
    return {
      minMarkup: MIN_MARKUP,
      creditUsd: CREDIT_USD,
      polarConnected: !!env.POLAR_ACCESS_TOKEN,
      plans: (["pro", "business"] as PaidPlan[]).map((key) => {
        const p = c.plans[key];
        const plan = PLANS[key];
        return {
          ...p,
          name: plan.name,
          costPerMember: round2(costPerPaidUser(plan).total),
          floorYearly: round2(floorPrice(plan, 12)),
          floorMonthly: round2(floorPrice(plan, 1)),
          marginYearly: markupAt(plan, p.priceYearly, 12),
          marginMonthly: markupAt(plan, p.priceMonthly, 1),
          polarSyncedAt: row(key)?.polarSyncedAt ?? null,
          polarError: row(key)?.polarError ?? null,
          updatedAt: row(key)?.updatedAt ?? null,
          updatedBy: row(key)?.updatedBy ?? null,
        };
      }),
      packs: c.packs.map((p) => ({
        ...p,
        margin: topupMarkup(p),
        floor: round2(floorPackPrice(p.credits)),
        geminiCost: round2(p.credits * CREDIT_USD),
        polarSyncedAt: row(p.key)?.polarSyncedAt ?? null,
        polarError: row(p.key)?.polarError ?? null,
      })),
    };
  },
});

async function upsert(ctx: MutationCtx, key: string, kind: "plan" | "pack", fields: Record<string, unknown>, by: string) {
  const existing = await ctx.db.query("catalog").withIndex("by_key", (q) => q.eq("key", key)).unique();
  const doc = { ...fields, polarError: undefined, updatedAt: Date.now(), updatedBy: by };
  if (existing) await ctx.db.patch(existing._id, doc);
  else await ctx.db.insert("catalog", { key, kind, active: true, ...doc } as never);
}

/** A plan's prices and trial. Below cost + 30% needs `override`. Pushed to Polar right after. */
export const savePlan = mutation({
  args: { key: v.union(v.literal("pro"), v.literal("business")), priceMonthly: v.number(), priceYearly: v.number(), trialDays: v.number(), override: v.boolean() },
  handler: async (ctx, a) => {
    const admin = await requireAdmin(ctx);
    if (!priceOk(a.priceMonthly) || !priceOk(a.priceYearly)) throw new ConvexError("Prices are in dollars with at most two decimals, between $0.01 and $10,000.");
    if (!Number.isInteger(a.trialDays) || a.trialDays < 0 || a.trialDays > 60) throw new ConvexError("A trial is 0 to 60 days.");
    const plan = PLANS[a.key];
    const low = [
      markupAt(plan, a.priceYearly, 12) < MIN_MARKUP ? `yearly $${a.priceYearly} (floor $${round2(floorPrice(plan, 12))})` : null,
      markupAt(plan, a.priceMonthly, 1) < MIN_MARKUP ? `monthly $${a.priceMonthly} (floor $${round2(floorPrice(plan, 1))})` : null,
    ].filter(Boolean);
    if (low.length && !a.override) throw new ConvexError(`Below cost + ${MIN_MARKUP * 100}%: ${low.join(", ")}. Raise the price, or save with the override on purpose.`);
    const before = (await loadCatalog(ctx)).plans[a.key];
    await upsert(ctx, a.key, "plan", { priceMonthly: a.priceMonthly, priceYearly: a.priceYearly, trialDays: a.trialDays, marginOverride: low.length > 0 }, admin.email);
    await audit(ctx, admin, "catalog.plan", a.key, `${plan.name}: monthly $${before.priceMonthly} → $${a.priceMonthly}, yearly $${before.priceYearly} → $${a.priceYearly}, trial ${before.trialDays} → ${a.trialDays} days${low.length ? " (below margin, overridden)" : ""}`);
    await ctx.scheduler.runAfter(0, internal.admin.catalog.push, { key: a.key });
    return null;
  },
});

/** A credit pack: new (no key) or existing. Withdrawn packs leave the shop; bought credits stay. */
export const savePack = mutation({
  args: { key: v.optional(v.string()), credits: v.number(), priceUsd: v.number(), active: v.boolean(), override: v.boolean() },
  handler: async (ctx, a) => {
    const admin = await requireAdmin(ctx);
    if (!Number.isInteger(a.credits) || a.credits < 100 || a.credits > 1_000_000) throw new ConvexError("A pack is between 100 and 1,000,000 credits.");
    if (!priceOk(a.priceUsd)) throw new ConvexError("The price is in dollars with at most two decimals.");
    const margin = topupMarkup(a);
    if (margin < MIN_MARKUP && !a.override) throw new ConvexError(`Below cost + ${MIN_MARKUP * 100}%: the floor for ${a.credits.toLocaleString("en-US")} credits is $${round2(floorPackPrice(a.credits))}. Raise the price, or save with the override on purpose.`);
    const catalog = await loadCatalog(ctx);
    const key = a.key ?? `credits_${a.credits}`;
    const existing = catalog.packs.find((p) => p.key === key);
    if (!a.key && existing) throw new ConvexError("There's already a pack with that many credits. Edit it instead.");
    if (a.key && !existing) throw new ConvexError("That pack doesn't exist.");
    if (existing && existing.credits !== a.credits && existing.polarProduct) throw new ConvexError("A pack's credits can't change once it's on sale. Add a new pack and withdraw this one.");
    await upsert(ctx, key, "pack", { credits: a.credits, priceUsd: a.priceUsd, active: a.active, marginOverride: margin < MIN_MARKUP }, admin.email);
    await audit(ctx, admin, existing ? "catalog.pack" : "catalog.pack.add", key, `${a.credits.toLocaleString("en-US")} credits at $${a.priceUsd}${a.active ? "" : " (withdrawn)"}${margin < MIN_MARKUP ? " (below margin, overridden)" : ""}${existing ? `, was $${existing.priceUsd}${existing.active ? "" : " withdrawn"}` : ""}`);
    await ctx.scheduler.runAfter(0, internal.admin.catalog.push, { key });
    return key;
  },
});

/** Pushes every plan and pack to Polar (to retry failed pushes, or after restoring data). */
export const pushAll = action({
  args: {},
  handler: async (ctx): Promise<{ pushed: number; failed: number }> => {
    await ctx.runQuery(internal.admin.catalog.check, {});
    const catalog: Catalog = await ctx.runQuery(internal.billing.catalog, {});
    const keys = [...Object.keys(catalog.plans), ...catalog.packs.map((p) => p.key)];
    let failed = 0;
    for (const key of keys) if (!(await pushKey(ctx, key))) failed++;
    await ctx.runMutation(internal.admin.catalog.logAction, { action: "catalog.sync", detail: `Pushed ${keys.length} catalog rows to Polar, ${failed} failed` });
    return { pushed: keys.length - failed, failed };
  },
});

/** Throws unless the caller is an admin (for actions, which can't read the database). */
export const check = internalQuery({
  args: {},
  handler: async (ctx) => {
    await requireAdmin(ctx);
    return null;
  },
});

export const logAction = internalMutation({
  args: { action: v.string(), detail: v.string(), target: v.optional(v.string()) },
  handler: async (ctx, a) => {
    const admin = await requireAdmin(ctx);
    await audit(ctx, admin, a.action, a.target, a.detail);
  },
});

export const recordPush = internalMutation({
  args: { key: v.string(), kind: v.union(v.literal("plan"), v.literal("pack")), ids: v.object({ polarMonth: v.optional(v.string()), polarYear: v.optional(v.string()), polarProduct: v.optional(v.string()) }), error: v.optional(v.string()) },
  handler: async (ctx, { key, kind, ids, error }) => {
    const existing = await ctx.db.query("catalog").withIndex("by_key", (q) => q.eq("key", key)).unique();
    const fields = { ...ids, ...(error ? { polarError: error } : { polarSyncedAt: Date.now(), polarError: undefined }) };
    if (existing) await ctx.db.patch(existing._id, fields);
    else await ctx.db.insert("catalog", { key, kind, active: true, updatedAt: Date.now(), ...fields });
  },
});

/** Makes Polar match one catalog row (scheduled after every save). */
export const push = internalAction({
  args: { key: v.string() },
  handler: async (ctx, { key }): Promise<boolean> => await pushKey(ctx, key),
});

type PolarProduct = { id: string; prices?: { id: string; amount_type: string; price_amount?: number; seat_tiers?: { tiers?: { price_per_seat: number }[] } }[] };

/** Creates the Polar product if it's missing, otherwise updates its price, trial and availability. */
async function pushKey(ctx: ActionCtx, key: string): Promise<boolean> {
  if (!env.POLAR_ACCESS_TOKEN) return false;
  const c: Catalog = await ctx.runQuery(internal.billing.catalog, {});
  const isPlan = key === "pro" || key === "business";
  try {
    if (isPlan) {
      const p = c.plans[key];
      const name = PLANS[key].name;
      const ids: { polarMonth?: string; polarYear?: string } = {};
      for (const interval of ["month", "year"] as const) {
        const perSeat = cents(interval === "year" ? p.priceYearly * 12 : p.priceMonthly);
        const price = { amount_type: "seat_based", price_currency: "usd", seat_tiers: { seat_tier_type: "volume", tiers: [{ min_seats: 1, max_seats: null, price_per_seat: perSeat }] } };
        const trial = p.trialDays > 0 ? { trial_interval: "day", trial_interval_count: p.trialDays } : { trial_interval: null, trial_interval_count: null };
        const id = interval === "year" ? p.polarYear : p.polarMonth;
        if (id) {
          const cur = await polar<PolarProduct>("GET", `/v1/products/${id}`);
          const same = cur.prices?.some((x) => x.amount_type === "seat_based" && x.seat_tiers?.tiers?.[0]?.price_per_seat === perSeat);
          await polar("PATCH", `/v1/products/${id}`, { ...trial, ...(same ? {} : { prices: [price] }) });
          ids[interval === "year" ? "polarYear" : "polarMonth"] = id;
        } else {
          const created = await polar<PolarProduct>("POST", "/v1/products/", {
            name: `Taskeni ${name} (${interval === "year" ? "yearly" : "monthly"})`,
            description: `Taskeni ${name} for your workspace, billed ${interval === "year" ? "yearly" : "monthly"} per member. Guests are free.`,
            recurring_interval: interval,
            ...(p.trialDays > 0 ? trial : {}),
            prices: [price],
            metadata: { taskeni_key: `${key}_${interval}` },
          });
          ids[interval === "year" ? "polarYear" : "polarMonth"] = created.id;
        }
      }
      await ctx.runMutation(internal.admin.catalog.recordPush, { key, kind: "plan", ids });
    } else {
      const pack = c.packs.find((x) => x.key === key);
      if (!pack) return false;
      const price = { amount_type: "fixed", price_currency: "usd", price_amount: cents(pack.priceUsd) };
      let id = pack.polarProduct;
      const label = `${pack.credits.toLocaleString("en-US")} Keni AI credits`;
      const description = `${label} for your Taskeni workspace, used after the plan's monthly allowance. They don't expire.`;
      if (id) {
        const cur = await polar<PolarProduct>("GET", `/v1/products/${id}`);
        const same = cur.prices?.some((x) => x.amount_type === "fixed" && x.price_amount === price.price_amount);
        // The name and description follow too, so checkout and invoices always match the app.
        await polar("PATCH", `/v1/products/${id}`, { name: label, description, is_archived: !pack.active, ...(same ? {} : { prices: [price] }) });
      } else if (pack.active) {
        const created = await polar<PolarProduct>("POST", "/v1/products/", {
          name: label,
          description,
          prices: [price],
          metadata: { taskeni_key: key },
        });
        id = created.id;
      }
      await ctx.runMutation(internal.admin.catalog.recordPush, { key, kind: "pack", ids: id ? { polarProduct: id } : {} });
    }
    return true;
  } catch (e) {
    const message = e instanceof Error ? e.message.slice(0, 300) : "Unknown error";
    await ctx.runMutation(internal.admin.catalog.recordPush, { key, kind: isPlan ? "plan" : "pack", ids: {}, error: message });
    return false;
  }
}
