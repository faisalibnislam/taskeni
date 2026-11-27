import { TEAMS } from "@/site/content/teams";
import { ogImage, OG_SIZE } from "@/site/og";

export const alt = "Taskeni for your team";
export const size = OG_SIZE;
export const contentType = "image/png";
export function generateStaticParams() {
  return TEAMS.map((p) => ({ slug: p.slug }));
}

export default async function Image({ params }: { params: Promise<{ slug: string }> }) {
  const { slug } = await params;
  const p = TEAMS.find((x) => x.slug === slug);
  return ogImage(p ? p.h1 : "Taskeni for every team", p ? p.nav : "Teams");
}
