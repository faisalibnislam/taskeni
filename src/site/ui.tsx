/*
 * Building blocks for the marketing site. Type comes from the app's roles (see T and the .site-h1,
 * .site-h2, .site-lead classes in site.css); surfaces are told apart by background, never by outline
 * rings; corners stay at 8px or below. Server components unless noted.
 */
import type { CSSProperties, ReactNode } from "react";
import { ICONS } from "@/ds/icon/Icon.jsx";
import { parseMarkdown } from "@/shared/markdown.jsx";
import { APP_STORE_URL, TESTFLIGHT_URL } from "./apps";

export const APP_URL = "https://app.taskeni.app";
export const SITE_URL = "https://taskeni.app";
export const SIGNUP = `${APP_URL}/signup`;
export const SIGNIN = `${APP_URL}/signin`;
export const SUPPORT_EMAIL = "support@taskeni.app";
/**
 * The iPhone and iPad app's links live in ./apps.ts with every other app's (APP_STORE_URL, then
 * TESTFLIGHT_URL for the public beta). Empty until public: iPhone and iPad buttons then point at
 * /download#ios, and the site says the app is coming soon.
 */
export { APP_STORE_URL };
/** Where the iPhone and iPad buttons go: the App Store page, else the public beta, else the download page. */
export const IOS_HREF = APP_STORE_URL || TESTFLIGHT_URL || "/download#ios";
/** True once the App Store link is filled in. */
export const IOS_ON_APP_STORE = APP_STORE_URL !== "";
/** People can get the iPhone and iPad app (App Store or the public TestFlight beta); until then the site says "coming soon". */
export const IOS_LIVE = APP_STORE_URL !== "" || TESTFLIGHT_URL !== "";

