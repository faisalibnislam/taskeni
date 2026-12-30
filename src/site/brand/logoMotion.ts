/*
 * The Taskeni logo in motion: pure timing, no DOM. `pose(name, ms)` says what is showing at a moment;
 * LogoReveal.tsx draws it with the official artwork. Past the end it returns null, which means "draw
 * the plain logo": the last frame is the original file with nothing applied to it.
 *
 * The movement comes from the mark. Its stair is one line of constant width that turns four times, so
 * it can be uncovered along its own path: across, up, across, up, across. Every reveal is a different way to
 * climb, build or unfold that stair and set the seven letters beside it.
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

export type RevealName = "climb" | "staircase" | "stack" | "unfold" | "short";
/** The reveals of the full logo, in the order the studio plays them. "short" is the mark alone. */
export const FULL_REVEALS = ["climb", "staircase", "stack", "unfold"] as const satisfies readonly RevealName[];
export const DURATION: Record<RevealName, number> = { climb: 1900, staircase: 2300, stack: 1700, unfold: 1800, short: 600 };

/** How far below the baseline a letter starts: the height of the tallest letter, so it is fully hidden. */
export const LETTER_DROP = 304;
export const LETTERS = 7;

/** Between rounds of a loop the finished logo holds, then fades so the next round doesn't start with a cut. */
export const HOLD: Record<RevealName, number> = { climb: 1500, staircase: 1500, stack: 1500, unfold: 1500, short: 1100 };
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
/** Progress from 0 to 1 of something that starts at `from` and takes `ms`. */
const span = (t: number, from: number, ms: number) => clamp((t - from) / ms);

export type Rect = { x: number; y: number; w: number; h: number };
export type Pose = {
  /** Opacity of the yellow tile. */
  tile: number;
  /** How far right of its place the whole mark is. */
  markX: number;
  /** The uncovered part of the stair. */
  stair: Rect[];
  /** Set when the stair's five runs move on their own: how far above its place each one is. */
  runs?: number[];
  letters: { x: number; y: number; o: number }[];
  /** The window the letters are seen through. */
  view: Rect;
};

/** Overlap between runs, in the mark's units: about a pixel at the smallest size the mark is used. */
const LAP = 20;
const PATH = LEGS.reduce((n, l) => n + l.len, 0);

/** One run of the stair, uncovered by `p` (0 to 1) from its start. */
function uncovered(leg: Leg, p: number, first: boolean): Rect {
  // A run starts a little early, inside the run before it, so no hairline shows where they meet.
  const lap = p > 0 && !first ? LAP : 0;
  if (leg.dir === "across") return { x: leg.x - lap, y: leg.y, w: leg.w * p + lap, h: leg.h };
  return { x: leg.x, y: leg.y + leg.h * (1 - p), w: leg.w, h: leg.h * p + lap };
}

/** The stair climbed run by run, each one easing into its corner. */
function climb(t: number, start: number, legs: number[], ease: (x: number) => number) {
  let from = start;
  return LEGS.map((leg, i) => {
    const p = ease(span(t, from, legs[i]));
    from += legs[i];
    return uncovered(leg, p, i === 0);
  });
}

/** The stair uncovered to `p` of its whole length: reading progress, for example. */
export function stairAt(p: number): Rect[] {
  let left = clamp(p) * PATH;
  return LEGS.map((leg, i) => {
    const part = clamp(left / leg.len);
    left -= leg.len;
    return uncovered(leg, part, i === 0);
  });
}

const FULL_STAIR = LEGS.map((l, i) => uncovered(l, 1, i === 0));
const ANYWHERE: Rect = { x: -600, y: -600, w: 3200, h: 1800 };
/** Everything above the letters' own baseline. */
const ABOVE_BASELINE: Rect = { x: 560, y: -100, w: 1330, h: 506 };
/** Everything below the top of the tallest letter. */
const BELOW_TOPS: Rect = { x: 560, y: 100, w: 1330, h: 412 };
const letters = (f: (i: number) => { x?: number; y?: number; o?: number }) => Array.from({ length: LETTERS }, (_, i) => ({ x: 0, y: 0, o: 1, ...f(i) }));

/** The step the letters climb in "staircase", and in the hero under the pointer. */
export const LETTER_STEP = 54;
/** Where the mark waits in "unfold": the middle of the full logo. */
const CENTER = (1884 - 512) / 2;

const POSES: Record<RevealName, (t: number) => Pose> = {
  // The line takes the stairs one at a time, then the letters rise onto the same baseline.
  climb: (t) => ({
    tile: clamp(t / 240), markX: 0, view: ABOVE_BASELINE,
    stair: climb(t, 160, [210, 160, 180, 160, 150], inOut),
    letters: letters((i) => ({ y: LETTER_DROP * (1 - out(span(t, 760 + i * 90, 600))) })),
  }),
  // The letters go up a staircase of their own, one step each, then line up.
  staircase: (t) => ({
    tile: clamp(t / 240), markX: 0, view: ANYWHERE,
    stair: climb(t, 160, [210, 160, 180, 160, 150], inOut),
    letters: letters((i) => {
      const up = out(span(t, 300 + i * 95, 420));
      const level = 1 - inOut(span(t, 1420 + i * 30, 600));
      return { y: (3 - i) * LETTER_STEP * level + LETTER_STEP * (1 - up), o: clamp(up * 1.6) };
    }),
  }),
  // The stair is built from its five pieces, and the letters drop in after it.
  stack: (t) => ({
    tile: clamp(t / 200), markX: 0, view: BELOW_TOPS, stair: FULL_STAIR,
    runs: LEGS.map((_, i) => 420 * (1 - out(span(t, 140 + i * 110, 460)))),
    letters: letters((i) => ({ y: -LETTER_DROP * (1 - out(span(t, 620 + i * 75, 560))) })),
  }),
  // The mark starts alone in the middle, then steps aside to let the name out.
  unfold: (t) => {
    const p = inOut(span(t, 780, 900));
    const markX = CENTER * (1 - p);
    return {
      tile: clamp(t / 200), markX, view: { x: markX + 500, y: -100, w: 2000, h: 712 },
      stair: climb(t, 100, [150, 120, 120, 120, 90], (x) => (x + inOut(x)) / 2),
      letters: letters(() => ({ x: markX - 1330 * (1 - p) })),
    };
  },
  // The climb in one breath, for the mark alone.
  short: (t) => ({
    tile: 1, markX: 0, view: ANYWHERE, letters: letters(() => ({})),
    stair: climb(t, 0, [150, 120, 120, 120, 90], (x) => (x + inOut(x)) / 2),
  }),
};

/** What shows `ms` into a reveal, or null once it has finished (the plain logo). */
export function pose(name: RevealName, ms: number): Pose | null {
  return ms >= DURATION[name] ? null : POSES[name](Math.max(0, ms));
}
