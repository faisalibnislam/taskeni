"use client";

/* The landing design's floating nav bar, site-wide, with a menu sheet on phones. */
import { useEffect, useState } from "react";
import { usePathname } from "next/navigation";
import { Icon, SIGNIN, SIGNUP } from "./ui";

export const NAV = [
  { href: "/features", label: "Features" },
  { href: "/teams", label: "Teams" },
  { href: "/pricing", label: "Pricing" },
  { href: "/compare", label: "Compare" },
  { href: "/help", label: "Help" },
];

/** Internal routes live under /site; on taskeni.app the browser sees them without it. */
const clean = (p: string) => (p.startsWith("/site") ? p.slice(5) || "/" : p);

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
    <nav aria-label="Main" style={{ position: "fixed", top: 12, left: 0, right: 0, zIndex: 50, padding: "0 16px", pointerEvents: "none" }}>
      <div style={{ pointerEvents: "auto", maxWidth: 1148, margin: "0 auto", padding: "10px 12px 10px 18px", display: "grid", gridTemplateColumns: "minmax(0, 1fr) auto minmax(0, 1fr)", alignItems: "center", gap: 24, borderRadius: 16, background: "rgba(255,255,255,.82)", backdropFilter: "blur(16px)", WebkitBackdropFilter: "blur(16px)", border: "1px solid rgba(27,26,20,.08)", boxShadow: "0 12px 32px -16px rgba(27,26,20,.28)" }}>
        <a href="/" aria-label="Taskeni home" style={{ justifySelf: "start", display: "flex", alignItems: "center", textDecoration: "none" }}>
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src="/brand/taskeni-logo.svg" alt="Taskeni" style={{ display: "block", height: 30, width: "auto" }} />
        </a>
        <div className="site-nav-links">
          {NAV.map((n) => <a key={n.href} href={n.href} aria-current={current(n.href) ? "page" : undefined}>{n.label}</a>)}
        </div>
        <div style={{ justifySelf: "end", display: "flex", alignItems: "center", gap: 16 }}>
          <a href={SIGNIN} className="site-nav-signin" style={{ font: "var(--type-label)", textDecoration: "none", color: "#1B1A14" }}>Sign in</a>
          <a href={SIGNUP} className="site-btn site-btn-dark site-btn-sm">Get started</a>
          <button type="button" className="site-nav-menu" aria-expanded={open} aria-controls="site-menu" aria-label={open ? "Close menu" : "Open menu"} onClick={() => setOpen(!open)}
            style={{ alignItems: "center", justifyContent: "center", width: 36, height: 36, borderRadius: 10, border: "1px solid rgba(27,26,20,.12)", background: "#FFFFFF", cursor: "pointer", padding: 0 }}>
            <Icon name={open ? "x" : "menu"} size={18} color="#1B1A14" />
          </button>
        </div>
      </div>
      <div id="site-menu" className="site-nav-sheet" data-open={open ? "true" : "false"}
        style={{ pointerEvents: "auto", maxWidth: 1148, margin: "8px auto 0", padding: 10, flexDirection: "column", gap: 2, borderRadius: 16, background: "#FFFFFF", border: "1px solid rgba(27,26,20,.08)", boxShadow: "0 24px 48px -20px rgba(27,26,20,.35)" }}>
        {NAV.map((n) => (
          <a key={n.href} href={n.href} aria-current={current(n.href) ? "page" : undefined} style={{ padding: "12px 14px", borderRadius: 10, textDecoration: "none", color: "#1B1A14", font: "var(--weight-medium) 16px/1.2 var(--font-core)", background: current(n.href) ? "#F5F4E9" : "transparent" }}>{n.label}</a>
        ))}
        <a href={SIGNIN} style={{ padding: "12px 14px", borderRadius: 10, textDecoration: "none", color: "#5B5847", font: "var(--weight-medium) 16px/1.2 var(--font-core)" }}>Sign in</a>
      </div>
    </nav>
  );
}
