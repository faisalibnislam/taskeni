import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { Article } from "@/site/Article";
import { helpArticleTitle, helpTree } from "@/site/content/help";
import { JsonLd, SITE_URL } from "@/site/ui";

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
  return { title: { absolute: helpArticleTitle(f.a, f.c) }, description: f.a.description, alternates: { canonical: `/help/${f.c.slug}/${f.a.slug}` } };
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
      <Article crumbs={crumbs} title={a.title} body={a.body}
        aside={
          <nav aria-label={`${c.title} articles`}>
            <p className="docs-label">{c.title}</p>
            <ul>
              {c.articles.map((x) => (
                <li key={x.slug}><a href={`/help/${c.slug}/${x.slug}`} aria-current={x.slug === a.slug ? "page" : undefined}>{x.title}</a></li>
              ))}
            </ul>
            <div className="docs-aside-foot"><a href="/help">All help topics</a></div>
          </nav>
        }
        footer={
          <>
            {prev || next ? (
              <nav className="docs-pager" aria-label="More in this topic">
                {prev ? <a href={`/help/${c.slug}/${prev.slug}`} rel="prev"><span className="docs-label">Previous</span><span className="docs-pager-title">{prev.title}</span></a> : null}
                {next ? <a href={`/help/${c.slug}/${next.slug}`} rel="next"><span className="docs-label">Next</span><span className="docs-pager-title">{next.title}</span></a> : null}
              </nav>
            ) : null}
            <p className="docs-after">Didn&apos;t find what you needed? <a href="/contact">Contact support</a>.</p>
          </>
        }
      />
    </>
  );
}
