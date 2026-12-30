"use client";

/* Things to try on /brand: the theme wipe, the pair tester, the type tester, the icon picker and the timing race. */
import { useEffect, useState, type ReactNode } from "react";
import { Icon } from "@/site/ui";
import { BRAND_COLORS, CONTRAST_PAIRS, contrast, ratioText, SUPPORT_COLORS } from "./data";
import { PlayerIcon } from "./PlayerIcon";
import { useAutoplay } from "./useAutoplay";

/* ───────── light | dark ───────── */

export function ThemeWipe({ light, dark }: { light: ReactNode; dark: ReactNode }) {
  const { watch, running, setPlaying } = useAutoplay();
  const [at, setAt] = useState(50);
  // It drifts from side to side until someone takes the handle.
  useEffect(() => {
    if (!running) return undefined;
    const start = performance.now();
    let id = requestAnimationFrame(function frame(now) {
      setAt(50 + Math.sin((now - start) / 1500) * 30);
      id = requestAnimationFrame(frame);
    });
    return () => cancelAnimationFrame(id);
  }, [running]);
  return (
    <div className="bg-wipe" ref={watch}>
      {light}
      <div className="bg-wipe-top" style={{ clipPath: `inset(0 0 0 ${at}%)` }}>{dark}</div>
      <span className="bg-wipe-line" style={{ left: `${at}%` }} aria-hidden="true"><i><Icon name="chevron-left" size={16} /><Icon name="chevron-right" size={16} /></i></span>
      <input type="range" min={0} max={100} value={Math.round(at)} aria-label="Light theme to dark theme" aria-valuetext={`${Math.round(at)}% light`}
        onPointerDown={() => setPlaying(false)} onChange={(e) => { setPlaying(false); setAt(Number(e.target.value)); }} />
    </div>
  );
}

/* ───────── any two colors together ───────── */

const INKS = [...BRAND_COLORS, ...SUPPORT_COLORS.filter((c) => c.name === "Terracotta")];
const GROUNDS = [...BRAND_COLORS, ...SUPPORT_COLORS.filter((c) => c.name !== "Terracotta")];

/** What the brand and WCAG AA say about text in `fg` on `bg`. */
function verdict(fg: string, bg: string): [boolean, string] {
  const r = contrast(fg, bg);
  if (fg === "#CF7656") return [false, "Terracotta never colors text"];
  if (bg === "#F8E77F" && fg !== "#1E2120") return [false, "On Yellow, text is Ink"];
  if (r >= 4.5) return [true, "Good for any text"];
  return r >= 3 ? [true, "Large text only"] : [false, "Too faint to read"];
}

export function PairTester() {
  const [fg, setFg] = useState("#1E2120");
  const [bg, setBg] = useState("#F8E77F");
  const [ok, says] = verdict(fg, bg);
  const row = (label: string, list: typeof INKS, value: string, set: (hex: string) => void) => (
    <div className="bg-pick-row" role="group" aria-label={label}><span>{label}</span>
      {list.map((c) => <button key={c.hex} type="button" aria-label={c.name} title={c.name} aria-pressed={value === c.hex} style={{ background: c.hex }} onClick={() => set(c.hex)} />)}
    </div>
  );
  return (
    <div className="bg-tester">
      <div className="bg-tester-stage" style={{ background: bg, color: fg }}>
        <p>Task management for the whole team</p>
        <div aria-live="polite"><b>{ratioText(fg, bg)}</b><span className="bg-verdict" data-ok={ok ? "" : undefined}><Icon name={ok ? "check" : "x"} size={15} />{says}</span></div>
      </div>
      <div className="bg-tester-side">
        {row("Text", INKS, fg, setFg)}
        {row("Behind", GROUNDS, bg, setBg)}
        <div className="bg-presets" role="group" aria-label="Pairs in use">
          {CONTRAST_PAIRS.map((p) => <button key={p.where} type="button" aria-label={p.where} aria-pressed={fg === p.fg && bg === p.bg} style={{ background: p.bg, color: p.fg }} onClick={() => { setFg(p.fg); setBg(p.bg); }}>Aa</button>)}
        </div>
      </div>
    </div>
  );
}

/* ───────── type ───────── */

export function TypeTester() {
  const [text, setText] = useState("Geist");
  const [weight, setWeight] = useState(300);
  const [size, setSize] = useState(100);
  return (
    <div className="bg-typer">
      <input className="bg-typer-in" type="text" value={text} maxLength={24} aria-label="Try your own words" spellCheck={false} onChange={(e) => setText(e.target.value)}
        style={{ fontWeight: weight, fontSize: `calc(clamp(72px, 15vw, 220px) * ${size / 100})`, letterSpacing: `${-0.06 + (weight - 300) * 0.0001}em` }} />
      <div className="bg-typer-c">
        <label>Weight <b>{weight}</b><input type="range" min={300} max={600} step={10} value={weight} onChange={(e) => setWeight(Number(e.target.value))} /></label>
        <label>Size <b>{size}%</b><input type="range" min={25} max={120} step={1} value={size} onChange={(e) => setSize(Number(e.target.value))} /></label>
      </div>
    </div>
  );
}

/* ───────── icons ───────── */

export function IconPicker({ icons }: { icons: [string, string][] }) {
  const [on, setOn] = useState(icons[0]);
  return (
    <div className="bg-iconry">
      <div className="bg-paper">
        <svg viewBox="-1 -1 26 26" className="bg-icon-grid" role="img" aria-label={`The ${on[1]} icon on its 24-unit grid`}>
          {Array.from({ length: 25 }, (_, i) => <g key={i} className={i % 12 ? undefined : "bg-major"}><line x1={i} x2={i} y1={0} y2={24} /><line y1={i} y2={i} x1={0} x2={24} /></g>)}
          <svg key={on[0]} className="bg-icon-draw" width="24" height="24"><Icon name={on[0]} size={24} color="#1E2120" /></svg>
        </svg>
      </div>
      <ul>{icons.map((i) => <li key={i[0]}><button type="button" aria-pressed={on[0] === i[0]} onClick={() => setOn(i)} onPointerEnter={(e) => { if (e.pointerType === "mouse") setOn(i); }}><Icon name={i[0]} size={28} />{i[1]}</button></li>)}</ul>
    </div>
  );
}

/* ───────── timing ───────── */

export function TimingRace({ times }: { times: [string, number][] }) {
  const { watch, playing, running, setPlaying } = useAutoplay();
  const [there, setThere] = useState(false);
  useEffect(() => {
    if (!running) return undefined;
    const id = setInterval(() => setThere((x) => !x), 1100);
    return () => clearInterval(id);
  }, [running]);
  return (
    <div className="bg-race" ref={watch}>
      <ul>{times.map(([n, ms]) => <li key={n}><b>{n}</b><span>{ms} ms</span><i data-there={there ? "" : undefined}><em style={{ transitionDuration: `${ms}ms` }} /></i></li>)}</ul>
      <button type="button" className="tl-btn tl-btn-ink bg-play" onClick={() => setPlaying(!playing)}><PlayerIcon name={playing ? "pause" : "play"} />{playing ? "Pause" : "Play"}</button>
    </div>
  );
}
