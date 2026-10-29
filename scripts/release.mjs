#!/usr/bin/env node
/*
 * Cuts a Taskeni release: the only thing that changes the version number (MAJOR.UPDATE.PATCH, see
 * src/shared/version.ts). Ordinary commits never touch it.
 *
 *   node scripts/release.mjs                  print the current version
 *   node scripts/release.mjs check            check every copy of it agrees (the tests run this too)
 *   node scripts/release.mjs changes          what changed since the last release, to choose its type
 *   node scripts/release.mjs patch  …         Small Update: 1.0.99 → 1.0.100
 *   node scripts/release.mjs update …         Big Update:   1.9.99 → 1.10.99 (PATCH is kept)
 *   node scripts/release.mjs major --confirm-major 2.0.00 …
 *                                             Major: 1.5.25 → 2.0.00, only with the exact version confirmed
 *   node scripts/release.mjs tag              tag the committed release v<version> (local; never pushed)
 *
 * Release options:
 *   --title "…"          the release's summary (required)
 *   --added "…"          a new feature      ┐
 *   --improved "…"       an improvement     │ repeat each as needed; or write the notes yourself
 *   --fixed "…"          a bug fix          │ with --notes notes.md (Markdown) and --tag New …
 *   --breaking "…"       a breaking change  ┘
 *   --at <ISO time>      when it was released (default: now)
 *   --dry-run            show what would change, write nothing
 *
 * The person releasing picks the type; nothing here guesses it, and Major needs --confirm-major.
 * The script refuses a version that is already released or tagged, older than the newest release,
 * or a second release while the last one isn't committed. It adds the record (version, time, type,
 * changes, tag) to src/site/content/changelog.ts and writes the version to VERSION, package.json,
 * package-lock.json and the Apple apps' MARKETING_VERSION (apple/project.yml and the checked-in
 * Taskeni.xcodeproj), all or none. Apple's build number (CURRENT_PROJECT_VERSION) is separate: the
 * scripts in apple/scripts set it from the commit count. Nothing is committed, pushed or deployed.
 */
