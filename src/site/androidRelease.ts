import { cacheLife } from "next/cache";

/*
 * The Android app as a direct APK download from taskeni.app (the owner's choice until Google Play
 * opens production access). The Android session uploads each build to the taskeni-downloads Blob
 * store and rewrites android/latest.json: { displayVersion, versionCode, apk: { url, size, sha256 },
 * minimumAndroid }. The site reads it (cached for a minute), so a release goes live without a
 * deploy. Same pattern as ./windowsRelease.ts.
 */

export const ANDROID_DOWNLOADS = "https://99hjnor5vkdn6n82.public.blob.vercel-storage.com/android";

export type AndroidRelease = {
  version: string;
  versionCode: number;
  minimumAndroid: string;
  apk: { url: string; size: number; sha256: string };
};

/** latest.json → a release, or null when it has no APK in our own store. */
export function parseAndroidRelease(raw: unknown): AndroidRelease | null {
  if (!raw || typeof raw !== "object") return null;
  const r = raw as Record<string, unknown>;
  const version = typeof r.displayVersion === "string" ? r.displayVersion : typeof r.version === "string" ? r.version : null;
  const a = (r.apk && typeof r.apk === "object" ? r.apk : null) as Record<string, unknown> | null;
  // Only ever send people to a file in our own store that is an APK.
  if (!version || !a || typeof a.url !== "string" || !a.url.startsWith(`${ANDROID_DOWNLOADS}/`) || !a.url.toLowerCase().endsWith(".apk")) return null;
  return {
    version,
    versionCode: Number(r.versionCode) || 0,
    minimumAndroid: String(r.minimumAndroid ?? "12"),
    apk: { url: a.url, size: Number(a.size) || 0, sha256: String(a.sha256 ?? "") },
  };
}

/** The newest Android build, or null before the first one (or if the store can't be reached). */
export async function androidRelease(): Promise<AndroidRelease | null> {
  "use cache";
  cacheLife("minutes");
  try {
    const res = await fetch(`${ANDROID_DOWNLOADS}/latest.json`);
    if (!res.ok) return null;
    return parseAndroidRelease(await res.json());
  } catch {
    return null;
  }
}

/** "12" or "12.0" → "Android 12 or later". */
export const androidLabel = (min: string) => `Android ${String(min).replace(/\.0$/, "") || "12"} or later`;
