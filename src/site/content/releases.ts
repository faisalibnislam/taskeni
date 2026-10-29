import { compareVersions, RELEASE_LABELS, releaseTag, type ReleaseType } from "@/shared/version";
import { CHANGELOG } from "./changelog";
import type { ChangelogEntry } from "./types";

export type ReleaseRecord = {
  version: string;
  type: ReleaseType;
  /** "Major", "Big Update" or "Small Update". */
  label: string;
  date: string;
  releasedAt?: string;
  title: string;
  body: string;
  tags: string[];
  /** The commit that cut the release, for releases made before tags. */
  commit?: string;
  /** The release's Git tag, v1.2.03 (created by `node scripts/release.mjs tag`). */
  gitTag: string;
};

/** Every versioned release, newest first. The changelog is the record; nothing here edits it. */
export function getReleaseHistory(entries: ChangelogEntry[] = CHANGELOG): ReleaseRecord[] {
  return entries
    .filter((e): e is ChangelogEntry & { version: string; release: ReleaseType } => Boolean(e.version && e.release))
    .map((e) => ({
      version: e.version,
      type: e.release,
      label: RELEASE_LABELS[e.release],
      date: e.date,
      releasedAt: e.releasedAt,
      title: e.title,
      body: e.body,
      tags: e.tags ?? [],
      commit: e.commit,
      gitTag: e.gitTag ?? releaseTag(e.version),
    }))
    .sort((a, b) => compareVersions(b.version, a.version));
}
