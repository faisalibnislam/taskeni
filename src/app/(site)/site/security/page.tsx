import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { Article } from "@/site/Article";
import { formatDate, legalDocs } from "@/site/content/load";

const doc = () => legalDocs().find((d) => d.slug === "security");

export function generateMetadata(): Metadata {
  const d = doc();
  return d ? { title: d.title, description: d.description, alternates: { canonical: "/security" } } : {};
}

export default function SecurityPage() {
  const d = doc();
  if (!d) notFound();
  return <Article crumbs={[{ href: "/", label: "Home" }, { href: "/security", label: "Security" }]} eyebrow="Trust" title={d.title} meta={d.meta.date ? <>Last updated {formatDate(d.meta.date)}</> : null} body={d.body} />;
}
