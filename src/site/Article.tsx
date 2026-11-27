import type { ReactNode } from "react";
import "./docs/docs.css";
import { Breadcrumbs, headingsOf, Markdown } from "./ui";

/**
 * A long-form page (help article, blog post, legal document): breadcrumbs, the title, a meta line,
 * the document, and an "On this page" list (or a custom `aside`). `eyebrow` is accepted for older
 * callers and not shown: the site doesn't put labels above headings.
 */
export function Article({ crumbs, title, lead, meta, body, aside, footer, variant }: {
  crumbs: { href: string; label: string }[];
  /** @deprecated Not rendered. */
  eyebrow?: string;
  title: string;
  lead?: ReactNode;
  meta?: ReactNode;
  body: string;
  aside?: ReactNode;
  footer?: ReactNode;
  variant?: "legal";
}) {
  const toc = headingsOf(body);
  const nav = aside ?? (toc.length > 1 ? (
    <>
      <p className="docs-label">On this page</p>
      <ul>
        {toc.map((h) => <li key={h.id}><a href={`#${h.id}`}>{h.text}</a></li>)}
      </ul>
    </>
  ) : null);
  return (
    <div className={`site-sec site-sec-head${variant === "legal" ? " docs-legal" : ""}`}><div className="site-sec-in" style={{ maxWidth: 1180 }}>
      <Breadcrumbs items={crumbs} />
      <div className="docs-layout">
        <aside className="docs-aside" aria-label={aside ? undefined : "On this page"}>{nav}</aside>
        <article className="docs-article">
          <h1 className="docs-title">{title}</h1>
          {lead ? <p className="docs-lead">{lead}</p> : null}
          {meta ? <div className="docs-meta">{meta}</div> : null}
          <div className="docs-prose"><Markdown text={body} /></div>
          {footer}
        </article>
      </div>
    </div></div>
  );
}
