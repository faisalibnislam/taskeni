import { cacheLife } from "next/cache";

/*
 * The Linux app people download from taskeni.app. desktop/scripts/release-linux.sh uploads each
 * build to the taskeni-downloads Blob store under linux/b<build>/ (AppImage, .deb and .rpm for
 * x86_64 and aarch64, plus SHA256SUMS) and rewrites linux/latest.json. The site reads it (cached
 * for a minute), so a release goes live without a deploy. Same pattern as ./macRelease.ts.
 */

export const LINUX_DOWNLOADS = "https://99hjnor5vkdn6n82.public.blob.vercel-storage.com/linux";

/** Store badges appear only once the owner has published there (flip these then). */
export const LINUX_STORES_LIVE = { flathub: false, snap: false };

export const LINUX_FORMATS = ["appimage", "deb", "rpm"] as const;
export const LINUX_ARCHES = ["x86_64", "aarch64"] as const;
export type LinuxFormat = (typeof LINUX_FORMATS)[number];
export type LinuxArch = (typeof LINUX_ARCHES)[number];

export type LinuxPackage = { url: string; size: number; sha256: string };

export type LinuxRelease = {
  version: string;
  build: number;
  publishedAt: string;
  packages: Partial<Record<LinuxFormat, Partial<Record<LinuxArch, LinuxPackage>>>>;
  stores: { flathub?: string; snap?: string };
};

const EXT: Record<LinuxFormat, string> = { appimage: ".AppImage", deb: ".deb", rpm: ".rpm" };
const STORE_HOSTS: Record<"flathub" | "snap", string> = { flathub: "https://flathub.org/", snap: "https://snapcraft.io/" };

/** latest.json → a release, keeping only packages in our own store (null when unusable). */
export function parseLinuxRelease(raw: unknown): LinuxRelease | null {
  if (!raw || typeof raw !== "object") return null;
  const r = raw as Record<string, unknown>;
  // latest.json is also the Tauri updater feed: "version" is SemVer (1.3.7), "displayVersion" the human one (1.3.07).
  const version = typeof r.displayVersion === "string" ? r.displayVersion : typeof r.version === "string" ? r.version : null;
  if (!version || !r.packages || typeof r.packages !== "object") return null;
  const packages: LinuxRelease["packages"] = {};
  for (const format of LINUX_FORMATS) {
    const byArch = (r.packages as Record<string, unknown>)[format];
    if (!byArch || typeof byArch !== "object") continue;
    for (const arch of LINUX_ARCHES) {
      const p = (byArch as Record<string, unknown>)[arch] as Record<string, unknown> | undefined;
      // Only ever send people to a file in our own store, of the format it claims to be.
      if (!p || typeof p.url !== "string" || !p.url.startsWith(`${LINUX_DOWNLOADS}/`) || !p.url.endsWith(EXT[format])) continue;
      (packages[format] ||= {})[arch] = { url: p.url, size: Number(p.size) || 0, sha256: String(p.sha256 ?? "") };
    }
  }
  if (!Object.keys(packages).length) return null;
  const stores: LinuxRelease["stores"] = {};
  const s = (r.stores && typeof r.stores === "object" ? r.stores : {}) as Record<string, unknown>;
  for (const key of ["flathub", "snap"] as const) {
    const url = s[key];
    if (typeof url === "string" && url.startsWith(STORE_HOSTS[key])) stores[key] = url;
  }
  return { version, build: Number(r.build) || 0, publishedAt: String(r.publishedAt ?? r.pub_date ?? ""), packages, stores };
}

/** The newest Linux release, or null before the first one (or if the store can't be reached). */
export async function linuxRelease(): Promise<LinuxRelease | null> {
  "use cache";
  cacheLife("minutes");
  try {
    const res = await fetch(`${LINUX_DOWNLOADS}/latest.json`);
    if (!res.ok) return null;
    return parseLinuxRelease(await res.json());
  } catch {
    return null;
  }
}

/** The package for a format and architecture, or null when that build wasn't published. */
export function linuxPackage(release: LinuxRelease | null, format: LinuxFormat = "appimage", arch: LinuxArch = "x86_64"): LinuxPackage | null {
  return (release && release.packages[format] && release.packages[format]![arch]) || null;
}
