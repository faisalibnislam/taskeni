"use client";

/*
 * The site-wide top bar: wordmark, four links, sign in, one action. A plain bar, no blur or
 * border. On pages built from flat fields (the landing), each section says which field it is
 * (data-field="page|sage|blush|ink"); the bar takes that field's colours as the section passes
 * under it, with a short colour transition. Elsewhere it sits on the page colour.
 */
import { useEffect, useState } from "react";
import { usePathname } from "next/navigation";
import { Icon, SIGNIN, SIGNUP } from "./ui";

export const NAV = [
  { href: "/features", label: "Features" },
  { href: "/pricing", label: "Pricing" },
  { href: "/compare", label: "Compare" },
  { href: "/help", label: "Help" },
];

/** Field → bar colours. Ink fields flip the bar to light text and a light button. */
const FIELDS: Record<string, { bg: string; ink: string; soft: string; btnBg: string; btnInk: string; logo?: string }> = {
  page: { bg: "#EEF0EE", ink: "#1E2120", soft: "#4F5652", btnBg: "#1E2120", btnInk: "#FFFFFF" },
  sage: { bg: "#C3CBC5", ink: "#1E2120", soft: "#2E3330", btnBg: "#1E2120", btnInk: "#FFFFFF" },
  mist: { bg: "#D5DBD8", ink: "#1E2120", soft: "#3E4541", btnBg: "#1E2120", btnInk: "#FFFFFF" },
  blush: { bg: "#F7E6DE", ink: "#1E2120", soft: "#4F5652", btnBg: "#1E2120", btnInk: "#FFFFFF" },
  ink: { bg: "#1E2120", ink: "#EEF2EF", soft: "#BFC6C1", btnBg: "#EEF2EF", btnInk: "#1E2120" },
  // The landing hero: ink on the left (the wordmark), logomark yellow on the right (the links), split
  // where the hero splits (landing.css, .lp-hero --split).
  split: { bg: "linear-gradient(90deg, #1E2120 0 min(50%, calc(100% - 580px)), #F8E77F 0)", ink: "#1E2120", soft: "#2E3330", btnBg: "#1E2120", btnInk: "#FFFFFF", logo: "#EEF2EF" },
};
const BAR_H = 64;

/** Internal routes live under /site; on taskeni.app the browser sees them without it. */
const clean = (p: string) => (p.startsWith("/site") ? p.slice(5) || "/" : p);

function useField(path: string) {
  const [field, setField] = useState("page");
  useEffect(() => {
    const pick = () => {
      // The section whose box covers the line just under the bar.
      const probe = BAR_H / 2;
      let found = "page";
      for (const el of document.querySelectorAll<HTMLElement>("[data-field]")) {
        const r = el.getBoundingClientRect();
        if (r.top <= probe && r.bottom > probe) found = (window.innerWidth < 1080 && el.dataset.fieldNarrow) || el.dataset.field || "page";
      }
      setField(found);
    };
    pick();
    window.addEventListener("scroll", pick, { passive: true });
    window.addEventListener("resize", pick);
    return () => { window.removeEventListener("scroll", pick); window.removeEventListener("resize", pick); };
  }, [path]);
  return FIELDS[field] ?? FIELDS.page;
}

export function SiteNav() {
  const path = clean(usePathname() || "/");
  const [open, setOpen] = useState(false);
  const [openedAt, setOpenedAt] = useState(path);
  // Close the sheet when the page changes (adjusting state during render, React's pattern for this).
  if (openedAt !== path) { setOpenedAt(path); setOpen(false); }
  useEffect(() => {
    if (!open) return undefined;
    const onKey = (e: KeyboardEvent) => { if (e.key === "Escape") setOpen(false); };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [open]);
  const c = useField(path);
  const current = (href: string) => path === href || path.startsWith(href + "/");
  const colours = "background-color 300ms ease, color 300ms ease";

  return (
    <nav aria-label="Main" style={{ position: "fixed", top: 0, left: 0, right: 0, zIndex: 50, background: c.bg, color: c.ink, transition: colours }}>
      <div style={{ maxWidth: 1440, margin: "0 auto", padding: "0 clamp(20px, 3vw, 40px)", height: BAR_H, display: "flex", alignItems: "center", gap: 28 }}>
        <a href="/" aria-label="Taskeni home" style={{ display: "flex", alignItems: "center", gap: 10, textDecoration: "none", color: c.logo ?? c.ink, transition: colours }}>
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src="/brand/taskeni-mark.svg" alt="" width={26} height={26} style={{ display: "block" }} />
          <span style={{ font: "600 19px/1 var(--font-display)", letterSpacing: "-0.03em" }}>Taskeni</span>
        </a>
        <div className="site-nav-links" style={{ marginLeft: "auto" }}>
          {NAV.map((n) => (
            <a key={n.href} href={n.href} aria-current={current(n.href) ? "page" : undefined} style={{ color: current(n.href) ? c.ink : c.soft, transition: colours }}>{n.label}</a>
          ))}
          <a href={SIGNIN} className="site-nav-signin" style={{ color: c.soft, transition: colours }}>Sign in</a>
        </div>
        <a href={SIGNUP} className="site-nav-cta" style={{ marginLeft: 4, background: c.btnBg, color: c.btnInk, transition: colours }}>Get started</a>
        <button type="button" className="site-nav-menu" aria-expanded={open} aria-controls="site-menu" aria-label={open ? "Close menu" : "Open menu"} onClick={() => setOpen(!open)}
          style={{ alignItems: "center", justifyContent: "center", width: 40, height: 40, borderRadius: 999, border: 0, background: "transparent", color: c.ink, cursor: "pointer", padding: 0 }}>
          <Icon name={open ? "x" : "menu"} size={20} color="currentColor" />
        </button>
      </div>
      <div id="site-menu" className="site-nav-sheet" data-open={open ? "true" : "false"}
        style={{ padding: "4px clamp(20px, 3vw, 40px) 20px", flexDirection: "column", gap: 2, background: c.bg }}>
        {NAV.map((n) => (
          <a key={n.href} href={n.href} aria-current={current(n.href) ? "page" : undefined} style={{ padding: "12px 0", textDecoration: "none", color: c.ink, font: "500 20px/1.2 var(--font-core)" }}>{n.label}</a>
        ))}
        <a href={SIGNIN} style={{ padding: "12px 0", textDecoration: "none", color: c.soft, font: "500 20px/1.2 var(--font-core)" }}>Sign in</a>
      </div>
    </nav>
  );
}
