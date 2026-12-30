/*
 * The sections of /brand. Facts come from the live site and app: sizes were measured in the browser,
 * colors are checked against the stylesheets by brand.test.ts, and screenshots (public/brand/guide)
 * show the app's sample data. Copy follows docs/site-brief.md.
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
import { ThemePanel } from "./ThemePanel";

/* ───────── pieces ───────── */

/** A plain image: the artwork must be served byte for byte, and the screenshots are already sized. */
export function Img({ src, alt, w, h, eager, ...rest }: { src: string; alt: string; w: number; h: number; eager?: boolean; className?: string; style?: CSSProperties }) {
  // eslint-disable-next-line @next/next/no-img-element
  return <img src={src} alt={alt} width={w} height={h} loading={eager ? undefined : "lazy"} decoding="async" {...rest} />;
}

function Block({ id, title, intro, children }: { id: string; title: string; intro: ReactNode; children: ReactNode }) {
  return (
    <section className="bg-section" aria-labelledby={id}>
      <div className="bg-head">
        <h2 id={id} tabIndex={-1} className="bg-h2">{title}</h2>
        <CopyLink id={id} label={title} />
      </div>
      <p className="bg-intro">{intro}</p>
      {children}
    </section>
  );
}

function Part({ title, note, children }: { title: string; note?: ReactNode; children: ReactNode }) {
  return (
    <div className="bg-part">
      <h3 className="bg-h3">{title}</h3>
      {note ? <p className="bg-note">{note}</p> : null}
      {children}
    </div>
  );
}

function Facts({ rows }: { rows: [string, ReactNode][] }) {
  return <dl className="bg-facts">{rows.map(([k, v]) => <div key={k}><dt>{k}</dt><dd>{v}</dd></div>)}</dl>;
}

/* ───────── overview ───────── */

export function Overview() {
  return (
    <Block id="overview" title="Overview" intro="Taskeni is task management for teams that work across development, design and marketing.">
      <p className="bg-statement">Taskeni shows your team where each piece of work stands: who’s on it, what’s next, and when it ships.</p>
      <Facts rows={[
        ["Taskeni", "The workspace. Boards open as Board, List, Table, Calendar or Timeline, five views of the same tasks."],
        ["Keni AI", "The assistant inside Taskeni. It answers from the work you can see and proposes changes. Nothing changes until you click Apply."],
        ["The apps", "Taskeni runs in the browser and in apps for Mac, iPhone and iPad."],
        ["The company", "Taskeni is operated by Space Cherries LLC."],
      ]} />
      <Part title="Writing the names">
        <Facts rows={[
          ["Taskeni", "One word with a capital T."],
          ["Keni AI", "Two words, with AI in capitals. The button that opens it says “Ask Keni AI”."],
          ["Views", "Board, List, Table, Calendar and Timeline take a capital when they name a view."],
          ["Plans", "Free, Pro and Business."],
          ["Addresses", "taskeni.app is the website and app.taskeni.app is the app, both in lowercase."],
          ["Headline", "“Task management for the whole team” is the home page headline. It is set as a headline and isn’t attached to the logo."],
        ]} />
      </Part>
    </Block>
  );
}

/* ───────── voice ───────── */

const SITE_LINES = [
  ["Task management for the whole team", "Home page headline"],
  ["Keni AI reads the board and asks before it acts", "Keni AI page"],
  ["Taskeni pricing: free for up to 10 members", "Pricing page"],
];
const APP_LINES = [
  ["None of your tasks is holding anyone up.", "Home, when nothing is waiting"],
  ["No tasks match. Clear the filters or add a task.", "A filtered board"],
  ["That invitation is no longer valid. Ask the workspace owner to send a new one.", "Sign-up, with an old invite"],
];

