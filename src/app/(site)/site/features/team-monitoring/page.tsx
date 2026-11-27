import type { Metadata } from "next";
import { FEATURES } from "@/site/content/features";
import { TEAMS } from "@/site/content/teams";
import page from "@/site/content/features/team-monitoring";
import { TeamFeaturePage } from "@/site/landing/home/team-feature";
import { pageTitle } from "@/site/ui";

/* Team monitoring has its own layout with live screenshots of the page (this static route wins
   over ../[slug]). Copy: src/site/content/features/team-monitoring.ts. */
export const metadata: Metadata = {
  title: pageTitle(page.title),
  description: page.metaDescription,
  alternates: { canonical: `/features/${page.slug}` },
  openGraph: { title: page.title, description: page.metaDescription, url: `/features/${page.slug}` },
};

export default function TeamMonitoringPage() {
  return <TeamFeaturePage page={page} all={[...FEATURES, ...TEAMS]} />;
}
