import { SUPPORT_EMAIL } from "./ui";

/*
 * The site-wide close: an invitation to talk, the site's links, the legal row, and the name set
 * huge and cropped by the bottom edge. One flat ink field (data-field="ink" for the nav).
 */

const COLUMNS: { title: string; links: [string, string][] }[] = [
  { title: "Product", links: [["/features", "Features"], ["/pricing", "Pricing"], ["/features/apps", "Apps"], ["/changelog", "Changelog"], ["/security", "Security"]] },
  { title: "Teams", links: [["/teams/marketing", "Marketing"], ["/teams/design", "Design"], ["/teams/development", "Development"], ["/teams/agencies", "Agencies"]] },
  { title: "Compare", links: [["/compare/trello", "vs Trello"], ["/compare/asana", "vs Asana"], ["/compare/clickup", "vs ClickUp"], ["/compare/monday", "vs monday.com"], ["/compare/notion", "vs Notion"], ["/compare", "All comparisons"]] },
  { title: "Resources", links: [["/help", "Help center"], ["/blog", "Blog"], ["/contact", "Contact"], ["/features/mcp", "MCP server"], ["/help/integrations", "Integrations"]] },
];
const LEGAL: [string, string][] = [["/legal/terms", "Terms"], ["/legal/privacy", "Privacy"], ["/legal/cookies", "Cookies"], ["/legal/subprocessors", "Subprocessors"], ["/legal/dpa", "Data processing"]];

export function SiteFooter() {
  return (
    <footer data-field="ink" className="site-foot" style={{ background: "#1E2120", color: "#EEF2EF", overflow: "hidden" }}>
      <div style={{ maxWidth: 1440, margin: "0 auto", padding: "120px clamp(20px, 3vw, 40px) 0" }}>
        <div className="site-foot-top">
          <div>
            <h2 style={{ margin: 0, font: "600 clamp(36px, 5vw, 76px)/1.0 var(--font-display)", letterSpacing: "-0.04em", color: "#EEF2EF" }}>Questions?<br />Talk to a person.</h2>
            <a href="/contact" className="site-foot-btn">Contact us</a>
          </div>
          <nav aria-label="Footer" className="site-foot-cols">
            {COLUMNS.map((c) => (
              <div key={c.title}>
                <h3 style={{ margin: 0, font: "500 15px/1.3 var(--font-core)", color: "#BFC6C1" }}>{c.title}</h3>
                <ul style={{ listStyle: "none", margin: "14px 0 0", padding: 0, display: "flex", flexDirection: "column", gap: 10 }}>
                  {c.links.map(([href, label]) => <li key={href}><a className="site-foot-link" href={href}>{label}</a></li>)}
                </ul>
              </div>
            ))}
          </nav>
        </div>
        <div className="site-foot-legal">
          <span>© 2026 Taskeni · <a className="site-foot-link" href={`mailto:${SUPPORT_EMAIL}`}>{SUPPORT_EMAIL}</a></span>
          <span style={{ display: "flex", gap: 18, flexWrap: "wrap" }}>{LEGAL.map(([href, label]) => <a key={href} className="site-foot-link" href={href}>{label}</a>)}</span>
        </div>
      </div>
      <div aria-hidden="true" className="site-foot-name">Taskeni</div>
    </footer>
  );
}
