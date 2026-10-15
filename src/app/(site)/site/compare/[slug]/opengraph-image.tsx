import { COMPARES } from "@/site/content/compare";
import { ogImage, OG_SIZE } from "@/site/og";

export const alt = "Taskeni comparison";
export const size = OG_SIZE;
export const contentType = "image/png";
export function generateStaticParams() {
  return COMPARES.map((c) => ({ slug: c.slug }));
}

export default async function Image({ params }: { params: Promise<{ slug: string }> }) {
  const { slug } = await params;
  const c = COMPARES.find((x) => x.slug === slug);
  return ogImage(c ? `Taskeni vs ${c.name}` : "Compare Taskeni", "Comparison");
}
