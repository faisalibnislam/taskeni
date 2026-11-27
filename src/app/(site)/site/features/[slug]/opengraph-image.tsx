import { FEATURES } from "@/site/content/features";
import { ogImage, OG_SIZE } from "@/site/og";

export const alt = "Taskeni feature";
export const size = OG_SIZE;
export const contentType = "image/png";
export function generateStaticParams() {
  return FEATURES.map((p) => ({ slug: p.slug }));
}

export default async function Image({ params }: { params: Promise<{ slug: string }> }) {
  const { slug } = await params;
  const p = FEATURES.find((x) => x.slug === slug);
  return ogImage(p ? p.h1 : "Taskeni features", p ? p.nav : "Features");
}
