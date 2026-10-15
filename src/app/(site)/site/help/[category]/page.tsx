import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { helpTree } from "@/site/content/help";
import { PageHeader, Section, T } from "@/site/ui";

export function generateStaticParams() {
  return helpTree().map((c) => ({ category: c.slug }));
}

export async function generateMetadata({ params }: { params: Promise<{ category: string }> }): Promise<Metadata> {
  const { category } = await params;
  const c = helpTree().find((x) => x.slug === category);
  if (!c) return {};
  return { title: `${c.title} · Help`, description: c.description, alternates: { canonical: `/help/${c.slug}` } };
}

export default async function HelpCategory({ params }: { params: Promise<{ category: string }> }) {
  const { category } = await params;
  const c = helpTree().find((x) => x.slug === category);
  if (!c) notFound();
  return (
    <>
      <PageHeader crumbs={[{ href: "/", label: "Home" }, { href: "/help", label: "Help" }, { href: `/help/${c.slug}`, label: c.title }]} eyebrow="Help center" title={c.title} intro={c.description} />
      <Section style={{ paddingTop: 40, maxWidth: 900 }}>
        <ul style={{ listStyle: "none", margin: 0, padding: 0, display: "flex", flexDirection: "column", gap: 10 }}>
          {c.articles.map((a) => (
            <li key={a.slug}>
              <a href={`/help/${c.slug}/${a.slug}`} className="site-card" style={{ padding: "18px 22px" }}>
                <span style={{ display: "block", font: "var(--weight-medium) 17px/1.35 var(--font-core)" }}>{a.title}</span>
                <span style={{ display: "block", ...T.body, marginTop: 4 }}>{a.description}</span>
              </a>
            </li>
          ))}
        </ul>
      </Section>
    </>
  );
}
