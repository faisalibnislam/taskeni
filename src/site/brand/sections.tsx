/*
 * The sections of /brand. Facts come from the live site and app: sizes were measured in the browser,
 * colors are checked against the stylesheets by brand.test.ts, and every screen is coded HTML with the
 * app's sample data (Screens.tsx). Copy follows docs/site-brief.md.
 */
import type { CSSProperties, ReactNode } from "react";
import { BOARD_COLORS } from "@/shared/boardColors";
import { Icon } from "@/site/ui";
import { LOGO_ART } from "./art";
import { CopyLink, CopyValue } from "./Copy";
import { BRAND_COLORS, CHART_COLORS, CONTRAST_PAIRS, ratioText, rgb, SUPPORT_COLORS } from "./data";
import { KeniMotion } from "./KeniMotion";
import { ShortPlayer, SignaturePlayer } from "./LogoReveal";
import { Measured } from "./Measured";
import { BoardShot, DashboardShot, EmailShot, HomePageShot, IPhoneShot, KeniPanelShot, KeniShot, LogoPlace, PhonePageShot, SignInShot, ViewTabs } from "./Screens";
import { Swipe } from "./Swipe";
import { ThemePanel } from "./ThemePanel";

/* ───────── pieces ───────── */

/** A plain image: the artwork must be served byte for byte, and the screenshots are already sized. */
export function Img({ src, alt, w, h, eager, ...rest }: { src: string; alt: string; w: number; h: number; eager?: boolean; className?: string; style?: CSSProperties }) {
  // eslint-disable-next-line @next/next/no-img-element
  return <img src={src} alt={alt} width={w} height={h} loading={eager ? undefined : "lazy"} fetchPriority={eager ? "high" : undefined} decoding="async" {...rest} />;
}

function Block({ id, title, intro, children }: { id: string; title: string; intro?: string; children: ReactNode }) {
  return (
    <section className="bg-section" aria-labelledby={id}>
      <div className="bg-head">
        <h2 id={id} tabIndex={-1} className="bg-h2">{title}</h2>
        <CopyLink id={id} label={title} />
      </div>
      {intro ? <p className="bg-intro">{intro}</p> : null}
      {children}
    </section>
  );
}

function Part({ title, note, children }: { title: string; note?: string; children: ReactNode }) {
  return (
    <div className="bg-part">
      <h3 className="bg-h3">{title}</h3>
      {note ? <p className="bg-note">{note}</p> : null}
      {children}
    </div>
  );
}

const Tags = ({ items }: { items: string[] }) => <ul className="bg-tags">{items.map((t) => <li key={t}>{t}</li>)}</ul>;

/* ───────── overview ───────── */

export function Overview() {
  return (
    <Block id="overview" title="Overview">
      <p className="bg-statement">Taskeni shows your team where each piece of work stands: who’s on it, what’s next, and when it ships.</p>
      <Swipe as="ul" className="bg-trio" label="What Taskeni is">
        <li><div style={{ background: "#FBF3BF" }}><BoardShot /></div><h3 className="bg-h3">Taskeni</h3><p>One set of tasks, five views</p></li>
        <li><div style={{ background: "#DCEDEF" }} data-crop="keni"><KeniPanelShot /></div><h3 className="bg-h3">Keni AI</h3><p>The assistant that asks before it acts</p></li>
        <li><div style={{ background: "#1E2120" }} data-crop="phone"><IPhoneShot /></div><h3 className="bg-h3">Apps</h3><p>Browser, Mac, iPhone and iPad</p></li>
      </Swipe>
      <Part title="Writing the names">
        <ul className="bg-names">
          <li><strong>Taskeni</strong><span>One word, capital T</span></li>
          <li><strong>Keni AI</strong><span>AI in capitals</span></li>
          <li><div><ViewTabs /></div><span>Views take a capital</span></li>
          <li><strong className="bg-names-s">Free<i /> Pro<i /> Business</strong><span>Plans</span></li>
        </ul>
      </Part>
    </Block>
  );
}

/* ───────── voice ───────── */

