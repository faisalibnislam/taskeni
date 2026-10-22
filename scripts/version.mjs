#!/usr/bin/env node
/*
 * Taskeni's one version number, shared by the web app, the iPhone/iPad app and the Mac app:
 * #.#.## — biggest release . big change . minor release (two digits), e.g. 1.0.00.
 *
 *   node scripts/version.mjs              print it
 *   node scripts/version.mjs minor        1.0.07 → 1.0.08 (1.0.99 → 1.1.00)
 *   node scripts/version.mjs big          1.0.07 → 1.1.00
 *   node scripts/version.mjs biggest      1.4.12 → 2.0.00
 *   node scripts/version.mjs set 1.2.00
 *
 * VERSION is the source; apple/project.yml (MARKETING_VERSION) is kept in step. The web app reads
 * VERSION at build time (next.config.ts). Apple's build numbers are separate and never shown.
 */
import { readFileSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

const root = fileURLToPath(new URL("..", import.meta.url));
const VERSION_FILE = root + "VERSION";
const PROJECT_YML = root + "apple/project.yml";
const FORMAT = /^(\d+)\.(\d+)\.(\d{2})$/;

const current = readFileSync(VERSION_FILE, "utf8").trim();
const m = FORMAT.exec(current);
if (!m) fail(`VERSION is "${current}", not #.#.## (for example 1.0.00).`);
let [major, mid, minor] = m.slice(1).map(Number);

const [cmd, arg] = process.argv.slice(2);
let next;
switch (cmd) {
  case undefined:
    console.log(current);
    process.exit(0);
  case "minor":
    next = minor >= 99 ? fmt(major, mid + 1, 0) : fmt(major, mid, minor + 1);
    break;
  case "big":
    next = fmt(major, mid + 1, 0);
    break;
  case "biggest":
    next = fmt(major + 1, 0, 0);
    break;
  case "set":
    if (!FORMAT.test(arg ?? "")) fail(`"${arg ?? ""}" isn't #.#.## (for example 1.2.00).`);
    next = arg;
    break;
  default:
    fail(`Unknown command "${cmd}". Use minor, big, biggest, or set #.#.##.`);
}

writeFileSync(VERSION_FILE, next + "\n");
const yml = readFileSync(PROJECT_YML, "utf8");
const updated = yml.replace(/(MARKETING_VERSION:\s*)"[^"]*"/, `$1"${next}"`);
if (updated === yml && !yml.includes(`MARKETING_VERSION: "${next}"`)) fail("Couldn't find MARKETING_VERSION in apple/project.yml.");
writeFileSync(PROJECT_YML, updated);
console.log(`${current} → ${next}`);

function fmt(a, b, c) {
  return `${a}.${b}.${String(c).padStart(2, "0")}`;
}
function fail(msg) {
  console.error(msg);
  process.exit(1);
}