import { execFileSync } from "node:child_process";
import { readFileSync, renameSync, rmSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

// The version rules live in TypeScript, which Node runs as is; loading it after dropping Node's
// warning printer keeps its "module type not specified" notice out of the output.
process.removeAllListeners("warning");
const V = await import("../src/shared/version.ts");

const root = fileURLToPath(new URL("..", import.meta.url));
const FILES = {
  version: "VERSION",
  pkg: "package.json",
  lock: "package-lock.json",
  yml: "apple/project.yml",
  pbxproj: "apple/Taskeni.xcodeproj/project.pbxproj",
  changelog: "src/site/content/changelog.ts",
};
const CHANGELOG_START = "export const CHANGELOG: ChangelogEntry[] = [\n";
const SECTIONS = [
  ["added", "Added", "New"],
  ["improved", "Improved", "Improved"],
  ["fixed", "Fixed", "Fixed"],
  ["breaking", "Breaking changes", "Breaking"],
];

const read = (f) => readFileSync(root + f, "utf8");
const fail = (msg) => {
  console.error(msg);
  process.exit(1);
};
const list = (problems) => problems.map((p) => "✗ " + p).join("\n");

const { cmd, opts } = parseArgs(process.argv.slice(2));
const current = read(FILES.version).trim();
if (!V.validateVersion(current)) fail(`VERSION is "${current}", not MAJOR.UPDATE.PATCH (for example 1.0.00 or 1.10.100).`);

if (cmd === undefined) {
  console.log(current);
} else if (cmd === "check") {
  const problems = check(current);
  if (problems.length) fail(list(problems));
  console.log(`✓ ${current} everywhere`);
} else if (cmd === "changes") {
  changes();
} else if (cmd === "tag") {
  tag();
} else if (V.isReleaseType(cmd)) {
  release(cmd);
} else {
  fail(`Unknown command "${cmd}". Use patch (Small Update), update (Big Update), major, check, changes or tag.`);
}

function release(type) {
  const problems = check(current);
  if (problems.length) fail(`Fix these before releasing (node scripts/release.mjs check):\n${list(problems)}`);
  if (inRepo() && git("show", "HEAD:VERSION").trim() !== current) {
    fail(`VERSION (${current}) isn't committed yet: a release is already prepared. Commit or discard it before cutting another.`);
  }

  let next;
  if (type === "major") {
    const proposed = `${V.requireVersion(current).major + 1n}.0.00`;
    if (!opts.confirmMajor) fail(`A major release (${current} → ${proposed}) only happens when it's asked for. To go ahead: --confirm-major ${proposed}`);
    try {
      next = V.incrementMajor(current, { explicitMajorRelease: true, confirmVersion: opts.confirmMajor });
    } catch (e) {
      fail(e.message);
    }
  } else {
    if (opts.confirmMajor) fail("--confirm-major is only for a major release.");
    next = V.nextVersion(current, type);
  }

  const released = changelogVersions(read(FILES.changelog));
  if (released.includes(next)) fail(`${next} is already in the changelog.`);
  if (released.length && V.compareVersions(next, released[0]) <= 0) fail(`${next} isn't newer than the latest release, ${released[0]}.`);
  const gitTag = V.releaseTag(next);
  if (inRepo() && tagExists(gitTag)) fail(`The tag ${gitTag} already exists.`);

  const title = opts.title?.trim();
  if (!title) fail('Give the release a summary: --title "What changed, in a few words".');
  const sections = SECTIONS.filter(([key]) => opts[key].length);
  if (opts.notes && sections.length) fail("Use --notes or --added/--improved/--fixed/--breaking, not both.");
  const body = opts.notes
    ? readFileSync(opts.notes, "utf8").trim()
    : sections.map(([key, heading]) => `**${heading}**\n\n${opts[key].map((c) => `- ${c.trim()}`).join("\n")}`).join("\n\n");
  if (!body) fail('Say what changed: --added, --improved, --fixed or --breaking "…" (repeat as needed), or --notes notes.md.');
  const tags = [...new Set([...sections.map(([, , t]) => t), ...opts.tag])];

  const at = opts.at ?? nowIso();
  if (!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2})?(\.\d+)?(Z|[+-]\d{2}:\d{2})$/.test(at)) fail(`--at "${at}" isn't an ISO time such as 2026-11-01T10:00:00+06:00.`);

  const writes = {
    [FILES.version]: next + "\n",
    [FILES.pkg]: replaceIn(read(FILES.pkg), /^(  "version": )"[^"]*"/m, `$1"${next}"`, FILES.pkg),
    [FILES.lock]: setLockVersion(read(FILES.lock), next),
    [FILES.yml]: replaceIn(read(FILES.yml), /(MARKETING_VERSION:\s*)"[^"]*"/g, `$1"${next}"`, FILES.yml),
    [FILES.pbxproj]: replaceIn(read(FILES.pbxproj), /(MARKETING_VERSION = )[^;]*;/g, `$1${next};`, FILES.pbxproj),
    [FILES.changelog]: addChangelogEntry(read(FILES.changelog), { date: at.slice(0, 10), version: next, release: type, releasedAt: at, gitTag, title, tags, body }),
  };

  console.log(`${current} → ${next} (${V.RELEASE_LABELS[type]}, ${at})`);
  if (opts.dryRun) {
    for (const f of Object.keys(writes)) console.log(`  would update ${f}`);
    return;
  }
  writeAllOrNothing(writes);
  for (const f of Object.keys(writes)) console.log(`  updated ${f}`);
  console.log(`Review the diff and commit it as "${next}". Then tag it (node scripts/release.mjs tag); pushing and shipping the apps are separate steps.`);
}

