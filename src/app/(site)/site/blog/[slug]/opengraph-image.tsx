import { blogPosts } from "@/site/content/load";
import { ogImage, OG_SIZE } from "@/site/og";

export const alt = "Taskeni blog";
export const size = OG_SIZE;
export const contentType = "image/png";
export function generateStaticParams() {
  return blogPosts().map((p) => ({ slug: p.slug }));
}

export default async function Image({ params }: { params: Promise<{ slug: string }> }) {
  const { slug } = await params;
  const p = blogPosts().find((x) => x.slug === slug);
  return ogImage(p?.title ?? "Taskeni blog", "Blog");
}