/* Lucide (ISC) icons the app's set doesn't carry. */
const EXTRA: Record<string, string> = {
  "chart-column": '<path d="M3 3v16a2 2 0 0 0 2 2h16"></path><path d="M18 17V9"></path><path d="M13 17V5"></path><path d="M8 17v-3"></path>',
  "share-2": '<circle cx="18" cy="5" r="3"></circle><circle cx="6" cy="12" r="3"></circle><circle cx="18" cy="19" r="3"></circle><line x1="8.59" x2="15.42" y1="13.51" y2="17.49"></line><line x1="15.41" x2="8.59" y1="6.51" y2="10.49"></line>',
  smartphone: '<rect width="14" height="20" x="5" y="2" rx="2" ry="2"></rect><path d="M12 18h.01"></path>',
  tablet: '<rect width="16" height="20" x="4" y="2" rx="2" ry="2"></rect><line x1="12" x2="12.01" y1="18" y2="18"></line>',
  monitor: '<rect width="20" height="14" x="2" y="3" rx="2"></rect><line x1="8" x2="16" y1="21" y2="21"></line><line x1="12" x2="12" y1="17" y2="21"></line>',
  plug: '<path d="M12 22v-5"></path><path d="M9 8V2"></path><path d="M15 8V2"></path><path d="M18 8v5a4 4 0 0 1-4 4h-4a4 4 0 0 1-4-4V8Z"></path>',
  "book-open": '<path d="M12 7v14"></path><path d="M3 18a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1h5a4 4 0 0 1 4 4 4 4 0 0 1 4-4h5a1 1 0 0 1 1 1v13a1 1 0 0 1-1 1h-6a3 3 0 0 0-3 3 3 3 0 0 0-3-3z"></path>',
  shield: '<path d="M20 13c0 5-3.5 7.5-7.66 8.95a1 1 0 0 1-.67-.01C7.5 20.5 4 18 4 13V6a1 1 0 0 1 1-1c2 0 4.5-1.2 6.24-2.72a1.17 1.17 0 0 1 1.52 0C14.51 3.81 17 5 19 5a1 1 0 0 1 1 1z"></path>',
  globe: '<circle cx="12" cy="12" r="10"></circle><path d="M12 2a14.5 14.5 0 0 0 0 20 14.5 14.5 0 0 0 0-20"></path><path d="M2 12h20"></path>',
  menu: '<line x1="4" x2="20" y1="12" y2="12"></line><line x1="4" x2="20" y1="6" y2="6"></line><line x1="4" x2="20" y1="18" y2="18"></line>',
  "external-link": '<path d="M15 3h6v6"></path><path d="M10 14 21 3"></path><path d="M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6"></path>',
  "circle-help": '<circle cx="12" cy="12" r="10"></circle><path d="M9.09 9a3 3 0 0 1 5.83 1c0 2-3 3-3 3"></path><path d="M12 17h.01"></path>',
  bot: '<path d="M12 8V4H8"></path><rect width="16" height="12" x="4" y="8" rx="2"></rect><path d="M2 14h2"></path><path d="M20 14h2"></path><path d="M15 13v2"></path><path d="M9 13v2"></path>',
  rocket: '<path d="M4.5 16.5c-1.5 1.26-2 5-2 5s3.74-.5 5-2c.71-.84.7-2.13-.09-2.91a2.18 2.18 0 0 0-2.91-.09z"></path><path d="m12 15-3-3a22 22 0 0 1 2-3.95A12.88 12.88 0 0 1 22 2c0 2.72-.78 7.5-6 11a22.35 22.35 0 0 1-4 2z"></path><path d="M9 12H4s.55-3.03 2-4c1.62-1.08 5 0 5 0"></path><path d="M12 15v5s3.03-.55 4-2c1.08-1.62 0-5 0-5"></path>',
  "credit-card": '<rect width="20" height="14" x="2" y="5" rx="2"></rect><line x1="2" x2="22" y1="10" y2="10"></line>',
  code: '<path d="m16 18 6-6-6-6"></path><path d="m8 6-6 6 6 6"></path>',
  "rotate-ccw": '<path d="M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8"></path><path d="M3 3v5h5"></path>',
  wifi: '<path d="M12 20h.01"></path><path d="M2 8.82a15 15 0 0 1 20 0"></path><path d="M5 12.859a10 10 0 0 1 14 0"></path><path d="M8.5 16.429a5 5 0 0 1 7 0"></path>',
  "battery-full": '<rect width="16" height="10" x="2" y="7" rx="2" ry="2"></rect><line x1="22" x2="22" y1="11" y2="13"></line><line x1="6" x2="6" y1="11" y2="13"></line><line x1="10" x2="10" y1="11" y2="13"></line><line x1="14" x2="14" y1="11" y2="13"></line>',
  "arrow-up": '<path d="m5 12 7-7 7 7"></path><path d="M12 19V5"></path>',
  filter: '<path d="M10 20a1 1 0 0 0 .553.895l2 1A1 1 0 0 0 14 21v-7a2 2 0 0 1 .517-1.341L21.74 4.67A1 1 0 0 0 21 3H3a1 1 0 0 0-.742 1.67l7.225 7.989A2 2 0 0 1 10 14z"></path>',
  palette: '<circle cx="13.5" cy="6.5" r=".5" fill="currentColor"></circle><circle cx="17.5" cy="10.5" r=".5" fill="currentColor"></circle><circle cx="8.5" cy="7.5" r=".5" fill="currentColor"></circle><circle cx="6.5" cy="12.5" r=".5" fill="currentColor"></circle><path d="M12 2C6.5 2 2 6.5 2 12s4.5 10 10 10c.926 0 1.648-.746 1.648-1.688 0-.437-.18-.835-.437-1.125-.29-.289-.438-.652-.438-1.125a1.64 1.64 0 0 1 1.668-1.668h1.996c3.051 0 5.555-2.503 5.555-5.554C21.965 6.012 17.461 2 12 2z"></path>',
  megaphone: '<path d="m3 11 18-5v12L3 14v-3z"></path><path d="M11.6 16.8a3 3 0 1 1-5.8-1.6"></path>',
  briefcase: '<path d="M16 20V4a2 2 0 0 0-2-2h-4a2 2 0 0 0-2 2v16"></path><rect width="20" height="14" x="2" y="6" rx="2"></rect>',
};

