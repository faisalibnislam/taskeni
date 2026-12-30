import { APP_URL, Icon, IOS_HREF, SUPPORT_EMAIL } from "./ui";
import { COMPANY, COMPANY_ADDRESS, copyright } from "@/shared/company";

/*
 * The site-wide footer (variant B, owner 2026-12-06): one yellow block. The apps on the left, the site's links in
 * columns on the right, the wordmark across the bottom, then the legal row and who runs Taskeni.
 */

const COLUMNS: { title: string; links: [string, string][] }[] = [
  { title: "Product", links: [["/features", "Features"], ["/features/built-in", "Built in"], ["/features/ai", "Keni AI"], ["/features/team-monitoring", "Team monitoring"], ["/features/integrations", "Integrations"], ["/features/mcp", "MCP server"], ["/pricing", "Pricing"], ["/security", "Security"]] },
  { title: "Teams", links: [["/teams/marketing", "Marketing"], ["/teams/design", "Design"], ["/teams/development", "Development"], ["/teams/agencies", "Agencies"]] },
  { title: "Compare", links: [["/compare/trello", "vs Trello"], ["/compare/asana", "vs Asana"], ["/compare/clickup", "vs ClickUp"], ["/compare/monday", "vs monday.com"], ["/compare/notion", "vs Notion"], ["/compare", "All comparisons"]] },
  { title: "Resources", links: [["/help", "Help center"], ["/blog", "Blog"], ["/changelog", "Changelog"], ["/brand", "Brand"], ["/contact", "Contact"], [APP_URL, "Open in browser"]] },
];
const LEGAL: [string, string][] = [["/legal/terms", "Terms"], ["/legal/privacy", "Privacy"], ["/legal/cookies", "Cookies"], ["/legal/subprocessors", "Subprocessors"], ["/legal/dpa", "Data processing"]];

export function SiteFooter() {
  return (
    <footer className="tl-foot" aria-label="Footer">
      <div className="tl-foot-grid">
        <div className="tl-foot-l">
          <h2 className="tl-foot-h2">Get Taskeni on every screen</h2>
          <p>On the web, and in apps for Mac, iPhone and iPad.</p>
          <div className="tl-foot-btns">
            <a href="/download#mac" className="tl-btn tl-btn-ink"><Icon name="monitor" size={15} />Mac</a>
            <a href={IOS_HREF} className="tl-btn tl-btn-ink"><Icon name="smartphone" size={15} />iPhone and iPad</a>
            <a href="/download" className="tl-btn tl-btn-soft">All apps</a>
          </div>
        </div>
        <nav className="tl-foot-cols" aria-label="Site">
          {COLUMNS.map((c) => (
            <div key={c.title}>
              <h3 className="tl-foot-h">{c.title}</h3>
              <ul>{c.links.map(([href, label]) => <li key={href}><a href={href}>{label}</a></li>)}</ul>
            </div>
          ))}
        </nav>
      </div>
      <a href="/" className="tl-foot-word" aria-label="Taskeni home">
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img src="/brand/taskeni-wordmark.svg" alt="Taskeni" width={1294} height={301} />
      </a>
      <div className="tl-foot-legal">
        <span>{copyright(2026)} · <a href={`mailto:${SUPPORT_EMAIL}`}>{SUPPORT_EMAIL}</a></span>
        <span className="tl-foot-legal-links">{LEGAL.map(([href, label]) => <a key={href} href={href}>{label}</a>)}</span>
      </div>
      <p className="tl-foot-op">
        Taskeni is operated by <a href={COMPANY.website} rel="noopener">{COMPANY.name}</a>, {COMPANY_ADDRESS}.
      </p>
    </footer>
  );
}
