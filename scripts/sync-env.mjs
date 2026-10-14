#!/usr/bin/env node
/*
 * Copies server-side settings from .env.local into the Convex deployment's environment, and
 * creates Web Push (VAPID) keys the first time. Values are never printed.
 *
 *   node scripts/sync-env.mjs            # the deployment in .env.local (local or cloud dev)
 *   node scripts/sync-env.mjs --prod     # the production deployment (npx convex env --prod)
 *
 * Keys copied when present in .env.local: GEMINI_API_KEY, GEMINI_MODEL, GEMINI_MODEL_FAST,
 * SLACK_CLIENT_ID, SLACK_CLIENT_SECRET, SLACK_SIGNING_SECRET, RESEND_WEBHOOK_SECRET.
 */
import { readFileSync, existsSync } from "node:fs";
import { spawnSync } from "node:child_process";
import webpush from "web-push";

const SYNC = ["GEMINI_API_KEY", "GEMINI_MODEL", "GEMINI_MODEL_FAST", "SLACK_CLIENT_ID", "SLACK_CLIENT_SECRET", "SLACK_SIGNING_SECRET", "RESEND_WEBHOOK_SECRET"];
const prod = process.argv.includes("--prod");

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
if (!prod && (local.CONVEX_DEPLOYMENT || "").startsWith("anonymous:")) env.CONVEX_AGENT_MODE = "anonymous";
const base = prod ? ["convex", "env", "--prod"] : ["convex", "env"];

function convex(args, input) {
  const r = spawnSync("npx", [...base, ...args], { env, encoding: "utf8", input });
  if (r.status !== 0) throw new Error((r.stderr || r.stdout || "").split("\n").filter(Boolean).slice(-2).join(" "));
  return r.stdout;
}

const existing = new Set(convex(["list"]).split("\n").map((l) => l.split("=")[0]).filter(Boolean));
let set = 0;
for (const key of SYNC) {
  if (!local[key]) continue;
  convex(["set", key, local[key]]);
  console.log(`✔ ${key}`);
  set++;
}
if (!existing.has("VAPID_PUBLIC_KEY") || !existing.has("VAPID_PRIVATE_KEY")) {
  const keys = webpush.generateVAPIDKeys();
  convex(["set", "VAPID_PUBLIC_KEY", keys.publicKey]);
  convex(["set", "VAPID_PRIVATE_KEY", keys.privateKey]);
  if (!existing.has("VAPID_SUBJECT")) convex(["set", "VAPID_SUBJECT", "mailto:hello@taskeni.app"]);
  console.log("✔ VAPID keys created for Web Push");
  set++;
}
const missing = SYNC.filter((k) => !local[k] && !existing.has(k));
console.log(set ? `Done (${set} updated).` : "Nothing to update.");
if (missing.includes("GEMINI_API_KEY")) console.log("Note: add GEMINI_API_KEY to .env.local to turn on the AI helpers, then run this again.");
