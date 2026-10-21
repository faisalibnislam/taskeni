/* Board colours — the pastel tiles behind each board's icon (sidebar, header, All boards, Home,
   pickers, search). Shared by the web app and the Convex backend.

   The 20 colours are one family built from the brand yellow #F8E77F in OKLCH: the same soft
   lightness (L 0.88, a step under the yellow's 0.92 so every hue fits in sRGB) and chroma up to
   0.09 (lowered per hue only where sRGB runs out, mostly the blues), with hues spread evenly
   around the wheel. Hues within ±30° of the brand yellow (and the yellow Keni AI button) are left
   out, so a board tile never reads as a brand or primary control.

   The icon on a tile is always near-black ink (#1E2120), in light and dark themes alike: every
   tile clears 10:1 with it (3:1 is the bar for non-text UI). Boards store the palette key, never a
   hex, so the palette can be tuned without touching data. */
import { BOARD_ICONS } from "./core";

/** The icon colour on every tile. */
export const BOARD_TILE_INK = "#1E2120";

export const BOARD_COLORS = [
  { key: "pistachio", name: "Pistachio", hex: "#B9E7AE" },
  { key: "mint", name: "Mint", hex: "#A8EABD" },
  { key: "seafoam", name: "Seafoam", hex: "#9AEBCE" },
  { key: "aqua", name: "Aqua", hex: "#90EBDF" },
  { key: "lagoon", name: "Lagoon", hex: "#8CEAEE" },
  { key: "sky", name: "Sky", hex: "#8EE7FC" },
  { key: "glacier", name: "Glacier", hex: "#A6E1FE" },
  { key: "cornflower", name: "Cornflower", hex: "#B6DDFE" },
  { key: "periwinkle", name: "Periwinkle", hex: "#C1D9FF" },
  { key: "iris", name: "Iris", hex: "#CBD5FF" },
  { key: "lavender", name: "Lavender", hex: "#D6D1FF" },
  { key: "lilac", name: "Lilac", hex: "#E2CCFF" },
  { key: "orchid", name: "Orchid", hex: "#F2C5FD" },
  { key: "bubblegum", name: "Bubblegum", hex: "#FDC2F0" },
  { key: "rose", name: "Rose", hex: "#FEC4DF" },
  { key: "blush", name: "Blush", hex: "#FFC6D2" },
  { key: "coral", name: "Coral", hex: "#FEC8C7" },
  { key: "salmon", name: "Salmon", hex: "#FFC9BC" },
  { key: "peach", name: "Peach", hex: "#FFCBAF" },
  { key: "apricot", name: "Apricot", hex: "#FFCD9D" },
] as const;

export type BoardColor = (typeof BOARD_COLORS)[number];
export type BoardColorKey = BoardColor["key"];

export const BOARD_COLOR_KEYS: BoardColorKey[] = BOARD_COLORS.map((c) => c.key);
const BY_KEY = new Map<string, BoardColor>(BOARD_COLORS.map((c) => [c.key, c]));

/** The board icon used when a board has none (and before the auto pick existed). */
export const DEFAULT_BOARD_ICON = "columns-3";

export function isBoardColor(x: unknown): x is BoardColorKey {
  return typeof x === "string" && BY_KEY.has(x);
}

/** A palette entry by key, or null for an unknown key. */
export function boardColor(key: unknown): BoardColor | null {
  return typeof key === "string" ? BY_KEY.get(key) ?? null : null;
}

/** A stable colour for a board that has none stored yet (FNV-1a of its id). */
export function fallbackBoardColor(id: string): BoardColor {
  let h = 0x811c9dc5;
  for (let i = 0; i < id.length; i++) {
    h ^= id.charCodeAt(i);
    h = Math.imul(h, 0x01000193);
  }
  return BOARD_COLORS[(h >>> 0) % BOARD_COLORS.length];
}

/** The colour a board shows: its stored key, else the stable fallback for its id. */
export function boardColorOf(board: { id?: string; cid?: string; color?: unknown } | null | undefined): BoardColor {
  const stored = board ? boardColor(board.color) : null;
  return stored ?? fallbackBoardColor((board && (board.id ?? board.cid)) || "");
}

/**
 * "Random, avoid repeats": a random choice among the options used least so far. Until every
 * option has been used once, that means one nobody uses yet; after that the cycle starts again.
 * With `ring` (options ordered round a circle, like the palette's hues), it also keeps away from
 * the ones in use: only options at least ¾ of the best possible distance from every used one
 * are in the draw, so neighbouring hues (Coral next to Salmon) rarely land side by side.
 */
export function pickLeastUsed<T extends string>(options: readonly T[], used: Iterable<string | null | undefined>, rand: () => number = Math.random, ring = false): T {
  const counts = new Map<string, number>(options.map((o) => [o, 0]));
  for (const u of used) if (u != null && counts.has(u)) counts.set(u, counts.get(u)! + 1);
  const least = Math.min(...counts.values());
  let fresh = options.filter((o) => counts.get(o) === least);
  const busy = options.map((o, i) => (counts.get(o)! > least ? i : -1)).filter((i) => i >= 0);
  if (ring && busy.length) {
    const n = options.length;
    const gap = (o: T) => {
      const i = options.indexOf(o);
      return Math.min(...busy.map((j) => Math.min(Math.abs(i - j), n - Math.abs(i - j))));
    };
    const best = Math.max(...fresh.map(gap));
    fresh = fresh.filter((o) => gap(o) >= Math.ceil(best * 0.75));
  }
  return fresh[Math.min(fresh.length - 1, Math.floor(rand() * fresh.length))];
}

type BoardLike = { id?: string; cid?: string; color?: unknown; icon?: unknown };

/** A colour for a new board, given the workspace's other boards (their shown colours count),
    as far round the hue wheel from theirs as the palette allows. */
export function pickBoardColor(others: readonly BoardLike[], rand?: () => number): BoardColorKey {
  return pickLeastUsed(BOARD_COLOR_KEYS, others.map((b) => boardColorOf(b).key), rand, true);
}

export const BOARD_ICON_NAMES: string[] = BOARD_ICONS.map(([name]) => name);

/** An icon for a new board from the board icon set, avoiding the workspace's other boards' icons. */
export function pickBoardIcon(others: readonly BoardLike[], rand?: () => number): string {
  return pickLeastUsed(BOARD_ICON_NAMES, others.map((b) => (typeof b.icon === "string" && b.icon ? b.icon : DEFAULT_BOARD_ICON)), rand);
}

/** Colour and icon for a new board. */
export function autoBoardLook(others: readonly BoardLike[], rand?: () => number): { color: BoardColorKey; icon: string } {
  return { color: pickBoardColor(others, rand), icon: pickBoardIcon(others, rand) };
}

/* ───────── contrast (WCAG 2.x), for the palette checks ───────── */
function channel(c: number) {
  const s = c / 255;
  return s <= 0.04045 ? s / 12.92 : ((s + 0.055) / 1.055) ** 2.4;
}
export function relativeLuminance(hex: string): number {
  const n = parseInt(hex.replace("#", ""), 16);
  return 0.2126 * channel((n >> 16) & 255) + 0.7152 * channel((n >> 8) & 255) + 0.0722 * channel(n & 255);
}
export function contrastRatio(a: string, b: string): number {
  const x = relativeLuminance(a);
  const y = relativeLuminance(b);
  return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05);
}