const SITE_LINES = [["Task management for the whole team", "Home page"], ["Keni AI reads the board and asks before it acts", "Keni AI page"]];
const APP_LINES = [["None of your tasks is holding anyone up.", "Nothing waiting"], ["No tasks match. Clear the filters or add a task.", "Filtered board"]];
const AVOID = ["Revolutionary", "Seamless", "Supercharge", "Unlock", "Game-changer", "Effortless", "Blazing", "Cutting-edge", "Robust", "Leverage", "Empower", "Delightful"];

export function Voice() {
  return (
    <Block id="voice" title="Voice" intro="Plain, calm and specific.">
      <div className="bg-lines">
        {([["Website", SITE_LINES], ["App", APP_LINES]] as const).map(([where, lines]) => (
          <div key={where}><h3 className="bg-h4">{where}</h3><ul>{lines.map(([t, w]) => <li key={t}><q>{t}</q><span>{w}</span></li>)}</ul></div>
        ))}
      </div>
      <Part title="Buttons start with a verb">
        <div className="bg-buttons">
          <span className="tl-btn tl-btn-sun">Start free</span>
          <span className="tl-btn tl-btn-soft">Sign in</span>
          <span className="tl-btn tl-btn-ink"><Icon name="plus" size={18} />Add a task</span>
          <span className="tl-btn tl-btn-sun"><Icon name="keni-ai" size={22} />Ask Keni AI</span>
          <span className="tl-btn tl-btn-ink"><Icon name="check" size={18} />Mark done</span>
        </div>
      </Part>
      <Part title="Words we leave out">
        <ul className="bg-avoid">{AVOID.map((w) => <li key={w}><s>{w}</s></li>)}</ul>
      </Part>
      <Part title="House style"><Tags items={["American English", "Sentence case", "Digits from 10 up", "No invented reviews or user counts"]} /></Part>
    </Block>
  );
}

/* ───────── logo ───────── */

const VERSIONS = [
  { name: "Full logo", file: "/brand/taskeni-logo.svg", w: 1884, h: 512, cls: "bg-v-full", use: "Email, onboarding, Mac installer" },
  { name: "Mark", file: "/brand/taskeni-mark.svg", w: 512, h: 512, cls: "bg-v-mark", use: "Headers, tabs, app icons" },
  { name: "Wordmark", file: "/brand/taskeni-wordmark.svg", w: 1294, h: 301, cls: "bg-v-word", use: "On Yellow, where the tile would vanish" },
];

const PLACES = [
  { place: "header", name: "Website", text: "26 px mark" },
  { place: "phone", name: "Website on a phone", text: "26 px, mark alone" },
  { place: "sidebar", name: "App", text: "26 px mark" },
  { place: "signin", name: "Sign-in", text: "32 px mark, drawn name" },
  { place: "signin-dark", name: "Sign-in, dark", text: "Name turns light" },
  { place: "email", name: "Email", text: "110 × 30 px" },
] as const;

/** A dimension line with its letter. */
function Dim({ x1, y1, x2, y2, label, lx, ly, size, tick }: { x1: number; y1: number; x2: number; y2: number; label: string; lx: number; ly: number; size: number; tick: number }) {
  const v = x1 === x2;
  return (
    <g className="bg-dim">
      <line x1={x1} y1={y1} x2={x2} y2={y2} />
      {[[x1, y1], [x2, y2]].map(([x, y], i) => (v ? <line key={i} x1={x - tick} x2={x + tick} y1={y} y2={y} /> : <line key={i} y1={y - tick} y2={y + tick} x1={x} x2={x} />))}
      <text x={lx} y={ly} fontSize={size}>{label}</text>
    </g>
  );
}