export function Icon({ name, size = 16, color = "currentColor", strokeWidth = 1.5, style }: { name: string; size?: number; color?: string; strokeWidth?: number; style?: CSSProperties }) {
  const d = EXTRA[name] ?? (ICONS as Record<string, string>)[name] ?? (ICONS as Record<string, string>)["circle"];
  return (
    <svg xmlns="http://www.w3.org/2000/svg" width={size} height={size} viewBox="0 0 24 24" fill="none" stroke={color} strokeWidth={strokeWidth} strokeLinecap="round" strokeLinejoin="round"
      style={{ flex: "0 0 auto", display: "block", ...style }} aria-hidden dangerouslySetInnerHTML={{ __html: d }} />
  );
}

/* Type from the app's roles (src/styles/tokens/typography.css, src/styles/skin.css). */
export const T = {
  h1: { margin: 0, font: "var(--type-display)", letterSpacing: "var(--tracking-display)", textWrap: "balance" } as CSSProperties,
  h2: { margin: 0, font: "var(--type-title-xl)", letterSpacing: "var(--tracking-display)", textWrap: "balance" } as CSSProperties,
  h3: { margin: 0, font: "var(--type-h4)" } as CSSProperties,
  lead: { margin: 0, font: "var(--weight-regular) var(--text-lg)/1.55 var(--font-core)", color: "var(--s-ink-2)", textWrap: "pretty" } as CSSProperties,
  body: { margin: 0, font: "var(--type-body)", color: "var(--s-ink-2)", textWrap: "pretty" } as CSSProperties,
  eyebrow: { font: "var(--type-section)", letterSpacing: "var(--tracking-section)", textTransform: "uppercase", color: "var(--s-ink-3)" } as CSSProperties,
  meta: { font: "var(--type-meta)", color: "var(--s-ink-3)" } as CSSProperties,
};

export const FILLS = ["#F7E6DE", "#A9D0D4", "#B4D18E", "#F0CDBF"];

export function Eyebrow({ children, color }: { children: ReactNode; color?: string }) {
  return <div style={{ ...T.eyebrow, ...(color ? { color } : {}) }}>{children}</div>;
}

/** Used to draw a hairline between sections; the card layout separates sections with space, so it draws nothing. */
// eslint-disable-next-line @typescript-eslint/no-unused-vars
export function Divider(_props: { top?: number }) {
  return null;
}

export function ButtonLink({ href, children, tone = "dark", size, icon }: { href: string; children: ReactNode; tone?: "dark" | "light"; size?: "sm"; icon?: string }) {
  return (
    <a href={href} className={`site-btn site-btn-${tone}${size ? " site-btn-sm" : ""}`}>
      {children}
      {icon ? <Icon name={icon} size={size ? 14 : 16} color={tone === "dark" ? "var(--s-on-ink)" : "var(--s-ink)"} /> : null}
    </a>
  );
}

export function StartButtons({ align = "flex-start", secondary }: { align?: CSSProperties["justifyContent"]; secondary?: { href: string; label: string } }) {
  return (
    <div style={{ display: "flex", gap: 10, justifyContent: align, flexWrap: "wrap" }}>
      <ButtonLink href={SIGNUP} icon="arrow-right">Start free, no card needed</ButtonLink>
      {secondary ? <ButtonLink href={secondary.href} tone="light">{secondary.label}</ButtonLink> : <ButtonLink href={SIGNIN} tone="light">Sign in</ButtonLink>}
    </div>
  );
}

/** Top of every inner page: breadcrumbs, H1, intro, optional actions. `eyebrow` is accepted for
    older callers and not drawn: the site has no small labels above headings (owner, 2026-11-27). */
// eslint-disable-next-line @typescript-eslint/no-unused-vars
export function PageHeader({ crumbs, eyebrow, title, intro, actions, children }: { crumbs?: { href: string; label: string }[]; eyebrow?: string; title: ReactNode; intro?: ReactNode; actions?: ReactNode; children?: ReactNode }) {
  return (
    <header className="site-sec site-sec-head"><div className="site-sec-in" style={{ maxWidth: 1180 }}>
      {crumbs?.length ? <Breadcrumbs items={crumbs} /> : null}
      <h1 className="site-h1" style={{ marginTop: crumbs?.length ? 28 : 0 }}>{title}</h1>
      {intro ? <p className="site-lead" style={{ marginTop: 20 }}>{intro}</p> : null}
      {actions ? <div style={{ marginTop: 28 }}>{actions}</div> : null}
      {children}
    </div></header>
  );
}

