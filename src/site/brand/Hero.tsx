"use client";

/*
 * The logo at the top of /brand. Under a pointer or finger the letters go up in steps, like the stair in
 * the mark, and touching the mark makes its line climb again. Left alone, a wave runs through it now and
 * then. At rest it is the official artwork.
 */
import { useEffect, useRef, useState, type PointerEvent as ReactPointerEvent } from "react";
import type { LogoArt } from "./artParse";
import { DURATION, LETTER_STEP } from "./logoMotion";
import { LogoReveal } from "./LogoReveal";
import { PlayerIcon } from "./PlayerIcon";
import { useAutoplay } from "./useAutoplay";

/** The middle of the mark and of each letter, across the 1884-unit logo. */
const MIDDLES = [256, 699, 873, 1085, 1287, 1475, 1696, 1851];
const REACH = 190;
const WAVE_EVERY = 5200;

export function HeroLogo({ art }: { art: LogoArt }) {
  const { watch, playing, running, setPlaying } = useAutoplay();
  const [at, setAt] = useState<number | null>(null);
  const [climb, setClimb] = useState<number>(DURATION.short);
  const touched = useRef(false);

  useEffect(() => {
    if (!running) return undefined;
    let step: ReturnType<typeof setInterval> | undefined;
    const wave = () => {
      if (touched.current) return;
      let x = -200;
      step = setInterval(() => {
        x += 110;
        if (x > 2300 || touched.current) { clearInterval(step); if (!touched.current) setAt(null); } else setAt(x);
      }, 60);
    };
    const first = setTimeout(wave, 900);
    const again = setInterval(wave, WAVE_EVERY);
    return () => { clearTimeout(first); clearInterval(again); clearInterval(step); };
  }, [running]);

  const climbing = climb < DURATION.short;
  useEffect(() => {
    if (!climbing) return undefined;
    let last = performance.now();
    let id = requestAnimationFrame(function frame(now) {
      const by = Math.min(50, now - last);
      last = now;
      setClimb((ms) => Math.min(DURATION.short, ms + by));
      id = requestAnimationFrame(frame);
    });
    return () => cancelAnimationFrame(id);
  }, [climbing]);

  const move = (e: ReactPointerEvent<HTMLDivElement>) => {
    const r = e.currentTarget.getBoundingClientRect();
    touched.current = true;
    setAt(((e.clientX - r.left) / r.width) * 1884);
  };
  const leave = () => { touched.current = false; setAt(null); };
  const level = (x: number) => (at === null ? 0 : Math.max(0, 2 - Math.round(Math.abs(at - x) / REACH)));
  const up = (x: number) => ({ transform: `translateY(${-level(x) * LETTER_STEP}px)` });
  return (
    <div className="bg-hero-art" ref={watch}>
      <div className="bg-hero-touch" onPointerMove={move} onPointerDown={move} onPointerLeave={leave} onPointerUp={(e) => { if (e.pointerType === "touch") leave(); }} onPointerCancel={leave}>
        <svg viewBox="0 0 1884 512" role="img" aria-label="Taskeni">
          <g style={up(MIDDLES[0])} onPointerEnter={() => setClimb(0)}>
            <foreignObject width="512" height="512"><LogoReveal art={art} name="short" ms={climb} /></foreignObject>
          </g>
          {art.letters.map((d, i) => <g key={i} style={up(MIDDLES[i + 1])}>{d.map((p) => <path key={p.slice(0, 40)} d={p} fill="black" />)}</g>)}
        </svg>
      </div>
      <button type="button" className="bg-hero-pause" aria-label={playing ? "Pause the logo" : "Play the logo"} onClick={() => { setPlaying(!playing); setAt(null); }}><PlayerIcon name={playing ? "pause" : "play"} /></button>
    </div>
  );
}