function MarkDiagram() {
  const d = { size: 27, tick: 9 };
  return (
    <svg className="bg-diagram" viewBox="-20 -84 552 690" role="img" aria-label="The Taskeni mark in units: tile 512 square, corner radius 117, stair width 64, each step 108 high, 101 from the left edge and 99 from the right">
      <image href="/brand/taskeni-mark.svg" width="512" height="512" />
      <Dim x1={0} y1={-24} x2={117.16} y2={-24} label="117" lx={34} ly={-42} {...d} />
      <Dim x1={0} y1={544} x2={512} y2={544} label="512" lx={233} ly={584} {...d} />
      <Dim x1={76} y1={331.27} x2={76} y2={395.12} label="64" lx={30} ly={373} {...d} />
      <Dim x1={436} y1={115.7} x2={436} y2={223.48} label="108" lx={451} ly={179} {...d} />
      <Dim x1={0} y1={452} x2={101.05} y2={452} label="101" lx={112} ly={462} {...d} />
      <Dim x1={413.28} y1={70} x2={512} y2={70} label="99" lx={372} ly={80} {...d} />
      <line className="bg-guide" x1={101.05} x2={101.05} y1={400} y2={470} /><line className="bg-guide" x1={413.28} x2={413.28} y1={50} y2={110} />
      <line className="bg-guide" x1={418} x2={446} y1={115.7} y2={115.7} /><line className="bg-guide" x1={350} x2={446} y1={223.48} y2={223.48} />
    </svg>
  );
}

function LogoDiagram() {
  const d = { size: 66, tick: 20 };
  return (
    <svg className="bg-diagram" viewBox="-190 -150 2280 760" role="img" aria-label="The full logo in units: 512 high, 78 between the tile and the T, letters 276 high on one baseline with the stair. The tile touches the edge of the file, shown dashed.">
      <rect className="bg-artboard" x="0" y="0" width="1884" height="512" />
      <image href="/brand/taskeni-logo.svg" width="1884" height="512" />
      <Dim x1={-50} y1={0} x2={-50} y2={512} label="512" lx={-186} ly={278} {...d} />
      <Dim x1={512} y1={-46} x2={590.2} y2={-46} label="78" lx={515} ly={-80} {...d} />
      <Dim x1={1930} y1={124.7} x2={1930} y2={400.7} label="276" lx={1960} ly={286} {...d} />
      <line className="bg-guide" x1={590.2} x2={590.2} y1={-46} y2={120} /><line className="bg-guide" x1={512} x2={512} y1={-46} y2={60} />
      <line className="bg-guide" x1={70} x2={1930} y1={400.7} y2={400.7} />
    </svg>
  );
}

const APP_ICONS = [
  { src: "/icons/icon-512.png", name: "Web app", s: 112 },
  { src: "/icons/apple-touch-icon.png", name: "iPhone and iPad", s: 112, r: 25 },
  { src: "/icons/icon-maskable-512.png", name: "Adaptive", s: 112, r: 56 },
  { src: "/brand/taskeni-mark.svg", name: "Browser tab", s: 16 },
  { src: "/icons/badge-96.png", name: "Notification badge", s: 40 },
];

const Download = ({ href, what }: { href: string; what: string }) => <a className="bg-dl" href={href} download aria-label={`Download ${what} as SVG`}><Icon name="download" size={15} />SVG</a>;

