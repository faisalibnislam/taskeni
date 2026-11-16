import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { Article } from "@/site/Article";
import { formatDate, legalDocs } from "@/site/content/load";

/* Terms, privacy, cookies, subprocessors, DPA. The security page has its own route (/security). */
const docs = () => legalDocs().filter((d) => d.slug !== "security");

export function generateStaticParams() {
  return docs().map((d) => ({ slug: d.slug }));
}

export async function generateMetadata({ params }: { params: Promise<{ slug: string }> }): Promise<Metadata> {
  const { slug } = await params;
  const d = docs().find((x) => x.slug === slug);
  if (!d) return {};
  return { title: d.title, description: d.description, alternates: { canonical: `/legal/${d.slug}` } };
}

export default async function LegalPage({ params }: { params: Promise<{ slug: string }> }) {
  const { slug } = await params;
  const d = docs().find((x) => x.slug === slug);
  if (!d) notFound();
  const others = docs().filter((x) => x.slug !== d.slug);
  return (
    <Article crumbs={[{ href: "/", label: "Home" }, { href: `/legal/${d.slug}`, label: d.title }]} eyebrow="Legal" title={d.title} meta={d.meta.date ? <>Last updated {formatDate(d.meta.date)}</> : null} body={d.body}
      footer={<p style={{ marginTop: 48, font: "var(--type-body-sm)", color: "var(--s-ink-2)" }}>Also see: {others.map((o, i) => <span key={o.slug}>{i ? " · " : ""}<a href={`/legal/${o.slug}`}>{o.title}</a></span>)} · <a href="/security">Security</a></p>} />
  );
}
