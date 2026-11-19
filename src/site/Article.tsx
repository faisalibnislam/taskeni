import type { ReactNode } from "react";
import { Breadcrumbs, headingsOf, Markdown, T } from "./ui";

/** A long-form page: breadcrumbs, title, meta line, the document, and an "On this page" list. */
export function Article({ crumbs, eyebrow, title, meta, body, aside, footer }: { crumbs: { href: string; label: string }[]; eyebrow?: string; title: string; meta?: ReactNode; body: string; aside?: ReactNode; footer?: ReactNode }) {
  const toc = headingsOf(body);
  return (
    <div className="site-sec site-sec-head"><div className="site-sec-in" style={{ maxWidth: 1180 }}>
      <Breadcrumbs items={crumbs} />
      <div className="site-docs" style={{ marginTop: 24 }}>
        <aside className="site-docs-nav" aria-label="On this page">
          {aside ?? (toc.length > 1 ? (
            <>
              <div style={{ ...T.eyebrow, color: "var(--s-ink-3)" }}>On this page</div>
              <ul style={{ listStyle: "none", margin: "12px 0 0", padding: 0, display: "flex", flexDirection: "column", gap: 8 }}>
                {toc.map((h) => <li key={h.id}><a className="site-muted-link" href={`#${h.id}`} style={{ font: "var(--type-body-sm)" }}>{h.text}</a></li>)}
              </ul>
            </>
          ) : null)}
        </aside>
        <article style={{ maxWidth: 740, minWidth: 0 }}>
          {eyebrow ? <div style={T.eyebrow}>{eyebrow}</div> : null}
          <h1 style={{ ...T.h1, fontSize: "clamp(36px, 4.6vw, 56px)", marginTop: eyebrow ? 12 : 0, maxWidth: "20ch" }}>{title}</h1>
          {meta ? <div style={{ ...T.meta, marginTop: 14 }}>{meta}</div> : null}
          <div className="prose" style={{ marginTop: 32 }}><Markdown text={body} /></div>
          {footer}
        </article>
      </div>
    </div></div>
  );
}
