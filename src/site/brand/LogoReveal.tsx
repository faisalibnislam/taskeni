"use client";

/*
 * The Taskeni logo in motion (timing in logoMotion.ts). At rest it is the official artwork with nothing
 * applied, on the server and without scripts too, so the logo is always there.
 *
 *   const { watch, ...reveal } = useReveal("climb");
 *   <div ref={watch}><LogoReveal art={art} name="climb" ms={reveal.ms} opacity={reveal.opacity} /></div>
 *
 * Only /brand uses it. It loops by itself while it is on screen (owner, 2026-12-30) until someone
 * pauses it. When the device asks for less motion it stays still until someone presses Play.
 */
import { memo, useCallback, useEffect, useId, useRef, useState } from "react";
import type { LogoArt } from "./artParse";
import { DURATION, FULL_REVEALS, inLoop, LEGS, pose, roundLength, type RevealName } from "./logoMotion";
import { PlayerIcon } from "./PlayerIcon";
import { useAutoplay } from "./useAutoplay";

/** `onRound` runs when a round ends, before the next one starts. */
export function useReveal(name: RevealName, { speed = 1, onRound }: { speed?: number; onRound?: () => void } = {}) {
  const total = DURATION[name];
  const round = roundLength(name);
  const { watch, playing, running, setPlaying } = useAutoplay();
  const [clock, setClock] = useState(total);
  const at = useRef(total);

  const seek = useCallback((to: number) => { at.current = to; setClock(to); }, []);
  // Pausing between rounds rests on the finished logo, never on a half-faded one.
  const pause = useCallback(() => { setPlaying(false); if (at.current > total) seek(total); }, [seek, setPlaying, total]);
  const play = useCallback(() => { if (at.current >= total) seek(0); setPlaying(true); }, [seek, setPlaying, total]);
  const replay = useCallback(() => { seek(0); setPlaying(true); }, [seek, setPlaying]);

  useEffect(() => {
    if (!running) return undefined;
    let last = 0;
    let id = requestAnimationFrame(function frame(now) {
      // A long gap (the tab was hidden) counts as one frame, so the reveal carries on instead of jumping.
      const next = at.current + (last ? Math.min(50, now - last) * speed : 0);
      last = now;
      if (next >= round) { seek(0); onRound?.(); } else seek(next);
      id = requestAnimationFrame(frame);
    });
    return () => cancelAnimationFrame(id);
  }, [onRound, round, running, seek, speed]);

  return { watch, ...inLoop(name, clock), total, playing, play, pause, replay, seek };
}

const Paths = memo(function Paths({ d }: { d: string[] }) {
  return d.map((p) => <path key={p.slice(0, 40)} d={p} fill="black" />);
});

/** The logo `ms` into a reveal. "short" draws the mark alone, every other name the full logo. */
export function LogoReveal({ art, name, ms, opacity = 1, className }: { art: LogoArt; name: RevealName; ms: number; opacity?: number; className?: string }) {
  const id = useId();
  const p = pose(name, ms);
  const full = name !== "short";
  const fade = opacity < 1 ? opacity : undefined;
  const ref = (part: string) => (p ? `url(#${id}${part})` : undefined);
  return (
    <svg className={className} viewBox={full ? "0 0 1884 512" : "0 0 512 512"} role="img" aria-label={full ? "Taskeni logo" : "Taskeni mark"} data-rest={p || fade !== undefined ? undefined : ""} opacity={full ? fade : undefined}>
      {p ? (
        <defs>
          <clipPath id={`${id}s`}>{p.stair.map((r, i) => <rect key={i} x={r.x} y={r.y} width={r.w} height={r.h} />)}</clipPath>
          {p.runs ? <clipPath id={`${id}t`}><rect width="512" height="512" rx={art.tile.rx} /></clipPath> : null}
          {p.runs ? LEGS.map((_, i) => <clipPath key={i} id={`${id}r${i}`}><rect x={p.stair[i].x} y={p.stair[i].y} width={p.stair[i].w} height={p.stair[i].h} /></clipPath>) : null}
          {full ? <clipPath id={`${id}l`}><rect x={p.view.x} y={p.view.y} width={p.view.w} height={p.view.h} /></clipPath> : null}
        </defs>
      ) : null}
      {full ? (
        <g clipPath={ref("l")}>
          {art.letters.map((d, i) => <g key={i} transform={p ? `translate(${p.letters[i].x} ${p.letters[i].y})` : undefined} opacity={p && p.letters[i].o < 1 ? p.letters[i].o : undefined}><Paths d={d} /></g>)}
        </g>
      ) : null}
      <g transform={p?.markX ? `translate(${p.markX} 0)` : undefined}>
        <rect width="512" height="512" rx={art.tile.rx} fill={art.tile.fill} opacity={p ? p.tile : undefined} />
        {p?.runs ? (
          <g clipPath={ref("t")}>{p.runs.map((dy, i) => <g key={i} transform={`translate(0 ${-dy})`}><g clipPath={ref(`r${i}`)}><Paths d={art.stair} /></g></g>)}</g>
        ) : (
          /* The short reveal keeps its tile between rounds, so only the stair fades. */
          <g clipPath={ref("s")} opacity={full ? undefined : fade}><Paths d={art.stair} /></g>
        )}
      </g>
    </svg>
  );
}

