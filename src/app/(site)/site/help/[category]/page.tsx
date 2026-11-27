import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { helpCategoryTitle, helpTree } from "@/site/content/help";
import { DocsHeader } from "@/site/docs/DocsHeader";
import { Icon, Section } from "@/site/ui";

export function generateStaticParams() {
  return helpTree().map((c) => ({ category: c.slug }));
}

export async function generateMetadata({ params }: { params: Promise<{ category: string }> }): Promise<Metadata> {
  const { category } = await params;
  const c = helpTree().find((x) => x.slug === category);
  if (!c) return {};
  return { title: { absolute: helpCategoryTitle(c) }, description: c.description, alternates: { canonical: `/help/${c.slug}` } };
}

export default async function HelpCategory({ params }: { params: Promise<{ category: string }> }) {
  const { category } = await params;
  const c = helpTree().find((x) => x.slug === category);
  if (!c) notFound();
  return (
    <>
      <DocsHeader crumbs={[{ href: "/", label: "Home" }, { href: "/help", label: "Help" }, { href: `/help/${c.slug}`, label: c.title }]} title={c.title} intro={c.description} />
      <Section>
        <ul className="docs-rows">
          {c.articles.map((a) => (
            <li key={a.slug}>
              <a href={`/help/${c.slug}/${a.slug}`} className="docs-row">
                <span>
                  <span className="docs-row-title">{a.title}</span>
                  <span className="docs-row-desc">{a.description}</span>
                </span>
                <span className="docs-row-go"><Icon name="arrow-right" size={16} /></span>
              </a>
            </li>
          ))}
        </ul>
      </Section>
    </>
  );
}
