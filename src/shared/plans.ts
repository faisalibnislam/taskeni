/*
 * Plans, prices, and the cost model behind them — one source for the pricing page, the server's
 * limits, and the margin check in plans.test.ts.
 *
 * Pricing rule: every price is at least cost × (1 + MIN_MARKUP) after payment fees, where cost
 * counts what a paying user actually costs to serve (Gemini, Convex, Vercel, Resend), a share of
 * Free users, and a share of fixed monthly bills. Change an assumption here and the test says
 * whether the prices still hold. Sources and dates are noted next to each figure.
 */

export const MIN_MARKUP = 0.3;

/* ───────── Keni AI credits ───────── */

/*
 * Gemini list prices, USD per 1M tokens (ai.google.dev/gemini-api/docs/pricing, Oct 2026).
 * gemini-3.8-flash doubles on 1 Jan 2027; the 2027 figure is used so prices don't depend on a
 * promotion. Thinking tokens bill as output.
 */
export const GEMINI_PRICES: Record<string, { input: number; output: number }> = {
  "gemini-3.8-flash": { input: 1.5, output: 7.5 },
  "gemini-3.5-flash-lite": { input: 0.3, output: 2.5 },
  "gemini-embedding-2": { input: 0.2, output: 0 },
};
const FALLBACK_PRICE = GEMINI_PRICES["gemini-3.8-flash"]; // unknown model ids bill as the dearest

/** One Keni AI credit is this much Gemini cost: about 1,000 tokens of typical Flash use. */
export const CREDIT_USD = 0.0024;

/** Credits a call costs, from its real token counts on its real model. Never less than a sliver. */
export function creditsFor(model: string, inputTokens: number, outputTokens: number) {
  const p = GEMINI_PRICES[model] ?? FALLBACK_PRICE;
  const usd = (inputTokens * p.input + outputTokens * p.output) / 1e6;
  return Math.max(0.01, Math.round((usd / CREDIT_USD) * 100) / 100);
}

/** Top-ups: credits sold in packs at cost + markup, after payment fees. */
export const TOPUP = { credits: 1000, priceUsd: 4 };

/** The packs on sale, all at the TOPUP rate (bigger packs pay the per-order fee once). */
export const TOPUP_PACKS = [
  { key: "credits_1000", credits: 1000, priceUsd: 4 },
  { key: "credits_5000", credits: 5000, priceUsd: 20 },
  { key: "credits_10000", credits: 10000, priceUsd: 40 },
] as const;
export type TopupPackKey = (typeof TOPUP_PACKS)[number]["key"];

/* ───────── billing ───────── */

export type BillingInterval = "month" | "year";
/** Days of the Pro trial (card required; charged when it ends unless cancelled). Once per workspace. */
export const TRIAL_DAYS = 14;
/** Polar product keys: one seat-based product per paid plan and interval. */
export const productKey = (plan: "pro" | "business", interval: BillingInterval) => `${plan}_${interval}` as const;

/* ───────── plans ───────── */

export type PlanId = "free" | "pro" | "business";

export type Plan = {
  id: PlanId;
  name: string;
  tagline: string;
  /** USD per user per month; null for free. */
  priceYearly: number | null;
  priceMonthly: number | null;
  available: boolean; // false = shown as "coming soon"
  memberLimit: number | null; // null = unlimited
  guestsPerBoard: number | null;
  /** Monthly Keni AI credits: a pool per workspace, plus a pool per member. */
  aiCreditsPerWorkspace: number;
  aiCreditsPerMember: number;
  features: { automations: boolean; reports: boolean; shareLinks: boolean; assistant: boolean; semanticSearch: boolean; auditLog: boolean; prioritySupport: boolean };
  highlights: string[];
};

export const PLANS: Record<PlanId, Plan> = {
  free: {
    id: "free",
    name: "Free",
    tagline: "For small teams getting organized.",
    priceYearly: null,
    priceMonthly: null,
    available: true,
    memberLimit: 10,
    guestsPerBoard: 3,
    aiCreditsPerWorkspace: 100,
    aiCreditsPerMember: 0,
    features: { automations: false, reports: false, shareLinks: false, assistant: true, semanticSearch: true, auditLog: false, prioritySupport: false },
    highlights: [
      "Up to 10 members",
      "Unlimited boards and tasks",
      "Board, List, Table, Timeline and Calendar views",
      "Subtasks, dependencies, time tracking, recurring tasks",
      "3 guests per board",
      "100 Keni AI credits a month to try Keni AI",
      "MCP server, REST API, webhooks, GitHub, Slack",
    ],
  },
  pro: {
    id: "pro",
    name: "Pro",
    tagline: "For growing teams that run their week in Taskeni.",
    priceYearly: 6,
    priceMonthly: 7.5,
    available: true,
    memberLimit: null,
    guestsPerBoard: null,
    aiCreditsPerWorkspace: 0,
    aiCreditsPerMember: 300,
    features: { automations: true, reports: true, shareLinks: true, assistant: true, semanticSearch: true, auditLog: false, prioritySupport: false },
    highlights: [
      "Everything in Free",
      "Unlimited members and guests",
      "Board automations",
      "Reports: cycle time, throughput, overdue trend",
      "Read-only share links for clients",
      "300 Keni AI credits per member a month, pooled",
      "Keni AI top-ups when you need more",
    ],
  },
  business: {
    id: "business",
    name: "Business",
    tagline: "For teams that need more Keni AI, control and support.",
    priceYearly: 12,
    priceMonthly: 15,
    available: true,
    memberLimit: null,
    guestsPerBoard: null,
    aiCreditsPerWorkspace: 0,
    aiCreditsPerMember: 1000,
    features: { automations: true, reports: true, shareLinks: true, assistant: true, semanticSearch: true, auditLog: true, prioritySupport: true },
    highlights: [
      "Everything in Pro",
      "1,000 Keni AI credits per member a month, pooled",
      "Audit log (coming soon)",
      "Single sign-on (coming soon)",
      "Priority support",
    ],
  },
};

