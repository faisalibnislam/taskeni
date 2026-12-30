"use client";

/*
 * Social posts and digital ads on /brand (owner, 2026-12-30), coded in HTML from the brand's own parts.
 * Concepts: none of them has run. Claims come from docs/site-brief.md. Styles: ./social.css.
 */
import { useEffect, useState, type ReactNode } from "react";
import { PlayerIcon } from "./PlayerIcon";
import { useAutoplay } from "./useAutoplay";

/* eslint-disable @next/next/no-img-element -- the logo files are served byte for byte, and the photos are already sized */
const Word = () => <img className="so-word" src="/brand/taskeni-wordmark.svg" alt="" width={1294} height={301} loading="lazy" />;
const Mark = () => <img className="so-mark" src="/brand/taskeni-mark.svg" alt="" width={512} height={512} loading="lazy" />;
const Photo = ({ name, at }: { name: string; at?: string }) => <img className="so-photo" src={`/brand/merch/photo/${name}.webp`} alt="" loading="lazy" style={at ? { objectPosition: at } : undefined} />;
const Keni = () => <img className="so-keni" src="/brand/keni-ai-mark.svg" alt="" width={512} height={512} loading="lazy" />;
/* eslint-enable @next/next/no-img-element */

/* ───────── posts and a story ───────── */

export function Posts({ board, phone }: { board: ReactNode; phone: ReactNode }) {
  return (
    <div className="so-social">
      <ul className="so-posts">
        <li><div className="so-post" role="img" aria-label="Post: Who’s on it?" style={{ background: "#F8E77F" }}><p>Who’s<br />on it?</p><Word /></div></li>
        <li><div className="so-post" role="img" aria-label="Post: a Taskeni T-shirt"><Photo name="shirt" at="50% 22%" /></div></li>
        <li><div className="so-post" role="img" aria-label="Post: What’s next?" style={{ background: "#1E2120", color: "#FFFFFF" }}><p>What’s<br />next?</p><Mark /></div></li>
        <li><div className="so-post" role="img" aria-label="Post: Five views of the same tasks" style={{ background: "#DCEDEF" }}><p className="so-s">Five views of<br />the same tasks</p><div className="so-board">{board}</div></div></li>
        <li><div className="so-post" role="img" aria-label="Post: a Taskeni mug on a desk"><Photo name="mug" at="30% 50%" /></div></li>
        <li><div className="so-post" role="img" aria-label="Post: Keni AI asks before it acts" style={{ background: "#F7E6DE" }}><Keni /><p className="so-s">Asks before<br />it acts</p></div></li>
      </ul>
      <Story phone={phone} />
    </div>
  );
}

const SLIDES = 3;
const SLIDE_MS = 3200;

function Story({ phone }: { phone: ReactNode }) {
  const { watch, playing, running, setPlaying } = useAutoplay();
  const [at, setAt] = useState(0);
  useEffect(() => {
    if (!running) return undefined;
    const id = setTimeout(() => setAt((i) => (i + 1) % SLIDES), SLIDE_MS);
    return () => clearTimeout(id);
  }, [running, at]);
  const slides = [
    <div key="a" style={{ background: "#F8E77F" }}><p>Task management for the whole team</p><Word /></div>,
    <div key="b" style={{ background: "#1E2120", color: "#FFFFFF" }}><p className="so-s">Your day,<br />in your pocket</p><div className="so-phone">{phone}</div></div>,
    <div key="c"><Photo name="tote" /><span className="so-cta">Free for up to 10 members</span></div>,
  ];
  return (
    <div className="so-story" ref={watch} role="group" aria-label="Story">
      <div className="so-bars" aria-hidden="true">{slides.map((_, i) => <i key={i} data-done={i < at ? "" : undefined}>{i === at ? <b key={at} style={{ animationDuration: `${SLIDE_MS}ms`, animationPlayState: running ? "running" : "paused" }} /> : null}</i>)}</div>
      {slides.map((s, i) => <div key={i} className="so-slide" data-on={i === at ? "" : undefined} aria-hidden="true">{s}</div>)}
      <button type="button" className="so-prev" aria-label="Previous slide" onClick={() => setAt((at + SLIDES - 1) % SLIDES)} />
      <button type="button" className="so-next" aria-label="Next slide" onClick={() => setAt((at + 1) % SLIDES)} />
      <button type="button" className="so-hold" aria-label={playing ? "Pause the story" : "Play the story"} onClick={() => setPlaying(!playing)}><PlayerIcon name={playing ? "pause" : "play"} /></button>
    </div>
  );
}

