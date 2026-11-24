/*
 * Size classes, by window width and never by device (docs/CROSS_PLATFORM.md › Layout):
 *   compact   under 600 px   phones, iPhone Duo closed or one screen: bottom tab bar, full-screen sheets
 *   medium    600 to 1023    iPad portrait and split view, Duo/foldables open, small windows: collapsible sidebar
 *   expanded  1024 and up    iPad landscape, desktops
 * CSS uses the same numbers: (max-width: 599px) and (min-width: 1024px).
 */
export const COMPACT_MAX = 600;
export const EXPANDED_MIN = 1024;

export type SizeClass = "compact" | "medium" | "expanded";

export function sizeClass(width: number): SizeClass {
  if (width < COMPACT_MAX) return "compact";
  if (width < EXPANDED_MIN) return "medium";
  return "expanded";
}

export interface Rect { x: number; y: number; width: number; height: number }

/**
 * A device folded open side by side (iPhone Duo open, a book-style foldable): two segments with a
 * hinge between them. The app keeps everything inside one segment; the right one holds the task
 * detail. Null for one segment, top-and-bottom segments, or anything odd.
 */
export interface Fold { left: Rect; right: Rect; hingeX: number; hingeWidth: number }

export function foldFrom(segments: readonly Rect[] | null | undefined): Fold | null {
  if (!segments || segments.length !== 2) return null;
  const [a, b] = [...segments].sort((p, q) => p.x - q.x);
  const valid = (r: Rect) => [r.x, r.y, r.width, r.height].every((n) => typeof n === "number" && Number.isFinite(n)) && r.width >= 200 && r.height >= 200;
  if (!valid(a) || !valid(b)) return null;
  // Side by side: no horizontal overlap, the same rows.
  if (b.x < a.x + a.width - 1 || Math.abs(a.y - b.y) > 1) return null;
  const hingeX = a.x + a.width;
  return { left: a, right: b, hingeX, hingeWidth: Math.max(0, b.x - hingeX) };
}

/**
 * The window's segments: what the native shell reported (a `fold` event, kept in
 * window.__tkSegments), else the Viewport Segments API (window.viewport.segments). Null when unknown.
 */
export function currentSegments(w?: unknown): Rect[] | null {
  const x = (w ?? (typeof window !== "undefined" ? window : null)) as { __tkSegments?: Rect[] | null; viewport?: { segments?: ArrayLike<Rect> | null } } | null;
  if (!x) return null;
  if (Array.isArray(x.__tkSegments)) return x.__tkSegments;
  const segs = x.viewport && x.viewport.segments;
  if (!segs || segs.length < 2) return null;
  return Array.from(segs, (r) => ({ x: r.x, y: r.y, width: r.width, height: r.height }));
}