export function Logo() {
  return (
    <Block id="logo" title="Logo" intro="A stair that climbs, and the name.">
      <ul className="bg-versions">
        {VERSIONS.map((v) => (
          <li key={v.name} className={v.cls}>
            <div className="bg-v-art"><Img src={v.file} alt={`Taskeni ${v.name.toLowerCase()}`} w={v.w} h={v.h} /></div>
            <div className="bg-v-text"><div><h3 className="bg-h4">{v.name}</h3><p>{v.use}</p></div><Download href={v.file} what={v.name} /></div>
          </li>
        ))}
      </ul>

      <Part title="Construction">
        <div className="bg-build">
          <figure><div className="bg-paper"><MarkDiagram /></div><figcaption>One line, one eighth of the tile wide, four square turns</figcaption></figure>
          <figure><div className="bg-paper"><LogoDiagram /></div><figcaption>No margin in the file: the layout adds the space around it</figcaption></figure>
        </div>
      </Part>

      <Part title="At real size">
        <Swipe as="ul" className="bg-places" label="The logo in place">
          {PLACES.map((p) => (
            <li key={p.place}>
              <div className="bg-place" data-place={p.place} role="img" aria-label={`${p.name}, at real size`}><LogoPlace place={p.place} /></div>
              <h4 className="bg-h4">{p.name}</h4><p>{p.text}</p>
            </li>
          ))}
        </Swipe>
      </Part>

      <Part title="App icons">
        <ul className="bg-icons-row">
          {APP_ICONS.map((i) => <li key={i.name}><span className="bg-icon-box"><Img src={i.src} alt="" w={i.s} h={i.s} style={{ width: i.s, height: i.s, borderRadius: i.r }} /></span><h4 className="bg-h4">{i.name}</h4></li>)}
        </ul>
      </Part>

      <Part title="Keni AI’s mark">
        <div className="bg-kenimark">
          <div><Img src="/brand/keni-ai-mark.svg" alt="Keni AI mark" w={512} h={512} style={{ width: 160, height: 160 }} /></div>
          <div><span className="tl-btn tl-btn-sun bg-btn-l"><Icon name="keni-ai" size={30} />Ask Keni AI</span></div>
        </div>
        <div className="bg-under"><p>For the assistant only</p><Download href="/brand/keni-ai-mark.svg" what="Keni AI mark" /></div>
      </Part>
    </Block>
  );
}

/* ───────── colors ───────── */

export function Colors() {
  return (
    <Block id="colors" title="Colors" intro="Yellow leads. Sage, white and ink stay quiet.">
      <ul className="bg-band">
        {BRAND_COLORS.map((c) => (
          <li key={c.name} style={{ background: c.hex }} data-dark={c.name === "Ink" ? "" : undefined} data-white={c.name === "White" ? "" : undefined}>
            <h3 className="bg-h3">{c.name}</h3>
            <p>{c.role}</p>
            <div className="bg-vals">
              <CopyValue value={c.hex} what={`${c.name} HEX`} />
              <CopyValue value={rgb(c.hex)} what={`${c.name} RGB`} />
              <CopyValue value={c.token} what={`${c.name} token`} />
            </div>
          </li>
        ))}
      </ul>

      <Part title="Supporting">
        <ul className="bg-swatches">
          {SUPPORT_COLORS.map((c) => <li key={c.name}><span style={{ background: c.hex }} /><b>{c.name}</b><small>{c.role}</small><CopyValue value={c.hex} what={`${c.name} HEX`} /><CopyValue value={rgb(c.hex)} what={`${c.name} RGB`} /></li>)}
          <li><span style={{ background: "#000000" }} /><b>Logo black</b><small>Logo files only</small><CopyValue value="#000000" what="Logo black HEX" /><CopyValue value="0, 0, 0" what="Logo black RGB" /></li>
        </ul>
      </Part>

      <Part title="Together" note="Contrast ratios. Body text needs 4.5:1.">
        <ul className="bg-pairs">
          {CONTRAST_PAIRS.map((p) => <li key={p.where}><div style={{ background: p.bg, color: p.fg }}>{p.sample}</div><span><b>{p.where}</b><span>{ratioText(p.fg, p.bg)}</span></span></li>)}
        </ul>
      </Part>

      <Part title="App themes and status"><ThemePanel /></Part>

      <Part title="Charts">
        <ul className="bg-chart" aria-label="Chart colors">
          {CHART_COLORS.map((c, i) => <li key={c.name}><span style={{ background: c.hex, height: [96, 168, 132, 72, 148, 112][i] }} /><b>{c.name}</b><CopyValue value={c.hex} what={`${c.name} HEX`} /></li>)}
        </ul>
      </Part>
      <Part title="Boards" note="20 pastels made from Yellow.">
        <ul className="bg-boards" aria-label="Board colors">
          {BOARD_COLORS.map((c, i) => <li key={c.key} style={{ background: c.hex }}><Icon name={["calendar", "inbox", "layout-grid", "users", "star", "flag"][i % 6]} size={20} /><span>{c.name}</span></li>)}
        </ul>
      </Part>
    </Block>
  );
}

/* ───────── typography ───────── */

