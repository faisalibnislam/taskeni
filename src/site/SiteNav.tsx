"use client";

/* The site-wide top bar (full width, white, hairline below), with a menu sheet on phones. */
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
    <nav aria-label="Main" style={{ position: "fixed", top: 0, left: 0, right: 0, zIndex: 50, background: "rgba(255,255,255,.92)", backdropFilter: "saturate(1.4) blur(14px)", WebkitBackdropFilter: "saturate(1.4) blur(14px)", borderBottom: "1px solid rgba(20,20,18,.08)" }}>
      <div style={{ maxWidth: 1240, margin: "0 auto", padding: "0 24px", height: 64, display: "grid", gridTemplateColumns: "minmax(0, 1fr) auto minmax(0, 1fr)", alignItems: "center", gap: 24 }}>
        <a href="/" aria-label="Taskeni home" style={{ justifySelf: "start", display: "flex", alignItems: "center", textDecoration: "none" }}>
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src="/brand/taskeni-logo.svg" alt="Taskeni" style={{ display: "block", height: 26, width: "auto" }} />
        </a>
        <div className="site-nav-links">
          {NAV.map((n) => <a key={n.href} href={n.href} aria-current={current(n.href) ? "page" : undefined}>{n.label}</a>)}
        </div>
        <div style={{ justifySelf: "end", display: "flex", alignItems: "center", gap: 16 }}>
          <a href={SIGNIN} className="site-nav-signin" style={{ font: "var(--type-label)", textDecoration: "none", color: "#1B1A14" }}>Sign in</a>
          <a href="/contact" className="site-btn site-btn-light site-btn-sm site-nav-signin">Contact us</a>
          <a href={SIGNUP} className="site-btn site-btn-dark site-btn-sm">Get started</a>
          <button type="button" className="site-nav-menu" aria-expanded={open} aria-controls="site-menu" aria-label={open ? "Close menu" : "Open menu"} onClick={() => setOpen(!open)}
            style={{ alignItems: "center", justifyContent: "center", width: 36, height: 36, borderRadius: 10, border: "1px solid rgba(27,26,20,.12)", background: "#FFFFFF", cursor: "pointer", padding: 0 }}>
            <Icon name={open ? "x" : "menu"} size={18} color="#1B1A14" />
          </button>
        </div>
      </div>
      <div id="site-menu" className="site-nav-sheet" data-open={open ? "true" : "false"}
        style={{ margin: "0 auto", padding: "8px 16px 14px", flexDirection: "column", gap: 2, background: "#FFFFFF", borderTop: "1px solid rgba(20,20,18,.06)" }}>
        {NAV.map((n) => (
          <a key={n.href} href={n.href} aria-current={current(n.href) ? "page" : undefined} style={{ padding: "12px 14px", borderRadius: 10, textDecoration: "none", color: "#1B1A14", font: "var(--weight-medium) 16px/1.2 var(--font-core)", background: current(n.href) ? "#FAFAF9" : "transparent" }}>{n.label}</a>
        ))}
        <a href={SIGNIN} style={{ padding: "12px 14px", borderRadius: 10, textDecoration: "none", color: "#55554F", font: "var(--weight-medium) 16px/1.2 var(--font-core)" }}>Sign in</a>
      </div>
    </nav>
  );
}