export function Voice() {
  return (
    <Block id="voice" title="Voice" intro="Taskeni sounds plain, calm and specific. Sentences are short, and they say what something does.">
      <div className="bg-lines">
        <div>
          <h3 className="bg-h3">On the website</h3>
          <p className="bg-note">States one fact about the product.</p>
          <ul>{SITE_LINES.map(([t, w]) => <li key={t}><q>{t}</q><span>{w}</span></li>)}</ul>
        </div>
        <div>
          <h3 className="bg-h3">In the app</h3>
          <p className="bg-note">Says what happened, then what to do next.</p>
          <ul>{APP_LINES.map(([t, w]) => <li key={t}><q>{t}</q><span>{w}</span></li>)}</ul>
        </div>
      </div>
      <Part title="Button labels" note="Each one starts with a verb. These are labels in use today.">
        <div className="bg-buttons">
          <span className="tl-btn tl-btn-sun">Start free</span>
          <span className="tl-btn tl-btn-soft">Sign in</span>
          <span className="tl-btn tl-btn-ink"><Icon name="plus" size={15} />Add a task</span>
          <span className="tl-btn tl-btn-sun"><Icon name="keni-ai" size={18} />Ask Keni AI</span>
          <span className="tl-btn tl-btn-sun"><Icon name="keni-ai" size={18} />Catch me up</span>
          <span className="tl-btn tl-btn-ink"><Icon name="check" size={15} />Mark done</span>
        </div>
      </Part>
      <Part title="Writing rules">
        <Facts rows={[
          ["Spelling", "American English."],
          ["Headings", "Sentence case."],
          ["Numbers", "Digits from 10 up."],
          ["Claims", "Only what the product can show. No invented testimonials, ratings or user counts."],
          ["Other tools", "Fair and factual, with a date and a source. Say where they are stronger."],
          ["Words to leave out", "Revolutionary, seamless, supercharge, unlock, game-changer, effortless, blazing, cutting-edge, robust, leverage, empower, delightful."],
        ]} />
      </Part>
    </Block>
  );
}

/* ───────── logo ───────── */

const VERSIONS = [
  { name: "Full logo", file: "/brand/taskeni-logo.svg", w: 1884, h: 512, cls: "bg-v-full", use: "Email, app onboarding and the Mac installer, where it introduces Taskeni." },
  { name: "Mark", file: "/brand/taskeni-mark.svg", w: 512, h: 512, cls: "bg-v-mark", use: "Website header, app sidebar, browser tab and app icons, where the name is already close by." },
  { name: "Wordmark", file: "/brand/taskeni-wordmark.svg", w: 1294, h: 301, cls: "bg-v-word", use: "The website footer, on Yellow. The mark’s tile is the same yellow and would disappear there." },
];

const PLACES = [
  { src: "/brand/guide/logo-header.webp", name: "Website header", text: "Mark at 26 px, a 9 px gap, then the name typed in Geist Medium at 20 px." },
  { src: "/brand/guide/logo-phone.webp", name: "Website header on a phone", text: "Mark alone at 26 px, centered in a bar 56 px high." },
  { src: "/brand/guide/logo-sidebar.webp", name: "App sidebar", text: "Mark at 26 px, a 9 px gap, then the name in Geist Medium at 19 px." },
  { src: "/brand/guide/logo-sidebar-dark.webp", name: "App sidebar, dark theme", text: "The mark keeps its colors. The typed name turns light." },
  { src: "/brand/guide/logo-signin.webp", name: "Sign-in", text: "Mark at 32 px, a 6 px gap, wordmark 81 by 19 px." },
  { src: "/brand/guide/logo-signin-dark.webp", name: "Sign-in, dark theme", text: "The wordmark takes the light text color, #EEF2EF. The mark stays the same." },
  { src: "/brand/guide/logo-email.webp", name: "Email header", text: "Full logo at 110 by 30 px, on white above a yellow line." },
];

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
  const d = { size: 34, tick: 9 };
  return (
    <svg className="bg-diagram" viewBox="-20 -84 552 690" role="img" aria-label="The Taskeni mark with measurements A to F, listed beside it">
      <image href="/brand/taskeni-mark.svg" width="512" height="512" />
      <Dim x1={0} y1={-28} x2={117.16} y2={-28} label="B" lx={48} ly={-44} {...d} />
      <Dim x1={0} y1={548} x2={512} y2={548} label="A" lx={246} ly={590} {...d} />
      <Dim x1={76} y1={331.27} x2={76} y2={395.12} label="C" lx={40} ly={375} {...d} />
      <Dim x1={440} y1={115.7} x2={440} y2={223.48} label="D" lx={456} ly={182} {...d} />
      <Dim x1={0} y1={452} x2={101.05} y2={452} label="E" lx={112} ly={464} {...d} />
      <Dim x1={413.28} y1={64} x2={512} y2={64} label="F" lx={382} ly={76} {...d} />
      <line className="bg-guide" x1={101.05} x2={101.05} y1={400} y2={470} /><line className="bg-guide" x1={413.28} x2={413.28} y1={46} y2={110} />
      <line className="bg-guide" x1={418} x2={450} y1={115.7} y2={115.7} /><line className="bg-guide" x1={350} x2={450} y1={223.48} y2={223.48} />
    </svg>
  );
}

