import { existsSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import { groupArt } from "./artParse";
import { BRAND_COLORS, CHART_COLORS, contrast, CONTRAST_PAIRS, ratioText, rgb, STATUS_COLORS, SUPPORT_COLORS, THEME_COLORS } from "./data";
import { DURATION, HOLD, inLoop, LEGS, LETTERS, pose, roundLength, STAIR } from "./logoMotion";

const read = (p: string) => readFileSync(join(process.cwd(), p), "utf8");
const skin = read("src/styles/skin.css");
const [lightCss, darkCss] = [skin.slice(0, skin.indexOf('data-theme="dark"]')), skin.slice(skin.indexOf('data-theme="dark"]'))];

/** True when some rule sets `token` to `hex`. A token starting with "." is a class with that background. */
function sets(css: string, token: string, hex: string) {
  const name = token.replace(/[.-]/g, "\\$&");
  return new RegExp(token.startsWith(".") ? `${name}\\s*\\{[^}]*background:\\s*${hex}` : `${name}:\\s*${hex}\\b`, "i").test(css);
}

describe("brand page colors", () => {
  it("match the stylesheets they come from", () => {
    for (const c of [...BRAND_COLORS, ...SUPPORT_COLORS, ...CHART_COLORS]) expect(sets(read(c.from), c.token, c.hex), `${c.name} ${c.token} ${c.hex}`).toBe(true);
  });

  it("match the app's light and dark themes", () => {
    for (const c of THEME_COLORS) {
      expect(sets(lightCss, c.token, c.light), `${c.name} light`).toBe(true);
      expect(sets(darkCss, c.token, c.dark), `${c.name} dark`).toBe(true);
    }
    for (const s of STATUS_COLORS) {
      for (const [css, pair] of [[lightCss, s.light], [darkCss, s.dark]] as const) {
        expect(sets(css, s.fgToken, pair.fg), `${s.name} ${pair.fg}`).toBe(true);
        expect(sets(css, s.bgToken, pair.bg), `${s.name} ${pair.bg}`).toBe(true);
        expect(contrast(pair.fg, pair.bg)).toBeGreaterThanOrEqual(4.5);
      }
    }
  });

  it("computes contrast the WCAG way", () => {
    expect(contrast("#000000", "#FFFFFF")).toBeCloseTo(21, 5);
    expect(ratioText("#777777", "#FFFFFF")).toBe("4.4:1");
    expect(rgb("#F8E77F")).toBe("248, 231, 127");
    for (const p of CONTRAST_PAIRS) expect(contrast(p.fg, p.bg), p.where).toBeGreaterThanOrEqual(4.5);
  });
});

describe("logo motion", () => {
  const art = groupArt(read("public/brand/taskeni-logo.svg"));

  it("draws the official artwork, letters in reading order", () => {
    expect(art.tile).toEqual({ rx: "117.16", fill: BRAND_COLORS[0].hex });
    expect(art.letters).toHaveLength(LETTERS);
    const startX = art.letters.map(([fill]) => Number(/^M([\d.]+)/.exec(fill)?.[1]));
    expect([...startX].sort((a, b) => a - b)).toEqual(startX);
  });

  it("follows the stair's own outline", () => {
    const mark = read("public/brand/taskeni-mark.svg");
    for (const n of [STAIR.left, STAIR.right, STAIR.top, STAIR.bottom, ...STAIR.x, ...STAIR.y]) expect(mark).toContain(String(n));
    // One line of constant width: every run is as thick as the next.
    for (const l of LEGS) expect(l.dir === "across" ? l.h : l.w).toBeCloseTo(STAIR.line, 1);
  });

  it("starts empty, never goes backwards, and ends on the plain logo", () => {
    for (const name of ["signature", "short"] as const) {
      expect(pose(name, 0)!.stair.every((r) => r.w * r.h < 1e-9)).toBe(true);
      let shown = 0;
      for (let ms = 0; ms < DURATION[name]; ms += 10) {
        const p = pose(name, ms)!;
        const area = p.stair.reduce((n, r) => n + r.w * r.h, 0);
        expect(area).toBeGreaterThanOrEqual(shown - 1e-6);
        shown = area;
      }
      const last = pose(name, DURATION[name] - 1)!;
      LEGS.forEach((l, i) => expect(last.stair[i].w * last.stair[i].h).toBeGreaterThan(l.w * l.h * 0.995));
      if (name === "signature") for (const dy of last.letters) expect(dy).toBeLessThan(0.5);
      expect(pose(name, DURATION[name])).toBeNull();
    }
  });
});

describe("looping", () => {
  it("holds the finished logo, then fades it before the next round", () => {
    for (const name of ["signature", "short"] as const) {
      expect(inLoop(name, 300)).toEqual({ ms: 300, opacity: 1 });
      expect(inLoop(name, DURATION[name] + HOLD[name])).toEqual({ ms: DURATION[name], opacity: 1 });
      expect(inLoop(name, roundLength(name))).toEqual({ ms: DURATION[name], opacity: 0 });
    }
  });
});

describe("brand page files", () => {
  it("only points at files that exist", () => {
    const src = ["src/app/(site)/site/brand/page.tsx", "src/site/brand/sections.tsx", "src/site/brand/Screens.tsx"].map(read).join("\n");
    const files = [...new Set([...src.matchAll(/["'](\/(?:brand|icons)\/[\w./-]+\.\w+)["']/g)].map((m) => m[1]))];
    expect(files.length).toBeGreaterThan(7);
    for (const f of files) expect(existsSync(join(process.cwd(), "public", f)), f).toBe(true);
  });
});
