import { env, type QueryCtx } from "../_generated/server";
import { PLANS, TOPUP_PACKS, TRIAL_DAYS, type BillingInterval } from "../../src/shared/plans";

/*
 * The live price list: what each paid plan and AI credit pack costs and which Polar products sell
 * them. The admin panel edits it (convex/admin/catalog.ts); rows in `catalog` override the
 * defaults in src/shared/plans.ts, and POLAR_PRODUCTS (from scripts/polar-setup.mjs) fills in
 * product ids that haven't been saved to the table yet. Plan features and limits stay in code.
 */

export type PaidPlan = "pro" | "business";

export type CatalogPlan = {
  key: PaidPlan;
  priceMonthly: number;
  priceYearly: number;
  trialDays: number;
  polarMonth: string | null;
  polarYear: string | null;
  marginOverride: boolean;
};
export type CatalogPack = { key: string; credits: number; priceUsd: number; active: boolean; polarProduct: string | null };
export type Catalog = { plans: Record<PaidPlan, CatalogPlan>; packs: CatalogPack[] };

function envProducts(): Record<string, string> {
  try {
    const parsed: unknown = JSON.parse(env.POLAR_PRODUCTS || "{}");
    if (!parsed || typeof parsed !== "object") return {};
    return Object.fromEntries(Object.entries(parsed).filter(([, v]) => typeof v === "string")) as Record<string, string>;
  } catch {
    return {};
  }
}

export async function loadCatalog(ctx: QueryCtx): Promise<Catalog> {
  const rows = await ctx.db.query("catalog").take(100);
  const byKey = new Map(rows.map((r) => [r.key, r]));
  const ids = envProducts();
  const plan = (key: PaidPlan): CatalogPlan => {
    const r = byKey.get(key);
    return {
      key,
      priceMonthly: r?.priceMonthly ?? PLANS[key].priceMonthly!,
      priceYearly: r?.priceYearly ?? PLANS[key].priceYearly!,
      trialDays: r?.trialDays ?? (key === "pro" ? TRIAL_DAYS : 0),
      polarMonth: r?.polarMonth ?? ids[`${key}_month`] ?? null,
      polarYear: r?.polarYear ?? ids[`${key}_year`] ?? null,
      marginOverride: !!r?.marginOverride,
    };
  };
  const packs: CatalogPack[] = TOPUP_PACKS.map((p) => {
    const r = byKey.get(p.key);
    return { key: p.key, credits: r?.credits ?? p.credits, priceUsd: r?.priceUsd ?? p.priceUsd, active: r?.active ?? true, polarProduct: r?.polarProduct ?? ids[p.key] ?? null };
  });
  // Packs added in the admin panel (not in the code defaults).
  for (const r of rows) {
    if (r.kind !== "pack" || packs.some((p) => p.key === r.key)) continue;
    packs.push({ key: r.key, credits: r.credits ?? 0, priceUsd: r.priceUsd ?? 0, active: r.active, polarProduct: r.polarProduct ?? null });
  }
  packs.sort((a, b) => a.credits - b.credits);
  return { plans: { pro: plan("pro"), business: plan("business") }, packs };
}

export function productIdFor(c: Catalog, plan: PaidPlan, interval: BillingInterval) {
  return interval === "year" ? c.plans[plan].polarYear : c.plans[plan].polarMonth;
}

/** What a Polar product sells: a plan at an interval, a credit pack, or nothing we know. */
export function productInfo(c: Catalog, productId: string | null | undefined):
  | { kind: "plan"; plan: PaidPlan; interval: BillingInterval }
  | { kind: "pack"; key: string; credits: number }
  | null {
  if (!productId) return null;
  for (const p of Object.values(c.plans)) {
    if (p.polarMonth === productId) return { kind: "plan", plan: p.key, interval: "month" };
    if (p.polarYear === productId) return { kind: "plan", plan: p.key, interval: "year" };
  }
  const pack = c.packs.find((p) => p.polarProduct === productId);
  return pack ? { kind: "pack", key: pack.key, credits: pack.credits } : null;
}

export function planOfProduct(c: Catalog, productId: string | null | undefined) {
  const info = productInfo(c, productId);
  return info?.kind === "plan" ? { plan: info.plan, interval: info.interval } : null;
}

export function billingReady(c: Catalog) {
  return !!env.POLAR_ACCESS_TOKEN && !!(c.plans.pro.polarMonth || c.plans.pro.polarYear);
}

/** What the pricing page and the app show: prices, trial, and packs on sale. */
export function publicCatalog(c: Catalog) {
  return {
    plans: Object.fromEntries(Object.values(c.plans).map((p) => [p.key, { priceMonthly: p.priceMonthly, priceYearly: p.priceYearly, trialDays: p.trialDays }])) as Record<PaidPlan, { priceMonthly: number; priceYearly: number; trialDays: number }>,
    packs: c.packs.filter((p) => p.active).map((p) => ({ key: p.key, credits: p.credits, priceUsd: p.priceUsd })),
  };
}
