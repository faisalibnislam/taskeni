import { cacheLife } from "next/cache";
import { fetchQuery } from "convex/nextjs";
import { api } from "../../convex/_generated/api";
import { PLANS, TOPUP_PACKS, TRIAL_DAYS, type Plan } from "@/shared/plans";

/*
 * The live price list for the website (set in the admin panel), cached for a few minutes. If the
 * backend can't be reached the defaults in src/shared/plans.ts are used, so pages still build.
 */

export type LivePrices = {
  plans: Record<"pro" | "business", { priceMonthly: number; priceYearly: number; trialDays: number }>;
  packs: { key: string; credits: number; priceUsd: number }[];
};

const FALLBACK: LivePrices = {
  plans: {
    pro: { priceMonthly: PLANS.pro.priceMonthly!, priceYearly: PLANS.pro.priceYearly!, trialDays: TRIAL_DAYS },
    business: { priceMonthly: PLANS.business.priceMonthly!, priceYearly: PLANS.business.priceYearly!, trialDays: 0 },
  },
  packs: TOPUP_PACKS.map((p) => ({ key: p.key, credits: p.credits, priceUsd: p.priceUsd })),
};

export async function livePrices(): Promise<LivePrices> {
  "use cache";
  cacheLife("minutes");
  if (!process.env.NEXT_PUBLIC_CONVEX_URL) return FALLBACK;
  try {
    return await fetchQuery(api.pricing.current, {});
  } catch {
    return FALLBACK;
  }
}

/** A plan with today's prices in place of the code defaults. */
export function withLivePrices(plan: Plan, live: LivePrices): Plan {
  if (plan.id === "free") return plan;
  const p = live.plans[plan.id];
  return { ...plan, priceMonthly: p.priceMonthly, priceYearly: p.priceYearly };
}
