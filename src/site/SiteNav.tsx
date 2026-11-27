"use client";

/*
 * The site's frame, built like the app's: a sage sidebar card on the left (the mark, the site's pages in groups like the app's boards) and a
 * white top bar card over the content (search, Download for Mac, Ask Keni AI, Sign in, Sign up). Under 1024px the sidebar
 * becomes a sheet that the top bar's menu button opens.
 */
import { useEffect, useState } from "react";
import { usePathname } from "next/navigation";
import { Icon, IOS_HREF, SIGNIN, SIGNUP } from "./ui";
import { PLAY_STORE_URL } from "./apps";
import { PlatformLogo, type PlatformKind } from "./PlatformLogo";

type Item = { href: string; label: string; icon: string; meta?: string; tint?: string; logo?: PlatformKind };

/** The main pages, like the app's Home / My tasks / Inbox block. */
export const NAV: Item[] = [
  { href: "/", label: "Home", icon: "house" },
  { href: "/features", label: "Features", icon: "layout-grid" },
  { href: "/features/ai", label: "Keni AI", icon: "keni" },
  { href: "/pricing", label: "Pricing", icon: "credit-card" },
  { href: "/compare", label: "Compare", icon: "columns-3" },
  { href: "/features/team-monitoring", label: "Team monitoring", icon: "eye" },
  { href: "/teams", label: "Teams", icon: "briefcase" },
];

const version = process.env.NEXT_PUBLIC_TASKENI_VERSION ?? "";

/** Collapsible groups, like the app's starred boards and categories. */
const GROUPS: { title: string; items: Item[] }[] = [
  {
    title: "Download Apps",
    items: [
      { href: "/download/mac", label: "Mac", icon: "monitor", logo: "apple" },
      { href: "/download#windows", label: "Windows", icon: "monitor", logo: "windows" },
      { href: "/download#linux", label: "Linux", icon: "monitor", logo: "linux" },
      { href: IOS_HREF, label: "iPhone and iPad", icon: "smartphone", logo: "apple", meta: IOS_HREF.includes("testflight") ? "Beta" : undefined },
      { href: PLAY_STORE_URL || "/download#android", label: "Android", icon: "smartphone", logo: "android" },
      { href: "/download", label: "All apps", icon: "download", tint: "pink" },
    ],
  },
  {
    title: "Resources",
    items: [
      { href: "/changelog", label: "Changelog", icon: "file-text", tint: "yellow", meta: version },
      { href: "/help", label: "Help center", icon: "book-open", tint: "peach" },
      { href: "/blog", label: "Blog", icon: "message-square", tint: "pink" },
      { href: "/security", label: "Security", icon: "shield", tint: "blue" },
      { href: "/contact", label: "Contact", icon: "mail", tint: "green" },
    ],
  },
];

/** Internal routes live under /site; on taskeni.app the browser sees them without it. */
const clean = (p: string) => (p.startsWith("/site") ? p.slice(5) || "/" : p);

export function SiteNav() {
  const path = clean(usePathname() || "/");
  const [open, setOpen] = useState(false);
  const [openedAt, setOpenedAt] = useState(path);
  const [shut, setShut] = useState<Record<string, boolean>>({});
  // Close the sheet when the page changes (adjusting state during render, React's pattern for this).
  if (openedAt !== path) { setOpenedAt(path); setOpen(false); }
  useEffect(() => {
    if (!open) return undefined;
    const onKey = (e: KeyboardEvent) => { if (e.key === "Escape") setOpen(false); };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [open]);
  // The home link is current only on the home page; the others for their whole section.
  const current = (href: string) => (href === "/" ? path === "/" : path === href || (path.startsWith(href + "/") && !NAV.some((n) => n.href !== href && n.href.startsWith(href + "/") && path.startsWith(n.href))));
  const row = (n: Item, tinted: boolean) => (
    <a key={n.label} href={n.href} className="ss-item" aria-current={current(n.href) ? "page" : undefined}>
      {n.logo
        ? <span className="ss-tile ss-logo"><PlatformLogo kind={n.logo} size={13} /></span>
        : tinted
          ? <span className="ss-tile" style={{ background: `var(--tint-${n.tint}-bg)`, color: `var(--tint-${n.tint}-fg)` }}><Icon name={n.icon} size={12} strokeWidth={2} /></span>
          : n.icon === "keni"
            // eslint-disable-next-line @next/next/no-img-element
            ? <img src="/brand/keni-ai-mark.svg" alt="" width={17} height={17} className="ss-keni" />
            : <Icon name={n.icon} size={17} />}
      <span className="ss-label">{n.label}</span>
      {n.meta ? <span className="ss-meta">{n.meta}</span> : null}
    </a>
  );

  return (
    <>
      <aside id="site-menu" className="site-side" data-open={open ? "true" : "false"} aria-label="Main">
        <div className="ss-card">
          <div className="ss-head">
            <a href="/" aria-label="Taskeni home" className="ss-brand">
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img src="/brand/taskeni-mark.svg" alt="" width={24} height={24} />
              <span>Taskeni</span>
            </a>
            <button type="button" className="ss-close" aria-label="Close menu" onClick={() => setOpen(false)}><Icon name="x" size={18} /></button>
          </div>
          <div className="ss-sec">
            <span className="ss-h">Taskeni</span>
            {NAV.map((n) => row(n, false))}
          </div>
          <div className="ss-scroll" data-nav-scroll="">
            {GROUPS.map((g) => (
              <div key={g.title} className="ss-sec">
                <button type="button" className="ss-h ss-toggle" aria-expanded={!shut[g.title]} onClick={() => setShut({ ...shut, [g.title]: !shut[g.title] })}>
                  {g.title}<Icon name="chevron-down" size={12} strokeWidth={2} />
                </button>
                {shut[g.title] ? null : g.items.map((n) => row(n, true))}
              </div>
            ))}
          </div>
        </div>
      </aside>
      <button type="button" className="ss-scrim" aria-label="Close menu" tabIndex={-1} data-open={open ? "true" : "false"} onClick={() => setOpen(false)} />
      <header className="site-top">
        <div className="st-bar">
          <button type="button" className="st-menu" aria-expanded={open} aria-controls="site-menu" aria-label={open ? "Close menu" : "Open menu"} onClick={() => setOpen(!open)}>
            <Icon name={open ? "x" : "menu"} size={20} />
          </button>
          <a href="/" aria-label="Taskeni home" className="st-brand">
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img src="/brand/taskeni-mark.svg" alt="" width={24} height={24} />
            <span>Taskeni</span>
          </a>
          <a href="/help" className="st-search">
            <Icon name="search" size={15} />
            <span>Search help</span>
            <kbd>⌘K</kbd>
          </a>
          <div className="st-actions">
            <a href="/download/mac" className="st-btn st-btn-ghost st-mac"><PlatformLogo kind="apple" size={15} />Download for Mac</a>
            <a href="/features/ai" className="st-btn st-btn-sun"><Icon name="keni-ai" size={15} />Ask Keni AI</a>
            <a href={SIGNIN} className="st-btn st-btn-ghost">Sign in</a>
            <a href={SIGNUP} className="st-btn st-btn-ink">Sign up</a>
          </div>
        </div>
      </header>
    </>
  );
}
