import type { Metadata } from "next";
import { CHANGELOG } from "@/site/content/changelog";
import { formatDate } from "@/site/content/load";
import { DocsHeader } from "@/site/docs/DocsHeader";
import { BreadcrumbLd, CtaBand, Markdown, Section } from "@/site/ui";
import { RELEASE_LABELS } from "@/shared/version";

export const metadata: Metadata = {
  title: { absolute: "Taskeni Changelog: every release and what changed" },
  description: "Every Taskeni release, numbered and dated: new features, improvements and fixes for the web and every Taskeni app, newest first.",
  alternates: { canonical: "/changelog" },
};

const TAG_BG: Record<string, string> = { new: "#B4D18E", improved: "#A9D0D4", fixed: "#F0CDBF", security: "#F7E6DE", breaking: "#F2C2C2" };

export default function ChangelogPage() {
  const latest = CHANGELOG.find((e) => e.version)?.version;
  return (
    <>
      <BreadcrumbLd items={[{ href: "/", label: "Home" }, { href: "/changelog", label: "Changelog" }]} />
      <DocsHeader title="Changelog" intro={<>Every release for the web and the Taskeni apps, newest first.{latest ? <> The latest is version {latest}.</> : null} A Big Update adds features; a Small Update fixes and polishes.</>} />
      <Section>
        <ol className="docs-log">
          {CHANGELOG.map((e) => (
            <li key={e.date + e.title} className="docs-log-entry">
              <div className="docs-log-when">
                <time className="docs-log-date" dateTime={e.date}>{formatDate(e.date)}</time>
                {e.version ? <span className="docs-log-version">Version {e.version}{e.release ? <> · {RELEASE_LABELS[e.release]}</> : null}</span> : null}
              </div>
              <div style={{ minWidth: 0 }}>
                {e.tags?.length ? (
                  <div className="docs-log-tags">
                    {e.tags.map((t) => <span key={t} className="docs-log-tag" style={{ background: TAG_BG[t.toLowerCase()] ?? "#E3E7E4" }}>{t}</span>)}
                  </div>
                ) : null}
                <h2 className="docs-log-title">{e.title}</h2>
                <div className="docs-prose"><Markdown text={e.body} /></div>
              </div>
            </li>
          ))}
        </ol>
      </Section>
      <CtaBand />
    </>
  );
}
