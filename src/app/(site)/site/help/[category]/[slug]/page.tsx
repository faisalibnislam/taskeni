import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { Article } from "@/site/Article";
import { helpTree } from "@/site/content/help";
import { JsonLd, pageTitle, SITE_URL, T } from "@/site/ui";

export function generateStaticParams() {
  return helpTree().flatMap((c) => c.articles.map((a) => ({ category: c.slug, slug: a.slug })));
}

async function find(params: Promise<{ category: string; slug: string }>) {
  const { category, slug } = await params;
  const c = helpTree().find((x) => x.slug === category);
  const i = c ? c.articles.findIndex((a) => a.slug === slug) : -1;
  return c && i >= 0 ? { c, a: c.articles[i], prev: c.articles[i - 1], next: c.articles[i + 1] } : null;
}

export async function generateMetadata({ params }: { params: Promise<{ category: string; slug: string }> }): Promise<Metadata> {
  const f = await find(params);
  if (!f) return {};
  return { title: pageTitle(f.a.title), description: f.a.description, alternates: { canonical: `/help/${f.c.slug}/${f.a.slug}` } };
}

export default async function HelpArticle({ params }: { params: Promise<{ category: string; slug: string }> }) {
  const f = await find(params);
  if (!f) notFound();
  const { c, a, prev, next } = f;
  const crumbs = [{ href: "/", label: "Home" }, { href: "/help", label: "Help" }, { href: `/help/${c.slug}`, label: c.title }, { href: `/help/${c.slug}/${a.slug}`, label: a.title }];
  return (
    <>
      <JsonLd data={{ "@context": "https://schema.org", "@type": "BreadcrumbList", itemListElement: crumbs.map((x, i) => ({ "@type": "ListItem", position: i + 1, name: x.label, item: SITE_URL + (x.href === "/" ? "" : x.href) })) }} />
      <JsonLd data={{ "@context": "https://schema.org", "@type": "TechArticle", headline: a.title, description: a.description, publisher: { "@type": "Organization", name: "Taskeni" }, mainEntityOfPage: `${SITE_URL}/help/${c.slug}/${a.slug}` }} />
      <Article crumbs={crumbs} eyebrow={c.title} title={a.title} body={a.body}
        aside={
          <nav aria-label={c.title}>
            <div style={{ ...T.eyebrow, color: "var(--s-ink-3)" }}>{c.title}</div>
            <ul style={{ listStyle: "none", margin: "12px 0 0", padding: 0, display: "flex", flexDirection: "column", gap: 4 }}>
              {c.articles.map((x) => (
                <li key={x.slug}>
                  <a href={`/help/${c.slug}/${x.slug}`} aria-current={x.slug === a.slug ? "page" : undefined}
                    style={{ display: "block", padding: "6px 10px", borderRadius: "var(--radius-card)", textDecoration: "none", font: "var(--type-body-sm)", color: x.slug === a.slug ? "var(--s-ink)" : "var(--s-ink-2)", background: x.slug === a.slug ? "var(--s-panel)" : "transparent", fontWeight: x.slug === a.slug ? 500 : 400 }}>{x.title}</a>
                </li>
              ))}
            </ul>
            <a href="/help" className="site-muted-link" style={{ display: "inline-block", marginTop: 16, font: "var(--type-body-sm)" }}>All help topics</a>
          </nav>
        }
        footer={
          <>
            <div style={{ display: "flex", justifyContent: "space-between", gap: 12, flexWrap: "wrap", marginTop: 56, paddingTop: 24, borderTop: "1px solid rgba(27,26,20,.1)" }}>
              {prev ? <a href={`/help/${c.slug}/${prev.slug}`} className="site-muted-link" style={{ font: "var(--type-body-sm)" }}>← {prev.title}</a> : <span />}
              {next ? <a href={`/help/${c.slug}/${next.slug}`} className="site-muted-link" style={{ font: "var(--type-body-sm)" }}>{next.title} →</a> : null}
            </div>
            <p style={{ marginTop: 28, font: "var(--type-body-sm)", color: "var(--s-ink-2)" }}>Didn&apos;t find what you needed? <a href="/contact">Contact support</a>.</p>
          </>
        }
      />
    </>
  );
}
