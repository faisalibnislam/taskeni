"use client";

/*
 * Taskeni on things (owner, 2026-12-30). Concept pieces: nobody sells them.
 *
 * Each product is a photo of a blank white one (public/brand/merch, generated without any logo), used
 * only as light and shade. Under it sits a flat brand color cut to the product's shape, and between the
 * two the official logo file, so the artwork is never redrawn and any product can take any brand color.
 * Styles: ./merch.css.
 */
import { useRef, useState, type CSSProperties } from "react";
import { Icon } from "@/site/ui";
import { STAIR } from "./logoMotion";

const TONES = {
  white: { name: "White", hex: "#FFFFFF" },
  yellow: { name: "Yellow", hex: "#F8E77F" },
  ink: { name: "Ink", hex: "#1E2120" },
  sage: { name: "Sage", hex: "#D6DBD7" },
} as const;
type Tone = keyof typeof TONES;
const ORDER = Object.keys(TONES) as Tone[];

/* eslint-disable @next/next/no-img-element -- the logo files are served byte for byte, and the product photos are already sized */
const File = ({ src, w, h, alt = "" }: { src: string; w: number; h: number; alt?: string }) => <img src={src} alt={alt} width={w} height={h} loading="lazy" decoding="async" draggable={false} />;
const Full = () => <File src="/brand/taskeni-logo.svg" w={1884} h={512} />;
const Mark = () => <File src="/brand/taskeni-mark.svg" w={512} h={512} />;
const Word = () => <File src="/brand/taskeni-wordmark.svg" w={1294} h={301} />;
/* eslint-enable @next/next/no-img-element */

const { x, y, left, right, top, bottom } = STAIR;
const STAIR_PATH = `M${right} ${y[0]}H${x[3]}V${y[2]}H${x[1]}V${bottom}H${left}V${y[3]}H${x[0]}V${y[1]}H${x[2]}V${top}H${right}V${y[0]}Z`;
/** The stair alone, as in the app's notification badge: for Yellow things, where the tile would vanish. */
const Stair = () => <svg viewBox="101 115 312.5 280.5" aria-hidden="true"><path d={STAIR_PATH} fill="#000" /></svg>;
/** The mark beside the drawn name in light text, as on the dark sign-in page. */
const OnInk = () => <span className="bm-onink"><Mark /><i /></span>;

/** The version of the logo each color takes, from the Logo section. */
function Logo({ tone, small }: { tone: Tone; small?: boolean }) {
  if (small) return tone === "yellow" ? <Stair /> : <Mark />;
  if (tone === "yellow") return <Word />;
  return tone === "ink" ? <OnInk /> : <Full />;
}

type Product = { id: string; name: string; w: number; h: number; size: number; tone: Tone; ground: string; at: { x: number; y: number; w: number }; small?: boolean };
const PRODUCTS: Product[] = [
  { id: "shirt", name: "T-shirt", w: 910, h: 900, size: 78, tone: "yellow", ground: "#1E2120", at: { x: 50, y: 34, w: 31 } },
  { id: "mug", name: "Mug", w: 821, h: 640, size: 66, tone: "ink", ground: "#F8E77F", at: { x: 34.6, y: 52, w: 44 } },
  { id: "tote", name: "Tote bag", w: 602, h: 980, size: 50, tone: "white", ground: "#DCEDEF", at: { x: 50, y: 67, w: 62 } },
  { id: "cap", name: "Cap", w: 708, h: 620, size: 62, tone: "ink", ground: "#F7E6DE", at: { x: 50, y: 40, w: 19 }, small: true },
  { id: "bottle", name: "Bottle", w: 291, h: 940, size: 25, tone: "yellow", ground: "#C3CBC5", at: { x: 50, y: 55, w: 48 }, small: true },
  { id: "shorts", name: "Shorts", w: 891, h: 860, size: 66, tone: "sage", ground: "#FBF3BF", at: { x: 21, y: 84, w: 11 }, small: true },
];

