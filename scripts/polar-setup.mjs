#!/usr/bin/env node
/*
 * Sets up billing in Polar and points Convex at it. Safe to run again: products are found by
 * their `taskeni_key` metadata and only missing ones are created. Secrets are never printed.
 *
 *   node scripts/polar-setup.mjs            # products + the local/dev deployment in .env.local
 *   node scripts/polar-setup.mjs --cloud    # products + webhook + the production deployment
 *                                           # (Convex deploy key via `vercel env pull`)
 *   add --dry-run to only show what would change.
 *
 * Needs POLAR_ACCESS_TOKEN (an organization token) in .env.local; POLAR_SERVER=sandbox uses the
 * sandbox. Prices come from src/shared/plans.ts so the pricing page and Polar never disagree.
 */
import { readFileSync, existsSync, mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { spawnSync } from "node:child_process";

const cloud = process.argv.includes("--cloud");
const dryRun = process.argv.includes("--dry-run");

function readEnvFile(path) {
  if (!existsSync(path)) return {};
  const out = {};
  for (const line of readFileSync(path, "utf8").split(/\r?\n/)) {
    const m = /^\s*([A-Z0-9_]+)\s*=\s*(.*)\s*$/.exec(line);
    if (!m) continue;
    let v = m[2];
    if ((v.startsWith('"') && v.endsWith('"')) || (v.startsWith("'") && v.endsWith("'"))) v = v.slice(1, -1);
    out[m[1]] = v;
  }
  return out;
}

const local = readEnvFile(".env.local");
const token = local.POLAR_ACCESS_TOKEN;
if (!token) {
  console.error("Add POLAR_ACCESS_TOKEN=polar_oat_… to .env.local first (Polar → Settings → Developers → New token).");
  process.exit(1);
}
const sandbox = local.POLAR_SERVER === "sandbox";
const API = sandbox ? "https://sandbox-api.polar.sh" : "https://api.polar.sh";

async function polar(method, path, body) {
  const res = await fetch(API + path, {
    method,
    headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json", Accept: "application/json" },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await res.text();
  const data = text ? JSON.parse(text) : null;
  if (!res.ok) throw new Error(`${method} ${path} → ${res.status}: ${JSON.stringify(data?.detail ?? data).slice(0, 600)}`);
  return data;
}

/* ───────── what to sell (prices from src/shared/plans.ts) ───────── */

const plansSrc = readFileSync("src/shared/plans.ts", "utf8");
function planPrices(id) {
  const block = plansSrc.slice(plansSrc.indexOf(`  ${id}: {`));
  const yearly = Number(/priceYearly:\s*([\d.]+)/.exec(block)[1]);
  const monthly = Number(/priceMonthly:\s*([\d.]+)/.exec(block)[1]);
  return { yearly, monthly };
}
const trialDays = Number(/TRIAL_DAYS = (\d+)/.exec(plansSrc)[1]);
const packs = [...plansSrc.matchAll(/\{ key: "(credits_\d+)", credits: (\d+), priceUsd: (\d+) \}/g)].map((m) => ({ key: m[1], credits: Number(m[2]), priceUsd: Number(m[3]) }));
const cents = (usd) => Math.round(usd * 100);

const wanted = [];
for (const [id, name] of [["pro", "Pro"], ["business", "Business"]]) {
  const p = planPrices(id);
  const trial = id === "pro" ? { trial_interval: "day", trial_interval_count: trialDays } : {};
  wanted.push({
    key: `${id}_month`,
    body: {
      name: `Taskeni ${name} (monthly)`,
      description: `Taskeni ${name} for your workspace, billed monthly per member. Guests are free.`,
      recurring_interval: "month",
      ...trial,
      prices: [{ amount_type: "seat_based", price_currency: "usd", seat_tiers: { seat_tier_type: "volume", tiers: [{ min_seats: 1, max_seats: null, price_per_seat: cents(p.monthly) }] } }],
    },
  });
  wanted.push({
    key: `${id}_year`,
    body: {
      name: `Taskeni ${name} (yearly)`,
      description: `Taskeni ${name} for your workspace, billed yearly per member. Guests are free.`,
      recurring_interval: "year",
      ...trial,
      prices: [{ amount_type: "seat_based", price_currency: "usd", seat_tiers: { seat_tier_type: "volume", tiers: [{ min_seats: 1, max_seats: null, price_per_seat: cents(p.yearly * 12) }] } }],
    },
  });
}
for (const pack of packs) {
  wanted.push({
    key: pack.key,
    body: {
      name: `${pack.credits.toLocaleString("en-US")} Keni AI credits`,
      description: `${pack.credits.toLocaleString("en-US")} Keni AI credits for your Taskeni workspace, used after the plan's monthly allowance. They don't expire.`,
      prices: [{ amount_type: "fixed", price_currency: "usd", price_amount: cents(pack.priceUsd) }],
    },
  });
}

/* ───────── products ───────── */

const existing = [];
for (let page = 1; page <= 10; page++) {
  const r = await polar("GET", `/v1/products/?limit=100&page=${page}&is_archived=false`);
  existing.push(...(r.items ?? []));
  if (!r.pagination || page >= r.pagination.max_page) break;
}
const ids = {};
for (const w of wanted) {
  const found = existing.find((p) => p.metadata?.taskeni_key === w.key);
  if (found) {
    ids[w.key] = found.id;
    console.log(`✔ ${w.key}: exists (${found.name})`);
    continue;
  }
  if (dryRun) {
    console.log(`… ${w.key}: would create "${w.body.name}"`);
    continue;
  }
  const created = await polar("POST", "/v1/products/", { ...w.body, metadata: { taskeni_key: w.key } });
  ids[w.key] = created.id;
  console.log(`✔ ${w.key}: created "${created.name}"`);
}

/* ───────── Convex deployment ───────── */

const env = { ...process.env, TMPDIR: "/tmp" };
let siteUrl = null;
if (cloud) {
  const dir = mkdtempSync(join(tmpdir(), "taskeni-env-"));
  try {
    const r = spawnSync("vercel", ["env", "pull", join(dir, "prod.env"), "--environment", "production", "--yes"], { encoding: "utf8" });
    if (r.status !== 0) throw new Error("vercel env pull failed — is the project linked (vercel link)?");
    env.CONVEX_DEPLOY_KEY = readEnvFile(join(dir, "prod.env")).CONVEX_DEPLOY_KEY;
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
  if (!env.CONVEX_DEPLOY_KEY) throw new Error("No CONVEX_DEPLOY_KEY on the Vercel project.");
  delete env.CONVEX_AGENT_MODE;
  const name = /^prod:([a-z0-9-]+)\|/.exec(env.CONVEX_DEPLOY_KEY)?.[1];
  if (!name) throw new Error("Couldn't read the deployment name from the deploy key.");
  siteUrl = `https://${name}.convex.site`;
} else if ((local.CONVEX_DEPLOYMENT || "").startsWith("anonymous:")) env.CONVEX_AGENT_MODE = "anonymous";

function convexEnvSet(key, value) {
  if (dryRun) return console.log(`… would set ${key} on ${cloud ? "production" : "the local deployment"}`);
  const r = spawnSync("npx", ["convex", "env", "set", key, "--", value], { env, encoding: "utf8" });
  if (r.status !== 0) throw new Error(`Setting ${key} failed: ${(r.stderr || r.stdout).split("\n").filter(Boolean).slice(-1)[0]}`);
  console.log(`✔ ${key} set on ${cloud ? "production" : "the local deployment"}`);
}

/* ───────── webhook (production only: Polar can't reach a local backend) ───────── */

if (cloud) {
  const url = `${siteUrl}/polar/events`;
  const events = ["subscription.created", "subscription.updated", "subscription.active", "subscription.canceled", "subscription.uncanceled", "subscription.revoked", "subscription.past_due", "order.paid", "order.refunded"];
  const list = await polar("GET", "/v1/webhooks/endpoints?limit=100");
  let endpoint = (list.items ?? []).find((e) => e.url === url);
  if (endpoint) {
    console.log(`✔ webhook: exists for ${url}`);
    const missing = events.filter((e) => !endpoint.events.includes(e));
    if (missing.length && !dryRun) {
      endpoint = await polar("PATCH", `/v1/webhooks/endpoints/${endpoint.id}`, { events: [...new Set([...endpoint.events, ...events])] });
      console.log(`✔ webhook: added ${missing.join(", ")}`);
    }
  } else if (dryRun) {
    console.log(`… webhook: would create for ${url}`);
  } else {
    endpoint = await polar("POST", "/v1/webhooks/endpoints", { url, format: "raw", events, name: "Taskeni (Convex)" });
    console.log(`✔ webhook: created for ${url}`);
  }
  if (endpoint?.secret) convexEnvSet("POLAR_WEBHOOK_SECRET", endpoint.secret);
  else if (!dryRun) console.log("! The webhook secret isn't readable for an existing endpoint. Copy it from Polar → Settings → Webhooks into POLAR_WEBHOOK_SECRET.");
}

convexEnvSet("POLAR_ACCESS_TOKEN", token);
if (sandbox) convexEnvSet("POLAR_SERVER", "sandbox");
convexEnvSet("POLAR_PRODUCTS", JSON.stringify(ids));
console.log(`Done: ${Object.keys(ids).length}/${wanted.length} products on ${sandbox ? "Polar sandbox" : "Polar"}.`);
