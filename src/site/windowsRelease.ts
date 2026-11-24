import { cacheLife } from "next/cache";

/*
 * The Windows app people download from taskeni.app. The desktop release script uploads each build
 * to the taskeni-downloads Blob store under windows/b<build>/ and rewrites windows/latest.json,
 * which is also the Tauri updater feed (`platforms`), with extras for this page: displayVersion,
 * build, exe (the per-user NSIS installer) and msi (per-machine, for IT). The site reads it
 * (cached for a minute), so a release goes live without a deploy. Same pattern as ./macRelease.ts.
 */

export const WINDOWS_DOWNLOADS = "https://99hjnor5vkdn6n82.public.blob.vercel-storage.com/windows";

export type WindowsInstaller = { url: string; size: number; sha256: string };

export type WindowsRelease = {
  version: string;
  build: number;
  publishedAt: string;
  minimumSystemVersion: string;
  exe: WindowsInstaller | null;
  msi: WindowsInstaller | null;
};

function installer(x: unknown, ext: string): WindowsInstaller | null {
  if (!x || typeof x !== "object") return null;
  const p = x as Record<string, unknown>;
  // Only ever send people to a file in our own store, of the kind it claims to be.
  if (typeof p.url !== "string" || !p.url.startsWith(`${WINDOWS_DOWNLOADS}/`) || !p.url.toLowerCase().endsWith(ext)) return null;
  return { url: p.url, size: Number(p.size) || 0, sha256: String(p.sha256 ?? "") };
}

/** latest.json → a release (null when it has no usable installer). */
export function parseWindowsRelease(raw: unknown): WindowsRelease | null {
  if (!raw || typeof raw !== "object") return null;
  const r = raw as Record<string, unknown>;
  const version = typeof r.displayVersion === "string" ? r.displayVersion : typeof r.version === "string" ? r.version : null;
  const exe = installer(r.exe, ".exe");
  const msi = installer(r.msi, ".msi");
  if (!version || (!exe && !msi)) return null;
  return {
    version,
    build: Number(r.build) || 0,
    publishedAt: String(r.pub_date ?? r.publishedAt ?? ""),
    minimumSystemVersion: String(r.minimumSystemVersion ?? "10.0.17763"),
    exe,
    msi,
  };
}

/** The newest Windows release, or null before the first one (or if the store can't be reached). */
export async function windowsRelease(): Promise<WindowsRelease | null> {
  "use cache";
  cacheLife("minutes");
  try {
    const res = await fetch(`${WINDOWS_DOWNLOADS}/latest.json`);
    if (!res.ok) return null;
    return parseWindowsRelease(await res.json());
  } catch {
    return null;
  }
}

// Windows 10 builds by version (Windows 11 starts at 22000).
const WIN10: [number, string][] = [[19045, "22H2"], [19044, "21H2"], [19043, "21H1"], [19042, "20H2"], [19041, "2004"], [18363, "1909"], [18362, "1903"], [17763, "1809"]];

/** "10.0.17763" → "Windows 10 version 1809 or later". */
export function windowsLabel(min: string): string {
  const build = Number(min.split(".")[2]) || 0;
  if (build >= 22000) return "Windows 11 or later";
  const named = WIN10.find(([b]) => b === build);
  return named ? `Windows 10 version ${named[1]} or later` : "Windows 10 or later";
}
