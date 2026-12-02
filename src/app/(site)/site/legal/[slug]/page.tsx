import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { Article } from "@/site/Article";
import { BreadcrumbLd } from "@/site/ui";
import { formatDate, legalDocs } from "@/site/content/load";

/* <title>s for search results: the document names alone are too short to say what they cover. */
const SEO_TITLES: Record<string, string> = {
  privacy: "Privacy Policy: how Taskeni handles your data",
  subprocessors: "Subprocessors: who hosts and runs Taskeni",
  terms: "Terms of Service for using Taskeni",
  cookies: "Cookies and local storage in Taskeni",
  dpa: "Data processing summary for Taskeni customers",
};

/* Terms, privacy, cookies, subprocessors, DPA. The security page has its own route (/security). */
const docs = () => legalDocs().filter((d) => d.slug !== "security");

export function generateStaticParams() {
  return docs().map((d) => ({ slug: d.slug }));
}

export async function generateMetadata({ params }: { params: Promise<{ slug: string }> }): Promise<Metadata> {
  const { slug } = await params;
  const d = docs().find((x) => x.slug === slug);
  if (!d) return {};
  return { title: { absolute: SEO_TITLES[d.slug] ?? `${d.title} · Taskeni` }, description: d.description, alternates: { canonical: `/legal/${d.slug}` } };
}

export default async function LegalPage({ params }: { params: Promise<{ slug: string }> }) {
  const { slug } = await params;
  const d = docs().find((x) => x.slug === slug);
  if (!d) notFound();
  const others = docs().filter((x) => x.slug !== d.slug);
  const crumbs = [{ href: "/", label: "Home" }, { href: `/legal/${d.slug}`, label: d.title }];
  return (
    <>
    <BreadcrumbLd items={crumbs} />
    <Article variant="legal" crumbs={crumbs} title={d.title} meta={d.meta.date ? <>Last updated {formatDate(d.meta.date)}</> : null} body={d.body}
      footer={
        <nav className="docs-legal-also" aria-label="Other legal documents">
          <p className="docs-label">Also see</p>
          <ul>
            {others.map((o) => <li key={o.slug}><a href={`/legal/${o.slug}`}>{o.title}</a></li>)}
            <li><a href="/security">Security</a></li>
          </ul>
        </nav>
      } />
    </>
  );
}