function LogoDiagram() {
  const d = { size: 78, tick: 20 };
  return (
    <svg className="bg-diagram" viewBox="-130 -150 2150 760" role="img" aria-label="The full Taskeni logo with measurements A to D, listed below">
      <rect className="bg-artboard" x="0" y="0" width="1884" height="512" />
      <image href="/brand/taskeni-logo.svg" width="1884" height="512" />
      <Dim x1={-50} y1={0} x2={-50} y2={512} label="A" lx={-128} ly={284} {...d} />
      <Dim x1={512} y1={-50} x2={590.2} y2={-50} label="B" lx={524} ly={-84} {...d} />
      <Dim x1={1930} y1={124.7} x2={1930} y2={400.7} label="C" lx={1960} ly={290} {...d} />
      <line className="bg-guide" x1={590.2} x2={590.2} y1={-50} y2={120} /><line className="bg-guide" x1={512} x2={512} y1={-50} y2={60} />
      <line className="bg-guide" x1={70} x2={1930} y1={400.7} y2={400.7} /><text className="bg-dim-t" x={1100} y={486} fontSize={78}>D</text>
    </svg>
  );
}

function Keys({ rows }: { rows: [string, string, ReactNode][] }) {
  return <dl className="bg-keys">{rows.map(([k, name, v]) => <div key={k}><dt><span>{k}</span>{name}</dt><dd>{v}</dd></div>)}</dl>;
}

const APP_ICONS = [
  { src: "/icons/icon-512.png", name: "Installed web app", text: "The mark as drawn, with clear corners.", s: 96 },
  { src: "/icons/apple-touch-icon.png", name: "iPhone and iPad home screen", text: "Yellow to every edge. The device rounds the corners.", s: 96, r: 21 },
  { src: "/icons/icon-maskable-512.png", name: "Adaptive icon", text: "Yellow to every edge, with a smaller stair so any mask shape clears it.", s: 96, r: 48 },
  { src: "/brand/taskeni-mark.svg", name: "Browser tab", text: "The mark file itself, drawn by the browser at about 16 px.", s: 16 },
  { src: "/icons/badge-96.png", name: "Notification badge", text: "The stair alone in one color, for the system to tint.", s: 32 },
];

