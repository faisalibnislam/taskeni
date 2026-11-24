import { execFileSync } from "node:child_process";
import { cpSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, realpathSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { afterEach, describe, expect, it } from "vitest";
import { CHANGELOG } from "../site/content/changelog";
import { getReleaseHistory } from "../site/content/releases";
import { getCurrentVersion } from "./appVersion";
import {
  chooseReleaseType,
  compareVersions,
  FIRST_VERSION,
  formatVersion,
  incrementMajor,
  incrementPatch,
  incrementUpdate,
  nextVersion,
  normalizeVersion,
  parseVersion,
  RELEASE_LABELS,
  releaseTag,
  requireVersion,
  validateVersion,
  versionLabel,
} from "./version";

const major = (v: string) => ({ explicitMajorRelease: true as const, confirmVersion: v });

describe("format and validation", () => {
  it("accepts MAJOR.UPDATE.PATCH of any size", () => {
    for (const ok of ["1.0.00", "1.0.01", "1.0.09", "1.0.10", "1.1.01", "1.9.99", "1.10.100", "1.100.1000", "10.1000.10000", "10.250.1500", "0.0.00", "123456789012345678901234567890.0.00"]) {
      expect(validateVersion(ok), ok).toBe(true);
    }
  });

  it("rejects a one-digit PATCH, leading zeros and anything else", () => {
    for (const bad of ["1.0.1", "1.0.001", "1.01.00", "01.0.00", "1.0.010", "1.0", "1", "v1.0.00", "1.0.00-beta", "-1.0.00", "1.-1.00", "1.0.-01", "1.5.0.00", "1.0.00.", "1..00", "a.b.cd", " 1.0.00", ""]) {
      expect(validateVersion(bad), bad).toBe(false);
    }
    expect(validateVersion(100)).toBe(false);
    expect(validateVersion(undefined)).toBe(false);
    expect(() => requireVersion("1.0.1")).toThrow(/MAJOR\.UPDATE\.PATCH/);
  });

  it("formats PATCH with at least two digits and nothing truncated", () => {
    expect(formatVersion(1, 0, 0)).toBe("1.0.00");
    expect(formatVersion(1, 0, 9)).toBe("1.0.09");
    expect(formatVersion(1, 0, 10)).toBe("1.0.10");
    expect(formatVersion(1, 10, 100)).toBe("1.10.100");
    expect(formatVersion(1, 100, 1000)).toBe("1.100.1000");
    expect(formatVersion(BigInt(10), BigInt(1000), BigInt(10000))).toBe("10.1000.10000");
    expect(formatVersion("1", "2", "3")).toBe("1.2.03");
  });

  it("normalizes a one-digit PATCH, and nothing it can't read", () => {
    expect(normalizeVersion("1.0.0")).toBe("1.0.00");
    expect(normalizeVersion("1.0.9")).toBe("1.0.09");
    expect(normalizeVersion("1.0.10")).toBe("1.0.10");
    expect(normalizeVersion("1.10.100")).toBe("1.10.100");
    expect(normalizeVersion("1.100.1000")).toBe("1.100.1000");
    expect(normalizeVersion("1.0.001")).toBeNull();
    expect(normalizeVersion("1.01.00")).toBeNull();
    expect(normalizeVersion("1.0")).toBeNull();
  });

  it("rejects negative, fractional and unsafe parts", () => {
    expect(() => formatVersion(-1, 0, 0)).toThrow();
    expect(() => formatVersion(1, -BigInt(1), 0)).toThrow();
    expect(() => formatVersion(1, 0, 1.5)).toThrow();
    expect(() => formatVersion(1, Number.NaN, 0)).toThrow();
    expect(() => formatVersion(1, 0, Infinity)).toThrow();
    expect(() => formatVersion(2 ** 60, 0, 0)).toThrow(); // past 2^53 a number isn't exact: use bigint
    expect(() => formatVersion("1e3", 0, 0)).toThrow();
    expect(() => formatVersion("-2", 0, 0)).toThrow();
  });

  it("parses into exact BigInts and round-trips", () => {
    expect(parseVersion("1.2.03")).toEqual({ major: BigInt(1), update: BigInt(2), patch: BigInt(3) });
    expect(parseVersion(" 2.0.10\n")).toEqual({ major: BigInt(2), update: BigInt(0), patch: BigInt(10) });
    const huge = "98765432109876543210.12345678901234567890.55555555555555555555";
    expect(parseVersion(huge)?.patch).toBe(BigInt("55555555555555555555"));
    for (const v of ["1.0.00", "4.7.31", "1.10.100", huge]) {
      const p = requireVersion(v);
      expect(formatVersion(p.major, p.update, p.patch)).toBe(v);
    }
  });
});

describe("incrementing", () => {
  it("Major adds one to MAJOR and resets to .0.00", () => {
    for (const [from, to] of [["1.0.00", "2.0.00"], ["1.5.25", "2.0.00"], ["1.9.99", "2.0.00"], ["1.100.1000", "2.0.00"], ["9.999.9999", "10.0.00"]]) {
      expect(incrementMajor(from, major(to))).toBe(to);
      expect(nextVersion(from, "major", major(to))).toBe(to);
    }
  });

  it("Big Update adds one to UPDATE, keeps PATCH, never rolls over", () => {
    for (const [from, to] of [["1.0.00", "1.1.00"], ["1.0.05", "1.1.05"], ["1.9.99", "1.10.99"], ["1.10.100", "1.11.100"], ["1.99.999", "1.100.999"], ["2.100.1000", "2.101.1000"]]) {
      expect(incrementUpdate(from)).toBe(to);
      expect(nextVersion(from, "update")).toBe(to);
    }
  });

  it("Small Update adds one to PATCH, never rolls over", () => {
    for (const [from, to] of [["1.0.00", "1.0.01"], ["1.0.09", "1.0.10"], ["1.0.99", "1.0.100"], ["1.9.99", "1.9.100"], ["1.10.100", "1.10.101"], ["1.100.999", "1.100.1000"]]) {
      expect(incrementPatch(from)).toBe(to);
      expect(nextVersion(from, "patch")).toBe(to);
    }
  });

  it("stays exact with very large numbers", () => {
    expect(incrementPatch("1.0.9007199254740993")).toBe("1.0.9007199254740994");
    expect(incrementUpdate("1.99999999999999999999.00")).toBe("1.100000000000000000000.00");
    expect(incrementMajor("99999999999999999999.5.05", major("100000000000000000000.0.00"))).toBe("100000000000000000000.0.00");
  });

  it("thousands of releases in a row stay valid and only move forward", () => {
    let v = "1.0.00";
    for (let i = 0; i < 2000; i++) {
      const next = nextVersion(v, i % 7 === 0 ? "update" : "patch");
      expect(validateVersion(next), next).toBe(true);
      expect(compareVersions(next, v)).toBe(1);
      v = next;
    }
    expect(v).toBe("1.286.1714");
  });

  it("refuses bad input", () => {
    expect(() => incrementPatch("1.0.1")).toThrow();
    expect(() => incrementUpdate("1.01.00")).toThrow();
    // @ts-expect-error not a release type
    expect(() => nextVersion("1.0.00", "minor")).toThrow(/release type/);
  });
});

describe("authorization", () => {
  it("a major release needs an explicit, exact confirmation", () => {
    // @ts-expect-error no authorization
    expect(() => incrementMajor("1.4.12")).toThrow(/explicit/);
    expect(() => nextVersion("1.4.12", "major")).toThrow(/explicit/);
    // @ts-expect-error not a real authorization
    expect(() => incrementMajor("1.4.12", { explicitMajorRelease: "yes", confirmVersion: "2.0.00" })).toThrow(/explicit/);
    expect(() => incrementMajor("1.4.12", major("3.0.00"))).toThrow(/makes 2\.0\.00/);
    expect(incrementMajor("1.4.12", major("2.0.00"))).toBe("2.0.00");
  });

  it("Big and Small Updates never change MAJOR", () => {
    for (const v of ["1.0.00", "1.9.99", "1.99.99", "3.999.9999", "7.0.99"]) {
      expect(requireVersion(incrementUpdate(v)).major).toBe(requireVersion(v).major);
      expect(requireVersion(incrementPatch(v)).major).toBe(requireVersion(v).major);
      expect(requireVersion(incrementPatch(v)).update).toBe(requireVersion(v).update);
    }
  });

  it("an explicit request always beats a classification, which can never pick Major", () => {
    expect(chooseReleaseType({ requested: "patch", suggested: "update" })).toBe("patch");
    expect(chooseReleaseType({ requested: "update", suggested: "patch" })).toBe("update");
    expect(chooseReleaseType({ requested: "major", suggested: "patch" })).toBe("major");
    expect(chooseReleaseType({ suggested: "update" })).toBe("update");
    expect(chooseReleaseType({ suggested: "patch" })).toBe("patch");
    expect(chooseReleaseType({})).toBe("patch"); // unclear: Small Update
    expect(() => chooseReleaseType({ suggested: "major" })).toThrow(/only Major when you ask/);
  });

  it("nothing but the release script moves the version", () => {
    const root = fileURLToPath(new URL("../..", import.meta.url));
    const pkg = JSON.parse(readFileSync(join(root, "package.json"), "utf8"));
    for (const [name, script] of Object.entries<string>(pkg.scripts)) {
      if (script.includes("release.mjs")) expect(["release", "release:check"]).toContain(name);
      expect(name).not.toMatch(/^(pre|post)/); // no npm hook runs a release on build, test or install
    }
    const vercel = JSON.parse(readFileSync(join(root, "vercel.json"), "utf8"));
    expect(vercel.buildCommand).not.toMatch(/release|version/);
    expect(readFileSync(join(root, "next.config.ts"), "utf8")).not.toMatch(/writeFile/);

    // The increment functions are used only by the release script.
    const users: string[] = [];
    const walk = (dir: string) => {
      for (const e of readdirSync(dir, { withFileTypes: true })) {
        const p = join(dir, e.name);
        if (e.isDirectory()) {
          if (e.name !== "node_modules" && e.name !== "_generated") walk(p);
        } else if (/\.(ts|tsx|js|jsx|mjs)$/.test(e.name) && /\b(incrementMajor|incrementUpdate|incrementPatch|nextVersion)\(/.test(readFileSync(p, "utf8"))) {
          users.push(p.slice(root.length));
        }
      }
    };
    for (const d of ["src", "convex", "scripts"]) walk(join(root, d));
    expect(users.sort()).toEqual(["scripts/release.mjs", "src/shared/version.test.ts", "src/shared/version.ts"]);
  });
});

describe("comparing", () => {
  it("compares each part as a number, across digit lengths", () => {
    expect(compareVersions("1.0.00", "1.0.00")).toBe(0);
    expect(compareVersions("1.0.09", "1.0.10")).toBe(-1);
    expect(compareVersions("1.0.99", "1.0.100")).toBe(-1);
    expect(compareVersions("1.9.99", "1.10.00")).toBe(-1);
    expect(compareVersions("1.100.00", "1.99.999")).toBe(1);
    expect(compareVersions("10.0.00", "9.999.9999")).toBe(1);
    expect(compareVersions("2.0.00", "1.100.1000")).toBe(1);
    expect(compareVersions("123456789012345678901.0.00", "123456789012345678900.9.99")).toBe(1);
    expect(compareVersions({ major: BigInt(1), update: BigInt(0), patch: BigInt(1) }, "1.0.00")).toBe(1);
    expect(() => compareVersions("1.0.1", "1.0.00")).toThrow();
  });

  it("sorts unlike text sorting", () => {
    const versions = ["1.10.00", "1.9.99", "1.0.100", "1.0.99", "10.0.00", "2.0.00"];
    expect([...versions].sort()).not.toEqual([...versions].sort(compareVersions));
    expect([...versions].sort(compareVersions)).toEqual(["1.0.99", "1.0.100", "1.9.99", "1.10.00", "2.0.00", "10.0.00"]);
  });
});

describe("labels and tags", () => {
  it("shows the version the same way everywhere", () => {
    expect(versionLabel("1.10.100")).toBe("Version 1.10.100");
    expect(versionLabel("1.2.02", { platform: "macos", version: "1.2.02" })).toBe("Version 1.2.02");
    expect(versionLabel("1.2.02", { platform: "macos", version: "1.2.01" })).toBe("Version 1.2.02 · Mac app 1.2.01");
    expect(versionLabel("1.2.02", { platform: "ios", version: "1.3.02" })).toBe("Version 1.2.02 · iPhone and iPad app 1.3.02");
    expect(versionLabel("1.2.02", { platform: "macos", version: "1.0" })).toBe("Version 1.2.02");
    expect(versionLabel("1.2.02", { platform: "android", version: "1.3.02" })).toBe("Version 1.2.02 · Android app 1.3.02");
    expect(versionLabel("1.2.02", { platform: "windows", version: "1.3.02" })).toBe("Version 1.2.02 · Windows app 1.3.02");
    expect(versionLabel(undefined)).toBe("Version unknown");
    expect(RELEASE_LABELS).toEqual({ major: "Major", update: "Big Update", patch: "Small Update" });
  });

  it("tags releases as v<version>", () => {
    expect(releaseTag("1.10.100")).toBe("v1.10.100");
    expect(() => releaseTag("1.0.1")).toThrow();
  });
});

/* ───────── the repository's copies of the version ───────── */

const root = realpathSync(fileURLToPath(new URL("../..", import.meta.url)));
const read = (f: string) => readFileSync(join(root, f), "utf8");
const VERSION = read("VERSION").trim();

describe("the current version", () => {
  it("is valid and the same everywhere", () => {
    expect(validateVersion(VERSION)).toBe(true);
    expect(JSON.parse(read("package.json")).version).toBe(VERSION);
    expect([...read("apple/project.yml").matchAll(/MARKETING_VERSION:\s*"([^"]*)"/g)].map((m) => m[1])).toEqual([VERSION]);
    for (const [, v] of read("apple/Taskeni.xcodeproj/project.pbxproj").matchAll(/MARKETING_VERSION = ([^;]*);/g)) expect(v).toBe(VERSION);
    expect(execFileSync(process.execPath, [join(root, "scripts/release.mjs"), "check"], { encoding: "utf8" })).toContain(VERSION);
  });

  it("is what getCurrentVersion returns in a build", () => {
    const before = process.env.NEXT_PUBLIC_TASKENI_VERSION;
    try {
      process.env.NEXT_PUBLIC_TASKENI_VERSION = VERSION;
      expect(getCurrentVersion()).toBe(VERSION);
      process.env.NEXT_PUBLIC_TASKENI_VERSION = "1.0.1";
      expect(() => getCurrentVersion()).toThrow();
    } finally {
      if (before === undefined) delete process.env.NEXT_PUBLIC_TASKENI_VERSION;
      else process.env.NEXT_PUBLIC_TASKENI_VERSION = before;
    }
  });

  it("is the newest release, and the history is complete and in order", () => {
    const history = getReleaseHistory();
    expect(history[0].version).toBe(VERSION);
    expect(history.at(-1)?.version).toBe(FIRST_VERSION);
    expect(history.map((r) => r.version)).toEqual(CHANGELOG.filter((e) => e.version).map((e) => e.version));
    for (let i = 1; i < history.length; i++) expect(compareVersions(history[i - 1].version, history[i].version)).toBe(1);
    // Releases cut before this system are kept as they were.
    expect(history.map((r) => `${r.version} ${r.label} ${r.commit}`).slice(-6)).toEqual([
      "1.2.02 Small Update e336ef5",
      "1.2.01 Small Update 4378ca8",
      "1.2.00 Big Update a3d96f5",
      "1.1.00 Big Update 6f397a7",
      "1.0.01 Small Update 22733d2",
      "1.0.00 Major 5418bb5",
    ]);
    for (const r of history) {
      expect(r.releasedAt).toMatch(/^\d{4}-\d{2}-\d{2}T/);
      expect(r.gitTag).toBe(`v${r.version}`);
    }
  });
});

/* ───────── the release script, on a copy of the files it touches ───────── */

const FILES = ["VERSION", "package.json", "package-lock.json", "apple/project.yml", "apple/Taskeni.xcodeproj/project.pbxproj", "src/site/content/changelog.ts", "scripts/release.mjs", "src/shared/version.ts"];
const CHANGELOG_FILE = "src/site/content/changelog.ts";
// Git in the sandbox ignores your own Git settings (signing, hooks) and has a name to commit with.
const GIT_ENV = { ...process.env, GIT_CONFIG_GLOBAL: "/dev/null", GIT_CONFIG_NOSYSTEM: "1", GIT_AUTHOR_NAME: "t", GIT_AUTHOR_EMAIL: "t@example.com", GIT_COMMITTER_NAME: "t", GIT_COMMITTER_EMAIL: "t@example.com" };
let dir = "";

function sandbox({ git = false } = {}) {
  dir = realpathSync(mkdtempSync(join(tmpdir(), "taskeni-release-")));
  for (const f of FILES) {
    mkdirSync(dirname(join(dir, f)), { recursive: true });
    cpSync(join(root, f), join(dir, f));
  }
  if (git) {
    gitIn("init", "-q");
    commitAll("start");
  }
}

function gitIn(...args: string[]) {
  return execFileSync("git", args, { cwd: dir, env: GIT_ENV, encoding: "utf8", stdio: "pipe" });
}
function commitAll(message: string) {
  gitIn("add", "-A");
  gitIn("commit", "-q", "-m", message);
}

function run(...args: string[]) {
  try {
    return { ok: true, out: execFileSync(process.execPath, [join(dir, "scripts/release.mjs"), ...args], { cwd: dir, env: GIT_ENV, encoding: "utf8", stdio: "pipe" }) };
  } catch (e) {
    const err = e as { stdout: string; stderr: string };
    return { ok: false, out: err.stdout + err.stderr };
  }
}

const inBox = (f: string) => readFileSync(join(dir, f), "utf8");
const snapshot = () => FILES.map(inBox);

afterEach(() => {
  if (dir) rmSync(dir, { recursive: true, force: true });
  dir = "";
});

describe("scripts/release.mjs", () => {
  it("cuts a Small Update everywhere and records it", { timeout: 20_000 }, () => {
    sandbox();
    const next = incrementPatch(VERSION);
    const r = run("patch", "--title", "Sharper due dates", "--fixed", "Due dates show the `weekday`.", "--fixed", "Costs ${nothing}.", "--improved", "Faster lists.", "--at", "2026-11-01T10:00:00+06:00");
    expect(r.ok, r.out).toBe(true);
    expect(r.out).toContain(`${VERSION} → ${next} (Small Update`);

    expect(inBox("VERSION")).toBe(next + "\n");
    expect(JSON.parse(inBox("package.json")).version).toBe(next);
    const lock = JSON.parse(inBox("package-lock.json"));
    expect([lock.version, lock.packages[""].version]).toEqual([next, next]);
    expect(inBox("apple/project.yml")).toContain(`MARKETING_VERSION: "${next}"`);
    expect(inBox("apple/project.yml")).toContain('CURRENT_PROJECT_VERSION: "1"'); // the build number is left alone
    expect(inBox("apple/Taskeni.xcodeproj/project.pbxproj")).not.toContain(`MARKETING_VERSION = ${VERSION};`);

    expect(inBox(CHANGELOG_FILE)).toContain(`  {
    date: "2026-11-01",
    version: "${next}",
    release: "patch",
    releasedAt: "2026-11-01T10:00:00+06:00",
    gitTag: "v${next}",
    title: "Sharper due dates",
    tags: ["Improved", "Fixed"],
    body: \`**Improved**

- Faster lists.

**Fixed**

- Due dates show the \\\`weekday\\\`.
- Costs \\\${nothing}.\`,
  },
  {
    date: "`);
    expect(run("check").ok).toBe(true);
  });

  it("Big Update keeps PATCH; history is kept", { timeout: 20_000 }, () => {
    sandbox();
    expect(run("update", "--title", "A", "--added", "a").ok).toBe(true);
    expect(inBox("VERSION").trim()).toBe(incrementUpdate(VERSION));
    const log = inBox(CHANGELOG_FILE);
    expect(log).toContain(read(CHANGELOG_FILE).slice(read(CHANGELOG_FILE).indexOf("[\n") + 2)); // every older entry, unchanged
  });

  it("a major release only happens with the exact version confirmed", { timeout: 20_000 }, () => {
    sandbox();
    const before = snapshot();
    const to = `${requireVersion(VERSION).major + BigInt(1)}.0.00`;
    let r = run("major", "--title", "B", "--breaking", "b");
    expect(r.ok).toBe(false);
    expect(r.out).toContain(`--confirm-major ${to}`);
    r = run("major", "--confirm-major", `${requireVersion(VERSION).major + BigInt(2)}.0.00`, "--title", "B", "--breaking", "b");
    expect(r.ok).toBe(false);
    expect(run("patch", "--confirm-major", to, "--title", "B", "--fixed", "b").ok).toBe(false);
    expect(snapshot()).toEqual(before);

    r = run("major", "--confirm-major", to, "--title", "B", "--breaking", "b");
    expect(r.ok, r.out).toBe(true);
    expect(inBox("VERSION").trim()).toBe(to);
    expect(inBox(CHANGELOG_FILE)).toContain(`release: "major"`);
    expect(inBox(CHANGELOG_FILE)).toContain(`tags: ["Breaking"]`);
  });

  it("refuses bad requests and writes nothing", { timeout: 20_000 }, () => {
    sandbox();
    const before = snapshot();
    expect(run("patch", "--fixed", "x").out).toMatch(/summary/);
    expect(run("patch", "--title", "x").out).toMatch(/what changed/i);
    expect(run("minor", "--title", "x", "--fixed", "x").out).toMatch(/Unknown command/);
    expect(run("patch", "--title", "x", "--fixed", "x", "--at", "tomorrow").out).toMatch(/ISO/);
    expect(run("patch", "--title", "x", "--fixed", "x", "--dry-run").ok).toBe(true);
    expect(snapshot()).toEqual(before);
  });

  it("refuses duplicates and downgrades", { timeout: 20_000 }, () => {
    sandbox();
    const next = incrementPatch(VERSION);
    const original = inBox(CHANGELOG_FILE);
    const older = CHANGELOG.filter((e) => e.version)[1].version!;

    // An older entry already claims the next version.
    writeFileSync(join(dir, CHANGELOG_FILE), original.replace(`version: "${older}",`, `version: "${next}",`));
    let r = run("patch", "--title", "x", "--fixed", "x");
    expect(r.ok).toBe(false);
    expect(r.out).toMatch(new RegExp(`${next.replaceAll(".", "\\.")} is already in the changelog|lists`));

    // VERSION behind the newest release.
    writeFileSync(join(dir, CHANGELOG_FILE), original.replace(`version: "${VERSION}",`, `version: "${incrementUpdate(VERSION)}",`));
    r = run("patch", "--title", "x", "--fixed", "x");
    expect(r.ok).toBe(false);
    expect(r.out).toMatch(/Fix these before releasing/);
    expect(inBox("VERSION").trim()).toBe(VERSION);

    // A malformed VERSION.
    writeFileSync(join(dir, "VERSION"), "1.0.1\n");
    expect(run("check").ok).toBe(false);
  });

  it("leaves every file as it was when it can't finish", { timeout: 20_000 }, () => {
    sandbox();
    const before = snapshot();
    // The Xcode project lost its version: found only after the other files are prepared.
    writeFileSync(join(dir, "apple/Taskeni.xcodeproj/project.pbxproj"), "// no version here\n");
    let r = run("patch", "--title", "x", "--fixed", "x");
    expect(r.ok).toBe(false);
    writeFileSync(join(dir, "apple/Taskeni.xcodeproj/project.pbxproj"), before[FILES.indexOf("apple/Taskeni.xcodeproj/project.pbxproj")]);
    // A file can't be written.
    mkdirSync(join(dir, CHANGELOG_FILE + ".release-tmp"));
    r = run("patch", "--title", "x", "--fixed", "x");
    expect(r.ok).toBe(false);
    expect(r.out).toMatch(/nothing changed/);
    expect(snapshot()).toEqual(before);
  });

  it("with Git: one release at a time, tagged once", { timeout: 30_000 }, () => {
    sandbox({ git: true });
    const next = incrementPatch(VERSION);
    expect(run("patch", "--title", "x", "--fixed", "x").ok).toBe(true);
    let r = run("patch", "--title", "y", "--fixed", "y");
    expect(r.ok).toBe(false);
    expect(r.out).toMatch(/already prepared/);
    expect(run("tag").out).toMatch(/commit the release first/);

    commitAll(next);
    r = run("tag");
    expect(r.ok, r.out).toBe(true);
    expect(gitIn("tag", "-n1").trim().split(/\s+/).join(" ")).toBe(`v${next} Taskeni ${next} (Small Update): x`);
    expect(run("tag").out).toMatch(/already exists/);

    // The next version's tag exists already.
    gitIn("tag", `v${incrementPatch(next)}`);
    r = run("patch", "--title", "z", "--fixed", "z");
    expect(r.ok).toBe(false);
    expect(r.out).toMatch(/already exists/);

    expect(run("changes").out).toContain(`Since ${next} (v${next})`);
  });
});
