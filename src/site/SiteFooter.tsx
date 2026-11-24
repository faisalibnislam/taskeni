import { APP_URL, SUPPORT_EMAIL } from "./ui";
import { APP_STORE_URL, PLAY_STORE_URL, TESTFLIGHT_URL } from "./apps";

/*
 * The site-wide footer, light like the app's page: the mark, one line, a way to reach a person,
 * the site's links in five columns (one per app in Apps, src/site/apps.ts), and the legal row.
 */

const COLUMNS: { title: string; links: [string, string][] }[] = [
  { title: "Product", links: [["/features", "Features"], ["/features/built-in", "Built in"], ["/features/ai", "Keni AI"], ["/pricing", "Pricing"], ["/download", "All apps"], ["/changelog", "Changelog"], ["/security", "Security"]] },
  { title: "Apps", links: [["/download#mac", "Mac"], ["/download#windows", "Windows"], ["/download#linux", "Linux"], [APP_STORE_URL || TESTFLIGHT_URL || "/download#ios", "iPhone and iPad"], [PLAY_STORE_URL || "/download#android", "Android"], [APP_URL, "Open in browser"]] },
  { title: "Teams", links: [["/teams/marketing", "Marketing"], ["/teams/design", "Design"], ["/teams/development", "Development"], ["/teams/agencies", "Agencies"]] },
  { title: "Compare", links: [["/compare/trello", "vs Trello"], ["/compare/asana", "vs Asana"], ["/compare/clickup", "vs ClickUp"], ["/compare/monday", "vs monday.com"], ["/compare/notion", "vs Notion"], ["/compare", "All comparisons"]] },
  { title: "Resources", links: [["/help", "Help center"], ["/blog", "Blog"], ["/contact", "Contact"], ["/features/mcp", "MCP server"], ["/features/integrations", "Integrations"]] },
];
const LEGAL: [string, string][] = [["/legal/terms", "Terms"], ["/legal/privacy", "Privacy"], ["/legal/cookies", "Cookies"], ["/legal/subprocessors", "Subprocessors"], ["/legal/dpa", "Data processing"]];

export function SiteFooter() {
  return (
    <footer data-field="page" className="site-foot">
      <div style={{ maxWidth: 1200, margin: "0 auto", padding: "72px clamp(20px, 3vw, 40px) 40px" }}>
        <div className="site-foot-top">
          <div>
            <a href="/" aria-label="Taskeni home" style={{ display: "inline-flex", alignItems: "center", gap: 10, textDecoration: "none", color: "var(--s-ink)" }}>
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img src="/brand/taskeni-mark.svg" alt="" width={26} height={26} style={{ display: "block" }} />
              <span style={{ font: "600 19px/1 var(--font-display)", letterSpacing: "-0.03em" }}>Taskeni</span>
            </a>
            <p style={{ margin: "16px 0 0", maxWidth: "30ch", font: "400 15px/1.5 var(--font-core)", color: "var(--s-ink-2)" }}>Every view, every plan, every screen. Task management for teams of 3 to 50.</p>
            <a href="/contact" className="site-foot-btn">Talk to a person</a>
          </div>
          <nav aria-label="Footer" className="site-foot-cols">
            {COLUMNS.map((c) => (
              <div key={c.title}>
                <h3 style={{ margin: 0, font: "500 12.5px/1.3 var(--font-core)", textTransform: "uppercase", letterSpacing: ".02em", color: "var(--s-ink-3)" }}>{c.title}</h3>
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
    </footer>
  );
}
