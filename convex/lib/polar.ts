import { env } from "../_generated/server";
import type { BillingInterval } from "../../src/shared/plans";

/*
 * Polar (polar.sh), the merchant of record for paid plans and AI top-ups. Plain fetch against the
 * REST API (works in the default runtime), Standard Webhooks signature checks with WebCrypto, and
 * the mapping from a Polar subscription to a workspace's plan.
 */

export type PaidPlan = "pro" | "business";

export function polarConfigured() {
  return !!env.POLAR_ACCESS_TOKEN && Object.keys(polarProducts()).length > 0;
}

function apiBase() {
  return env.POLAR_SERVER === "sandbox" ? "https://sandbox-api.polar.sh" : "https://api.polar.sh";
}

/** Product keys (pro_month, business_year, credits_1000, …) → Polar product ids, from POLAR_PRODUCTS. */
export function polarProducts(): Record<string, string> {
  try {
    const parsed: unknown = JSON.parse(env.POLAR_PRODUCTS || "{}");
    if (!parsed || typeof parsed !== "object") return {};
    const out: Record<string, string> = {};
    for (const [k, v] of Object.entries(parsed)) if (typeof v === "string") out[k] = v;
    return out;
  } catch {
    return {};
  }
}

/** The plan and interval a subscription product stands for, or null for an unknown product. */
export function planOfProduct(productId: string | null | undefined): { plan: PaidPlan; interval: BillingInterval } | null {
  if (!productId) return null;
  for (const [key, id] of Object.entries(polarProducts())) {
    if (id !== productId) continue;
    const m = /^(pro|business)_(month|year)$/.exec(key);
    if (m) return { plan: m[1] as PaidPlan, interval: m[2] as BillingInterval };
  }
  return null;
}

export class PolarError extends Error {
  constructor(
    message: string,
    readonly status: number,
  ) {
    super(message);
  }
}

