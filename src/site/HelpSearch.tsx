"use client";

/* Instant search across help article titles and summaries (the whole index ships with the page). */
import { useMemo, useState } from "react";
import { Icon } from "./ui";

type Entry = { href: string; title: string; description: string; category: string };

export function HelpSearch({ entries }: { entries: Entry[] }) {
  const [q, setQ] = useState("");
  const hits = useMemo(() => {
    const words = q.toLowerCase().split(/\s+/).filter(Boolean);
    if (!words.length) return [];
    return entries
      .map((e) => {
        const t = e.title.toLowerCase();
        const d = e.description.toLowerCase();
        let score = 0;
        for (const w of words) { if (t.includes(w)) score += 3; else if (d.includes(w)) score += 1; else return null; }
        return { e, score };
      })
      .filter((x): x is { e: Entry; score: number } => !!x)
      .sort((a, b) => b.score - a.score)
      .slice(0, 8)
      .map((x) => x.e);
  }, [q, entries]);
  return (
    <div role="search" style={{ position: "relative", maxWidth: 620 }}>
      <label htmlFor="help-q" className="sr-only">Search the help center</label>
      <div style={{ display: "flex", alignItems: "center", gap: 10, height: 56, padding: "0 18px", borderRadius: "var(--radius-card)", background: "var(--s-panel)", border: "1px solid var(--s-line-2)", boxShadow: "0 16px 34px -24px rgba(27,26,20,.35)" }}>
        <Icon name="search" size={18} color="var(--s-ink-3)" />
        <input id="help-q" type="search" value={q} onChange={(e) => setQ(e.target.value)} placeholder="Search for an answer, e.g. invite a guest" autoComplete="off"
          style={{ flex: 1, minWidth: 0, height: "100%", border: "none", outline: "none", background: "transparent", font: "var(--type-body)", color: "var(--s-ink)" }} />
      </div>
      {q.trim() ? (
        <div style={{ marginTop: 8, padding: 6, borderRadius: "var(--radius-card)", background: "var(--s-panel)", border: "1px solid var(--s-line)" }} aria-live="polite">
          {hits.length ? hits.map((h) => (
            <a key={h.href} href={h.href} style={{ display: "block", padding: "10px 12px", borderRadius: "var(--radius-control)", textDecoration: "none", color: "var(--s-ink)" }} className="site-help-hit">
              <span style={{ display: "block", font: "var(--weight-medium) 15px/1.35 var(--font-core)" }}>{h.title}</span>
              <span style={{ display: "block", font: "var(--type-meta)", color: "var(--s-ink-3)", marginTop: 2 }}>{h.category} · {h.description}</span>
            </a>
          )) : <p style={{ margin: 0, padding: "10px 12px", font: "var(--type-body-sm)", color: "var(--s-ink-2)" }}>Nothing matches yet. Try other words, or <a href="/contact">ask us</a>.</p>}
        </div>
      ) : null}
    </div>
  );
}
