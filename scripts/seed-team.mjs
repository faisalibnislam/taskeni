#!/usr/bin/env node
/*
 * Adds the photos to the local "Taskeni Team" people (convex/devTeam.ts). Each "User Avatar N.jpg"
 * in the folder is shrunk to 256px with macOS `sips` (the apps skip avatars over 60,000 characters)
 * and sent to devTeam:setAvatars in small batches. Photos stay on this machine; none are committed.
 *
 *   node scripts/seed-team.mjs "<folder with User Avatar 10.jpg … 68.jpg>"
 */
import { execFileSync } from "node:child_process";
import { mkdtempSync, readdirSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

const dir = process.argv[2];
if (!dir) { console.error('Usage: node scripts/seed-team.mjs "<photo folder>"'); process.exit(1); }

const out = mkdtempSync(join(tmpdir(), "team-avatars-"));
const items = [];
for (const f of readdirSync(dir)) {
  const m = /^User Avatar (\d+)\.(jpe?g|png)$/i.exec(f);
  if (!m) continue;
  const small = join(out, m[1] + ".jpg");
  execFileSync("sips", ["-Z", "256", "-s", "format", "jpeg", "-s", "formatOptions", "78", join(dir, f), "--out", small], { stdio: "ignore" });
  items.push({ photo: Number(m[1]), avatar: "data:image/jpeg;base64," + readFileSync(small).toString("base64") });
}
rmSync(out, { recursive: true, force: true });

let done = 0;
for (let i = 0; i < items.length; i += 8) {
  const res = execFileSync("npx", ["convex", "run", "devTeam:setAvatars", JSON.stringify({ items: items.slice(i, i + 8) })], { env: { ...process.env, TMPDIR: "/tmp" }, encoding: "utf8" });
  done += Number(res.trim()) || 0;
}
console.log(done + " of " + items.length + " photos added.");
