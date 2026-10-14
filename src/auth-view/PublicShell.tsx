/*
 * The frame for Taskeni's standalone pages (email confirmation, agent consent, request forms):
 * the brand mark over a white card on the cream page, the same look as the sign-in screen.
 */
import type { CSSProperties, ReactNode } from "react";

// DS controls set box-shadow inline, which hides the global focus ring, so these pages add an outline.
const FOCUS_CSS = ".tk-public :where(a,button,select,[tabindex]):focus-visible{outline:2px solid var(--border-focus);outline-offset:2px}";

export function PublicShell({ children, maxWidth = 420, footer }: { children: ReactNode; maxWidth?: number; footer?: ReactNode }) {
  return (
    <main
      className="tk-public"
      style={{
        minHeight: "100vh", display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center",
        gap: 24, padding: "40px 16px", background: "var(--surface-page)", color: "var(--text-primary)",
      }}
    >
      <style>{FOCUS_CSS}</style>
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img src="/brand/taskeni-mark.svg" alt="Taskeni" width={36} height={36} style={{ display: "block", width: 36, height: 36 }} />
      <div style={{ width: "100%", maxWidth }}>
        <div
          style={{
            width: "100%", padding: "clamp(20px, 6vw, 32px)", borderRadius: 14, background: "var(--surface-default)",
            border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-card)",
          }}
        >
          {children}
        </div>
      </div>
      {footer ? (
        <div style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", textAlign: "center", maxWidth }}>{footer}</div>
      ) : null}
    </main>
  );
}

export function Title({ children, style }: { children: ReactNode; style?: CSSProperties }) {
  return (
    <h1 style={{ font: "var(--type-h2)", letterSpacing: "var(--tracking-display)", margin: 0, textWrap: "balance", ...style }}>
      {children}
    </h1>
  );
}

export function Lead({ children, style }: { children: ReactNode; style?: CSSProperties }) {
  return (
    <p style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", margin: "8px 0 22px", textWrap: "pretty", ...style }}>
      {children}
    </p>
  );
}

const boxStyle: CSSProperties = { padding: "10px 12px", borderRadius: 8, font: "var(--type-body-sm)", textWrap: "pretty" };

/** An error, announced by screen readers when it appears. */
export function Alert({ children, style }: { children: ReactNode; style?: CSSProperties }) {
  return (
    <div role="alert" style={{ ...boxStyle, background: "var(--surface-danger-subtle)", color: "var(--text-danger)", ...style }}>
      {children}
    </div>
  );
}

/** A calm status message, announced politely. */
export function Status({ children, tone = "success", style }: { children: ReactNode; tone?: "success" | "info"; style?: CSSProperties }) {
  return (
    <div
      role="status"
      style={{ ...boxStyle, background: tone === "success" ? "var(--surface-success-subtle)" : "var(--surface-info-subtle)", color: "var(--text-primary)", ...style }}
    >
      {children}
    </div>
  );
}

/** A full-width primary link that looks like the DS primary button. */
export function ButtonLink({ href, children }: { href: string; children: ReactNode }) {
  return (
    <a
      href={href}
      style={{
        display: "flex", alignItems: "center", justifyContent: "center", width: "100%", height: "var(--control-height-xl)",
        padding: "0 18px", borderRadius: "var(--radius-xl)", background: "var(--surface-accent)", color: "var(--text-inverse)",
        font: "var(--weight-medium) var(--text-base)/1 var(--font-core)", textDecoration: "none", boxShadow: "var(--shadow-xs)",
      }}
    >
      {children}
    </a>
  );
}