export function Breadcrumbs({ items }: { items: { href: string; label: string }[] }) {
  return (
    <nav aria-label="Breadcrumb" style={{ font: "var(--type-meta)", color: "var(--s-ink-3)" }}>
      <ol style={{ listStyle: "none", margin: 0, padding: 0, display: "flex", flexWrap: "wrap", gap: 6 }}>
        {items.map((c, i) => (
          <li key={c.href} style={{ display: "flex", gap: 6 }}>
            {i ? <span aria-hidden>/</span> : null}
            {i === items.length - 1 ? <span aria-current="page">{c.label}</span> : <a className="site-muted-link" href={c.href}>{c.label}</a>}
          </li>
        ))}
      </ol>
    </nav>
  );
}

/** A section of an inner page: its own card on the grey frame. `style` keeps working for width and
    alignment (applied to the content); spacing comes from the card, so padding and margins are ignored. */
export function Section({ id, children, style, labelledBy }: { id?: string; children: ReactNode; style?: CSSProperties; labelledBy?: string }) {
  const { maxWidth = 1180, textAlign, scrollMarginTop, background, color } = style ?? {};
  return (
    <section id={id} aria-labelledby={labelledBy} className="site-sec" style={{ scrollMarginTop: scrollMarginTop ?? 96, background, color }}>
      <div className="site-sec-in" style={{ maxWidth, textAlign }}>{children}</div>
    </section>
  );
}

/** A section's heading and intro. `eyebrow` is accepted for older callers and not drawn. */
// eslint-disable-next-line @typescript-eslint/no-unused-vars
export function SectionHead({ eyebrow, title, intro, id, center }: { eyebrow?: string; title: ReactNode; intro?: ReactNode; id?: string; center?: boolean }) {
  return (
    <div style={{ maxWidth: center ? 720 : 680, margin: center ? "0 auto" : undefined, textAlign: center ? "center" : undefined }}>
      <h2 id={id} className="site-h2">{title}</h2>
      {intro ? <p className="site-lead" style={{ marginTop: 14 }}>{intro}</p> : null}
    </div>
  );
}

export function Faq({ items, title = "Common questions" }: { items: { q: string; a: string }[]; title?: string }) {
  if (!items.length) return null;
  return (
    <section aria-labelledby="faq-h" className="site-sec"><div className="site-sec-in site-faq" style={{ maxWidth: 1180 }}>
      <h2 id="faq-h" className="site-h2">{title}</h2>
      <div className="site-faq-list">
        {items.map((f) => (
          <details key={f.q} className="site-faq-item">
            <summary>{f.q}</summary>
            <div className="prose site-faq-a"><Markdown text={f.a} /></div>
          </details>
        ))}
      </div>
    </div></section>
  );
}

/** The closing call to action now lives in the footer (SiteFooter), so pages that still place it draw nothing. */
// eslint-disable-next-line @typescript-eslint/no-unused-vars
export function CtaBand(_props: { title?: string; body?: string }) {
  return null;
}

export function JsonLd({ data }: { data: object }) {
  // JSON.stringify output with "<" escaped can't close the script element.
  return <script type="application/ld+json" dangerouslySetInnerHTML={{ __html: JSON.stringify(data).replace(/</g, "\\u003c") }} />;
}

/** BreadcrumbList structured data for a page's trail (Home first, the page itself last). */
export function BreadcrumbLd({ items }: { items: { href: string; label: string }[] }) {
  return (
    <JsonLd data={{
      "@context": "https://schema.org",
      "@type": "BreadcrumbList",
      itemListElement: items.map((c, i) => ({ "@type": "ListItem", position: i + 1, name: c.label, item: SITE_URL + (c.href === "/" ? "" : c.href) })),
    }} />
  );
}

/* ───────── Markdown for articles (server-rendered, no raw HTML) ───────── */

type Inline = { type: string; value?: string; children?: Inline[]; href?: string; key?: string; name?: string };
type ListItem = { children: Inline[]; lists: Block[]; checked?: boolean | null };
type Block = { type: string; level?: number; children?: Inline[] | Block[]; items?: ListItem[]; value?: string; lang?: string; start?: number };