/** Every place the version lives, compared with VERSION, and the changelog's own order. */
function check(version) {
  const problems = [];
  const expect = (where, found) => {
    if (found !== version) problems.push(`${where} says ${found ?? "nothing"}, VERSION says ${version}`);
  };
  expect(FILES.pkg, JSON.parse(read(FILES.pkg)).version);
  const lock = JSON.parse(read(FILES.lock));
  expect(FILES.lock, lock.version);
  expect(`${FILES.lock} (packages[""])`, lock.packages?.[""]?.version);
  for (const [, v] of read(FILES.yml).matchAll(/MARKETING_VERSION:\s*"([^"]*)"/g)) expect(FILES.yml, v);
  for (const [, v] of read(FILES.pbxproj).matchAll(/MARKETING_VERSION = ([^;]*);/g)) expect(FILES.pbxproj, v);

  const released = changelogVersions(read(FILES.changelog));
  expect(`${FILES.changelog} (newest entry)`, released[0]);
  const valid = released.filter((v) => {
    if (!V.validateVersion(v)) problems.push(`changelog version "${v}" isn't MAJOR.UPDATE.PATCH`);
    return V.validateVersion(v);
  });
  for (let i = 1; i < valid.length; i++) {
    if (V.compareVersions(valid[i - 1], valid[i]) <= 0) problems.push(`changelog lists ${valid[i - 1]} above ${valid[i]}; newest must come first, each version once`);
  }
  return problems;
}

/** Commits and files changed since the last release, to decide between a Big and a Small Update. */
function changes() {
  if (!inRepo()) fail("Not in the Taskeni Git repository.");
  const tagName = V.releaseTag(current);
  const base = tagExists(tagName) ? tagName : git("log", "-1", "--format=%H", "--", FILES.version).trim();
  if (!base) fail("Couldn't find the last release commit.");
  console.log(`Since ${current} (${tagExists(tagName) ? tagName : base.slice(0, 7)}):\n`);
  console.log(git("log", "--no-merges", "--format=  %h %s", `${base}..HEAD`) || "  (no commits)");
  console.log(git("diff", "--stat", base, "--", ".", ":(exclude)package-lock.json"));
  console.log("Choose: patch (Small Update: fixes, refinements, small additions) or update (Big Update: significant new features or workflows). Major only on an explicit instruction.");
}

/** Tags the committed release. Local only: pushing it is up to you. */
function tag() {
  if (!inRepo()) fail("Not in the Taskeni Git repository.");
  const name = V.releaseTag(current);
  if (tagExists(name)) fail(`The tag ${name} already exists.`);
  if (git("show", "HEAD:VERSION").trim() !== current) fail(`HEAD doesn't contain VERSION ${current}; commit the release first.`);
  if (git("status", "--porcelain", "--", ...Object.values(FILES)).trim()) fail("The release files have uncommitted changes; commit them first.");
  const entry = parseEntries(read(FILES.changelog)).find((e) => e.version === current);
  const label = entry?.release ? V.RELEASE_LABELS[entry.release] : "Release";
  git("tag", "-a", name, "-m", `Taskeni ${current} (${label})${entry?.title ? `: ${entry.title}` : ""}`);
  console.log(`✓ Tagged ${git("rev-parse", "--short", "HEAD").trim()} as ${name} (not pushed).`);
}

function changelogVersions(source) {
  return parseEntries(source).map((e) => e.version);
}

function parseEntries(source) {
  return [...source.matchAll(/^ {4}version: "([^"]*)",\n(?: {4}release: "([^"]*)",\n)?/gm)].map((m) => {
    const title = source.slice(m.index).match(/^ {4}title: ("(?:[^"\\]|\\.)*"),$/m);
    return { version: m[1], release: m[2], title: title ? JSON.parse(title[1]) : undefined };
  });
}

