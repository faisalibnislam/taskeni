import { execFileSync } from "node:child_process";
import { describe, expect, it, vi } from "vitest";

// The site's content loaders are server-only; these tests read them directly.
vi.mock("server-only", () => ({}));
import sitemap from "../app/(site)/site/sitemap";
import { postsAbout } from "./BlogLinks";
import { blogPosts } from "./content/load";
import { modified } from "./lastmod";

describe("sitemap", () => {
  it("gives every URL a lastmod date", () => {
    const missing = sitemap().filter((e) => !e.lastModified).map((e) => e.url);
    expect(missing).toEqual([]);
    for (const e of sitemap()) expect(String(e.lastModified)).toMatch(/^\d{4}-\d{2}-\d{2}$/);
  });

  it("lists the brand guidelines", () => {
    expect(sitemap().map((e) => e.url)).toContain("https://taskeni.app/brand");
  });

  it("takes the newest date among a page's files", () => {
    const a = modified("src/site/content/features/mcp.ts"), b = modified("src/site/content/blog/");
    expect(modified("src/site/content/features/mcp.ts", "src/site/content/blog/")).toBe([a, b].sort().pop());
    expect(modified("no/such/file.ts")).toBeUndefined();
  });

  it("has dates that match git (run node scripts/site-lastmod.mjs if this fails)", () => {
    expect(() => execFileSync("node", ["scripts/site-lastmod.mjs", "--check"], { stdio: "pipe" })).not.toThrow();
  });
});

describe("blog links", () => {
  it("links every post back from at least one page, and only to pages in the sitemap", () => {
    const urls = new Set(sitemap().map((e) => e.url.replace(/^https:\/\/taskeni\.app/, "") || "/"));
    for (const p of blogPosts()) {
      const pages = (p.meta.pages || "").split(",").map((s) => s.trim()).filter(Boolean);
      expect(pages.length, p.slug).toBeGreaterThan(0);
      for (const page of pages) expect(urls.has(page), `${p.slug} → ${page}`).toBe(true);
    }
    expect(postsAbout("/features/mcp").map((p) => p.slug)).toContain("connect-ai-assistants-to-your-task-list-with-mcp");
  });
});
