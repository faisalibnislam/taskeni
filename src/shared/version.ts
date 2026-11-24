/*
 * Taskeni's version number — one for the web app, the Mac app and the iPhone/iPad app.
 *
 * MAJOR.UPDATE.PATCH, e.g. 1.0.00, 1.0.09, 1.10.100, 10.250.1500. No part has a limit and none
 * rolls over into another. PATCH shows at least two digits (00–09), otherwise its plain value;
 * no part carries extra leading zeros (never 1.0.1, 1.0.001 or 1.01.00). Parts are BigInts, so
 * any size stays exact.
 *
 *   major (Major)          1.5.25 → 2.0.00    only on an explicit, confirmed major release
 *   update (Big Update)    1.9.99 → 1.10.99   PATCH is kept
 *   patch (Small Update)   1.0.99 → 1.0.100
 *
 * The number moves only when a release is cut (scripts/release.mjs); ordinary commits leave it
 * alone. Everything here is deterministic. Plain TypeScript with no imports, so Node runs it as
 * is from the release script.
 */

export type Version = { major: bigint; update: bigint; patch: bigint };
export type ReleaseType = "major" | "update" | "patch";
type Part = bigint | number | string;

// BigInt() calls, not 0n literals: the app compiles for ES2017.
const ZERO = BigInt(0);
const ONE = BigInt(1);
const TEN = BigInt(10);

export const RELEASE_TYPES: readonly ReleaseType[] = ["major", "update", "patch"];
export const RELEASE_LABELS: Record<ReleaseType, string> = { major: "Major", update: "Big Update", patch: "Small Update" };
export const FIRST_VERSION = "1.0.00";

/** The one accepted spelling. */
export const VERSION_PATTERN = /^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0\d|[1-9]\d+)$/;
/** Also accepted by normalizeVersion: a one-digit PATCH (1.0.9 → 1.0.09). */
const LOOSE_PATTERN = /^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(\d|0\d|[1-9]\d+)$/;

export function validateVersion(text: unknown): text is string {
  return typeof text === "string" && VERSION_PATTERN.test(text);
}

/** The parts of a version, or null for anything not spelled exactly as MAJOR.UPDATE.PATCH (spaces around it are ignored). */
export function parseVersion(text: string): Version | null {
  const m = VERSION_PATTERN.exec(String(text).trim());
  return m ? { major: BigInt(m[1]), update: BigInt(m[2]), patch: BigInt(m[3]) } : null;
}

/** Like parseVersion, but throws with a readable message. */
export function requireVersion(text: string): Version {
  const v = parseVersion(text);
  if (!v) throw new Error(`"${String(text).trim()}" isn't a Taskeni version: use MAJOR.UPDATE.PATCH, for example ${FIRST_VERSION} or 1.10.100.`);
  return v;
}

/** The proper spelling of a version written with a one-digit PATCH (1.0.0 → 1.0.00), or null if it can't be read. */
export function normalizeVersion(text: string): string | null {
  const m = LOOSE_PATTERN.exec(String(text).trim());
  return m ? formatVersion(m[1], m[2], m[3]) : null;
}

/** Whole, non-negative parts only. Numbers past 2^53 can't be exact, so pass those as bigint or a digit string. */
function toPart(value: Part, name: string): bigint {
  if (typeof value === "bigint") {
    if (value < ZERO) throw new Error(`${name} can't be negative.`);
    return value;
  }
  if (typeof value === "number") {
    if (!Number.isSafeInteger(value) || value < 0) throw new Error(`${name} must be a whole number from 0 up (got ${value}).`);
    return BigInt(value);
  }
  if (!/^\d+$/.test(value)) throw new Error(`${name} must be a whole number from 0 up (got "${value}").`);
  return BigInt(value);
}

export function formatVersion(major: Part, update: Part, patch: Part): string {
  const p = toPart(patch, "PATCH");
  return `${toPart(major, "MAJOR")}.${toPart(update, "UPDATE")}.${p < TEN ? "0" + p : String(p)}`;
}

