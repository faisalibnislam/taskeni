import type { Metadata } from "next";
import { helpTree } from "@/site/content/help";
import { HelpSearch } from "@/site/HelpSearch";
import { FILLS, Icon, PageHeader, Section, SUPPORT_EMAIL, T } from "@/site/ui";

export const metadata: Metadata = {
  title: "Help center",
  description: "Guides for every part of Taskeni: boards and views, tasks, planning and time, your team, notifications, Keni AI, integrations, security, and plans.",
  alternates: { canonical: "/help" },
};

export default function HelpIndex() {
  const tree = helpTree();
  const entries = tree.flatMap((c) => c.articles.map((a) => ({ href: `/help/${c.slug}/${a.slug}`, title: a.title, description: a.description, category: c.title })));
  return (
    <>
      <PageHeader eyebrow="Help center" title="How can we help?" intro={`Step-by-step guides for every part of Taskeni. Can't find it? Email ${SUPPORT_EMAIL}.`}>
        <div style={{ marginTop: 28 }}><HelpSearch entries={entries} /></div>
      </PageHeader>
      <Section style={{ paddingTop: 56 }}>
        <div className="site-grid">
          {tree.map((c, i) => (
            <div key={c.slug} className="site-card" style={{ display: "flex", flexDirection: "column", gap: 10 }}>
              <a href={`/help/${c.slug}`} style={{ display: "flex", alignItems: "center", gap: 12, textDecoration: "none", color: "var(--s-ink)" }}>
                <span style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", width: 38, height: 38, borderRadius: "var(--radius-control)", background: FILLS[i % FILLS.length] }}><Icon name={c.icon} size={17} color="#1E2120" /></span>
                <span style={{ font: "400 21px/1.2 var(--font-display)", letterSpacing: "-0.02em" }}>{c.title}</span>
              </a>
              <p style={T.body}>{c.description}</p>
              <ul style={{ listStyle: "none", margin: "4px 0 0", padding: 0, display: "flex", flexDirection: "column", gap: 7 }}>
                {c.articles.slice(0, 5).map((a) => <li key={a.slug}><a className="site-muted-link" href={`/help/${c.slug}/${a.slug}`} style={{ font: "var(--type-body-sm)" }}>{a.title}</a></li>)}
              </ul>
              {c.articles.length > 5 ? <a href={`/help/${c.slug}`} style={{ font: "var(--weight-medium) 14px/1 var(--font-core)", marginTop: 4 }}>All {c.articles.length} articles</a> : null}
            </div>
          ))}
        </div>
      </Section>
      <Section style={{ paddingTop: 72 }}>
        <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 20, justifyContent: "space-between", padding: 32, borderRadius: "var(--radius-card)", background: "var(--s-band)", color: "#EEF0EE" }}>
          <div>
            <h2 style={{ ...T.h3, color: "#EEF0EE", fontSize: 26 }}>Still stuck?</h2>
            <p style={{ ...T.body, color: "#BFC6C1", marginTop: 6 }}>Write to us and a person will answer, usually within a working day.</p>
          </div>
          <a href="/contact" className="site-btn site-btn-light">Contact support</a>
        </div>
      </Section>
    </>
  );
}
