"use client";

/*
 * The site-wide top bar: wordmark, five links, sign in, one action. A plain bar, no blur or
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
  { href: "/download", label: "Apps" },
  { href: "/changelog", label: "Changelog" },
];

const BAR_H = 64;

/** Internal routes live under /site; on taskeni.app the browser sees them without it. */
const clean = (p: string) => (p.startsWith("/site") ? p.slice(5) || "/" : p);

/** The bar's colours: a white card with ink text, like the app's top bar. */
const c = { bg: "var(--s-panel)", ink: "var(--s-ink)", soft: "var(--s-ink-2)", btnBg: "var(--s-ink)", btnInk: "var(--s-on-ink)" };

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
  const current = (href: string) => path === href || path.startsWith(href + "/");

  return (
    <nav aria-label="Main" className="site-nav-cards">
      <div className="site-nav-bar" style={{ padding: "0 20px", height: BAR_H, display: "flex", alignItems: "center", gap: 28, background: c.bg, color: c.ink }}>
        <a href="/" aria-label="Taskeni home" style={{ display: "flex", alignItems: "center", gap: 10, textDecoration: "none", color: c.ink }}>
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src="/brand/taskeni-mark.svg" alt="" width={26} height={26} style={{ display: "block" }} />
          <span style={{ font: "600 19px/1 var(--font-display)", letterSpacing: "-0.03em" }}>Taskeni</span>
        </a>
        <div className="site-nav-links" style={{ marginLeft: "auto" }}>
          {NAV.map((n) => (
            <a key={n.href} href={n.href} aria-current={current(n.href) ? "page" : undefined} style={{ color: current(n.href) ? c.ink : c.soft }}>{n.label}</a>
          ))}
          <a href={SIGNIN} className="site-nav-signin" style={{ color: c.soft }}>Sign in</a>
        </div>
        <a href={SIGNUP} className="site-nav-cta" style={{ marginLeft: 4, background: c.btnBg, color: c.btnInk }}>Start free</a>
        <button type="button" className="site-nav-menu" aria-expanded={open} aria-controls="site-menu" aria-label={open ? "Close menu" : "Open menu"} onClick={() => setOpen(!open)}
          style={{ alignItems: "center", justifyContent: "center", width: 40, height: 40, borderRadius: "var(--radius-control)", border: 0, background: "transparent", color: c.ink, cursor: "pointer", padding: 0 }}>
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
