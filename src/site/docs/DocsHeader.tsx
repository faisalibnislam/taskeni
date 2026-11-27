import type { ReactNode } from "react";
import "./docs.css";
import { Breadcrumbs } from "../ui";

/** The top card of the help, blog and changelog index pages: breadcrumbs, the H1, an intro. */
export function DocsHeader({ crumbs, title, intro, children }: { crumbs?: { href: string; label: string }[]; title: ReactNode; intro?: ReactNode; children?: ReactNode }) {
  return (
    <header className="site-sec site-sec-head"><div className="site-sec-in" style={{ maxWidth: 1180 }}>
      {crumbs?.length ? <div className="docs-crumbs"><Breadcrumbs items={crumbs} /></div> : null}
      <h1 className="docs-head-title">{title}</h1>
      {intro ? <p className="docs-head-intro">{intro}</p> : null}
      {children}
    </div></header>
  );
}
