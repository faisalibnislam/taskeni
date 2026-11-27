"use client";

/* Instant search across help article titles and summaries (the whole index ships with the page).
   Arrow keys move through the results; Enter opens the highlighted one. */
import { useMemo, useState } from "react";
import { Icon } from "./ui";

type Entry = { href: string; title: string; description: string; category: string };

export function HelpSearch({ entries }: { entries: Entry[] }) {
  const [q, setQ] = useState("");
  const [active, setActive] = useState(0);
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
  const open = q.trim().length > 0;
  const current = Math.min(active, Math.max(0, hits.length - 1));

  function onKeyDown(e: React.KeyboardEvent<HTMLInputElement>) {
    if (!hits.length) return;
    if (e.key === "ArrowDown") { e.preventDefault(); setActive((current + 1) % hits.length); }
    else if (e.key === "ArrowUp") { e.preventDefault(); setActive((current - 1 + hits.length) % hits.length); }
    else if (e.key === "Enter") { e.preventDefault(); window.location.href = hits[current].href; }
  }

  return (
    <div role="search" className="docs-search">
      <label htmlFor="help-q" className="sr-only">Search the help center</label>
      <div className="docs-search-box">
        <Icon name="search" size={18} />
        <input id="help-q" type="search" value={q} onChange={(e) => { setQ(e.target.value); setActive(0); }} onKeyDown={onKeyDown}
          placeholder="Search help, e.g. invite a guest" autoComplete="off"
          role="combobox" aria-expanded={open} aria-controls="help-hits" aria-autocomplete="list"
          aria-activedescendant={open && hits.length ? `help-hit-${current}` : undefined} />
      </div>
      {open ? (
        <div id="help-hits" className="docs-hits" role="listbox" aria-label="Matching articles">
          {hits.length ? hits.map((h, i) => (
            <a key={h.href} id={`help-hit-${i}`} href={h.href} role="option" aria-selected={i === current} className="docs-hit" onMouseEnter={() => setActive(i)}>
              <span className="docs-hit-title">{h.title}</span>
              <span className="docs-hit-meta">{h.category}</span>
            </a>
          )) : <p className="docs-hits-empty" role="status">No articles match. Try other words, or <a href="/contact">ask us</a>.</p>}
        </div>
      ) : null}
    </div>
  );
}
