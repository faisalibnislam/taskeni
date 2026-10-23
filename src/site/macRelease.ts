import { cacheLife } from "next/cache";

/*
 * The Mac app people download from taskeni.app. apple/scripts/release-mac.sh uploads each build
 * to the taskeni-downloads Blob store: the disk image (a new name per build), the Sparkle appcast
 * that updates installed copies, and latest.json, which points at the newest image. The site reads
 * those (cached for a minute) so a release goes live without a deploy.
 */

export const MAC_DOWNLOADS = "https://99hjnor5vkdn6n82.public.blob.vercel-storage.com/mac";

export type MacRelease = {
  version: string;
  build: number;
  url: string;
  size: number;
  sha256: string;
  minimumSystemVersion: string;
  publishedAt: string;
};

/** The newest Mac release, or null before the first one (or if the store can't be reached). */
export async function macRelease(): Promise<MacRelease | null> {
  "use cache";
  cacheLife("minutes");
  try {
    const res = await fetch(`${MAC_DOWNLOADS}/latest.json`);
    if (!res.ok) return null;
    const r = (await res.json()) as Partial<MacRelease>;
    // Only ever send people to an image in our own store.
    if (typeof r.version !== "string" || typeof r.url !== "string" || !r.url.startsWith(`${MAC_DOWNLOADS}/`) || !r.url.endsWith(".dmg")) return null;
    return {
      version: r.version,
      build: Number(r.build) || 0,
      url: r.url,
      size: Number(r.size) || 0,
      sha256: String(r.sha256 ?? ""),
      minimumSystemVersion: String(r.minimumSystemVersion ?? "26.0"),
      publishedAt: String(r.publishedAt ?? ""),
    };
  } catch {
    return null;
  }
}

/** The Sparkle appcast, as published (null if it can't be read). */
export async function macAppcast(): Promise<string | null> {
  "use cache";
  cacheLife("minutes");
  try {
    const res = await fetch(`${MAC_DOWNLOADS}/appcast.xml`);
    return res.ok ? await res.text() : null;
  } catch {
    return null;
  }
}
