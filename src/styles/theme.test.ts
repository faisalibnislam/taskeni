/**
 * Contrast checks for the light "Pastel" theme and the "Dark Pastel" theme.
 *
 * A tiny, dependency-free CSS reader pulls the custom properties out of the token files (in the
 * same order globals.css imports them), resolves var() references, composites translucent colors
 * over their background, and asserts WCAG 2.2 contrast for every text/background pair we ship.
 */
import { describe, expect, it } from "vitest";
import { readFileSync } from "node:fs";
import { join } from "node:path";

const DIR = join(process.cwd(), "src", "styles");
// Import order from src/app/globals.css (only the files that declare colors).
const FILES = ["tokens/colors.css", "tokens/elevation.css", "tokens/tints.css", "skin.css"];

type Vars = Record<string, string>;
type RGBA = { r: number; g: number; b: number; a: number };

const DARK_SELECTOR = /^:root\[data-theme="dark"\]$/;
const MEDIA_DARK_SELECTOR = /^:root:not\(\[data-theme="light"\]\)$/;
const DARK_MEDIA = /prefers-color-scheme:\s*dark/;

/** Walks a stylesheet and yields every rule with its selector list and enclosing at-rule. */
function rules(css: string): { selectors: string[]; media: string; body: string }[] {
  const src = css.replace(/\/\*[\s\S]*?\*\//g, "");
  const out: { selectors: string[]; media: string; body: string }[] = [];
  const walk = (text: string, media: string) => {
    let i = 0;
    while (i < text.length) {
      const open = text.indexOf("{", i);
      if (open < 0) break;
      const prelude = text.slice(i, open).trim();
      let depth = 1;
      let j = open + 1;
      while (j < text.length && depth > 0) {
        if (text[j] === "{") depth++;
        else if (text[j] === "}") depth--;
        j++;
      }
      const body = text.slice(open + 1, j - 1);
      if (prelude.startsWith("@media")) walk(body, prelude);
      else if (!prelude.startsWith("@")) {
        out.push({ selectors: prelude.split(",").map((s) => s.trim()), media, body });
      }
      i = j;
    }
  };
  walk(src, "");
  return out;
}

function decls(body: string): Vars {
  const v: Vars = {};
  for (const part of body.split(";")) {
    const m = part.match(/^\s*(--[\w-]+)\s*:\s*([\s\S]+?)\s*$/);
    if (m) v[m[1]] = m[2];
  }
  return v;
}

function loadThemes() {
  const light: Vars = {};
  const dark: Vars = {};
  const media: Vars = {};
  const darkFromFile: Record<string, Vars> = {};
  const mediaFromFile: Record<string, Vars> = {};
  for (const f of FILES) {
    const css = readFileSync(join(DIR, f), "utf8");
    darkFromFile[f] = {};
    mediaFromFile[f] = {};
    for (const r of rules(css)) {
      const d = decls(r.body);
      if (!r.media && r.selectors.includes(":root")) Object.assign(light, d);
      if (!r.media && r.selectors.some((s) => DARK_SELECTOR.test(s))) {
        Object.assign(dark, d);
        Object.assign(darkFromFile[f], d);
      }
      if (DARK_MEDIA.test(r.media) && r.selectors.some((s) => MEDIA_DARK_SELECTOR.test(s))) {
        Object.assign(media, d);
        Object.assign(mediaFromFile[f], d);
      }
    }
  }
  return { light, dark: { ...light, ...dark }, darkOnly: dark, media, darkFromFile, mediaFromFile };
}

function resolve(vars: Vars, value: string, seen: string[] = []): string {
  return value.replace(/var\(\s*(--[\w-]+)\s*(?:,\s*([^()]*(?:\([^()]*\))?[^()]*))?\)/g, (_m, name: string, fb?: string) => {
    if (seen.includes(name)) throw new Error(`var() cycle: ${[...seen, name].join(" -> ")}`);
    const v = vars[name] ?? fb;
    if (v == null) throw new Error(`Unresolved ${name}`);
    return resolve(vars, v.trim(), [...seen, name]);
  });
}

function parseColor(value: string): RGBA | null {
  const s = value.trim().toLowerCase();
  let m = s.match(/^#([0-9a-f]{3,8})$/);
  if (m) {
    let h = m[1];
    if (h.length === 3 || h.length === 4) h = h.split("").map((c) => c + c).join("");
    if (h.length !== 6 && h.length !== 8) return null;
    const n = (k: number) => parseInt(h.slice(k, k + 2), 16);
    return { r: n(0), g: n(2), b: n(4), a: h.length === 8 ? n(6) / 255 : 1 };
  }
  m = s.match(/^rgba?\(\s*([^)]+)\)$/);
  if (m) {
    const parts = m[1].split(/[\s,/]+/).filter(Boolean);
    const num = (p: string, max: number) => (p.endsWith("%") ? (parseFloat(p) / 100) * max : parseFloat(p));
    const [r, g, b] = parts.slice(0, 3).map((p) => num(p, 255));
    const a = parts[3] != null ? num(parts[3], 1) : 1;
    return { r, g, b, a };
  }
  if (s === "white") return { r: 255, g: 255, b: 255, a: 1 };
  if (s === "black") return { r: 0, g: 0, b: 0, a: 1 };
  return null;
}

function over(top: RGBA, under: RGBA): RGBA {
  const a = top.a;
  return { r: top.r * a + under.r * (1 - a), g: top.g * a + under.g * (1 - a), b: top.b * a + under.b * (1 - a), a: 1 };
}

function luminance({ r, g, b }: RGBA): number {
  const ch = (c: number) => {
    const x = c / 255;
    return x <= 0.03928 ? x / 12.92 : Math.pow((x + 0.055) / 1.055, 2.4);
  };
  return 0.2126 * ch(r) + 0.7152 * ch(g) + 0.0722 * ch(b);
}

function ratio(a: RGBA, b: RGBA): number {
  const [hi, lo] = [luminance(a), luminance(b)].sort((x, y) => y - x);
  return (hi + 0.05) / (lo + 0.05);
}

/** Resolves a token (or literal) to an opaque color, compositing translucent values over `base`. */
function color(vars: Vars, token: string, base?: RGBA): RGBA {
  const raw = token.startsWith("--") ? resolve(vars, `var(${token})`) : token;
  const c = parseColor(raw);
  if (!c) throw new Error(`${token} is not a color: ${raw}`);
  if (c.a >= 1) return c;
  const page = base ?? color(vars, "--surface-page");
  return over(c, page);
}

function contrast(vars: Vars, fg: string, bg: string): number {
  const back = color(vars, bg);
  return ratio(color(vars, fg, back), back);
}

const AA = 4.5;
const UI = 3;

type Pair = [fg: string, bg: string, min: number];

const SURFACES = ["--surface-page", "--surface-default", "--surface-subtle", "--surface-muted"];
const TINTS = ["gray", "yellow", "green", "blue", "peach", "pink", "lavender", "red"];

const PAIRS: Pair[] = [
  ...SURFACES.flatMap((bg): Pair[] => [
    ["--text-primary", bg, AA],
    ["--text-secondary", bg, AA],
    // Tertiary is meta text; the light theme holds it to full AA, so dark does too.
    ["--text-tertiary", bg, AA],
  ]),
  ["--text-placeholder", "--surface-default", AA],
  ["--text-accent", "--surface-default", AA],
  ["--text-accent", "--surface-accent-subtle", AA],
  ["--text-link", "--surface-page", AA],
  ["--text-link", "--surface-default", AA],
  // Accent buttons and inverse chips.
  ["--tk-on-accent", "--accent-primary", AA],
  ["--text-inverse", "--surface-accent", AA],
  ["--text-inverse", "--surface-accent-hover", AA],
  ["--text-inverse", "--surface-inverse", AA],
  ["--text-inverse", "--state-danger", AA],
  // Hero card.
  ["--text-primary", "--tk-hero", AA],
  ["--tk-hero-soft-ink", "--tk-hero", AA],
  // Tints: ink on fill, and avatar ink on the solid fill.
  ...TINTS.flatMap((t): Pair[] => [
    [`--tint-${t}-fg`, `--tint-${t}-bg`, AA],
    ["--tint-ink", `--tint-${t}-solid`, AA],
  ]),
  // Status text on its subtle surface.
  ["--text-danger", "--surface-danger-subtle", AA],
  ["--text-warning", "--surface-warning-subtle", AA],
  ["--text-success", "--surface-success-subtle", AA],
  ["--text-info", "--surface-info-subtle", AA],
  // Due-date badges and attachment tiles read the ramps directly.
  ["--melon-700", "--melon-50", AA],
  ["--amber-600", "--amber-50", AA],
  ["--leaf-700", "--leaf-50", AA],
  ["--blue-700", "--blue-50", AA],
  ["--text-danger", "--red-50", AA],
  // Priority labels, on cards and on their badge tints.
  ...(["urgent", "high", "medium", "low", "none"] as const).map((p): Pair => [`--priority-${p}-ink`, "--surface-default", AA]),
  ["--priority-urgent-ink", "--red-50", AA],
  ["--priority-high-ink", "--tint-peach-bg", AA],
  ["--priority-medium-ink", "--blue-50", AA],
  ["--priority-low-ink", "--leaf-50", AA],
  ["--priority-none-ink", "--sage-150", AA],
  // Non-text: focus outline and priority icons must stand off the page (3:1).
  ["--border-focus", "--surface-page", UI],
  ["--border-focus", "--surface-default", UI],
  ...(["urgent", "high", "medium", "low"] as const).map((p): Pair => [`--priority-${p}`, "--surface-default", UI]),
];

/**
 * Pairs the locked light palette already misses. Light values are locked, so these are reported
 * rather than changed; the dark theme must still pass them.
 */
const KNOWN_LIGHT_FAILURES = new Set<string>([
  // Danger button: white label on the pastel coral fill (Button.jsx `danger` variant).
  "--text-inverse on --state-danger",
]);

const themes = loadThemes();

function report(name: "light" | "dark") {
  const vars = themes[name];
  return PAIRS.map(([fg, bg, min]) => ({ key: `${fg} on ${bg}`, ratio: contrast(vars, fg, bg), min }));
}

describe("theme contrast", () => {
  for (const name of ["light", "dark"] as const) {
    describe(name, () => {
      const rows = report(name);
      for (const row of rows) {
        const known = name === "light" && KNOWN_LIGHT_FAILURES.has(row.key);
        it.skipIf(known)(`${row.key} >= ${row.min}:1 (${row.ratio.toFixed(2)})`, () => {
          expect(row.ratio).toBeGreaterThanOrEqual(row.min);
        });
      }
    });
  }

  it("known light failures are still real (remove them from the list once fixed)", () => {
    const light = new Map(report("light").map((r) => [r.key, r]));
    for (const key of KNOWN_LIGHT_FAILURES) {
      const row = light.get(key)!;
      expect(row.ratio, key).toBeLessThan(row.min);
    }
  });
});

describe("dark theme definition", () => {
  it("the explicit and the system-preference dark blocks are identical, file by file", () => {
    for (const f of FILES) expect(themes.mediaFromFile[f], f).toEqual(themes.darkFromFile[f]);
  });

  it("every color token from the light theme has a dark value", () => {
    const missing = Object.keys(themes.light).filter((k) => {
      let v: string;
      try {
        v = resolve(themes.light, themes.light[k]);
      } catch {
        return false;
      }
      const isColor = parseColor(v) != null || /#[0-9a-f]{3,8}\b|rgba?\(/i.test(v);
      return isColor && !(k in themes.darkOnly);
    });
    expect(missing).toEqual([]);
  });

  it("every dark token resolves", () => {
    for (const k of Object.keys(themes.darkOnly)) expect(() => resolve(themes.dark, themes.dark[k]), k).not.toThrow();
  });
});

describe("parser", () => {
  it("reads hex, rgb() and rgba() and composites alpha", () => {
    expect(parseColor("#fff")).toEqual({ r: 255, g: 255, b: 255, a: 1 });
    expect(parseColor("rgba(27, 26, 20, .5)")).toEqual({ r: 27, g: 26, b: 20, a: 0.5 });
    expect(parseColor("rgb(0 0 0 / 50%)")).toEqual({ r: 0, g: 0, b: 0, a: 0.5 });
    expect(over({ r: 0, g: 0, b: 0, a: 0.5 }, { r: 255, g: 255, b: 255, a: 1 }).r).toBeCloseTo(127.5);
    expect(ratio(parseColor("#000")!, parseColor("#fff")!)).toBeCloseTo(21);
  });

  it("resolves var() chains and fallbacks", () => {
    expect(resolve({ "--a": "var(--b)", "--b": "#123456" }, "var(--a)")).toBe("#123456");
    expect(resolve({}, "var(--missing, #BEDC8C)")).toBe("#BEDC8C");
  });
});