function addChangelogEntry(source, e) {
  const at = source.indexOf(CHANGELOG_START);
  if (at < 0) fail(`Couldn't find "${CHANGELOG_START.trim()}" in ${FILES.changelog}.`);
  const tags = e.tags.length ? `\n    tags: [${e.tags.map((t) => JSON.stringify(t)).join(", ")}],` : "";
  const body = e.body.replaceAll("\\", "\\\\").replaceAll("`", "\\`").replaceAll("${", "\\${");
  const entry = `  {
    date: "${e.date}",
    version: "${e.version}",
    release: "${e.release}",
    releasedAt: "${e.releasedAt}",
    gitTag: "${e.gitTag}",
    title: ${JSON.stringify(e.title)},${tags}
    body: \`${body}\`,
  },
`;
  const insertAt = at + CHANGELOG_START.length;
  return source.slice(0, insertAt) + entry + source.slice(insertAt);
}

/** The lock file's own version, at the top and under packages[""] (never a dependency's). */
function setLockVersion(text, version) {
  const top = replaceIn(text, /^(  "version": )"[^"]*"/m, `$1"${version}"`, FILES.lock);
  return replaceIn(top, /("packages": \{\n    "": \{\n      "name": "[^"]*",\n      "version": )"[^"]*"/, `$1"${version}"`, FILES.lock);
}

function replaceIn(text, pattern, replacement, file) {
  if (!new RegExp(pattern.source, pattern.flags.replace("g", "")).test(text)) fail(`Couldn't find the version in ${file}.`);
  return text.replace(pattern, replacement);
}

/** Writes every file or, if anything fails part way, puts back the ones already written. */
function writeAllOrNothing(writes) {
  const originals = Object.fromEntries(Object.keys(writes).map((f) => [f, read(f)]));
  const staged = [];
  const done = [];
  try {
    for (const [f, text] of Object.entries(writes)) {
      writeFileSync(root + f + ".release-tmp", text);
      staged.push(f);
    }
    for (const f of Object.keys(writes)) {
      renameSync(root + f + ".release-tmp", root + f);
      done.push(f);
    }
  } catch (e) {
    for (const f of done) writeFileSync(root + f, originals[f]);
    for (const f of staged) rmSync(root + f + ".release-tmp", { force: true });
    fail(`Release not written (nothing changed): ${e.message}`);
  }
}

function git(...args) {
  return execFileSync("git", args, { cwd: root, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] });
}

function inRepo() {
  try {
    return git("rev-parse", "--show-toplevel").trim() + "/" === root;
  } catch {
    return false;
  }
}

function tagExists(name) {
  try {
    git("rev-parse", "--verify", "--quiet", `refs/tags/${name}`);
    return true;
  } catch {
    return false;
  }
}

function nowIso() {
  const d = new Date();
  const pad = (n) => String(Math.abs(n)).padStart(2, "0");
  const off = -d.getTimezoneOffset();
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}:${pad(d.getSeconds())}${off >= 0 ? "+" : "-"}${pad(Math.trunc(off / 60))}:${pad(off % 60)}`;
}

function parseArgs(args) {
  const opts = { added: [], improved: [], fixed: [], breaking: [], tag: [], dryRun: false };
  const single = { "--title": "title", "--notes": "notes", "--at": "at", "--confirm-major": "confirmMajor" };
  let cmd;
  for (let i = 0; i < args.length; i++) {
    const a = args[i];
    const value = () => (i + 1 < args.length ? args[++i] : fail(`${a} needs a value.`));
    if (a === "--dry-run") opts.dryRun = true;
    else if (["--added", "--improved", "--fixed", "--breaking", "--tag"].includes(a)) opts[a.slice(2)].push(value());
    else if (single[a]) opts[single[a]] = value();
    else if (a.startsWith("--")) fail(`Unknown option ${a}.`);
    else if (cmd === undefined) cmd = a;
    else fail(`Unexpected "${a}".`);
  }
  return { cmd, opts };
}
