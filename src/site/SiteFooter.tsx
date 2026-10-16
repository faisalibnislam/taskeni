import { SUPPORT_EMAIL } from "./ui";

const COLUMNS: { title: string; links: [string, string][] }[] = [
  { title: "Product", links: [["/features", "Features"], ["/pricing", "Pricing"], ["/features/apps", "Apps"], ["/changelog", "Changelog"], ["/security", "Security"]] },
  { title: "Teams", links: [["/teams/marketing", "Marketing"], ["/teams/design", "Design"], ["/teams/development", "Development"], ["/teams/agencies", "Agencies"]] },
  { title: "Compare", links: [["/compare/trello", "vs Trello"], ["/compare/asana", "vs Asana"], ["/compare/clickup", "vs ClickUp"], ["/compare/monday", "vs monday.com"], ["/compare/notion", "vs Notion"], ["/compare", "All comparisons"]] },
  { title: "Resources", links: [["/help", "Help center"], ["/blog", "Blog"], ["/contact", "Contact"], ["/features/mcp", "MCP server"], ["/help/integrations", "Integrations"]] },
  { title: "Legal", links: [["/legal/terms", "Terms"], ["/legal/privacy", "Privacy"], ["/legal/cookies", "Cookies"], ["/legal/subprocessors", "Subprocessors"], ["/legal/dpa", "Data processing"]] },
];

export function SiteFooter() {
  return (
    <footer style={{ maxWidth: 1180, margin: "0 auto", padding: "96px 24px 40px" }}>
      <div style={{ display: "grid", gap: "32px 24px", gridTemplateColumns: "repeat(auto-fit, minmax(150px, 1fr))", paddingBottom: 40, borderBottom: "1px solid rgba(27,26,20,.1)" }}>
        {COLUMNS.map((c) => (
          <div key={c.title}>
            <h2 style={{ margin: 0, font: "var(--weight-medium) 13px/1 var(--font-core)", letterSpacing: ".04em", textTransform: "uppercase", color: "#85857F" }}>{c.title}</h2>
            <ul style={{ listStyle: "none", margin: "14px 0 0", padding: 0, display: "flex", flexDirection: "column", gap: 10 }}>
              {c.links.map(([href, label]) => <li key={href}><a className="site-muted-link" href={href} style={{ font: "var(--type-body-sm)" }}>{label}</a></li>)}
            </ul>
          </div>
        ))}
      </div>
      <div style={{ display: "flex", alignItems: "center", gap: 20, flexWrap: "wrap", paddingTop: 24 }}>
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img src="/brand/taskeni-logo.svg" alt="Taskeni" style={{ display: "block", height: 26, width: "auto" }} />
        <span style={{ font: "var(--type-meta)", color: "#85857F" }}>© 2026 Taskeni</span>
        <div style={{ flex: 1 }} />
        <a className="site-muted-link" href={`mailto:${SUPPORT_EMAIL}`} style={{ font: "var(--type-body-sm)" }}>{SUPPORT_EMAIL}</a>
      </div>
    </footer>
  );
}