const G = "var(--font-core)";
const SITE_TYPE: { role: string; text: string; style: CSSProperties; note: string }[] = [
  { role: "Home headline", text: "Task management for the whole team", style: { font: `300 clamp(40px, 5vw, 72px)/1.04 ${G}`, letterSpacing: "-0.035em" }, note: "72 px on desktop, 40 px on phones" },
  { role: "Page title", text: "Taskeni pricing: free for up to 10 members", style: { font: `300 clamp(35.2px, calc(2.72vw + 22.4px), 57.6px)/1 ${G}`, letterSpacing: "-0.035em" }, note: "57.6 px on desktop, 35.2 px on phones" },
  { role: "Section heading", text: "Five views of the same tasks", style: { font: `300 clamp(34px, 3.4vw, 48px)/1.1 ${G}`, letterSpacing: "-0.03em" }, note: "48 px on desktop, 34 px on phones" },
  { role: "Intro", text: "Plan on a board, then switch to a list, table, calendar or timeline. The same tasks in every view.", style: { font: `400 17px/1.5 ${G}`, maxWidth: 520 }, note: "17 px at every width" },
  { role: "Button", text: "Start free", style: { font: `500 14px/1 ${G}` }, note: "14 px at every width" },
];
const APP_TYPE: typeof SITE_TYPE = [
  { role: "Big number", text: "62%", style: { font: `300 44px/1 ${G}`, letterSpacing: "-0.055em" }, note: "44 px" },
  { role: "Page and board title", text: "Content calendar", style: { font: `300 clamp(18px, calc(1.4vw + 12px), 30px)/1.1 ${G}`, letterSpacing: "-0.055em" }, note: "30 px on desktop, 18 px on phones" },
  { role: "Panel heading", text: "My week ahead", style: { font: `500 12.5px/1.3 ${G}`, letterSpacing: ".02em", textTransform: "uppercase" }, note: "12.5 px, capitals" },
  { role: "Task and body text", text: "Priya Nair mentioned you", style: { font: `400 14px/1.55 ${G}` }, note: "14 px" },
  { role: "Details", text: "Next 7 days", style: { font: `400 12px/1.4 ${G}`, color: "#5B635E" }, note: "12 px" },
];

function Specimens({ rows }: { rows: typeof SITE_TYPE }) {
  return <ul className="bg-specs">{rows.map((r) => <li key={r.role}><h4 className="bg-h4">{r.role}</h4><div><Measured style={r.style} note={r.note}>{r.text}</Measured></div></li>)}</ul>;
}

const FACES = [
  { name: "Geist", where: "Website and app", font: G, fill: "#EEF0EE" },
  { name: "System font", where: "Email, and controls in the Apple apps", font: "-apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif", fill: "#DCEDEF" },
  { name: "Geist Mono", where: "Code on the website", font: "var(--font-geist-mono), monospace", fill: "#F7E6DE" },
];

export function Typography() {
  return (
    <Block id="typography" title="Typography" intro="One typeface. Light when large, regular when small.">
      <div className="bg-geist">
        <p aria-hidden="true">Geist</p>
        <ul>
          {([[300, "Light"], [400, "Regular"], [500, "Medium"]] as const).map(([w, n]) => <li key={w} style={{ fontWeight: w }}>{n} {w}</li>)}
        </ul>
      </div>
      <Part title="Website"><Specimens rows={SITE_TYPE} /></Part>
      <Part title="App"><Specimens rows={APP_TYPE} /></Part>
      <Part title="Which face, where">
        <ul className="bg-faces">
          {FACES.map((f) => <li key={f.name}><div style={{ background: f.fill, fontFamily: f.font }} aria-hidden="true">{f.name === "Geist Mono" ? "{01}" : "Aa"}</div><h4 className="bg-h4">{f.name}</h4><p>{f.where}</p></li>)}
        </ul>
        <p className="bg-aside"><a href="https://vercel.com/font">Get Geist</a>, free under the SIL Open Font License.</p>
      </Part>
    </Block>
  );
}

/* ───────── visual language ───────── */

