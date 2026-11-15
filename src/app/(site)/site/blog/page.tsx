import type { Metadata } from "next";
import { blogPosts, formatDate, readingMinutes } from "@/site/content/load";
import { CtaBand, FILLS, PageHeader, Section, T } from "@/site/ui";

export const metadata: Metadata = {
  title: "Blog",
  description: "Notes from the Taskeni team: how we build and price Taskeni, moving off Trello, connecting AI assistants with MCP, and running a launch on one board.",
  alternates: { canonical: "/blog", types: { "application/rss+xml": "/blog/rss.xml" } },
};

export default function BlogIndex() {
  const posts = blogPosts();
  return (
    <>
      <PageHeader eyebrow="Blog" title="Notes on running a team's work." intro="Practical guides, and how we build and price Taskeni." />
      <Section style={{ paddingTop: 48 }}>
        <div style={{ display: "flex", flexDirection: "column", gap: 14 }}>
          {posts.map((p, i) => (
            <a key={p.slug} href={`/blog/${p.slug}`} className="site-card" style={{ display: "grid", gridTemplateColumns: "12px minmax(0, 1fr)", gap: 18, padding: 26 }}>
              <span style={{ width: 12, height: 12, borderRadius: 4, background: FILLS[i % FILLS.length], marginTop: 10 }} />
              <span>
                <span style={{ display: "block", font: "400 26px/1.2 var(--font-display)", letterSpacing: "-0.02em" }}>{p.title}</span>
                <span style={{ display: "block", ...T.body, marginTop: 8, fontSize: 16 }}>{p.description}</span>
                <span style={{ display: "block", ...T.meta, marginTop: 10 }}>{formatDate(p.meta.date)} · {readingMinutes(p.body)} min read</span>
              </span>
            </a>
          ))}
        </div>
      </Section>
      <CtaBand />
    </>
  );
}