/* ───────── one campaign in every ad size ───────── */

const LINES = ["Task management for the whole team", "Five views of the same tasks", "Free for up to 10 members"];
const LOOKS = [
  { name: "Yellow", bg: "#F8E77F", fg: "#1E2120", cta: "#1E2120", on: "#FFFFFF" },
  { name: "Ink", bg: "#1E2120", fg: "#FFFFFF", cta: "#F8E77F", on: "#1E2120" },
  { name: "Sage", bg: "#D6DBD7", fg: "#1E2120", cta: "#F8E77F", on: "#1E2120" },
];
/** Standard display sizes, in pixels. `area` places each one on the wall. */
const SIZES = [
  { w: 970, h: 250, area: "wide", art: true },
  { w: 300, h: 600, area: "tall", art: true },
  { w: 300, h: 250, area: "box", art: false },
  // Fills the phone wall; hidden on wide screens.
  { w: 1080, h: 1080, area: "square", art: false },
  { w: 1200, h: 628, area: "link", art: true },
  { w: 728, h: 90, area: "bar", art: false },
];

export function AdWall({ board }: { board: ReactNode }) {
  const { watch, playing, running, setPlaying } = useAutoplay();
  const [line, setLine] = useState(0);
  const [look, setLook] = useState(0);
  useEffect(() => {
    if (!running) return undefined;
    const id = setTimeout(() => { setLine((line + 1) % LINES.length); setLook((look + 1) % LOOKS.length); }, 3000);
    return () => clearTimeout(id);
  }, [running, line, look]);
  const c = LOOKS[look];
  return (
    <div ref={watch}>
      <div className="so-ctrl">
        <div role="group" aria-label="Ad color">{LOOKS.map((l, i) => <button key={l.name} type="button" className="bg-seg so-look" aria-pressed={look === i} onClick={() => { setPlaying(false); setLook(i); }}><i style={{ background: l.bg }} />{l.name}</button>)}</div>
        <div role="group" aria-label="Ad headline">{LINES.map((l, i) => <button key={l} type="button" className="bg-seg" aria-pressed={line === i} onClick={() => { setPlaying(false); setLine(i); }}>{["Team", "Views", "Free"][i]}</button>)}</div>
        <button type="button" className="tl-btn tl-btn-ink bg-play" onClick={() => setPlaying(!playing)}><PlayerIcon name={playing ? "pause" : "play"} />{playing ? "Pause" : "Play"}</button>
      </div>
      <ul className="so-wall">
        {SIZES.map((s) => (
          <li key={s.area} style={{ gridArea: s.area }}>
            <div className="so-ad" data-area={s.area} role="img" aria-label={`${s.w} by ${s.h} ad: ${LINES[line]}`} style={{ aspectRatio: `${s.w} / ${s.h}`, background: c.bg, color: c.fg }}>
              <div className="so-ad-t"><p key={line}>{LINES[line]}</p><div className="so-ad-row"><span style={{ background: c.cta, color: c.on }}>Start free</span>{look === 0 ? <Word /> : <Mark />}</div></div>
              {s.art ? <div className="so-ad-art">{board}</div> : null}
            </div>
            <small>{s.w} × {s.h}</small>
          </li>
        ))}
      </ul>
    </div>
  );
}
