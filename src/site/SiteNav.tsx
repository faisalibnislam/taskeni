"use client";

/*
 * The site's top bar (variant B, owner 2026-12-06): Features, Keni AI and Pricing on the left, the mark in the
 * middle, Sign in and Start free on the right. Once the page scrolls (and always on phones) it becomes a floating
 * pill: Menu, the mark, Start free. Menu opens a panel with every section of the site, the downloads included.
 */
import { useEffect, useRef, useState } from "react";
import { usePathname } from "next/navigation";
import { Icon, IOS_HREF, SIGNIN, SIGNUP } from "./ui";

/** The links that stay in the bar on wide screens. */
export const NAV: [string, string][] = [["/features", "Features"], ["/features/ai", "Keni AI"], ["/pricing", "Pricing"]];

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
  const [open, setOpen] = useState(false);
  const [openedAt, setOpenedAt] = useState(path);
  const ref = useRef<HTMLElement>(null);
  // Close the panel when the page changes (adjusting state during render, React's pattern for this).
  if (openedAt !== path) { setOpenedAt(path); setOpen(false); }
  useEffect(() => {
    const on = () => setScrolled(window.scrollY > 80);
    on();
    window.addEventListener("scroll", on, { passive: true });
    return () => window.removeEventListener("scroll", on);
  }, []);
  useEffect(() => {
    if (!open) return undefined;
    const onKey = (e: KeyboardEvent) => { if (e.key === "Escape") setOpen(false); };
    const onDown = (e: PointerEvent) => { if (ref.current && !ref.current.contains(e.target as Node)) setOpen(false); };
    window.addEventListener("keydown", onKey);
    window.addEventListener("pointerdown", onDown);
    return () => { window.removeEventListener("keydown", onKey); window.removeEventListener("pointerdown", onDown); };
  }, [open]);
  const current = (href: string) => (path === href ? "page" : undefined);

  return (
    <header ref={ref} className="tl-nav" data-scrolled={scrolled ? "" : undefined} data-open={open ? "" : undefined}>
      <div className="tl-bar">
        <nav className="tl-bar-l" aria-label="Main">
          <button type="button" className="tl-menu-btn" aria-expanded={open} aria-controls="tl-menu" onClick={() => setOpen(!open)}>
            Menu<Icon name="chevron-down" size={14} strokeWidth={2} />
          </button>
          {NAV.map(([href, label]) => <a key={href} href={href} className="tl-bar-link" aria-current={current(href)}>{label}</a>)}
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
      <div id="tl-menu" className="tl-menu" hidden={!open}>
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