const ICON_SET: [string, string][] = [["house", "Home"], ["circle-check", "My tasks"], ["inbox", "Inbox"], ["columns-3", "Board"], ["list", "List"], ["table-2", "Table"], ["calendar-days", "Calendar"], ["flag", "Priority"], ["users", "Members"], ["message-square", "Comments"], ["paperclip", "Files"], ["repeat", "Repeats"]];

export function VisualLanguage() {
  return (
    <Block id="visual-language" title="Visual language" intro="Flat panels, small corners, thin icons.">
      <Part title="Icons" note="Lucide, 1.5 line on a 24 grid.">
        <div className="bg-iconry">
          <div className="bg-paper">
            <svg viewBox="-1 -1 26 26" className="bg-icon-grid" role="img" aria-label="The calendar icon on its 24-unit grid">
              {Array.from({ length: 25 }, (_, i) => <g key={i} className={i % 12 ? undefined : "bg-major"}><line x1={i} x2={i} y1={0} y2={24} /><line y1={i} y2={i} x1={0} x2={24} /></g>)}
              <svg width="24" height="24"><Icon name="calendar-days" size={24} color="#1E2120" /></svg>
            </svg>
          </div>
          <ul>{ICON_SET.map(([n, l]) => <li key={n}><Icon name={n} size={28} />{l}</li>)}</ul>
        </div>
      </Part>

      <Part title="Corners and spacing">
        <div className="bg-corners">
          <div className="bg-c-panel"><span className="bg-c-l">8 px</span>
            <div className="bg-c-card"><span className="bg-c-l">6 px</span>
              <div className="bg-c-row"><span className="tl-btn tl-btn-ink">6 px</span><span className="tl-chip tl-chip-sun">4 px</span></div>
            </div>
          </div>
          <div className="bg-c-gap" aria-hidden="true"><span>16 px</span></div>
          <div className="bg-c-panel bg-c-blush"><span className="bg-c-l">8 px</span></div>
        </div>
      </Part>

      <Part title="Shadows" note="Only for things that float.">
        <ul className="bg-shadows">
          <li><span style={{ boxShadow: "0 10px 30px rgba(30, 33, 32, .07)" }} /><b>App card</b></li>
          <li><span style={{ boxShadow: "0 10px 30px rgba(30, 33, 32, .12), 0 0 0 1px rgba(27, 26, 20, .1)" }} /><b>Website bar</b></li>
          <li><span style={{ boxShadow: "0 20px 40px rgba(30, 33, 32, .16), 0 0 0 1px rgba(27, 26, 20, .1)" }} /><b>Open menu</b></li>
        </ul>
      </Part>

      <Part title="Product screens" note="Flat panel, real screen, cropped by the edge.">
        <div className="bg-crops">
          <div style={{ background: "#FBF3BF" }}><BoardShot /></div>
          <div style={{ background: "#1E2120" }}><DashboardShot /></div>
        </div>
      </Part>

      <Part title="People" note="Small, round, beside the work.">
        <div className="bg-people">
          {["dana", "priya", "marco", "amara", "jun"].map((p) => <Img key={p} src={`/brand/people/${p}.jpg`} alt="" w={96} h={96} />)}
        </div>
      </Part>
    </Block>
  );
}

/* ───────── motion ───────── */

const TIMES: [string, number][] = [["Press and hover", 140], ["Menu", 200], ["Dialog", 280], ["Website bar", 320]];

