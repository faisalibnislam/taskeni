/*
 * A team page (/teams/<slug>) from src/site/content/teams/<slug>.ts: the hero with a coded app
 * screen and short proof points, sections with a screen beside them, the rest as tiles, questions
 * and related pages. Styles: ./pages.css.
 */
import type { FeaturePage } from "@/site/content/types";
import { FILLS, Icon, Markdown, Section, StartButtons } from "@/site/ui";
import { CrumbsLd, PageTop, Questions, Screen } from "./bits";

const mdOf = (s: FeaturePage["sections"][number]) => s.body + (s.bullets?.length ? "\n\n" + s.bullets.map((b) => `- ${b}`).join("\n") : "");

export function TeamPage({ page, all }: { page: FeaturePage; all: FeaturePage[] }) {
  const related = page.related.map((s) => all.find((p) => p.slug === s)).filter((p): p is FeaturePage => !!p);
  const crumbs = [{ href: "/", label: "Home" }, { href: "/teams", label: "Teams" }, { href: `/teams/${page.slug}`, label: page.nav }];
  const shown = page.sections.filter((s) => s.mock);
  const tiles = page.sections.filter((s) => !s.mock);
  return (
    <>
      <CrumbsLd crumbs={crumbs} />
      <PageTop crumbs={crumbs} title={page.h1} intro={page.intro}
        actions={<div className="mp-stack">
          <StartButtons secondary={{ href: "/pricing", label: "See pricing" }} />
          {page.plan ? <p className="mp-meta">{page.plan}</p> : null}
        </div>}
      >
        <Screen view={page.mock} label={`Taskeni for ${page.nav.toLowerCase()}`} />
        {page.highlights.length ? (
          <div className="mp-grid mp-grid-4">
            {page.highlights.map((h, i) => (
              <div key={h.title} className="mp-tile">
                <span className="mp-dot" style={{ background: FILLS[i % FILLS.length] }} aria-hidden />
                <h2 className="mp-h4">{h.title}</h2>
                <p className="mp-body">{h.body}</p>
              </div>
            ))}
          </div>
        ) : null}
      </PageTop>

      {shown.map((s, i) => (
        <Section key={s.title}>
          <div className="mp-split" data-flip={i % 2 ? "" : undefined}>
            <div>
              <h2 className="mp-h2">{s.title}</h2>
              <div className="mp-md" style={{ marginTop: 18, font: "var(--type-body)" }}><Markdown text={mdOf(s)} /></div>
            </div>
            <Screen view={s.mock ?? null} label={s.title} fill={FILLS[(i + 1) % FILLS.length]} />
          </div>
        </Section>
      ))}

      {tiles.length ? (
        <Section labelledBy="more-h">
          <h2 id="more-h" className="mp-h2">More for {page.nav.toLowerCase()}</h2>
          <div className="mp-grid mp-grid-2">
            {tiles.map((s) => (
              <div key={s.title} className="mp-tile">
                <h3 className="mp-h3">{s.title}</h3>
                <div className="mp-md" style={{ marginTop: 8 }}><Markdown text={mdOf(s)} /></div>
              </div>
            ))}
          </div>
        </Section>
      ) : null}

      <Questions items={page.faq} />

      {related.length ? (
        <Section labelledBy="rel-h">
          <h2 id="rel-h" className="mp-h2">Related</h2>
          <div className={related.length === 4 ? "mp-grid mp-grid-4" : "mp-grid"}>
            {related.map((r, i) => (
              <a key={r.slug} href={`${r.kind === "team" ? "/teams" : "/features"}/${r.slug}`} className="mp-tile">
                <span className="mp-mark" style={{ background: FILLS[i % FILLS.length] }}><Icon name={r.icon} size={16} color="#1E2120" /></span>
                <span className="mp-h4">{r.nav}</span>
                <span className="mp-body">{r.intro}</span>
              </a>
            ))}
          </div>
        </Section>
      ) : null}
    </>
  );
}

/** The /teams index: one tile per team page. */
export function TeamIndex({ pages }: { pages: FeaturePage[] }) {
  return (
    <div className="mp-grid mp-grid-2">
      {pages.map((p, i) => (
        <a key={p.slug} href={`/teams/${p.slug}`} className="mp-tile">
          <span className="mp-mark" style={{ background: FILLS[i % FILLS.length] }}><Icon name={p.icon} size={16} color="#1E2120" /></span>
          <h2 className="mp-h3">{p.nav}</h2>
          <span className="mp-body">{p.intro}</span>
          <span className="mp-meta" style={{ marginTop: 14, display: "inline-flex", alignItems: "center", gap: 6, color: "var(--s-ink)" }}>See how it works<Icon name="arrow-right" size={14} /></span>
        </a>
      ))}
    </div>
  );
}
