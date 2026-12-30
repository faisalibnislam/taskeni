import type { MetadataRoute } from "next";
import { COMPARES } from "@/site/content/compare";
import { FEATURES } from "@/site/content/features";
import { TEAMS } from "@/site/content/teams";
import { helpTree } from "@/site/content/help";
import { blogPosts, legalDocs } from "@/site/content/load";
import { SITE_URL } from "@/site/ui";
import { modified } from "@/site/lastmod";

/* taskeni.app/sitemap.xml (served from /site/sitemap.xml through the host rewrite).
   Every URL carries <lastmod>: the last commit date of the files that hold that page's own content
   (src/site/generated/lastmod.json, written by `node scripts/site-lastmod.mjs`), so search engines
   recrawl pages that changed. Shared templates aren't counted; a redesign isn't new content. */

const APP = "src/app/(site)/site";
const C = "src/site/content";
/** Pages with content outside their content file. */
const FEATURE_EXTRA: Record<string, string[]> = {
  ai: ["src/site/landing/keni/"],
  "team-monitoring": [`${APP}/features/team-monitoring/`, "src/site/landing/home/team-feature.jsx", "src/site/landing/home/team-tour.jsx"],
};

export default function sitemap(): MetadataRoute.Sitemap {
  const u = (path: string, priority: number, ...sources: string[]): MetadataRoute.Sitemap[number] => {
    const lastModified = modified(...sources);
    return { url: SITE_URL + path, priority, ...(lastModified ? { lastModified } : {}) };
  };
  return [
    u("/", 1, "src/site/landing/tailor/", "src/site/landing/home/", `${APP}/page.tsx`),
    u("/pricing", 0.9, "src/site/landing/pricing/", `${APP}/pricing/page.tsx`, "src/shared/plans.ts"),
    u("/download", 0.8, `${APP}/download/page.tsx`, "src/site/apps.ts", "src/site/PlatformDownload.tsx"),
    u("/features", 0.8, `${C}/features/index.ts`, `${APP}/features/page.tsx`),
    ...FEATURES.map((f) => u(`/features/${f.slug}`, 0.8, `${C}/features/${f.slug}.ts`, ...(FEATURE_EXTRA[f.slug] ?? []))),
    u("/teams", 0.7, `${C}/teams/index.ts`, `${APP}/teams/page.tsx`),
    ...TEAMS.map((t) => u(`/teams/${t.slug}`, 0.7, `${C}/teams/${t.slug}.ts`)),
    u("/compare", 0.7, `${C}/compare/index.ts`, `${C}/compare/taglines.ts`, `${APP}/compare/page.tsx`),
    ...COMPARES.map((c) => u(`/compare/${c.slug}`, 0.8, `${C}/compare/${c.slug}.ts`)),
    u("/help", 0.7, `${C}/help/categories.ts`, `${APP}/help/page.tsx`),
    ...helpTree().flatMap((c) => [
      u(`/help/${c.slug}`, 0.5, `${C}/help/${c.slug}/`),
      ...c.articles.map((a) => u(`/help/${c.slug}/${a.slug}`, 0.5, `${C}/help/${c.slug}/${a.slug}.md`)),
    ]),
    u("/blog", 0.6, `${C}/blog/`, `${APP}/blog/page.tsx`),
    ...blogPosts().map((p) => u(`/blog/${p.slug}`, 0.6, `${C}/blog/${p.slug}.md`)),
    u("/changelog", 0.5, `${C}/changelog.ts`, `${C}/releases.ts`),
    u("/brand", 0.4, "src/site/brand/", `${APP}/brand/page.tsx`),
    u("/contact", 0.4, `${APP}/contact/page.tsx`),
    u("/security", 0.4, `${APP}/security/page.tsx`, `${C}/legal/security.md`),
    ...legalDocs().filter((d) => d.slug !== "security").map((d) => u(`/legal/${d.slug}`, 0.3, `${C}/legal/${d.slug}.md`)),
  ];
}