export function Motion() {
  return (
    <Block id="motion" title="Motion" intro="Quick, with a soft landing.">
      <Part title="Signature reveal"><SignaturePlayer art={LOGO_ART} /><Tags items={["1.9 seconds", "Videos and talks", "New, made for this guide"]} /></Part>
      <Part title="Short reveal"><ShortPlayer art={{ ...LOGO_ART, letters: [] }} /><Tags items={["0.6 seconds", "Small places", "New, made for this guide"]} /></Part>
      <Part title="Keni AI’s mark"><KeniMotion /><Tags items={["In the app today"]} /></Part>
      <Part title="Timing">
        <div className="bg-timing">
          <ul>{TIMES.map(([n, ms]) => <li key={n}><b>{n}</b><i style={{ width: `${(ms / 320) * 100}%` }} /><span>{ms} ms</span></li>)}</ul>
          <figure>
            <svg viewBox="-6 -6 112 112" role="img" aria-label="The standard easing curve: fast out, soft landing"><path className="bg-ease-g" d="M0 0V100H100" /><path className="bg-ease" d="M0 100C20 20 30 0 100 0" /></svg>
            <figcaption><CopyValue value="cubic-bezier(.2, .8, .3, 1)" what="standard easing" /></figcaption>
          </figure>
        </div>
      </Part>
    </Block>
  );
}

/* ───────── applications ───────── */

type Pin = { x: number; y: number; text: string };
type App = { name: string; screen: ReactNode; fill: string; shape?: "phone" | "email" | "form"; fromEnd?: boolean; pins: Pin[] };

const APPS: App[] = [
  { name: "Home page", screen: <HomePageShot />, fill: "#EEF0EE", pins: [
    { x: 83, y: 3.7, text: "Yellow starts a sign-up" },
    { x: 47, y: 84, text: "Geist Light, 72 px" },
    { x: 71.5, y: 62, text: "A real screen, cropped" },
  ] },
  { name: "Home page on a phone", screen: <PhonePageShot />, fill: "#FBF3BF", shape: "phone", pins: [
    { x: 62, y: 5.2, text: "Mark alone" },
    { x: 90, y: 74, text: "Geist Light, 40 px" },
  ] },
  { name: "A board", screen: <BoardShot />, fill: "#F7E6DE", pins: [
    { x: 18.6, y: 58.3, text: "Ink shows where you are" },
    { x: 55.5, y: 37.4, text: "Color stays on labels and dates" },
    { x: 67.5, y: 4.3, text: "Yellow means Keni AI" },
  ] },
  { name: "Dark theme", screen: <BoardShot theme="dark" />, fill: "#1E2120", pins: [
    { x: 13.4, y: 4.9, text: "Mark unchanged" },
    { x: 93.6, y: 8.4, text: "Main button turns light" },
    { x: 55.5, y: 37.4, text: "Deep tints, light text" },
  ] },
  { name: "Keni AI", screen: <KeniShot />, fill: "#DCEDEF", fromEnd: true, pins: [
    { x: 78, y: 32.2, text: "Its own mark" },
    { x: 97.2, y: 38, text: "Nothing changes until Apply" },
  ] },
  { name: "Sign-in", screen: <SignInShot />, fill: "#EEF0EE", shape: "form", pins: [
    { x: 62, y: 7, text: "Mark and drawn name" },
    { x: 54.5, y: 19.6, text: "Geist Light title" },
    { x: 78.4, y: 81.2, text: "One Ink button" },
  ] },
  { name: "Email", screen: <EmailShot />, fill: "#E3E7E4", shape: "email", pins: [
    { x: 35.8, y: 8, text: "Full logo, yellow line" },
    { x: 61.9, y: 19.3, text: "System font" },
    { x: 40, y: 72.6, text: "One Ink button" },
  ] },
];

export function Applications() {
  return (
    <Block id="applications" title="Applications">
      <ol className="bg-apps">
        {APPS.map((a) => (
          <li key={a.name} data-shape={a.shape}>
            <figure>
              <Swipe className="bg-app-art" style={{ background: a.fill }} label={a.name} fromEnd={a.fromEnd}>
                <div className="bg-app-pic">
                  {a.screen}
                  {a.pins.map((p, i) => <span key={i} className="bg-pin" style={{ left: `${p.x}%`, top: `${p.y}%` }} aria-hidden="true">{i + 1}</span>)}
                </div>
              </Swipe>
              <figcaption>
                <h3 className="bg-h3">{a.name}</h3>
                <ol className="bg-pins">{a.pins.map((p) => <li key={p.text}>{p.text}</li>)}</ol>
              </figcaption>
            </figure>
          </li>
        ))}
      </ol>
    </Block>
  );
}
