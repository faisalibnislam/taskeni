import type { Metadata } from "next";
import { COMPARES } from "@/site/content/compare";
import type { Compare, CompareCell } from "@/site/content/types";
import { CtaBand, Icon, PageHeader, Section, T } from "@/site/ui";

export const metadata: Metadata = {
  title: "Compare Taskeni",
  description: "Taskeni compared with Trello, Asana, ClickUp, monday.com, Notion, Linear, Basecamp, and Plane: features, plans, and where each fits best.",
  alternates: { canonical: "/compare" },
};

/*
 * The quick comparison: each card shows three rows from that tool's own, dated comparison table
 * (src/site/content/compare/<slug>.ts), so nothing here is a new claim. The full page has the rest.
 */
const PICK: { label: string; match: RegExp }[] = [
  { label: "Free plan", match: /free plan/i },
  { label: "Time tracking", match: /time tracking/i },
  { label: "AI", match: /\bai\b/i },
];

function cell(v: CompareCell) {
  return v === true ? "Yes" : v === false ? "No" : v;
}

function quickRows(c: Compare) {
  const used = new Set<number>();
  return PICK.map((p) => {
    const i = c.rows.findIndex((r, j) => !used.has(j) && p.match.test(r.feature));
    if (i < 0) return null;
    used.add(i);
    return { label: p.label, taskeni: cell(c.rows[i].taskeni), them: cell(c.rows[i].them) };
  }).filter((r): r is { label: string; taskeni: string; them: string } => !!r);
}

export default function CompareIndex() {
  return (
    <>
      <PageHeader eyebrow="Compare" title="How Taskeni compares." intro="Fair, dated comparisons with sources, including where the other tool is the better fit. Here's the short version; each page has the full table." />
      <Section style={{ paddingTop: 48 }}>
        <div className="cmp-grid">
          {COMPARES.map((c) => (
            <a key={c.slug} href={`/compare/${c.slug}`} className="cmp-card">
              <div className="cmp-head">
                <span className="cmp-title">Taskeni <span>vs</span> {c.name}</span>
                <span className="cmp-go">Full comparison<Icon name="arrow-right" size={13} /></span>
              </div>
              <p className="cmp-why"><Icon name="check" size={14} strokeWidth={2} />{c.chooseTaskeni[0]}</p>
              <table className="cmp-table">
                <thead><tr><th scope="col"><span className="sr-only">Feature</span></th><th scope="col">Taskeni</th><th scope="col">{c.name}</th></tr></thead>
                <tbody>
                  {quickRows(c).map((r) => (
                    <tr key={r.label}><th scope="row">{r.label}</th><td>{r.taskeni}</td><td>{r.them}</td></tr>
                  ))}
                </tbody>
              </table>
              <span style={{ ...T.meta, marginTop: "auto" }}>Checked {c.asOf}</span>
            </a>
          ))}
        </div>
      </Section>
      <CtaBand />
    </>
  );
}
