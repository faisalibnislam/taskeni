import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { COMPARES } from "@/site/content/compare";
import type { CompareCell } from "@/site/content/types";
import { MockFrame } from "@/site/FeatureTemplate";
import { CtaBand, Divider, Faq, Icon, JsonLd, Markdown, PageHeader, Section, SectionHead, SITE_URL, StartButtons, T } from "@/site/ui";

export function generateStaticParams() {
  return COMPARES.map((c) => ({ slug: c.slug }));
}

export async function generateMetadata({ params }: { params: Promise<{ slug: string }> }): Promise<Metadata> {
  const { slug } = await params;
  const c = COMPARES.find((x) => x.slug === slug);
  if (!c) return {};
  const title = `Taskeni vs ${c.name}: ${c.titleSuffix}`;
  return { title: { absolute: title }, description: c.metaDescription, alternates: { canonical: `/compare/${c.slug}` }, openGraph: { title, description: c.metaDescription, url: `/compare/${c.slug}` } };
}

function Cell({ v }: { v: CompareCell }) {
  if (v === true) return <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}><Icon name="check" size={16} color="#5E7A2E" />Yes</span>;
  if (v === false) return <span style={{ color: "var(--s-ink-3)" }}>No</span>;
  return <>{v}</>;
}

const VIEWS = [["board", "Board view", "Drag cards across lists."], ["table", "Table view", "Sort by due date, priority, assignee, or time tracked."], ["timeline", "Timeline view", "See four weeks of work and spot overlaps."], ["list", "List view", "Scan every task in rows grouped by list."]] as const;

