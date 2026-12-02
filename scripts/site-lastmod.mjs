#!/usr/bin/env node
/**
 * Records when each source file of the marketing site last changed (its last commit date), for the
 * sitemap's <lastmod> (src/app/(site)/site/sitemap.ts). Vercel builds without git history, so the
 * dates are committed in src/site/generated/lastmod.json.
 *
 *   node scripts/site-lastmod.mjs          rewrite the file from git
 *   node scripts/site-lastmod.mjs --check  exit 1 if it's out of date (the tests run this)
 *
 * Run it after changing site pages, before committing. Uncommitted changes count as today.
 */
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const OUT = path.join(ROOT, "src/site/generated/lastmod.json");
const DIRS = ["src/site", "src/app/(site)/site", "src/shared/plans.ts"];
const SKIP = "src/site/generated/";

const git = (...args) => execFileSync("git", args, { cwd: ROOT, encoding: "utf8", maxBuffer: 64 << 20 });

/** { "src/site/content/features/mcp.ts": "2026-11-27", … }, sorted by path. */
export function computeLastmod() {
  const dates = {};
  let date = "";
  for (const line of git("log", "--format=%x00%cs", "--name-only", "--", ...DIRS).split("\n")) {
    if (line.startsWith("\0")) date = line.slice(1);
    else if (line && !(line in dates) && !line.startsWith(SKIP)) dates[line] = date;
  }
  // Uncommitted edits are changes made today.
  const today = new Date().toISOString().slice(0, 10);
  for (const line of git("status", "--porcelain", "--", ...DIRS).split("\n")) {
    const file = line.slice(3).replace(/^"|"$/g, "").split(" -> ").pop();
    if (file && !file.startsWith(SKIP)) dates[file] = today;
  }
  return Object.fromEntries(Object.keys(dates).filter((f) => existsSync(path.join(ROOT, f))).sort().map((f) => [f, dates[f]]));
}

const isShallow = () => git("rev-parse", "--is-shallow-repository").trim() === "true";

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const next = JSON.stringify(computeLastmod(), null, 1) + "\n";
  if (process.argv.includes("--check")) {
    if (isShallow()) { console.log("Shallow clone: can't check sitemap dates."); process.exit(0); }
    const now = existsSync(OUT) ? readFileSync(OUT, "utf8") : "";
    if (now !== next) { console.error("src/site/generated/lastmod.json is out of date: run node scripts/site-lastmod.mjs"); process.exit(1); }
    console.log("Sitemap dates are up to date.");
  } else {
    writeFileSync(OUT, next);
    console.log(`Wrote ${path.relative(ROOT, OUT)}`);
  }
}