export function Logo() {
  return (
    <Block id="logo" title="Logo" intro="The logo is a black stair on a yellow tile, followed by the name. The stair climbs from the bottom left to the top right.">
      <Part title="Versions" note="There is one drawing of each. The files below are the originals.">
        <ul className="bg-versions">
          {VERSIONS.map((v) => (
            <li key={v.name} className={v.cls}>
              <div className="bg-v-art"><Img src={v.file} alt={`Taskeni ${v.name.toLowerCase()}`} w={v.w} h={v.h} /></div>
              <div className="bg-v-text">
                <h4 className="bg-h4">{v.name}</h4>
                <p>{v.use}</p>
                <a className="bg-dl" href={v.file} download><Icon name="download" size={15} />Download SVG</a>
              </div>
            </li>
          ))}
        </ul>
      </Part>

      <Part title="How the mark is built" note="The stair is one line of constant width with four square turns. Turn the mark half way round and the stair reads the same.">
        <div className="bg-build">
          <div className="bg-paper"><MarkDiagram /></div>
          <Keys rows={[
            ["A", "Tile", "512 units square. The other sizes are shares of this."],
            ["B", "Corner radius", "117.2 units, 22.9%"],
            ["C", "Stair width", "63.9 units, 12.5%, or one eighth of the tile"],
            ["D", "Height of a step", "107.8 units, 21.1%"],
            ["E", "Left of the stair", "101.1 units, 19.7%"],
            ["F", "Right of the stair", "98.7 units, 19.3%"],
          ]} />
        </div>
      </Part>

      <Part title="Spacing in the full logo" note="The dashed line is the edge of the file. The tile touches it on three sides, so the file has no margin of its own. Any space you see around the logo on a page comes from the layout.">
        <div className="bg-paper bg-paper-wide"><LogoDiagram /></div>
        <Keys rows={[
          ["A", "Tile height", "512 units. The whole logo is 3.68 times as wide as it is high."],
          ["B", "Tile to T", "78.2 units, 15.3% of the tile"],
          ["C", "Capital T", "276 units high, 53.9% of the tile"],
          ["D", "Baseline", "The letters stand 5.5 units below the foot of the stair, so the two read as level."],
        ]} />
      </Part>

      <Part title="At real size" note="Cut from the live site, app and email, shown at the size people see them.">
        <ul className="bg-places">
          {PLACES.map((p) => (
            <li key={p.src}>
              <div className="bg-place"><Img src={p.src} alt={`${p.name}, at real size`} w={360} h={120} /></div>
              <h4 className="bg-h4">{p.name}</h4>
              <p>{p.text}</p>
            </li>
          ))}
        </ul>
        <p className="bg-aside">In the header and sidebar the name is interface text in Geist. Email and the Mac installer use the full logo file, where the letters are drawn.</p>
      </Part>

      <Part title="App icons">
        <ul className="bg-icons-row">
          {APP_ICONS.map((i) => (
            <li key={i.name}>
              <span className="bg-icon-box"><Img src={i.src} alt="" w={i.s} h={i.s} style={{ width: i.s, height: i.s, borderRadius: i.r }} /></span>
              <h4 className="bg-h4">{i.name}</h4>
              <p>{i.text}</p>
            </li>
          ))}
        </ul>
      </Part>

      <Part title="Keni AI’s mark" note="Keni AI has its own mark: a short yellow stair with three rising squares on a black tile. It stands for the assistant. The Taskeni mark stands for the product.">
        <div className="bg-kenimark">
          <Img src="/brand/keni-ai-mark.svg" alt="Keni AI mark" w={512} h={512} style={{ width: 132, height: 132 }} />
          <div className="bg-kenimark-use">
            <span className="tl-btn tl-btn-sun"><Icon name="keni-ai" size={18} />Ask Keni AI</span>
            <p>In the app it sits on the yellow button and at the top of the Keni AI panel. On Yellow, its black tile keeps it separate from the button.</p>
            <a className="bg-dl" href="/brand/keni-ai-mark.svg" download><Icon name="download" size={15} />Download SVG</a>
          </div>
        </div>
      </Part>
    </Block>
  );
}

/* ───────── colors ───────── */

