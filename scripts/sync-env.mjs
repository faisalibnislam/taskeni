#!/usr/bin/env node
/*
 * Copies server-side settings from .env.local into the Convex deployment's environment, and
 * creates Web Push (VAPID) keys the first time. Values are never printed.
 *
 *   node scripts/sync-env.mjs            # the deployment in .env.local (local or cloud dev)
 *   node scripts/sync-env.mjs --cloud    # the cloud deployment behind the linked Vercel project
 *                                        # (uses its Convex deploy key via `vercel env pull`)
 *
 *   node scripts/sync-env.mjs --cloud --only SLACK_CLIENT_ID,SLACK_CLIENT_SECRET
 *                                        # just these keys; no Web Push keys
 *
 * Keys copied when present in .env.local: GEMINI_API_KEY, GEMINI_MODEL, GEMINI_MODEL_FAST,
 * SLACK_CLIENT_ID, SLACK_CLIENT_SECRET, SLACK_SIGNING_SECRET, RESEND_WEBHOOK_SECRET.
 */
import { readFileSync, existsSync, mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { spawnSync } from "node:child_process";
import webpush from "web-push";

const SYNC = ["GEMINI_API_KEY", "GEMINI_MODEL", "GEMINI_MODEL_FAST", "SLACK_CLIENT_ID", "SLACK_CLIENT_SECRET", "SLACK_SIGNING_SECRET", "RESEND_WEBHOOK_SECRET"];
const cloud = process.argv.includes("--cloud");
const onlyAt = process.argv.indexOf("--only");
const only = onlyAt === -1 ? null : (process.argv[onlyAt + 1] || "").split(",").filter(Boolean);
if (only && (!only.length || only.some((k) => !SYNC.includes(k)))) throw new Error(`--only takes keys from: ${SYNC.join(", ")}`);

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

const env = { ...process.env, TMPDIR: "/tmp" }; // the local backend's Node executor needs a short TMPDIR
const local = readEnvFile(".env.local");
if (cloud) {
  // The deploy key comes from the Vercel project (set by the Convex Marketplace integration).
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
} else if ((local.CONVEX_DEPLOYMENT || "").startsWith("anonymous:")) env.CONVEX_AGENT_MODE = "anonymous";
const base = ["convex", "env"];

function convex(args, input) {
  const r = spawnSync("npx", [...base, ...args], { env, encoding: "utf8", input });
  if (r.status !== 0) throw new Error((r.stderr || r.stdout || "").split("\n").filter(Boolean).slice(-2).join(" "));
  return r.stdout;
}

const existing = new Set(convex(["list"]).split("\n").map((l) => l.split("=")[0]).filter(Boolean));
let set = 0;
for (const key of only ?? SYNC) {
  if (!local[key]) continue;
  convex(["set", key, "--", local[key]]);
  console.log(`✔ ${key}`);
  set++;
}
if (!only && (!existing.has("VAPID_PUBLIC_KEY") || !existing.has("VAPID_PRIVATE_KEY"))) {
  const keys = webpush.generateVAPIDKeys();
  convex(["set", "VAPID_PUBLIC_KEY", "--", keys.publicKey]);
  convex(["set", "VAPID_PRIVATE_KEY", "--", keys.privateKey]);
  if (!existing.has("VAPID_SUBJECT")) convex(["set", "VAPID_SUBJECT", "mailto:hello@taskeni.app"]);
  console.log("✔ VAPID keys created for Web Push");
  set++;
}
const missing = (only ?? SYNC).filter((k) => !local[k] && !existing.has(k));
console.log((cloud ? "Cloud: " : "Local: ") + (set ? `done (${set} updated).` : "nothing to update."));
if (missing.includes("GEMINI_API_KEY")) console.log("Note: add GEMINI_API_KEY to .env.local to turn on Keni AI, then run this again.");
