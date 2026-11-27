/*
 * Shared pieces for the Teams, Download, Security and Contact pages: the page top, the questions
 * list and a coded app screen. Styles: ./pages.css (everything under .mp-*).
 */
import type { ReactNode } from "react";
import type { MockView } from "@/site/content/types";
import { BoardScreen, DesktopWindow, HomeScreen, TaskScreen, ViewScreen } from "@/site/landing/home/AppScreens";
import { Breadcrumbs, JsonLd, Markdown, Section, SITE_URL } from "@/site/ui";
import "./pages.css";

type Crumb = { href: string; label: string };

/** Breadcrumb JSON-LD for a page's trail. */
export function CrumbsLd({ crumbs }: { crumbs: Crumb[] }) {
  return (
    <JsonLd data={{
      "@context": "https://schema.org",
      "@type": "BreadcrumbList",
      itemListElement: crumbs.map((c, i) => ({ "@type": "ListItem", position: i + 1, name: c.label, item: SITE_URL + (c.href === "/" ? "" : c.href) })),
    }} />
  );
}

/** The first card of a page: breadcrumbs, the page's only H1, a short intro and actions. */
export function PageTop({ crumbs, title, intro, actions, children }: { crumbs?: Crumb[]; title: ReactNode; intro?: ReactNode; actions?: ReactNode; children?: ReactNode }) {
  return (
    <header className="site-sec site-sec-head"><div className="site-sec-in" style={{ maxWidth: 1180 }}>
      {crumbs?.length ? <Breadcrumbs items={crumbs} /> : null}
      <div className="mp-head">
        <h1 className="mp-title" style={crumbs?.length ? { marginTop: 22 } : { marginTop: 0 }}>{title}</h1>
        {intro ? <p className="mp-lead">{intro}</p> : null}
      </div>
      {actions ? <div className="mp-actions">{actions}</div> : null}
      {children}
    </div></header>
  );
}

/** Common questions, with FAQPage JSON-LD. */
export function Questions({ items, title = "Common questions" }: { items: { q: string; a: string }[]; title?: string }) {
  if (!items.length) return null;
  return (
    <Section labelledBy="faq-h" style={{ maxWidth: 880 }}>
      <JsonLd data={{ "@context": "https://schema.org", "@type": "FAQPage", mainEntity: items.map((f) => ({ "@type": "Question", name: f.q, acceptedAnswer: { "@type": "Answer", text: f.a } })) }} />
      <h2 id="faq-h" className="mp-h2">{title}</h2>
      <div className="mp-faq">
        {items.map((f) => (
          <details key={f.q}>
            <summary>{f.q}</summary>
            <div className="mp-md"><Markdown text={f.a} /></div>
          </details>
        ))}
      </div>
    </Section>
  );
}

/** One of the coded app screens in a plain window on a tinted panel. Sample data only. */
export function Screen({ view, label, fill = "#F7E6DE" }: { view: MockView; label: string; fill?: string }) {
  if (!view) return null;
  const body = view === "board" ? <BoardScreen height={undefined} />
    : view === "table" ? <ViewScreen view="Table" />
    : view === "timeline" ? <ViewScreen view="Timeline" />
    : view === "list" || view === "mytasks" ? <ViewScreen view="List" />
    : view === "task" ? <TaskScreen />
    : <HomeScreen />;
  return (
    <div className="mp-shot" style={{ background: fill }}>
      <DesktopWindow label={label}>{body}</DesktopWindow>
    </div>
  );
}