export function Colors() {
  return (
    <Block id="colors" title="Colors" intro="Yellow stands out because almost everything around it is sage, white or ink. Select any value to copy it.">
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
      <p className="bg-aside">The logo files use pure black, #000000, for the stair and letters. Text and buttons use Ink.</p>

      <Part title="Supporting colors" note="Flat fills for panels and surfaces. The website’s panels don’t use gradients.">
        <ul className="bg-rows">
          {SUPPORT_COLORS.map((c) => (
            <li key={c.name}>
              <span className="bg-chip-lg" style={{ background: c.hex }} />
              <span className="bg-rows-t"><b>{c.name}</b><span>{c.role}</span></span>
              <span className="bg-rows-v"><CopyValue value={c.hex} what={`${c.name} HEX`} /><CopyValue value={rgb(c.hex)} what={`${c.name} RGB`} /></span>
            </li>
          ))}
        </ul>
      </Part>

      <Part title="Together" note="Pairs in use, with their contrast. WCAG AA asks for 4.5:1 for body text and 3:1 for large text.">
        <ul className="bg-pairs">
          {CONTRAST_PAIRS.map((p) => (
            <li key={p.where}>
              <div style={{ background: p.bg, color: p.fg }}>{p.sample}</div>
              <span><b>{p.where}</b><span>{ratioText(p.fg, p.bg)}</span></span>
            </li>
          ))}
        </ul>
      </Part>

      <Part title="App themes and status colors" note="The app has a light and a dark theme. The website is light only. Status colors tell people something about their work, so keep them out of decoration.">
        <ThemePanel />
      </Part>

      <Part title="Chart and board colors" note="Charts use six soft colors. Each board gets a tile in one of 20 pastels, all worked out from Yellow at the same lightness. Hues close to Yellow are left out, so a board never looks like a button.">
        <ul className="bg-chart" aria-label="Chart colors">
          {CHART_COLORS.map((c) => <li key={c.name}><span style={{ background: c.hex }} /><b>{c.name}</b><CopyValue value={c.hex} what={`${c.name} HEX`} /></li>)}
        </ul>
        <ul className="bg-boards" aria-label="Board colors">
          {BOARD_COLORS.map((c) => <li key={c.key} style={{ background: c.hex }}><span>{c.name}</span></li>)}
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

export function Typography() {
  return (
    <Block id="typography" title="Typography" intro="Taskeni uses one typeface, Geist. Large type is light and tightly spaced. Small type is regular or medium.">
      <div className="bg-geist">
        <p aria-hidden="true">Geist</p>
        <ul>
          {([[300, "Light", "Titles, headlines and big numbers"], [400, "Regular", "Body text"], [500, "Medium", "Buttons, labels and emphasis"]] as const).map(([w, n, u]) => (
            <li key={w}><span style={{ fontWeight: w }}>{n} {w}</span><span>{u}</span></li>
          ))}
        </ul>
      </div>
      <p className="bg-aside">Nothing in the interface goes heavier than SemiBold 600, which is kept for a few small labels. Geist is open source under the SIL Open Font License. <a href="https://vercel.com/font">Get Geist from Vercel</a>.</p>
      <Part title="Website" note="The measurements under each line are read from your screen, so they change with the window.">
        <Specimens rows={SITE_TYPE} />
      </Part>
      <Part title="App" note="The app is denser. It uses the same light titles at smaller sizes.">
        <Specimens rows={APP_TYPE} />
      </Part>
      <Part title="Where Geist steps aside">
        <Facts rows={[
          ["iPhone, iPad and Mac apps", "Controls, labels and body text use Apple’s system font. Page titles, task names and big numbers use Geist."],
          ["Email", "The reader’s system font."],
          ["Fallback on the web", "The system interface font, then any sans-serif."],
          ["Code on the website", "Geist Mono."],
        ]} />
      </Part>
    </Block>
  );
}

/* ───────── visual language ───────── */

const ICON_SET: [string, string][] = [["house", "Home"], ["circle-check", "My tasks"], ["inbox", "Inbox"], ["columns-3", "Board"], ["list", "List"], ["table-2", "Table"], ["calendar-days", "Calendar"], ["flag", "Priority"], ["users", "Members"], ["message-square", "Comments"], ["paperclip", "Files"], ["repeat", "Repeats"]];

export function VisualLanguage() {
  return (
    <Block id="visual-language" title="Visual language" intro="Flat panels, small corners and thin icons. The product is the picture.">
      <Part title="Icons" note="Lucide icons, drawn on a 24-unit grid with a 1.5-unit line and round ends. The line scales with the icon. The small arrows in the website’s menus use a 2-unit line.">
        <div className="bg-iconry">
          <div className="bg-paper">
            <svg viewBox="-1 -1 26 26" className="bg-icon-grid" role="img" aria-label="The calendar icon on its 24-unit grid">
              {Array.from({ length: 25 }, (_, i) => <g key={i} className={i % 12 ? undefined : "bg-major"}><line x1={i} x2={i} y1={0} y2={24} /><line y1={i} y2={i} x1={0} x2={24} /></g>)}
              <svg width="24" height="24"><Icon name="calendar-days" size={24} color="#1E2120" /></svg>
            </svg>
          </div>
          <ul>{ICON_SET.map(([n, l]) => <li key={n}><Icon name={n} size={20} />{l}</li>)}</ul>
        </div>
      </Part>

      <Part title="Corners and spacing" note="The website’s largest corner is 8 px. Things inside a panel get a smaller one. Panels sit 16 px from the window and from each other, or 12 px on phones.">
        <div className="bg-corners">
          <div className="bg-c-panel"><span className="bg-c-l">Panel, 8 px</span>
            <div className="bg-c-card"><span className="bg-c-l">Product screen, 6 px</span>
              <div className="bg-c-row"><span className="tl-btn tl-btn-ink">Button, 6 px</span><span className="tl-chip tl-chip-sun">Chip, 4 px</span></div>
            </div>
          </div>
          <div className="bg-c-gap" aria-hidden="true"><span>16 px</span></div>
          <div className="bg-c-panel bg-c-blush"><span className="bg-c-l">Panel, 8 px</span></div>
        </div>
      </Part>

      <Part title="Shadows" note="Website panels are told apart by color and have no shadow. Shadows are for things that float.">
        <ul className="bg-shadows">
          <li><span style={{ boxShadow: "0 10px 30px rgba(30, 33, 32, .07)" }} /><b>Card in the app</b><code>0 10px 30px, Ink at 7%</code></li>
          <li><span style={{ boxShadow: "0 10px 30px rgba(30, 33, 32, .12), 0 0 0 1px rgba(27, 26, 20, .1)" }} /><b>Floating website bar</b><code>0 10px 30px, Ink at 12%, with a hairline</code></li>
          <li><span style={{ boxShadow: "0 20px 40px rgba(30, 33, 32, .16), 0 0 0 1px rgba(27, 26, 20, .1)" }} /><b>Open menu</b><code>0 20px 40px, Ink at 16%, with a hairline</code></li>
        </ul>
      </Part>

      <Part title="Product screens" note="The website’s main images are real Taskeni screens filled with sample work. They sit on a flat panel and run off its edge, so the crop keeps the interface readable.">
        <div className="bg-crops">
          <div style={{ background: "#FBF3BF" }}><Img src="/brand/guide/board.webp" alt="A Taskeni board cropped by a soft yellow panel" w={1920} h={1200} /></div>
          <div style={{ background: "#1E2120" }}><Img src="/brand/guide/dashboard.webp" alt="Taskeni’s Home screen cropped by an ink panel" w={1920} h={1200} /></div>
        </div>
      </Part>

      <Part title="People" note="Photos appear only as small headshots beside work, cropped to a circle. In screenshots they are stock photos with made-up names.">
        <div className="bg-people">
          {["dana", "priya", "marco", "amara", "jun"].map((p) => <Img key={p} src={`/brand/people/${p}.jpg`} alt="" w={56} h={56} />)}
        </div>
      </Part>
    </Block>
  );
}

/* ───────── motion ───────── */

export function Motion() {
  return (
    <Block id="motion" title="Motion" intro="Movement in Taskeni is quick and lands softly. It confirms an action and gets out of the way.">
      <Part title="Signature reveal" note={<>The line climbs the stair one step at a time, then the letters rise onto the same baseline. It ends on the logo file exactly as drawn.</>}>
        <SignaturePlayer art={LOGO_ART} />
        <Facts rows={[
          ["Use it for", "The start of a video, a launch page or the opening slide of a talk."],
          ["Length", "1.9 seconds, played once."],
          ["Status", "New, made for this guide. The product doesn’t use it yet."],
        ]} />
      </Part>
      <Part title="Short reveal" note="The same climb in one pass, for the mark alone. The tile is there from the first frame, so small sizes stay readable.">
        <ShortPlayer art={LOGO_ART} />
        <Facts rows={[
          ["Use it for", "Small places, such as the corner of a screen recording or the end of a short clip."],
          ["Length", "0.6 seconds, played once."],
          ["Status", "New, made for this guide. The product doesn’t use it yet."],
        ]} />
      </Part>
      <Part title="Keni AI’s mark" note="This one is already in the app, and it plays here with the app’s own timing. The mark shows what Keni AI is doing. It is the one playful piece: its squares overshoot a little before they settle.">
        <KeniMotion />
      </Part>
      <Part title="Timing in the product">
        <Facts rows={[
          ["Hover and press", "140 ms in the app, 160 ms on the website"],
          ["Menus and small panels", "140 to 200 ms"],
          ["Dialogs and sheets", "280 ms, moving up 8 px into place"],
          ["Website header", "320 ms, as the bar turns into a floating pill"],
          ["Easing", <CopyValue key="e" value="cubic-bezier(.2, .8, .3, 1)" what="standard easing" />],
          ["Less motion", "When a device asks for less motion, app transitions drop to zero and this page’s logos stay still until someone presses Play."],
        ]} />
      </Part>
    </Block>
  );
}

/* ───────── applications ───────── */

type Pin = { x: number; y: number; text: string };
type App = { name: string; where: string; src: string; w: number; h: number; alt: string; fill: string; shape?: "phone" | "email"; pins: Pin[] };

const APPS: App[] = [
  { name: "Home page", where: "Website, desktop", src: "/brand/guide/home.webp", w: 1920, h: 1200, fill: "#EEF0EE", alt: "Taskeni’s home page: a dark panel with the headline, a phone and a board", pins: [
    { x: 83, y: 3.7, text: "Yellow marks the one button that starts a sign-up." },
    { x: 47, y: 84, text: "The headline is Geist Light at 72 px, white on Ink, over two lines." },
    { x: 71.5, y: 62, text: "A real board fills the panel and runs off its edge." },
  ] },
  { name: "Home page on a phone", where: "Website, 390 px wide", src: "/brand/guide/phone.webp", w: 860, h: 1861, fill: "#FBF3BF", shape: "phone", alt: "Taskeni’s home page on a phone", pins: [
    { x: 62, y: 4.6, text: "The mark stands alone when there’s no room for the name." },
    { x: 90, y: 69, text: "The same headline at 40 px, still over two lines." },
  ] },
  { name: "A board", where: "App, light theme", src: "/brand/guide/board.webp", w: 1920, h: 1200, fill: "#F7E6DE", alt: "A content calendar board in Taskeni", pins: [
    { x: 18.6, y: 58.3, text: "Ink fills the page you’re on." },
    { x: 55.5, y: 37.4, text: "Color belongs to labels, dates and board tiles. Surfaces stay sage and white." },
    { x: 67.5, y: 4.3, text: "Taskeni yellow is kept for the logo and Keni AI, so both are easy to find." },
  ] },
  { name: "The same board in the dark", where: "App, dark theme", src: "/brand/guide/dark.webp", w: 1920, h: 1200, fill: "#1E2120", alt: "The same board in Taskeni’s dark theme", pins: [
    { x: 13.4, y: 4.9, text: "The mark and the yellow button don’t change." },
    { x: 93.6, y: 8.4, text: "The main button turns from Ink to near-white." },
    { x: 55.5, y: 37.4, text: "Labels become deep tints with light text." },
  ] },
  { name: "Keni AI", where: "App, assistant panel", src: "/brand/guide/keni.webp", w: 1920, h: 1200, fill: "#DCEDEF", alt: "The Keni AI panel open beside a board", pins: [
    { x: 78, y: 32.2, text: "Keni AI’s mark leads its own panel." },
    { x: 97.2, y: 38, text: "The first message says what it can do, and that nothing changes until you click Apply." },
  ] },
  { name: "Sign-in", where: "App, light theme", src: "/brand/guide/signin.webp", w: 1440, h: 1400, fill: "#EEF0EE", alt: "Taskeni’s sign-in page", pins: [
    { x: 62, y: 7, text: "Mark and wordmark together introduce the product before the form." },
    { x: 54.5, y: 19.6, text: "The title is Geist Light, like every page title." },
    { x: 78.4, y: 81.2, text: "One Ink button finishes the job." },
  ] },
  { name: "Email", where: "Daily digest", src: "/brand/guide/email.webp", w: 1140, h: 1500, fill: "#E3E7E4", shape: "email", alt: "A Taskeni daily digest email", pins: [
    { x: 38, y: 7.3, text: "The full logo sits on white above a yellow line." },
    { x: 60, y: 17.5, text: "Text is in the reader’s system font." },
    { x: 38, y: 71, text: "One Ink button opens the app." },
  ] },
];

export function Applications() {
  return (
    <Block id="applications" title="Applications" intro="How the pieces work together in things people already see. Every example is real and shows sample data.">
      <ol className="bg-apps">
        {APPS.map((a) => (
          <li key={a.name} data-shape={a.shape}>
            <figure>
              <div className="bg-app-art" style={{ background: a.fill }}>
                <div className="bg-app-pic">
                  <Img src={a.src} alt={a.alt} w={a.w} h={a.h} />
                  {a.pins.map((p, i) => <span key={i} className="bg-pin" style={{ left: `${p.x}%`, top: `${p.y}%` }} aria-hidden="true">{i + 1}</span>)}
                </div>
              </div>
              <figcaption>
                <h3 className="bg-h3">{a.name}</h3>
                <p className="bg-note">{a.where}</p>
                <ol className="bg-pins">{a.pins.map((p) => <li key={p.text}>{p.text}</li>)}</ol>
              </figcaption>
            </figure>
          </li>
        ))}
      </ol>
    </Block>
  );
}
