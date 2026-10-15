import "server-only";
import fs from "node:fs";
import path from "node:path";

/*
 * Markdown documents with simple front matter (see types.ts), read at build time. Every route
 * that uses these is static (generateStaticParams), so nothing reads the
 * file system at request time.
 */

export type Doc = { slug: string; title: string; description: string; body: string; meta: Record<string, string> };

const ROOT = path.join(process.cwd(), "src/site/content");

export function parseDoc(slug: string, raw: string): Doc {
  const meta: Record<string, string> = {};
  let body = raw;
  const m = /^---\r?\n([\s\S]*?)\r?\n---\r?\n?/.exec(raw);
  if (m) {
    for (const line of m[1].split(/\r?\n/)) {
      const kv = /^([A-Za-z][\w-]*):\s*(.*)$/.exec(line.trim());
      if (kv) meta[kv[1]] = kv[2].replace(/^["']|["']$/g, "").trim();
    }
    body = raw.slice(m[0].length);
  }
  return { slug, title: meta.title || slug, description: meta.description || "", body: body.trim(), meta };
}

function readDir(rel: string): Doc[] {
  const dir = path.join(ROOT, rel);
  if (!fs.existsSync(dir)) return [];
  return fs
    .readdirSync(dir)
    .filter((f) => f.endsWith(".md"))
    .map((f) => parseDoc(f.replace(/\.md$/, ""), fs.readFileSync(path.join(dir, f), "utf8")));
}

export function blogPosts() {
  return readDir("blog").sort((a, b) => (b.meta.date || "").localeCompare(a.meta.date || "") || a.title.localeCompare(b.title));
}

export function legalDocs() {
  return readDir("legal");
}

export function helpArticles(category: string) {
  return readDir(path.join("help", category)).sort((a, b) => Number(a.meta.order || 99) - Number(b.meta.order || 99) || a.title.localeCompare(b.title));
}

/** Rough reading time for an article. */
export function readingMinutes(body: string) {
  return Math.max(1, Math.round(body.split(/\s+/).length / 230));
}

export function formatDate(iso: string | undefined) {
  if (!iso) return "";
  const d = new Date(iso + "T12:00:00Z");
  return Number.isNaN(d.getTime()) ? iso : d.toLocaleDateString("en-US", { month: "long", day: "numeric", year: "numeric", timeZone: "UTC" });
}
