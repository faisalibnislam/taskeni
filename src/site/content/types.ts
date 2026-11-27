import type { ReleaseType } from "@/shared/version";
/*
 * Content shapes for the marketing site (taskeni.app). Pages under src/app/(site) render these;
 * writers only touch the data files in src/site/content.
 *
 * Markdown fields use Taskeni's Markdown subset (src/shared/markdown.jsx): paragraphs, ## and ###
 * headings, bullet/numbered lists, **bold**, *italic*, `code`, fenced code blocks, > quotes, and
 * [links](https://…) or [internal links](/pricing). No tables or raw HTML.
 */

export type Faq = { q: string; a: string /* markdown */ };
export type Source = { label: string; url: string };

/* ───────── comparisons: src/site/content/compare/<slug>.ts (default export) ───────── */

export type CompareCell = string | boolean; // true = "Yes", false = "No", or a short phrase
export type Compare = {
  slug: string; // "trello" → /compare/trello
  name: string; // "Trello"
  /** <title> and H1 use "Taskeni vs {name}"; this is the SEO title suffix, e.g. "a Trello alternative with every view built in". */
  titleSuffix: string;
  metaDescription: string; // ≤ 155 chars
  intro: string; // 1–2 sentences under the H1
  /** "The short version" */
  chooseTaskeni: string[]; // "Choose Taskeni when…" bullets
  chooseThem: string[]; // "{name} may suit you when…" bullets (honest)
  same: string; // "What stays the same" paragraph
  /** Feature table. Keep it factual; mark plan-gated features in the cell ("Premium plan"). */
  rows: { feature: string; taskeni: CompareCell; them: CompareCell; note?: string }[];
  pricing: { taskeni: string; them: string }; // one-line plan/price summaries
  asOf: string; // "October 2026" — when the competitor facts were checked
  sources: Source[];
  switchSteps: { title: string; body: string }[]; // "How to move from {name}" 3–5 steps
  faq: Faq[]; // 4–6
};

/* ───────── features & use cases: src/site/content/features/<slug>.ts, teams/<slug>.ts ───────── */

/** Which illustration to show: one of the App Mock views, or none. */
export type MockView = "board" | "list" | "table" | "calendar" | "timeline" | "mytasks" | "activity" | "home" | "task" | null;

export type FeaturePage = {
  slug: string; // /features/<slug> or /teams/<slug>
  kind: "feature" | "team";
  nav: string; // short label for menus, e.g. "Time tracking"
  icon: string; // a lucide icon name used in the app's DS (e.g. "clock", "columns-3", "sparkles")
  title: string; // <title>
  metaDescription: string; // ≤ 155 chars
  eyebrow: string; // small caps line above the H1
  h1: string;
  intro: string; // 1–2 sentences
  mock: MockView;
  /** A coded screen shown under the hero instead of a mock: "team" is the Team monitoring page. */
  visual?: "team";
  /** Short proof points shown as a row of chips/cards under the hero. 3–4. */
  highlights: { title: string; body: string }[];
  sections: { title: string; body: string /* markdown */; bullets?: string[]; mock?: MockView }[];
  /** For team pages: a concrete workflow. */
  workflow?: { title: string; body: string }[];
  related: string[]; // other feature/team slugs
  faq: Faq[];
  /** Plan note, e.g. "Included on Pro and Business." Omit when every plan has it. */
  plan?: string;
};

/* ───────── markdown documents with front matter ─────────
 * Help:      src/site/content/help/<category>/<slug>.md   → /help/<category>/<slug>
 * Blog:      src/site/content/blog/<slug>.md              → /blog/<slug>
 * Legal:     src/site/content/legal/<slug>.md             → /legal/<slug> (security → /security)
 *
 * Front matter is simple `key: value` lines between --- fences (no nesting, no quotes needed):
 *   ---
 *   title: Invite your team
 *   description: Add teammates by email or link, and guests to a single board.   (≤ 155 chars)
 *   order: 2                         (help: order within the category)
 *   date: 2026-10-15                 (blog, legal "last updated")
 *   tags: guides, ai                 (blog, comma separated)
 *   ---
 */

export type HelpCategory = { slug: string; title: string; description: string; icon: string };

export type ChangelogEntry = {
  date: string /* YYYY-MM-DD */;
  title: string;
  body: string /* markdown */;
  tags?: string[];
  /** The release, MAJOR.UPDATE.PATCH (from 1.0.00 on; see src/shared/version.ts). */
  version?: string;
  /** Major, Big Update ("update") or Small Update ("patch"). Written by scripts/release.mjs. */
  release?: ReleaseType;
  /** When the release was cut, ISO 8601 with the offset. */
  releasedAt?: string;
  /** The commit that cut it (releases from before Git tags). */
  commit?: string;
  /** Its Git tag, v1.2.03. */
  gitTag?: string;
};
