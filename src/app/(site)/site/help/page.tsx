import type { Metadata } from "next";
import { helpTree } from "@/site/content/help";
import { DocsHeader } from "@/site/docs/DocsHeader";
import { HelpSearch } from "@/site/HelpSearch";
import { BreadcrumbLd, ButtonLink, FILLS, Icon, Section, SUPPORT_EMAIL } from "@/site/ui";

export const metadata: Metadata = {
  title: { absolute: "Taskeni Help Center: guides for every feature" },
  description: "Step-by-step guides for Taskeni: boards and views, tasks, planning and time, your team, notifications, Keni AI, integrations, security and plans.",
  alternates: { canonical: "/help" },
};

export default function HelpIndex() {
  const tree = helpTree();
  const entries = tree.flatMap((c) => c.articles.map((a) => ({ href: `/help/${c.slug}/${a.slug}`, title: a.title, description: a.description, category: c.title })));
  return (
    <>
      <BreadcrumbLd items={[{ href: "/", label: "Home" }, { href: "/help", label: "Help" }]} />
      <DocsHeader title="How can we help?" intro={<>Search the guides or pick a topic below. You can also email <a href={`mailto:${SUPPORT_EMAIL}`}>{SUPPORT_EMAIL}</a>.</>}>
        <HelpSearch entries={entries} />
      </DocsHeader>
      <Section>
        <div className="docs-cats">
          {tree.map((c, i) => (
            <section key={c.slug} className="docs-cat" aria-labelledby={`cat-${c.slug}`}>
              <a href={`/help/${c.slug}`} className="docs-cat-head">
                <span className="docs-cat-icon" style={{ background: FILLS[i % FILLS.length] }}><Icon name={c.icon} size={17} color="#1E2120" /></span>
                <h2 id={`cat-${c.slug}`} className="docs-cat-title">{c.title}</h2>
              </a>
              <ul className="docs-cat-list">
                {c.articles.slice(0, 5).map((a) => <li key={a.slug}><a href={`/help/${c.slug}/${a.slug}`}>{a.title}</a></li>)}
              </ul>
              {c.articles.length > 5 ? <a href={`/help/${c.slug}`} className="docs-cat-more site-muted-link">All {c.articles.length} articles</a> : null}
            </section>
          ))}
        </div>
      </Section>
      <Section>
        <div className="docs-band">
          <div>
            <h2>Still stuck?</h2>
            <p>Write to us and a person will answer, usually within a working day.</p>
          </div>
          <ButtonLink href="/contact" tone="light">Contact support</ButtonLink>
        </div>
      </Section>
    </>
  );
}
