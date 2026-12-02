import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { FEATURES } from "@/site/content/features";
import { TEAMS } from "@/site/content/teams";
import { FeatureTemplate } from "@/site/FeatureTemplate";
import { KeniAiPage } from "@/site/landing/keni/KeniAiPage";
import { pageTitle } from "@/site/ui";
import { BlogLinks } from "@/site/BlogLinks";

export function generateStaticParams() {
  return FEATURES.map((p) => ({ slug: p.slug }));
}

export async function generateMetadata({ params }: { params: Promise<{ slug: string }> }): Promise<Metadata> {
  const { slug } = await params;
  const p = FEATURES.find((x) => x.slug === slug);
  if (!p) return {};
  return { title: pageTitle(p.title), description: p.metaDescription, alternates: { canonical: `/features/${p.slug}` }, openGraph: { title: p.title, description: p.metaDescription, url: `/features/${p.slug}` } };
}

export default async function FeaturePage({ params }: { params: Promise<{ slug: string }> }) {
  const { slug } = await params;
  const page = FEATURES.find((x) => x.slug === slug);
  if (!page) notFound();
  // Keni AI has its own page with live, interactive mocks.
  const blog = <BlogLinks path={`/features/${page.slug}`} />;
  if (page.slug === "ai") return <><KeniAiPage page={page} />{blog}</>;
  return <><FeatureTemplate page={page} all={[...FEATURES, ...TEAMS]} />{blog}</>;
}
