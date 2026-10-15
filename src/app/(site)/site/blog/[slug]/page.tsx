import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { Article } from "@/site/Article";
import { blogPosts, formatDate, readingMinutes } from "@/site/content/load";
import { CtaBand, JsonLd, pageTitle, SITE_URL } from "@/site/ui";

export function generateStaticParams() {
  return blogPosts().map((p) => ({ slug: p.slug }));
}

export async function generateMetadata({ params }: { params: Promise<{ slug: string }> }): Promise<Metadata> {
  const { slug } = await params;
  const p = blogPosts().find((x) => x.slug === slug);
  if (!p) return {};
  return {
    title: pageTitle(p.title), description: p.description, alternates: { canonical: `/blog/${p.slug}` },
    openGraph: { type: "article", title: p.title, description: p.description, url: `/blog/${p.slug}`, publishedTime: p.meta.date },
  };
}

export default async function BlogPost({ params }: { params: Promise<{ slug: string }> }) {
  const { slug } = await params;
  const p = blogPosts().find((x) => x.slug === slug);
  if (!p) notFound();
  return (
    <>
      <JsonLd data={{
        "@context": "https://schema.org", "@type": "BlogPosting", headline: p.title, description: p.description, datePublished: p.meta.date, dateModified: p.meta.updated || p.meta.date,
        author: { "@type": "Organization", name: "Taskeni" }, publisher: { "@type": "Organization", name: "Taskeni", logo: { "@type": "ImageObject", url: SITE_URL + "/brand/taskeni-logo.svg" } },
        mainEntityOfPage: `${SITE_URL}/blog/${p.slug}`,
      }} />
      <Article crumbs={[{ href: "/", label: "Home" }, { href: "/blog", label: "Blog" }, { href: `/blog/${p.slug}`, label: p.title }]} eyebrow={p.meta.tags?.split(",")[0]?.trim()} title={p.title} meta={<>{formatDate(p.meta.date)} · {readingMinutes(p.body)} min read · The Taskeni team</>} body={p.body} />
      <CtaBand />
    </>
  );
}