const formatParts = (v: Version) => formatVersion(v.major, v.update, v.patch);
const cmp = (a: bigint, b: bigint) => (a < b ? -1 : a > b ? 1 : 0);

/** -1 when a is older than b, 0 when equal, 1 when a is newer. Compares each part as a number, never as text. */
export function compareVersions(a: string | Version, b: string | Version): -1 | 0 | 1 {
  const x = typeof a === "string" ? requireVersion(a) : a;
  const y = typeof b === "string" ? requireVersion(b) : b;
  return (cmp(x.major, y.major) || cmp(x.update, y.update) || cmp(x.patch, y.patch)) as -1 | 0 | 1;
}

/** Small Update: PATCH + 1, nothing else changes and nothing rolls over. */
export function incrementPatch(version: string): string {
  const v = requireVersion(version);
  return formatParts({ ...v, patch: v.patch + ONE });
}

/** Big Update: UPDATE + 1, PATCH kept, nothing rolls over. */
export function incrementUpdate(version: string): string {
  const v = requireVersion(version);
  return formatParts({ ...v, update: v.update + ONE });
}

/**
 * Proof that a person asked for this major release: they name the exact version it makes.
 * Nothing in Taskeni creates one by itself; the release script builds it from --confirm-major.
 */
export type MajorReleaseAuthorization = { explicitMajorRelease: true; confirmVersion: string };

/** Major: MAJOR + 1, UPDATE to 0 and PATCH to 00. Only with an authorization that names the result. */
export function incrementMajor(version: string, authorization: MajorReleaseAuthorization): string {
  const v = requireVersion(version);
  const next = formatParts({ major: v.major + ONE, update: ZERO, patch: ZERO });
  if (authorization?.explicitMajorRelease !== true) throw new Error("A major release needs an explicit instruction; it never happens by itself.");
  if (authorization.confirmVersion !== next) throw new Error(`This major release makes ${next}; confirm that exact version to go ahead.`);
  return next;
}

export function isReleaseType(text: unknown): text is ReleaseType {
  return typeof text === "string" && (RELEASE_TYPES as readonly string[]).includes(text);
}

/** The version after `current` for a release of this type. A major release needs its authorization. */
export function nextVersion(current: string, type: ReleaseType, authorization?: MajorReleaseAuthorization): string {
  if (type === "patch") return incrementPatch(current);
  if (type === "update") return incrementUpdate(current);
  if (type === "major") return incrementMajor(current, authorization as MajorReleaseAuthorization);
  throw new Error(`Unknown release type "${String(type)}": use ${RELEASE_TYPES.join(", ")}.`);
}

/**
 * The release type to use. An explicit request always wins. Without one, a suggested
 * classification (from looking at the changes) may pick Big or Small Update; when there is no
 * clear suggestion it's a Small Update. A suggestion can never make a release Major.
 */
export function chooseReleaseType({ requested, suggested }: { requested?: ReleaseType | null; suggested?: ReleaseType | null }): ReleaseType {
  if (requested) {
    if (!isReleaseType(requested)) throw new Error(`Unknown release type "${String(requested)}".`);
    return requested;
  }
  if (suggested === "major") throw new Error("A release is only Major when you ask for one; a classification can't choose it.");
  return suggested === "update" ? "update" : "patch";
}

/**
 * How the version is shown: "Version 1.2.02". Inside the Mac or iPhone/iPad app, whose own version
 * can lag the web app it shows, that version is added when it differs: "Version 1.2.02 · Mac app 1.2.01".
 */
export function versionLabel(web: string | undefined, app?: { platform?: string; version?: string } | null): string {
  const label = validateVersion(web) ? `Version ${web}` : "Version unknown";
  if (!app || !validateVersion(app.version) || app.version === web) return label;
  const names: Record<string, string> = { macos: "Mac app", android: "Android app", windows: "Windows app", linux: "Linux app" };
  return `${label} · ${(app.platform && names[app.platform]) || "iPhone and iPad app"} ${app.version}`;
}

/** The Git tag for a release: v1.10.100. */
export function releaseTag(version: string): string {
  requireVersion(version);
  return `v${version}`;
}
