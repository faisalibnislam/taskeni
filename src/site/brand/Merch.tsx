"use client";

/*
 * Taskeni on things (owner, 2026-12-30). Concept pieces: nobody sells them.
 *
 * Each product is a photo of a blank white one (public/brand/merch, generated without any logo), used
 * only as light and shade. Under it sits a flat brand color cut to the product's shape, and between the
 * two the official logo file, so the artwork is never redrawn and any product can take any brand color.
 * Styles: ./merch.css.
 */
import { useRef, useState, type CSSProperties, type PointerEvent as ReactPointerEvent, type ReactNode } from "react";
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
                <span className="bm-item" data-tone={tone} style={{ width: `${p.size}%`, aspectRatio: `${p.w} / ${p.h}`, "--cut": `url(${src})` } as CSSProperties}>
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

/* ───────── business card: tilts under the pointer, turns over when pressed ───────── */

export function BusinessCard() {
  const [back, setBack] = useState(false);
  const [tilt, setTilt] = useState<[number, number]>([0, 0]);
  const move = (e: ReactPointerEvent<HTMLElement>) => {
    if (e.pointerType === "touch") return;
    const r = e.currentTarget.getBoundingClientRect();
    setTilt([(e.clientX - r.left) / r.width - 0.5, (e.clientY - r.top) / r.height - 0.5]);
  };
  return (
    <div className="bm-cards" onPointerMove={move} onPointerLeave={() => setTilt([0, 0])}>
      <button type="button" className="bm-card3d" aria-label={back ? "Business card, back. Turn it over" : "Business card, front. Turn it over"} onClick={() => setBack(!back)}
        style={{ transform: `rotateX(${-tilt[1] * 16}deg) rotateY(${tilt[0] * 22 + (back ? 180 : 0)}deg)` }}>
        <span className="bm-face bm-front"><Word /></span>
        <span className="bm-face bm-back"><span className="bm-who"><b>Dana Fisk</b>Product designer</span><span className="bm-card-foot"><Mark /><span>taskeni.app</span></span></span>
      </button>
      <span className="bm-hint" aria-hidden="true"><Icon name="repeat" size={15} />Turn it over</span>
    </div>
  );
}

/* ───────── the desk: pieces people can pick up and move ───────── */

type Piece = { id: string; name: string; x: number; y: number; w: number; r: number; art: ReactNode };
const PIECES: Piece[] = [
  { id: "letter", name: "Letterhead", x: 5, y: 7, w: 30, r: -4, art: <span className="bm-letter"><Full />{[92, 86, 95, 78, 0, 90, 84, 93, 60].map((w, i) => <i key={i} style={{ width: `${w}%` }} />)}<small>taskeni.app</small></span> },
  { id: "envelope", name: "Envelope", x: 27, y: 53, w: 34, r: 5, art: <span className="bm-envelope"><Full /><i /></span> },
  { id: "notebook", name: "Notebook", x: 63, y: 8, w: 25, r: 6, art: <span className="bm-notebook"><Stair /><i /></span> },
  { id: "badge", name: "Event badge", x: 42, y: -4, w: 17, r: -3, art: <span className="bm-badge"><i /><span><Mark /><b>Dana</b>Taskeni</span></span> },
  { id: "pen", name: "Pen", x: 60, y: 77, w: 33, r: -14, art: <span className="bm-pen"><i /><Word /></span> },
  { id: "sticker-mark", name: "Mark sticker", x: 85, y: 55, w: 11, r: 12, art: <span className="bm-sticker"><Mark /></span> },
  // eslint-disable-next-line @next/next/no-img-element -- served byte for byte
  { id: "sticker-keni", name: "Keni AI sticker", x: 74, y: 62, w: 10, r: -9, art: <span className="bm-sticker"><img src="/brand/keni-ai-mark.svg" alt="" width={512} height={512} loading="lazy" draggable={false} /></span> },
  { id: "sticker-word", name: "Name sticker", x: 6, y: 80, w: 18, r: -7, art: <span className="bm-sticker bm-sticker-w"><Word /></span> },
];

export function Desk() {
  const ref = useRef<HTMLDivElement>(null);
  const [moved, setMoved] = useState<Record<string, [number, number]>>({});
  const [order, setOrder] = useState(() => PIECES.map((p) => p.id));
  const [held, setHeld] = useState<string | null>(null);
  const grab = useRef<{ id: string; px: number; py: number; from: [number, number] } | null>(null);
  const lift = (id: string) => setOrder((o) => [...o.filter((x) => x !== id), id]);
  const nudge = (id: string, dx: number, dy: number) => setMoved((m) => { const [a, b] = m[id] ?? [0, 0]; return { ...m, [id]: [a + dx, b + dy] }; });

  const down = (e: ReactPointerEvent<HTMLButtonElement>, id: string) => {
    lift(id);
    // A finger scrolls the page as usual; only a mouse or pen drags.
    if (e.pointerType === "touch") return;
    e.currentTarget.setPointerCapture(e.pointerId);
    grab.current = { id, px: e.clientX, py: e.clientY, from: moved[id] ?? [0, 0] };
    setHeld(id);
  };
  const drag = (e: ReactPointerEvent) => {
    const g = grab.current;
    const box = ref.current?.getBoundingClientRect();
    if (!g || !box) return;
    // Kept in shares of the desk, so the pieces stay put when the window changes size.
    setMoved((m) => ({ ...m, [g.id]: [g.from[0] + ((e.clientX - g.px) / box.width) * 100, g.from[1] + ((e.clientY - g.py) / box.height) * 100] }));
  };
  const drop = () => { grab.current = null; setHeld(null); };
  const KEYS: Record<string, [number, number]> = { ArrowLeft: [-2, 0], ArrowRight: [2, 0], ArrowUp: [0, -3], ArrowDown: [0, 3] };
  return (
    <div className="bm-desk-wrap">
      <div className="bm-desk" ref={ref} role="group" aria-label="Stationery. Drag a piece, or move it with the arrow keys">
        {PIECES.map((p) => {
          const [dx, dy] = moved[p.id] ?? [0, 0];
          return (
            <button key={p.id} type="button" className="bm-piece" aria-label={p.name} data-held={held === p.id ? "" : undefined}
              style={{ left: `${p.x + dx}%`, top: `${p.y + dy}%`, width: `${p.w}%`, zIndex: order.indexOf(p.id) + 1, "--r": `${p.r}deg` } as CSSProperties}
              onPointerDown={(e) => down(e, p.id)} onPointerMove={drag} onPointerUp={drop} onPointerCancel={drop} onFocus={() => lift(p.id)}
              onKeyDown={(e) => { const k = KEYS[e.key]; if (k) { e.preventDefault(); nudge(p.id, ...k); } }}>
              {p.art}
            </button>
          );
        })}
      </div>
      {Object.keys(moved).length ? <button type="button" className="tl-btn tl-btn-soft bm-tidy" onClick={() => setMoved({})}>Tidy up</button> : <span className="bm-hint bm-hint-desk" aria-hidden="true">Drag anything</span>}
    </div>
  );
}

/* ───────── out in the street ───────── */

export function Billboard() {
  return (
    <div className="bm-street" role="img" aria-label="A Taskeni billboard: Task management for the whole team">
      <div className="bm-board"><p>Task management<br />for the whole team</p><Word /></div>
      <i /><i />
    </div>
  );
}
