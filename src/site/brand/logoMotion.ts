/*
 * The Taskeni logo in motion: pure timing, no DOM. `pose(name, ms)` says what is showing at a moment;
 * LogoReveal.tsx draws it with the official artwork. Past the end it returns null, which means "draw
 * the plain logo": the last frame is the original file with nothing applied to it.
 *
 * The movement comes from the mark. Its stair is one line of constant width that turns four times, so
 * it can be uncovered along its own path: across, up, across, up, across.
 */

/** Taskeni's stair in the mark's 512-unit grid: the corner points of the outer outline. */
export const STAIR = { left: 101.051, right: 413.283, top: 115.696, bottom: 395.123, line: 63.852, x: [171.347, 235.199, 279.134, 342.987], y: [179.548, 223.483, 287.336, 331.271] };

type Leg = { dir: "across" | "up"; x: number; y: number; w: number; h: number; len: number };

const S = STAIR;
/** The stair cut into its five runs, bottom left to top right. */
export const LEGS: Leg[] = [
  { dir: "across", x: S.left, y: S.y[3], w: S.x[1] - S.left, h: S.bottom - S.y[3], len: S.x[1] - S.left },
  { dir: "up", x: S.x[0], y: S.y[1], w: S.x[1] - S.x[0], h: S.y[3] - S.y[1], len: S.y[3] - S.y[1] },
  { dir: "across", x: S.x[1], y: S.y[1], w: S.x[3] - S.x[1], h: S.y[2] - S.y[1], len: S.x[3] - S.x[1] },
  { dir: "up", x: S.x[2], y: S.top, w: S.x[3] - S.x[2], h: S.y[1] - S.top, len: S.y[1] - S.top },
  { dir: "across", x: S.x[3], y: S.top, w: S.right - S.x[3], h: S.y[0] - S.top, len: S.right - S.x[3] },
];

export type RevealName = "signature" | "short";
export const DURATION: Record<RevealName, number> = { signature: 1900, short: 600 };

/** How far below the baseline a letter starts: the height of the tallest letter, so it is fully hidden. */
export const LETTER_DROP = 304;
export const LETTERS = 7;

/** Between rounds of a loop the finished logo holds, then fades so the next round doesn't start with a cut. */
export const HOLD: Record<RevealName, number> = { signature: 1800, short: 1100 };
export const FADE = 240;
export const roundLength = (name: RevealName) => DURATION[name] + HOLD[name] + FADE;

/** Where a looping reveal is `clock` ms into a round: the reveal's own time, and how visible the logo is. */
export function inLoop(name: RevealName, clock: number) {
  const fading = clock - DURATION[name] - HOLD[name];
  return { ms: Math.min(clock, DURATION[name]), opacity: fading > 0 ? Math.max(0, 1 - fading / FADE) : 1 };
}

const clamp = (n: number) => Math.min(1, Math.max(0, n));
const inOut = (x: number) => (x < 0.5 ? 4 * x ** 3 : 1 - (-2 * x + 2) ** 3 / 2);
/** Fast out, soft landing, no overshoot: the same character as the site's cubic-bezier(.16, 1, .3, 1). */
const out = (x: number) => (1 - 2 ** (-10 * x)) / (1 - 2 ** -10);

const TIMING: Record<RevealName, { start: number; legs: number[]; ease: (x: number) => number }> = {
  // Each run slows into its corner, so the line takes the stairs one at a time.
  signature: { start: 160, legs: [210, 160, 180, 160, 150], ease: inOut },
  // The same climb in one breath: half the hesitation at each corner.
  short: { start: 0, legs: [150, 120, 120, 120, 90], ease: (x) => (x + inOut(x)) / 2 },
};
const LETTER_START = 760;
const LETTER_STEP = 90;
const LETTER_TIME = 600;

/** Overlap between runs, in the mark's units: about a pixel at the smallest size the mark is used. */
const LAP = 20;

export type Rect = { x: number; y: number; w: number; h: number };
export type Pose = { tile: number; stair: Rect[]; letters: number[] };

/** What shows `ms` into a reveal, or null once it has finished (the plain logo). */
export function pose(name: RevealName, ms: number): Pose | null {
  if (ms >= DURATION[name]) return null;
  const t = Math.max(0, ms);
  const { start, legs, ease } = TIMING[name];
  let from = start;
  const stair = LEGS.map((leg, i): Rect => {
    const p = ease(clamp((t - from) / legs[i]));
    from += legs[i];
    // A run starts a little early, inside the run before it, so no hairline shows where they meet.
    const lap = p > 0 && i > 0 ? LAP : 0;
    if (leg.dir === "across") return { x: leg.x - lap, y: leg.y, w: leg.w * p + lap, h: leg.h };
    return { x: leg.x, y: leg.y + leg.h * (1 - p), w: leg.w, h: leg.h * p + lap };
  });
  const letters = Array.from({ length: LETTERS }, (_, i) => LETTER_DROP * (1 - out(clamp((t - LETTER_START - i * LETTER_STEP) / LETTER_TIME))));
  return { tile: name === "signature" ? clamp(t / 240) : 1, stair, letters };
}
