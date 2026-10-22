import type { MetadataRoute } from "next";
import { COMPARES } from "@/site/content/compare";
import { FEATURES } from "@/site/content/features";
import { TEAMS } from "@/site/content/teams";
import { helpTree } from "@/site/content/help";
import { blogPosts, legalDocs } from "@/site/content/load";
import { SITE_URL } from "@/site/ui";

/* taskeni.app/sitemap.xml (served from /site/sitemap.xml through the host rewrite). */
export default function sitemap(): MetadataRoute.Sitemap {
  const u = (path: string, priority = 0.6, lastModified?: string): MetadataRoute.Sitemap[number] => ({ url: SITE_URL + path, priority, ...(lastModified ? { lastModified } : {}) });
  return [
    u("/", 1),
    u("/pricing", 0.9),
    u("/download", 0.7),
    u("/features", 0.8), ...FEATURES.map((f) => u(`/features/${f.slug}`, 0.8)),
    u("/teams", 0.7), ...TEAMS.map((t) => u(`/teams/${t.slug}`, 0.7)),
    u("/compare", 0.7), ...COMPARES.map((c) => u(`/compare/${c.slug}`, 0.8)),
    u("/help", 0.7), ...helpTree().flatMap((c) => [u(`/help/${c.slug}`, 0.5), ...c.articles.map((a) => u(`/help/${c.slug}/${a.slug}`, 0.5))]),
    u("/blog", 0.6), ...blogPosts().map((p) => u(`/blog/${p.slug}`, 0.6, p.meta.date)),
    u("/changelog", 0.5), u("/contact", 0.4), u("/security", 0.4),
    ...legalDocs().filter((d) => d.slug !== "security").map((d) => u(`/legal/${d.slug}`, 0.3, d.meta.date)),
  ];
}