const secs = (ms: number) => (ms / 1000).toFixed(2);

function Controls({ label, r, children }: { label: string; r: Omit<ReturnType<typeof useReveal>, "watch">; children?: React.ReactNode }) {
  return (
    <div className="bg-player" role="group" aria-label={`${label} controls`}>
      <button type="button" className="tl-btn tl-btn-ink bg-play" onClick={r.playing ? r.pause : r.play}>
        <PlayerIcon name={r.playing ? "pause" : "play"} />{r.playing ? "Pause" : "Play"}
      </button>
      <button type="button" className="tl-btn tl-btn-soft bg-replay" onClick={r.replay}><PlayerIcon name="replay" />Replay</button>
      <input type="range" min={0} max={r.total} step={10} value={Math.round(r.ms)} aria-label={`Position in the ${label.toLowerCase()}`}
        aria-valuetext={`${secs(r.ms)} of ${secs(r.total)} seconds`} onChange={(e) => { r.pause(); r.seek(Number(e.target.value)); }} />
      <span className="bg-time" aria-hidden="true">{secs(r.ms)} / {secs(r.total)} s</span>
      {children}
    </div>
  );
}

const NAMES: Record<(typeof FULL_REVEALS)[number], [string, string]> = {
  climb: ["Climb", "Up the stair, then the name"],
  staircase: ["Staircase", "The letters take the stairs"],
  stack: ["Stack", "Built piece by piece"],
  unfold: ["Unfold", "The mark steps aside"],
};
const SPEEDS = [0.5, 1, 2];

/** Every full-logo reveal on one stage. It plays them in turn; picking one repeats it. */
export function LogoStudio({ art }: { art: LogoArt }) {
  const [at, setAt] = useState(0);
  const [tour, setTour] = useState(true);
  const [speed, setSpeed] = useState(1);
  const name = FULL_REVEALS[at];
  const onRound = useCallback(() => { if (tour) setAt((i) => (i + 1) % FULL_REVEALS.length); }, [tour]);
  const { watch, ...r } = useReveal(name, { speed, onRound });
  const pick = (i: number) => { setAt(i); setTour(false); r.replay(); };
  return (
    <div className="bg-studio" ref={watch}>
      <div className="bg-stage-wrap">
        <div className="bg-stage bg-stage-sign"><LogoReveal art={art} name={name} ms={r.ms} opacity={r.opacity} /></div>
        <Controls label={NAMES[name][0]} r={r}>
          <span className="bg-speeds" role="group" aria-label="Speed">
            {SPEEDS.map((x) => <button key={x} type="button" className="bg-seg" aria-pressed={speed === x} onClick={() => setSpeed(x)}>{x}×</button>)}
          </span>
        </Controls>
      </div>
      <div className="bg-picks" role="group" aria-label="Full logo animations">
        {FULL_REVEALS.map((n, i) => (
          <button key={n} type="button" className="bg-pick" aria-pressed={at === i} onClick={() => pick(i)}>
            <span className="bg-pick-art" aria-hidden="true"><LogoReveal art={art} name={n} ms={DURATION[n] * STILL[n]} /></span>
            <b>{NAMES[n][0]}</b><span>{NAMES[n][1]}</span>
            <i style={{ transform: `scaleX(${at === i ? r.ms / r.total : 0})` }} />
          </button>
        ))}
      </div>
    </div>
  );
}
/** The moment each reveal is most itself, for its picture. */
const STILL: Record<(typeof FULL_REVEALS)[number], number> = { climb: 0.58, staircase: 0.6, stack: 0.54, unfold: 0.7 };

/** The short reveal large, and at the sizes the mark really has: 64, 32 and 26 px, on the app's light and dark grounds. */
export function ShortPlayer({ art }: { art: LogoArt }) {
  const { watch, ...r } = useReveal("short");
  return (
    <div className="bg-stage-wrap" ref={watch}>
      <div className="bg-stage bg-stage-short">
        <div className="bg-short-big"><LogoReveal art={art} name="short" ms={r.ms} opacity={r.opacity} /></div>
        {(["light", "dark"] as const).map((g) => (
          <div key={g} className="bg-short-ground" data-ground={g}>
            {[64, 32, 26].map((s) => <span key={s} className="bg-short-size"><span style={{ width: s, height: s }}><LogoReveal art={art} name="short" ms={r.ms} opacity={r.opacity} /></span>{s} px</span>)}
          </div>
        ))}
      </div>
      <Controls label="Short reveal" r={r} />
    </div>
  );
}
