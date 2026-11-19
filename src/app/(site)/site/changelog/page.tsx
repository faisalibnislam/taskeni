import type { Metadata } from "next";
import { CHANGELOG } from "@/site/content/changelog";
import { formatDate } from "@/site/content/load";
import { CtaBand, Markdown, PageHeader, Section, T } from "@/site/ui";
import { RELEASE_LABELS } from "@/shared/version";

export const metadata: Metadata = {
  title: "Changelog",
  description: "Every Taskeni release, numbered and dated: new features, improvements and fixes for the web, iPhone, iPad and Mac apps, newest first.",
  alternates: { canonical: "/changelog" },
};

const TAG_BG: Record<string, string> = { new: "#B4D18E", improved: "#A9D0D4", fixed: "#F0CDBF", security: "#F7E6DE", breaking: "#F2C2C2" };

export default function ChangelogPage() {
  return (
    <>
      <PageHeader eyebrow="Changelog" title="What's new in Taskeni." intro={`Every release, numbered and dated, for the web and the iPhone, iPad and Mac apps. Latest: version ${CHANGELOG.find((e) => e.version)?.version ?? ""}. A Big Update adds features; a Small Update fixes and polishes.`} />
      <Section style={{ paddingTop: 48, maxWidth: 900 }}>
        <ol style={{ listStyle: "none", margin: 0, padding: 0, display: "flex", flexDirection: "column", gap: 14 }}>
          {CHANGELOG.map((e) => (
            <li key={e.date + e.title} className="site-card" style={{ display: "grid", gridTemplateColumns: "140px minmax(0, 1fr)", gap: 20, padding: 26 }}>
              <div style={{ paddingTop: 6 }}>
                <time dateTime={e.date} style={T.meta}>{formatDate(e.date)}</time>
                {e.version ? <div style={{ ...T.meta, marginTop: 4 }}>Version {e.version}{e.release ? <><br />{RELEASE_LABELS[e.release]}</> : null}</div> : null}
              </div>
              <div style={{ minWidth: 0 }}>
                <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
                  {(e.tags ?? []).map((t) => <span key={t} style={{ padding: "2px 8px", borderRadius: "var(--radius-control)", background: TAG_BG[t.toLowerCase()] ?? "#E3E7E4", font: "var(--weight-medium) 12px/1.5 var(--font-core)", color: "#1E2120" }}>{t}</span>)}
                </div>
                <h2 style={{ margin: (e.tags ?? []).length ? "10px 0 0" : 0, font: "400 24px/1.2 var(--font-display)", letterSpacing: "-0.02em" }}>{e.title}</h2>
                <div className="prose" style={{ marginTop: 10, fontSize: 16 }}><Markdown text={e.body} /></div>
              </div>
            </li>
          ))}
        </ol>
      </Section>
      <CtaBand />
    </>
  );
}
