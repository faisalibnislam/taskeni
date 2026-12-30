"use client";

/*
 * The Taskeni logo reveal (timing in logoMotion.ts). At rest it is the official artwork with nothing
 * applied, on the server and without scripts too, so the logo is always there.
 *
 *   const reveal = useReveal("signature");
 *   <div ref={reveal.watch}><LogoReveal art={art} name="signature" ms={reveal.ms} opacity={reveal.opacity} /></div>
 *
 * Only /brand uses it. It loops by itself while it is on screen (owner, 2026-12-30) until someone
 * pauses it. When the device asks for less motion it stays still until someone presses Play.
 */
import { memo, useCallback, useEffect, useId, useRef, useState } from "react";
import type { LogoArt } from "./artParse";
import { DURATION, inLoop, pose, roundLength, type RevealName } from "./logoMotion";
import { PlayerIcon } from "./PlayerIcon";
import { useAutoplay } from "./useAutoplay";

export function useReveal(name: RevealName) {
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
      const next = at.current + (last ? Math.min(50, now - last) : 0);
      last = now;
      seek(next >= round ? 0 : next);
      id = requestAnimationFrame(frame);
    });
    return () => cancelAnimationFrame(id);
  }, [round, running, seek]);

  return { watch, ...inLoop(name, clock), total, playing, play, pause, replay, seek };
}

const Paths = memo(function Paths({ d }: { d: string[] }) {
  return d.map((p) => <path key={p.slice(0, 40)} d={p} fill="black" />);
});

/** The logo `ms` into a reveal. "signature" draws the full logo, "short" the mark alone. */
export function LogoReveal({ art, name, ms, opacity = 1, className }: { art: LogoArt; name: RevealName; ms: number; opacity?: number; className?: string }) {
  const id = useId();
  const p = pose(name, ms);
  const full = name === "signature";
  return (
    <svg className={className} viewBox={full ? "0 0 1884 512" : "0 0 512 512"} role="img" aria-label={full ? "Taskeni logo" : "Taskeni mark"} data-rest={p || opacity < 1 ? undefined : ""} opacity={full && opacity < 1 ? opacity : undefined}>
      {p ? (
        <defs>
          <clipPath id={`${id}s`}>{p.stair.map((r, i) => <rect key={i} x={r.x} y={r.y} width={r.w} height={r.h} />)}</clipPath>
          {/* The letters rise from behind their own baseline. */}
          {full ? <clipPath id={`${id}l`}><rect x="560" y="0" width="1324" height="406" /></clipPath> : null}
        </defs>
      ) : null}
      <rect width="512" height="512" rx={art.tile.rx} fill={art.tile.fill} opacity={p ? p.tile : undefined} />
      {/* The short reveal keeps its tile between rounds, so only the stair fades. */}
      <g clipPath={p ? `url(#${id}s)` : undefined} opacity={!full && opacity < 1 ? opacity : undefined}><Paths d={art.stair} /></g>
      {full ? (
        <g clipPath={p ? `url(#${id}l)` : undefined}>
          {art.letters.map((d, i) => <g key={i} transform={p ? `translate(0 ${p.letters[i]})` : undefined}><Paths d={d} /></g>)}
        </g>
      ) : null}
    </svg>
  );
}

const secs = (ms: number) => (ms / 1000).toFixed(2);

function Controls({ label, r }: { label: string; r: Omit<ReturnType<typeof useReveal>, "watch"> }) {
  return (
    <div className="bg-player" role="group" aria-label={`${label} controls`}>
      <button type="button" className="tl-btn tl-btn-ink bg-play" onClick={r.playing ? r.pause : r.play}>
        <PlayerIcon name={r.playing ? "pause" : "play"} />{r.playing ? "Pause" : "Play"}
      </button>
      <button type="button" className="tl-btn tl-btn-soft" onClick={r.replay}><PlayerIcon name="replay" />Replay</button>
      <input type="range" min={0} max={r.total} step={10} value={Math.round(r.ms)} aria-label={`Position in the ${label.toLowerCase()}`}
        aria-valuetext={`${secs(r.ms)} of ${secs(r.total)} seconds`} onChange={(e) => { r.pause(); r.seek(Number(e.target.value)); }} />
      <span className="bg-time" aria-hidden="true">{secs(r.ms)} / {secs(r.total)} s</span>
    </div>
  );
}

export function SignaturePlayer({ art }: { art: LogoArt }) {
  const { watch, ...r } = useReveal("signature");
  return (
    <div className="bg-stage-wrap" ref={watch}>
      <div className="bg-stage bg-stage-sign"><LogoReveal art={art} name="signature" ms={r.ms} opacity={r.opacity} /></div>
      <Controls label="Signature reveal" r={r} />
    </div>
  );
}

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