export default async function ComparePage({ params }: { params: Promise<{ slug: string }> }) {
  const { slug } = await params;
  const c = COMPARES.find((x) => x.slug === slug);
  if (!c) notFound();
  const crumbs = [{ href: "/", label: "Home" }, { href: "/compare", label: "Compare" }, { href: `/compare/${c.slug}`, label: `Taskeni vs ${c.name}` }];
  const others = COMPARES.filter((x) => x.slug !== c.slug);
  return (
    <>
      <JsonLd data={{ "@context": "https://schema.org", "@type": "BreadcrumbList", itemListElement: crumbs.map((x, i) => ({ "@type": "ListItem", position: i + 1, name: x.label, item: SITE_URL + (x.href === "/" ? "" : x.href) })) }} />
      <JsonLd data={{ "@context": "https://schema.org", "@type": "FAQPage", mainEntity: c.faq.map((f) => ({ "@type": "Question", name: f.q, acceptedAnswer: { "@type": "Answer", text: f.a } })) }} />
      <PageHeader crumbs={crumbs} eyebrow={`Taskeni vs ${c.name}`} title={`Taskeni vs ${c.name}`} intro={c.intro} actions={<StartButtons secondary={{ href: "#comparison", label: "See the comparison" }} />} />

      <Section labelledBy="short-h" style={{ paddingTop: 64 }}>
        <SectionHead id="short-h" eyebrow="The short version" title={c.chooseTaskeni.length ? "Where each one fits." : "The short version."} />
        <div style={{ display: "grid", gap: 14, gridTemplateColumns: "repeat(auto-fit, minmax(280px, 1fr))", marginTop: 32 }}>
          <div style={{ padding: 26, borderRadius: "var(--radius-card)", background: "var(--s-blush)" }}>
            <h3 style={{ ...T.h3 }}>Choose Taskeni when</h3>
            <ul style={{ listStyle: "none", margin: "16px 0 0", padding: 0, display: "flex", flexDirection: "column", gap: 10 }}>
              {c.chooseTaskeni.map((x) => <li key={x} style={{ display: "flex", gap: 10, font: "var(--type-body-sm)", color: "var(--s-ink)" }}><Icon name="check" size={16} color="var(--s-ink)" style={{ marginTop: 2 }} />{x}</li>)}
            </ul>
          </div>
          <div className="site-card" style={{ padding: 26, borderRadius: "var(--radius-card)" }}>
            <h3 style={{ ...T.h3 }}>{c.name} may suit you when</h3>
            <ul style={{ listStyle: "none", margin: "16px 0 0", padding: 0, display: "flex", flexDirection: "column", gap: 10 }}>
              {c.chooseThem.map((x) => <li key={x} style={{ display: "flex", gap: 10, font: "var(--type-body-sm)", color: "var(--s-ink-2)" }}><Icon name="arrow-right" size={16} color="var(--s-ink-3)" style={{ marginTop: 2 }} />{x}</li>)}
            </ul>
          </div>
          <div style={{ padding: 26, borderRadius: "var(--radius-card)", background: "var(--s-band)", color: "#EEF0EE" }}>
            <h3 style={{ ...T.h3, color: "#EEF0EE" }}>What stays the same</h3>
            <p style={{ ...T.body, color: "#BFC6C1", marginTop: 14 }}>{c.same}</p>
          </div>
        </div>
      </Section>

      <Divider />
      <Section id="comparison" labelledBy="table-h">
        <SectionHead id="table-h" eyebrow="Feature comparison" title={`Taskeni and ${c.name}, feature by feature`} intro={`${c.name} details come from public plan descriptions as of ${c.asOf}. Plans change, so check the sources below for current terms.`} />
        <div className="site-table-wrap" style={{ marginTop: 32 }}>
          <table className="site-table">
            <thead><tr><th scope="col" style={{ width: "36%" }}>Feature</th><th scope="col">Taskeni</th><th scope="col">{c.name}</th></tr></thead>
            <tbody>
              {c.rows.map((r) => (
                <tr key={r.feature}>
                  <th scope="row">{r.feature}{r.note ? <span style={{ display: "block", ...T.meta, fontWeight: 400, marginTop: 4 }}>{r.note}</span> : null}</th>
                  <td><Cell v={r.taskeni} /></td>
                  <td><Cell v={r.them} /></td>
                </tr>
              ))}
              <tr><th scope="row">Price</th><td>{c.pricing.taskeni}</td><td>{c.pricing.them}</td></tr>
            </tbody>
          </table>
        </div>
      </Section>

      <Divider />
      <Section labelledBy="views-h">
        <SectionHead id="views-h" eyebrow="Views" title="Board, List, Table, Calendar, and Timeline on every board" />
        <div style={{ display: "grid", gap: 14, gridTemplateColumns: "repeat(auto-fit, minmax(300px, 1fr))", marginTop: 32 }}>
          {VIEWS.map(([view, title, body], i) => (
            <figure key={view} style={{ margin: 0 }}>
              <MockFrame view={view} bg={["#F7E6DE", "#A9D0D4", "#F0CDBF", "#B4D18E"][i]} alt={`Taskeni ${title}`} />
              <figcaption style={{ marginTop: 12 }}><strong style={{ font: "var(--weight-medium) 16px/1.3 var(--font-core)" }}>{title}.</strong> <span style={T.body}>{body}</span></figcaption>
            </figure>
          ))}
        </div>
      </Section>

      <Divider />
      <Section labelledBy="switch-h">
        <SectionHead id="switch-h" eyebrow="Switching guide" title={`How to move from ${c.name} to Taskeni`} />
        <ol style={{ listStyle: "none", margin: "32px 0 0", padding: 0, display: "grid", gap: 14, gridTemplateColumns: "repeat(auto-fit, minmax(240px, 1fr))" }}>
          {c.switchSteps.map((s, i) => (
            <li key={s.title} className="site-card">
              <span style={{ font: "300 40px/1 var(--font-display)", color: "#BFC6C1" }}>{String(i + 1).padStart(2, "0")}</span>
              <h3 style={{ ...T.h3, marginTop: 14, fontSize: 20 }}>{s.title}</h3>
              <div className="prose" style={{ marginTop: 8, fontSize: 15 }}><Markdown text={s.body} /></div>
            </li>
          ))}
        </ol>
      </Section>

      <Faq items={c.faq} />

      <Section style={{ paddingTop: 72 }}>
        <div style={{ padding: 22, borderRadius: "var(--radius-card)", background: "var(--s-muted)" }}>
          <h2 style={{ margin: 0, font: "var(--weight-medium) 14px/1.3 var(--font-core)" }}>Sources (checked {c.asOf})</h2>
          <ul style={{ margin: "10px 0 0", paddingLeft: 18, display: "flex", flexDirection: "column", gap: 6, font: "var(--type-body-sm)" }}>
            {c.sources.map((s) => <li key={s.url}><a href={s.url} rel="noopener nofollow">{s.label}</a></li>)}
          </ul>
          <p style={{ ...T.meta, marginTop: 12 }}>Product names are trademarks of their owners. Taskeni isn&apos;t affiliated with {c.name}.</p>
        </div>
        <h2 style={{ ...T.h3, fontSize: 22, marginTop: 48 }}>More comparisons</h2>
        <div style={{ display: "flex", flexWrap: "wrap", gap: 8, marginTop: 14 }}>
          {others.map((o) => <a key={o.slug} href={`/compare/${o.slug}`} className="site-btn site-btn-light site-btn-sm">Taskeni vs {o.name}</a>)}
        </div>
      </Section>

      <CtaBand />
    </>
  );
}