const ANCHOR = SITE_URL + "/__anchor__";
const slugify = (s: string) => s.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/(^-|-$)/g, "");
export const inlineText = (nodes: Inline[] = []): string => nodes.map((n) => (n.value ?? "") + (n.children ? inlineText(n.children) : "")).join("");

function renderInline(nodes: Inline[] = [], k = ""): ReactNode[] {
  return nodes.map((n, i) => {
    const key = k + i;
    switch (n.type) {
      case "text": return n.value;
      case "lineBreak": return <br key={key} />;
      case "code": return <code key={key}>{n.value}</code>;
      case "strong": return <strong key={key}>{renderInline(n.children, key + ".")}</strong>;
      case "em": return <em key={key}>{renderInline(n.children, key + ".")}</em>;
      case "strike": return <del key={key}>{renderInline(n.children, key + ".")}</del>;
      case "link": {
        // Internal links were made absolute for the parser (it only keeps absolute URLs); make them relative again.
        const raw = n.href ?? "#";
        const href = raw.startsWith(ANCHOR) ? raw.slice(ANCHOR.length) : raw.startsWith(SITE_URL + "/") ? raw.slice(SITE_URL.length) : raw === SITE_URL ? "/" : raw;
        const external = /^https?:/.test(href);
        return <a key={key} href={href} {...(external ? { rel: "noopener" } : {})}>{renderInline(n.children, key + ".")}</a>;
      }
      case "autolink": return <a key={key} href={n.href ?? n.value}>{n.value}</a>;
      case "taskKey": return <code key={key}>{n.key}</code>;
      case "mention": return <span key={key}>{n.value}</span>;
      default: return n.children ? renderInline(n.children, key + ".") : n.value ?? null;
    }
  });
}

function renderBlocks(blocks: Block[], k = ""): ReactNode[] {
  return blocks.map((b, i) => {
    const key = k + i;
    switch (b.type) {
      case "heading": {
        const text = inlineText(b.children as Inline[]);
        const H = b.level === 1 || b.level === 2 ? "h2" : "h3";
        return <H key={key} id={slugify(text)}>{renderInline(b.children as Inline[], key + ".")}</H>;
      }
      case "paragraph": return <p key={key}>{renderInline(b.children as Inline[], key + ".")}</p>;
      case "codeBlock": return <pre key={key}><code>{b.value}</code></pre>;
      case "blockquote": return <blockquote key={key}>{renderBlocks(b.children as Block[], key + ".")}</blockquote>;
      case "hr": return <hr key={key} />;
      case "bulletList":
        return <ul key={key}>{(b.items ?? []).map((it, j) => <li key={j}>{renderInline(it.children, `${key}.${j}.`)}{renderBlocks(it.lists ?? [], `${key}.${j}.l`)}</li>)}</ul>;
      case "orderedList":
        return <ol key={key} start={b.start}>{(b.items ?? []).map((it, j) => <li key={j}>{renderInline(it.children, `${key}.${j}.`)}{renderBlocks(it.lists ?? [], `${key}.${j}.l`)}</li>)}</ol>;
      default: return null;
    }
  });
}

/** Relative links ("/pricing", "#section") become absolute so the parser keeps them. */
const absolutize = (text: string) => text.replace(/\]\((\/[^)\s]*|#[^)\s]*)/g, (_, path: string) => "](" + (path.startsWith("#") ? ANCHOR : SITE_URL) + path);

export function Markdown({ text }: { text: string }) {
  return <>{renderBlocks(parseMarkdown(absolutize(text)) as Block[])}</>;
}

/** The ## headings of a Markdown document, for an "On this page" list. */
export function headingsOf(text: string) {
  return (parseMarkdown(absolutize(text)) as Block[]).filter((b) => b.type === "heading" && (b.level ?? 2) <= 2).map((b) => { const t = inlineText(b.children as Inline[]); return { id: slugify(t), text: t }; });
}

/** A page <title>: content that already names Taskeni is used as is (the layout template would add it twice). */
export function pageTitle(t: string) {
  return /\btaskeni\b/i.test(t) ? { absolute: t.replace(/\s*[|·–-]\s*Taskeni$/i, " · Taskeni") } : t;
}
