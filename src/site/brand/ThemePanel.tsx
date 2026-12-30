"use client";

/* The app's surface and status colors, in the theme the visitor picks. */
import { useState } from "react";
import { CopyValue } from "./Copy";
import { ratioText, STATUS_COLORS, THEME_COLORS } from "./data";

export function ThemePanel() {
  const [theme, setTheme] = useState<"light" | "dark">("light");
  const value = (token: string) => THEME_COLORS.find((c) => c.token === token)![theme];
  return (
    <div className="bg-theme" data-theme-view={theme} style={{ background: value("--surface-page"), color: value("--text-primary") }}>
      <div className="bg-theme-top">
        <h4 className="bg-h4">{theme === "light" ? "Light theme" : "Dark theme"}</h4>
        <div className="bg-segs" role="group" aria-label="Theme">
          {(["light", "dark"] as const).map((t) => <button key={t} type="button" className="bg-seg" aria-pressed={theme === t} onClick={() => setTheme(t)}>{t === "light" ? "Light" : "Dark"}</button>)}
        </div>
      </div>
      <ul className="bg-theme-grid">
        {THEME_COLORS.map((c) => (
          <li key={c.token}>
            <span className="bg-chip-lg" style={{ background: c[theme] }} />
            <span className="bg-theme-t"><b>{c.name}</b><CopyValue value={c[theme]} what={`${c.name} HEX, ${theme} theme`} /></span>
          </li>
        ))}
      </ul>
      <ul className="bg-status">
        {STATUS_COLORS.map((s) => (
          <li key={s.name} style={{ background: s[theme].bg, color: s[theme].fg }}>
            <b>{s.name}</b><span>{s.use}</span>
            <span className="bg-status-v">
              <CopyValue value={s[theme].fg} what={`${s.name} text HEX, ${theme} theme`} />
              <CopyValue value={s[theme].bg} what={`${s.name} fill HEX, ${theme} theme`} />
              <span>{ratioText(s[theme].fg, s[theme].bg)}</span>
            </span>
          </li>
        ))}
      </ul>
    </div>
  );
}