/** One Polar API call. Throws PolarError with Polar's own message on a non-2xx answer. */
export async function polar<T = Record<string, unknown>>(method: "GET" | "POST" | "PATCH" | "DELETE", path: string, body?: unknown): Promise<T> {
  if (!env.POLAR_ACCESS_TOKEN) throw new PolarError("Billing isn't set up on this server yet.", 503);
  const res = await fetch(apiBase() + path, {
    method,
    headers: { Authorization: `Bearer ${env.POLAR_ACCESS_TOKEN}`, "Content-Type": "application/json", Accept: "application/json" },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await res.text();
  let data: unknown = null;
  try {
    data = text ? JSON.parse(text) : null;
  } catch {
    data = null;
  }
  if (!res.ok) {
    const detail = (data as { detail?: unknown } | null)?.detail;
    const msg = typeof detail === "string" ? detail : Array.isArray(detail) ? detail.map((d) => (d as { msg?: string }).msg).filter(Boolean).join("; ") : text.slice(0, 300);
    throw new PolarError(`Polar: ${msg || res.statusText}`, res.status);
  }
  return data as T;
}

/* ───────── subscriptions ───────── */

/** The fields of a Polar subscription this app keeps (camelCase, epoch ms). */
export type SubscriptionSnapshot = {
  subscriptionId: string;
  customerId: string | null;
  externalCustomerId: string | null;
  productId: string;
  status: string;
  seats: number | null;
  currentPeriodEnd: number | null;
  cancelAtPeriodEnd: boolean;
  trialEnd: number | null;
  endedAt: number | null;
  pendingProductId: string | null;
  modifiedAt: number;
  metadataWsId: string | null;
};

const ms = (x: unknown) => (typeof x === "string" && x ? Date.parse(x) || null : null);
const str = (x: unknown) => (typeof x === "string" && x ? x : null);

export function snapshotOf(raw: unknown): SubscriptionSnapshot | null {
  if (!raw || typeof raw !== "object") return null;
  const s = raw as Record<string, unknown>;
  const id = str(s.id);
  const productId = str(s.product_id) ?? str((s.product as Record<string, unknown> | undefined)?.id);
  if (!id || !productId) return null;
  const customer = (s.customer ?? {}) as Record<string, unknown>;
  const pending = (s.pending_update ?? null) as Record<string, unknown> | null;
  const metadata = (s.metadata ?? {}) as Record<string, unknown>;
  return {
    subscriptionId: id,
    customerId: str(s.customer_id) ?? str(customer.id),
    externalCustomerId: str(customer.external_id),
    productId,
    status: str(s.status) ?? "incomplete",
    seats: typeof s.seats === "number" ? s.seats : null,
    currentPeriodEnd: ms(s.current_period_end),
    cancelAtPeriodEnd: s.cancel_at_period_end === true,
    trialEnd: ms(s.trial_end),
    endedAt: ms(s.ended_at),
    pendingProductId: pending ? str(pending.product_id) : null,
    modifiedAt: ms(s.modified_at) ?? ms(s.created_at) ?? 0,
    metadataWsId: str(metadata.wsId),
  };
}

/** Statuses that keep the paid plan: trials, paid-up, and payment retries (Polar dunning). */
export const PAID_STATUSES = new Set(["trialing", "active", "past_due"]);

/** The workspace's subscriptions, newest first (bounded: a workspace rarely has more than a few). */
export async function subscriptionsOf(wsId: string): Promise<SubscriptionSnapshot[]> {
  const page = await polar<{ items?: unknown[] }>("GET", `/v1/subscriptions/?external_customer_id=${encodeURIComponent(wsId)}&limit=20&sorting=-started_at`);
  return (page.items ?? []).map(snapshotOf).filter((x): x is SubscriptionSnapshot => !!x);
}

/** The subscription that decides the plan: a live one first, else the most recent. */
export function currentOf(subs: SubscriptionSnapshot[]) {
  return subs.find((s) => PAID_STATUSES.has(s.status) && planOfProduct(s.productId)) ?? subs[0] ?? null;
}

/* ───────── webhooks (Standard Webhooks) ───────── */

function b64ToBytes(b64: string): Uint8Array<ArrayBuffer> {
  const bin = atob(b64);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

function bytesToB64(bytes: ArrayBuffer) {
  let bin = "";
  for (const b of new Uint8Array(bytes)) bin += String.fromCharCode(b);
  return btoa(bin);
}

function timingSafeEqual(a: string, b: string) {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

/**
 * Checks a delivery's `webhook-signature` against the endpoint secret. Standard Webhooks signs
 * `${id}.${timestamp}.${body}` with the base64 key after `whsec_`; Polar's older format uses the
 * UTF-8 bytes of the whole secret. Both are accepted. Deliveries older than 5 minutes are refused.
 */
export async function verifyWebhook(secret: string, headers: Headers, body: string, now = Date.now()) {
  const id = headers.get("webhook-id");
  const timestamp = headers.get("webhook-timestamp");
  const signatures = headers.get("webhook-signature");
  if (!id || !timestamp || !signatures) return false;
  const ts = Number(timestamp);
  if (!Number.isFinite(ts) || Math.abs(now / 1000 - ts) > 300) return false;
  const keys: Uint8Array<ArrayBuffer>[] = [new TextEncoder().encode(secret)];
  if (secret.startsWith("whsec_")) {
    try {
      keys.unshift(b64ToBytes(secret.slice(6)));
    } catch {
      /* not base64: only the UTF-8 form applies */
    }
  }
  const payload = new TextEncoder().encode(`${id}.${timestamp}.${body}`);
  const given = signatures.split(" ").map((s) => s.split(",")[1]).filter(Boolean);
  for (const raw of keys) {
    const key = await crypto.subtle.importKey("raw", raw, { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
    const expected = bytesToB64(await crypto.subtle.sign("HMAC", key, payload));
    if (given.some((g) => timingSafeEqual(g, expected))) return true;
  }
  return false;
}
