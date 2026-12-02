import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { FEATURES } from "@/site/content/features";
import { TEAMS } from "@/site/content/teams";
import { TeamPage as Team } from "@/site/landing/pages/TeamPage";
import { pageTitle } from "@/site/ui";
import { BlogLinks } from "@/site/BlogLinks";

export function generateStaticParams() {
  return TEAMS.map((p) => ({ slug: p.slug }));
}

export async function generateMetadata({ params }: { params: Promise<{ slug: string }> }): Promise<Metadata> {
  const { slug } = await params;
  const p = TEAMS.find((x) => x.slug === slug);
  if (!p) return {};
  return { title: pageTitle(p.title), description: p.metaDescription, alternates: { canonical: `/teams/${p.slug}` }, openGraph: { title: p.title, description: p.metaDescription, url: `/teams/${p.slug}` } };
}

export default async function TeamPage({ params }: { params: Promise<{ slug: string }> }) {
  const { slug } = await params;
  const page = TEAMS.find((x) => x.slug === slug);
  if (!page) notFound();
  return <><Team page={page} all={[...FEATURES, ...TEAMS]} /><BlogLinks path={`/teams/${page.slug}`} /></>;
}