export const PLAN_ORDER: PlanId[] = ["free", "pro", "business"];

export function planOf(id: string | null | undefined): Plan {
  return PLANS[(id as PlanId) in PLANS ? (id as PlanId) : "free"];
}

/** A workspace's monthly Keni AI allowance in credits. */
export function monthlyCredits(plan: Plan, members: number) {
  return plan.aiCreditsPerWorkspace + plan.aiCreditsPerMember * Math.max(1, members);
}

/* ───────── cost model (per paying user per month, USD) ───────── */

/*
 * Assumptions for an active member of a ~6-person workspace. Service prices:
 * Convex Professional overage (docs.convex.dev/production/state/limits, Oct 2026): database I/O
 * $0.20/GB, function calls $2/1M, file storage $0.03/GB-month, file egress $0.12/GB.
 * Resend $0.90 per 1,000 emails over the plan (received mail counts too). Vercel functions and
 * transfer for a client-rendered app are a few cents.
 * Usage: the live workspace query reads only hot tasks (convex/lib/settled.ts); ~4 GB of database
 * reads per active member a month, ~80k function calls (presence heartbeats are most of them).
 */
export const COSTS = {
  convexDbIoGbPerUser: 4,
  convexDbIoPerGb: 0.2,
  convexCallsPerUser: 80_000,
  convexPerMillionCalls: 2,
  fileStorageGbPerUser: 0.5,
  fileStoragePerGb: 0.03,
  fileEgressGbPerUser: 1,
  fileEgressPerGb: 0.12,
  vercelPerUser: 0.05,
  emailsPerUser: 80,
  resendPer1000: 0.9,
  embeddingsPerUser: 0.02, // semantic search: ~60k embedded tokens a month
  /** Free members per paying member, and what a Free member costs (no Keni AI beyond the trial). */
  freeUsersPerPaid: 2,
  freeUserCost: 0.67,
  /** Fixed monthly bills: Vercel Pro $20, Convex Professional $25, Resend Pro $20, Apple Developer $99/yr, domain, Polar payouts $2. */
  fixedMonthly: 76.5,
  paidUsersForFixed: 150,
  /**
   * Polar, merchant of record (polar.sh/docs/merchant-of-record/fees, Oct 2026), Starter plan:
   * 5% + $0.50 a transaction, +1.5% on non-US cards, and Stripe's payout to Bangladesh
   * (0.25% + 1% cross-border). Assumes every card is non-US.
   */
  paymentFeeRate: 0.0775,
  paymentFeePerInvoice: 0.5,
  usersPerInvoice: 6,
  /** Support time per Business member a month. */
  prioritySupportPerUser: 0.5,
  /** Business members store and download more files. */
  businessExtraFiles: 0.29,
};

export function costPerPaidUser(plan: Plan) {
  const c = COSTS;
  const convex =
    c.convexDbIoGbPerUser * c.convexDbIoPerGb +
    (c.convexCallsPerUser / 1e6) * c.convexPerMillionCalls +
    c.fileStorageGbPerUser * c.fileStoragePerGb +
    c.fileEgressGbPerUser * c.fileEgressPerGb;
  const email = (c.emailsPerUser / 1000) * c.resendPer1000;
  const ai = plan.aiCreditsPerMember * CREDIT_USD + c.embeddingsPerUser; // assumes the whole allowance is used
  const extras = (plan.features.prioritySupport ? c.prioritySupportPerUser + c.businessExtraFiles : 0);
  const freeShare = c.freeUsersPerPaid * c.freeUserCost;
  const fixed = c.fixedMonthly / c.paidUsersForFixed;
  return { convex, vercel: c.vercelPerUser, email, ai, extras, freeShare, fixed, total: convex + c.vercelPerUser + email + ai + extras + freeShare + fixed };
}

/** What's left of a price after payment fees. */
export function netOf(price: number, months = 12) {
  const c = COSTS;
  return price * (1 - c.paymentFeeRate) - c.paymentFeePerInvoice / (c.usersPerInvoice * months);
}

/** The lowest price per member a month that keeps the minimum markup on cost (months = billing period). */
export function floorPrice(plan: Plan, months = 12) {
  const c = COSTS;
  return (costPerPaidUser(plan).total * (1 + MIN_MARKUP) + c.paymentFeePerInvoice / (c.usersPerInvoice * months)) / (1 - c.paymentFeeRate);
}

/** The lowest price for a credit pack that keeps the minimum markup on its Gemini cost. */
export function floorPackPrice(credits: number) {
  return (credits * CREDIT_USD * (1 + MIN_MARKUP) + COSTS.paymentFeePerInvoice) / (1 - COSTS.paymentFeeRate);
}

/** Markup on cost at a given price: 0.3 = 30%. */
export function markupAt(plan: Plan, price: number, months = 12) {
  return netOf(price, months) / costPerPaidUser(plan).total - 1;
}

/** Top-up margin: price after fees against the Gemini cost of the credits. */
export function topupMarkup(pack: { credits: number; priceUsd: number } = TOPUP) {
  return (pack.priceUsd * (1 - COSTS.paymentFeeRate) - COSTS.paymentFeePerInvoice) / (pack.credits * CREDIT_USD) - 1;
}