export function Shelf() {
  const [tones, setTones] = useState<Record<string, Tone>>(() => Object.fromEntries(PRODUCTS.map((p) => [p.id, p.tone])));
  const all = ORDER.find((t) => PRODUCTS.every((p) => tones[p.id] === t));
  const next = (id: string) => setTones((s) => ({ ...s, [id]: ORDER[(ORDER.indexOf(s[id]) + 1) % ORDER.length] }));
  return (
    <div className="bm-shelf-wrap">
      <div className="bm-tones" role="group" aria-label="Color for every product">
        <button type="button" className="bg-seg" aria-pressed={!all} onClick={() => setTones(Object.fromEntries(PRODUCTS.map((p) => [p.id, p.tone])))}>Mixed</button>
        {ORDER.map((t) => <button key={t} type="button" className="bg-seg bm-tone" aria-pressed={all === t} onClick={() => setTones(Object.fromEntries(PRODUCTS.map((p) => [p.id, t])))}><i style={{ background: TONES[t].hex }} />{TONES[t].name}</button>)}
      </div>
      <ul className="bm-shelf">
        {PRODUCTS.map((p) => {
          const tone = tones[p.id];
          const src = `/brand/merch/${p.id}.webp`;
          return (
            <li key={p.id} data-item={p.id} style={{ background: p.ground }} data-dark={p.ground === "#1E2120" ? "" : undefined}>
              <button type="button" onClick={() => next(p.id)} aria-label={`${p.name} in ${TONES[tone].name}. Change its color`}>
                <span className="bm-item" data-tone={tone} style={{ width: `min(${p.size}%, ${((84 * p.w) / p.h).toFixed(1)}cqh)`, aspectRatio: `${p.w} / ${p.h}`, "--cut": `url(${src})` } as CSSProperties}>
                  <span className="bm-dye" style={{ background: TONES[tone].hex }} />
                  <span className="bm-logo" style={{ left: `${p.at.x}%`, top: `${p.at.y}%`, width: `${p.at.w}%` }}><Logo tone={tone} small={p.small} /></span>
                  <span className="bm-shade"><File src={src} w={p.w} h={p.h} /></span>
                  <span className="bm-shine"><File src={src} w={p.w} h={p.h} /></span>
                </span>
              </button>
              <span className="bm-name">{p.name}</span>
            </li>
          );
        })}
      </ul>
    </div>
  );
}

/* ───────── photos ───────── */

const PHOTOS = [
  { id: "cards", name: "Business cards", alt: "Two Taskeni business cards on stone, one yellow and one white", w: 1536, h: 1024 },
  { id: "desk", name: "Stationery", alt: "A Taskeni letterhead, envelope and yellow notebook on a dark desk", w: 1536, h: 1024 },
  { id: "shirt", name: "T-shirt", alt: "A person wearing a yellow Taskeni T-shirt", w: 900, h: 1350 },
  { id: "tote", name: "Tote bag", alt: "A canvas Taskeni tote bag on a shoulder", w: 900, h: 1350 },
  { id: "badge", name: "Event badge", alt: "A Taskeni event badge on a yellow lanyard", w: 900, h: 1350 },
  { id: "mug", name: "Mug", alt: "A dark Taskeni mug steaming on a desk", w: 1536, h: 1024 },
  { id: "bottle", name: "Bottle", alt: "A yellow bottle with the Taskeni stair on a stone ledge", w: 900, h: 1350 },
  { id: "shorts", name: "Shorts", alt: "Sage shorts with the Taskeni mark on the leg", w: 900, h: 1350 },
  { id: "cap", name: "Cap", alt: "A dark cap with the Taskeni mark on the front", w: 1536, h: 1024 },
  { id: "billboard", name: "Billboard", alt: "A yellow Taskeni billboard over a street at dusk: Task management for the whole team", w: 1536, h: 1024 },
];

/**
 * Photos of Taskeni on things. The scenes were made with ChatGPT with every surface blank; the official
 * logo files were then printed onto them in perspective, so the artwork is exact. Press one to see it large.
 */
export function Gallery() {
  const dialog = useRef<HTMLDialogElement>(null);
  const [at, setAt] = useState(0);
  const step = (by: number) => setAt((i) => (i + by + PHOTOS.length) % PHOTOS.length);
  const p = PHOTOS[at];
  return (
    <>
      <ul className="bm-photos">
        {PHOTOS.map((x, i) => (
          <li key={x.id} data-photo={x.id}><button type="button" aria-label={`${x.name}. See it large`} onClick={() => { setAt(i); dialog.current?.showModal(); }}><File src={`/brand/merch/photo/${x.id}.webp`} w={x.w} h={x.h} alt={x.alt} /><span>{x.name}</span></button></li>
        ))}
      </ul>
      {/* A press on the backdrop lands on the dialog itself. */}
      <dialog ref={dialog} className="bm-large" aria-label={p.name} onClick={(e) => { if (e.target === e.currentTarget) e.currentTarget.close(); }}
        onKeyDown={(e) => { if (e.key === "ArrowRight") step(1); if (e.key === "ArrowLeft") step(-1); }}>
        <File src={`/brand/merch/photo/${p.id}.webp`} w={p.w} h={p.h} alt={p.alt} />
        <div><b aria-live="polite">{p.name}</b>
          <button type="button" aria-label="Previous photo" onClick={() => step(-1)}><Icon name="chevron-left" size={18} /></button>
          <button type="button" aria-label="Next photo" onClick={() => step(1)}><Icon name="chevron-right" size={18} /></button>
          <button type="button" aria-label="Close" onClick={() => dialog.current?.close()}><Icon name="x" size={18} /></button></div>
      </dialog>
    </>
  );
}
