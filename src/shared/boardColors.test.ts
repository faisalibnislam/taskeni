import { describe, expect, it } from "vitest";
import {
  BOARD_COLORS, BOARD_COLOR_KEYS, BOARD_ICON_NAMES, BOARD_TILE_INK, autoBoardLook, boardColorOf, contrastRatio,
  fallbackBoardColor, isBoardColor, pickBoardColor, pickBoardIcon, pickLeastUsed,
} from "./boardColors";

/* sRGB hex → OKLCH (Björn Ottosson's OKLab), to check the palette's lightness and hues. */
function oklch(hex: string): [number, number, number] {
  const n = parseInt(hex.slice(1), 16);
  const lin = (c: number) => ((c /= 255) <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4);
  const r = lin(n >> 16), g = lin((n >> 8) & 255), b = lin(n & 255);
  const l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
  const m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
  const s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
  const L = 0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s;
  const A = 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s;
  const B = 0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s;
  return [L, Math.hypot(A, B), ((Math.atan2(B, A) * 180) / Math.PI + 360) % 360];
}
const hueGap = (a: number, b: number) => Math.min(Math.abs(a - b), 360 - Math.abs(a - b));
/** A seeded random source, so picks are repeatable in tests. */
const seeded = (seed: number) => () => ((seed = (seed * 16807) % 2147483647) - 1) / 2147483646;

describe("board palette", () => {
  it("has 20 named colours with unique keys and hexes", () => {
    expect(BOARD_COLORS).toHaveLength(20);
    expect(new Set(BOARD_COLOR_KEYS).size).toBe(20);
    expect(new Set(BOARD_COLORS.map((c) => c.hex)).size).toBe(20);
    for (const c of BOARD_COLORS) {
      expect(c.key).toMatch(/^[a-z]+$/);
      expect(c.name.length).toBeGreaterThan(2);
      expect(c.hex).toMatch(/^#[0-9A-F]{6}$/);
    }
  });

  it("gives the near-black icon well over 3:1 on every tile", () => {
    for (const c of BOARD_COLORS) expect(contrastRatio(c.hex, BOARD_TILE_INK)).toBeGreaterThanOrEqual(10);
  });

  it("is one pastel family: the same lightness, soft chroma, hues spread around the wheel", () => {
    const hues = BOARD_COLORS.map((c) => oklch(c.hex));
    for (const [L, C] of hues) {
      expect(Math.abs(L - 0.88)).toBeLessThan(0.01);
      expect(C).toBeGreaterThan(0.05);
      expect(C).toBeLessThan(0.1);
    }
    const sorted = hues.map((h) => h[2]).sort((a, b) => a - b);
    for (let i = 1; i < sorted.length; i++) expect(sorted[i] - sorted[i - 1]).toBeGreaterThan(10);
  });

  it("leaves out the brand yellow and the Keni AI button's yellows", () => {
    for (const brand of ["#F8E77F", "#F2DC5A"]) {
      const h = oklch(brand)[2];
      for (const c of BOARD_COLORS) expect(hueGap(oklch(c.hex)[2], h)).toBeGreaterThanOrEqual(30);
    }
  });
});

describe("board colour lookup", () => {
  it("validates keys", () => {
    expect(isBoardColor("coral")).toBe(true);
    expect(isBoardColor("yellow")).toBe(false);
    expect(isBoardColor("#FEC8C7")).toBe(false);
    expect(isBoardColor(undefined)).toBe(false);
  });

  it("uses the stored colour, else a stable one from the board id", () => {
    expect(boardColorOf({ id: "b_1", color: "sky" }).key).toBe("sky");
    const a = boardColorOf({ id: "b_1" });
    expect(boardColorOf({ id: "b_1", color: "nope" })).toBe(a);
    expect(fallbackBoardColor("b_1")).toBe(a);
    expect(boardColorOf({ cid: "b_1" })).toBe(a);
    const spread = new Set(Array.from({ length: 200 }, (_, i) => fallbackBoardColor("b_" + i).key));
    expect(spread.size).toBeGreaterThan(15);
  });
});

describe("auto pick", () => {
  it("never repeats a colour until all 20 are used", () => {
    const rand = seeded(7);
    const boards: { id: string; color: string }[] = [];
    for (let i = 0; i < 20; i++) boards.push({ id: "b" + i, color: pickBoardColor(boards, rand) });
    expect(new Set(boards.map((b) => b.color)).size).toBe(20);
    // The 21st starts the next round; the 22nd avoids it.
    const c21 = pickBoardColor(boards, rand);
    boards.push({ id: "b20", color: c21 });
    expect(pickBoardColor(boards, rand)).not.toBe(c21);
  });

  it("keeps new colours away from the hues already in use", () => {
    const rand = seeded(13);
    for (let i = 0; i < 40; i++) {
      const pick = pickBoardColor([{ id: "a", color: "coral" }], rand);
      const gap = Math.abs(BOARD_COLOR_KEYS.indexOf(pick) - BOARD_COLOR_KEYS.indexOf("coral"));
      expect(Math.min(gap, 20 - gap)).toBeGreaterThanOrEqual(8);
    }
    // The first five boards land in five different parts of the wheel.
    const boards: { id: string; color: string }[] = [];
    for (let i = 0; i < 5; i++) boards.push({ id: "b" + i, color: pickBoardColor(boards, rand) });
    const idx = boards.map((b) => BOARD_COLOR_KEYS.indexOf(b.color as never)).sort((a, b) => a - b);
    for (let i = 0; i < idx.length; i++) {
      const d = (idx[(i + 1) % idx.length] - idx[i] + 20) % 20;
      expect(d).toBeGreaterThanOrEqual(2);
    }
  });

  it("counts a board's fallback colour as used", () => {
    const others = [{ id: "legacy" }];
    const taken = fallbackBoardColor("legacy").key;
    const rand = seeded(11);
    for (let i = 0; i < 50; i++) expect(pickBoardColor(others, rand)).not.toBe(taken);
  });

  it("picks icons from the board icon set, avoiding ones in use", () => {
    const used = BOARD_ICON_NAMES.slice(0, BOARD_ICON_NAMES.length - 1).map((icon, i) => ({ id: "b" + i, icon }));
    expect(pickBoardIcon(used, seeded(3))).toBe(BOARD_ICON_NAMES[BOARD_ICON_NAMES.length - 1]);
    // Boards with no icon show the default, so it counts as used.
    const rand = seeded(5);
    for (let i = 0; i < 50; i++) expect(pickBoardIcon([{ id: "x" }], rand)).not.toBe("columns-3");
    const look = autoBoardLook([], seeded(9));
    expect(isBoardColor(look.color)).toBe(true);
    expect(BOARD_ICON_NAMES).toContain(look.icon);
  });

  it("is random among the least used", () => {
    const seen = new Set<string>();
    const rand = seeded(2);
    for (let i = 0; i < 200; i++) seen.add(pickLeastUsed(["a", "b", "c"], ["a"], rand));
    expect([...seen].sort()).toEqual(["b", "c"]);
  });
});
