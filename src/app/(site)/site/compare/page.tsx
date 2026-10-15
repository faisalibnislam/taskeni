import type { Metadata } from "next";
import { COMPARES } from "@/site/content/compare";
import { CtaBand, FILLS, PageHeader, Section, T } from "@/site/ui";

export const metadata: Metadata = {
  title: "Compare Taskeni",
  description: "Taskeni compared with Trello, Asana, ClickUp, monday.com, Notion, Linear, Basecamp, and Plane: features, plans, and where each fits best.",
  alternates: { canonical: "/compare" },
};

export default function CompareIndex() {
  return (
    <>
      <PageHeader eyebrow="Compare" title="How Taskeni compares." intro="Fair, dated comparisons with sources, including where the other tool is the better fit." />
      <Section style={{ paddingTop: 48 }}>
        <div className="site-grid">
          {COMPARES.map((c, i) => (
            <a key={c.slug} href={`/compare/${c.slug}`} className="site-card" style={{ display: "flex", flexDirection: "column", gap: 10 }}>
              <span style={{ display: "inline-flex", width: 10, height: 10, borderRadius: 3, background: FILLS[i % FILLS.length] }} />
              <span style={{ font: "400 24px/1.15 var(--font-display)", letterSpacing: "-0.02em" }}>Taskeni vs {c.name}</span>
              <span style={T.body}>{c.intro}</span>
              <span style={{ ...T.meta, marginTop: "auto" }}>Checked {c.asOf}</span>
            </a>
          ))}
        </div>
      </Section>
      <CtaBand />
    </>
  );
}
