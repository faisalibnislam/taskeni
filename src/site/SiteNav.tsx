"use client";

/*
 * The site's top bar (variant B, owner 2026-12-06): Features, Keni AI and Pricing on the left, the mark in the
 * middle, Sign in and Start free on the right. Once the page scrolls (and always on phones) it becomes a floating
 * pill: Menu, the mark, Start free. Menu opens a panel with every section of the site, the downloads included.
 * Features opens a panel in the same style with every feature page (owner 2026-12-06).
 */
import { useEffect, useRef, useState } from "react";
import { usePathname } from "next/navigation";
import { Icon, IOS_HREF, SIGNIN, SIGNUP } from "./ui";

/** The links that stay in the bar on wide screens. */
export const NAV: [string, string][] = [["/features", "Features"], ["/features/ai", "Keni AI"], ["/pricing", "Pricing"]];

/** Every feature page, as the Features panel lists it (the order of `content/features`). Kept as plain links
 * so the nav doesn't pull the feature pages' content into the browser. */
export const FEATURE_MENU: { title: string; links: [string, string][] }[] = [
  { title: "Everyday work", links: [["/features/views", "Views"], ["/features/tasks", "Tasks"], ["/features/built-in", "Built in"], ["/features/time-tracking", "Time tracking"], ["/features/team-monitoring", "Team monitoring"]] },
  { title: "Plan and report", links: [["/features/planning", "Planning"], ["/features/automations", "Automations"], ["/features/ai", "Keni AI"], ["/features/reports", "Reports"]] },
  { title: "Connect", links: [["/features/client-sharing", "Client sharing"], ["/features/integrations", "Integrations"], ["/features/mcp", "MCP server"], ["/features/notifications", "Notifications"], ["/features/apps", "Apps"]] },
];

/** Every section of the site, as the Menu panel lists it. */
export const MENU: { title: string; links: [string, string][] }[] = [
  { title: "Product", links: [["/features", "All features"], ["/features/built-in", "Built in"], ["/features/ai", "Keni AI"], ["/features/team-monitoring", "Team monitoring"], ["/features/integrations", "Integrations"], ["/features/mcp", "MCP server"], ["/pricing", "Pricing"], ["/security", "Security"]] },
  { title: "Teams", links: [["/teams", "All teams"], ["/teams/development", "Development"], ["/teams/design", "Design"], ["/teams/marketing", "Marketing"], ["/teams/agencies", "Agencies"]] },
  { title: "Compare", links: [["/compare", "All comparisons"], ["/compare/trello", "vs Trello"], ["/compare/asana", "vs Asana"], ["/compare/clickup", "vs ClickUp"], ["/compare/monday", "vs monday.com"], ["/compare/notion", "vs Notion"]] },
  { title: "Resources", links: [["/help", "Help center"], ["/blog", "Blog"], ["/changelog", "Changelog"], ["/contact", "Contact"]] },
  { title: "Download", links: [["/download#mac", "Mac"], [IOS_HREF, "iPhone and iPad"], ["/download", "All apps"]] },
];

/** Internal routes live under /site; on taskeni.app the browser sees them without it. */
const clean = (p: string) => (p.startsWith("/site") ? p.slice(5) || "/" : p);

export function SiteNav() {
  const path = clean(usePathname() || "/");
  const [scrolled, setScrolled] = useState(false);
  const [open, setOpen] = useState<null | "menu" | "features">(null);
  const [openedAt, setOpenedAt] = useState(path);
  const ref = useRef<HTMLElement>(null);
  // Close the panel when the page changes (adjusting state during render, React's pattern for this).
  if (openedAt !== path) { setOpenedAt(path); setOpen(null); }
  useEffect(() => {
    const on = () => {
      const s = window.scrollY > 80;
      setScrolled(s);
      // The Features button leaves the bar once it turns into the pill, so its panel goes too.
      if (s) setOpen((o) => (o === "features" ? null : o));
    };
    on();
    window.addEventListener("scroll", on, { passive: true });
    return () => window.removeEventListener("scroll", on);
  }, []);
  useEffect(() => {
    if (!open) return undefined;
    const onKey = (e: KeyboardEvent) => { if (e.key === "Escape") setOpen(null); };
    const onDown = (e: PointerEvent) => { if (ref.current && !ref.current.contains(e.target as Node)) setOpen(null); };
    window.addEventListener("keydown", onKey);
    window.addEventListener("pointerdown", onDown);
    return () => { window.removeEventListener("keydown", onKey); window.removeEventListener("pointerdown", onDown); };
  }, [open]);
  const current = (href: string) => (path === href ? "page" : undefined);

  return (
    <header ref={ref} className="tl-nav" data-scrolled={scrolled ? "" : undefined} data-open={open ?? undefined}>
      <div className="tl-bar">
        <nav className="tl-bar-l" aria-label="Main">
          <button type="button" className="tl-menu-btn" aria-expanded={open === "menu"} aria-controls="tl-menu" onClick={() => setOpen(open === "menu" ? null : "menu")}>
            Menu<Icon name="chevron-down" size={14} strokeWidth={2} />
          </button>
          <button type="button" className="tl-bar-link tl-feat-btn" aria-expanded={open === "features"} aria-controls="tl-feat"
            aria-current={path.startsWith("/features") && path !== "/features/ai" ? "page" : undefined} onClick={() => setOpen(open === "features" ? null : "features")}>
            Features<Icon name="chevron-down" size={14} strokeWidth={2} />
          </button>
          {NAV.slice(1).map(([href, label]) => <a key={href} href={href} className="tl-bar-link" aria-current={current(href)}>{label}</a>)}
        </nav>
        <a href="/" className="tl-brand" aria-label="Taskeni home">
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src="/brand/taskeni-mark.svg" alt="" width={26} height={26} />
          <span>Taskeni</span>
        </a>
        <div className="tl-bar-r">
          <a href={SIGNIN} className="tl-btn tl-btn-soft tl-signin">Sign in</a>
          <a href={SIGNUP} className="tl-btn tl-btn-sun">Start free</a>
        </div>
      </div>
      <div id="tl-feat" className="tl-menu tl-feat" hidden={open !== "features"}>
        {FEATURE_MENU.map((g) => (
          <div key={g.title}>
            <p className="tl-menu-h">{g.title}</p>
            <ul>{g.links.map(([href, label]) => <li key={href}><a href={href} aria-current={current(href)}>{label}</a></li>)}</ul>
          </div>
        ))}
        <div className="tl-menu-foot"><a href="/features" className="tl-btn tl-btn-soft">All features</a><a href={SIGNUP} className="tl-btn tl-btn-ink">Start free</a></div>
      </div>
      <div id="tl-menu" className="tl-menu" hidden={open !== "menu"}>
        {MENU.map((g) => (
          <div key={g.title}>
            <p className="tl-menu-h">{g.title}</p>
            <ul>{g.links.map(([href, label]) => <li key={href}><a href={href} aria-current={current(href)}>{label}</a></li>)}</ul>
          </div>
        ))}
        <div className="tl-menu-foot"><a href={SIGNIN} className="tl-btn tl-btn-soft">Sign in</a><a href={SIGNUP} className="tl-btn tl-btn-ink">Start free</a></div>
      </div>
    </header>
  );
}
