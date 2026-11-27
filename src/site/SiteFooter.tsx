import { APP_URL, Icon, IOS_HREF, SIGNUP, SUPPORT_EMAIL } from "./ui";
import { PLAY_STORE_URL } from "./apps";
import { COMPANY, COMPANY_ADDRESS, copyright } from "@/shared/company";

/*
 * The site-wide footer, one black card: the closing call to action (start free, get the apps),
 * then the mark and a way to reach a person beside the site's links in five columns (one per app
 * in Apps, src/site/apps.ts), and the legal row.
 */

const COLUMNS: { title: string; links: [string, string][] }[] = [
  { title: "Product", links: [["/features", "Features"], ["/features/built-in", "Built in"], ["/features/ai", "Keni AI"], ["/features/team-monitoring", "Team monitoring"], ["/pricing", "Pricing"], ["/download", "All apps"], ["/changelog", "Changelog"], ["/security", "Security"]] },
  { title: "Apps", links: [["/download#mac", "Mac"], ["/download#windows", "Windows"], ["/download#linux", "Linux"], [IOS_HREF, "iPhone and iPad"], [PLAY_STORE_URL || "/download#android", "Android"], [APP_URL, "Open in browser"]] },
  { title: "Teams", links: [["/teams/marketing", "Marketing"], ["/teams/design", "Design"], ["/teams/development", "Development"], ["/teams/agencies", "Agencies"]] },
  { title: "Compare", links: [["/compare/trello", "vs Trello"], ["/compare/asana", "vs Asana"], ["/compare/clickup", "vs ClickUp"], ["/compare/monday", "vs monday.com"], ["/compare/notion", "vs Notion"], ["/compare", "All comparisons"]] },
  { title: "Resources", links: [["/help", "Help center"], ["/blog", "Blog"], ["/contact", "Contact"], ["/features/mcp", "MCP server"], ["/features/integrations", "Integrations"]] },
];
const LEGAL: [string, string][] = [["/legal/terms", "Terms"], ["/legal/privacy", "Privacy"], ["/legal/cookies", "Cookies"], ["/legal/subprocessors", "Subprocessors"], ["/legal/dpa", "Data processing"]];

export function SiteFooter() {
  return (
    <footer className="site-foot" aria-label="Footer">
      <div className="site-foot-in">
        <div className="site-foot-cta">
          <h2>Your team’s next board starts here.</h2>
          <div className="site-foot-cta-r">
            <p>Free for up to 10 people. No card. On the web and in an app for every screen.</p>
            <div className="site-foot-btns">
              <a className="site-foot-start" href={SIGNUP}>Start free<Icon name="arrow-right" size={16} /></a>
              <a className="site-foot-ghost" href="/download"><Icon name="download" size={15} />Get the apps</a>
            </div>
          </div>
        </div>
        <div className="site-foot-top">
          <div>
            <a href="/" aria-label="Taskeni home" className="site-foot-brand">
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img src="/brand/taskeni-mark.svg" alt="" width={28} height={28} />
              <span>Taskeni</span>
            </a>
            <p className="site-foot-line">Every view, every plan, every screen. Task management for teams of any size.</p>
            <a href="/contact" className="site-foot-btn">Talk to a person</a>
          </div>
          <nav aria-label="Site" className="site-foot-cols">
            {COLUMNS.map((c) => (
              <div key={c.title}>
                <h3 className="site-foot-h">{c.title}</h3>
                <ul>
                  {c.links.map(([href, label]) => <li key={href}><a className="site-foot-link" href={href}>{label}</a></li>)}
                </ul>
              </div>
            ))}
          </nav>
        </div>
        <div className="site-foot-legal">
          <span>{copyright(2026)} · <a className="site-foot-link" href={`mailto:${SUPPORT_EMAIL}`}>{SUPPORT_EMAIL}</a></span>
          <span className="site-foot-legal-links">{LEGAL.map(([href, label]) => <a key={href} className="site-foot-link" href={href}>{label}</a>)}</span>
        </div>
        <p className="site-foot-operator">
          Taskeni is operated by <a className="site-foot-link" href={COMPANY.website} rel="noopener">{COMPANY.name}</a>, {COMPANY_ADDRESS}.
        </p>
      </div>
    </footer>
  );
}
