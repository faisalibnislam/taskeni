import type { Metadata } from "next";
import { blogPosts, formatDate, readingMinutes } from "@/site/content/load";
import { DocsHeader } from "@/site/docs/DocsHeader";
import { BreadcrumbLd, CtaBand, Section } from "@/site/ui";

export const metadata: Metadata = {
  title: { absolute: "Taskeni Blog: guides and how we build Taskeni" },
  description: "Notes from the Taskeni team: how we price Keni AI, moving off Trello, connecting AI assistants with MCP, and running a product launch on one board.",
  alternates: { canonical: "/blog", types: { "application/rss+xml": "/blog/rss.xml" } },
};

export default function BlogIndex() {
  const posts = blogPosts();
  return (
    <>
      <BreadcrumbLd items={[{ href: "/", label: "Home" }, { href: "/blog", label: "Blog" }]} />
      <DocsHeader title="Blog" intro={<>Guides to running work in Taskeni, and how we build and price it. Follow along with the <a href="/blog/rss.xml">RSS feed</a>.</>} />
      <Section>
        <ul className="docs-posts">
          {posts.map((p) => (
            <li key={p.slug}>
              <a href={`/blog/${p.slug}`} className="docs-post">
                <time className="docs-post-date" dateTime={p.meta.date}>{formatDate(p.meta.date)}</time>
                <span>
                  <h2 className="docs-post-title">{p.title}</h2>
                  <span className="docs-post-desc">{p.description}</span>
                  <span className="docs-post-meta">{readingMinutes(p.body)} min read</span>
                </span>
              </a>
            </li>
          ))}
        </ul>
      </Section>
      <CtaBand />
    </>
  );
}
