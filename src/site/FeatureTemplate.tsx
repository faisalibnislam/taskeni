import type { FeaturePage } from "./content/types";
import { AppMock } from "./AppMock";
import { FeatureShot } from "./FeatureShot";
import { TeamScreen } from "./landing/home/TeamScreen";
import { Faq, FILLS, Icon, JsonLd, Markdown, PageHeader, Section, SITE_URL, StartButtons } from "./ui";

/*
 * Feature and team pages (/features/<slug>, /teams/<slug>): a header card with the live app screen
 * and the short proof points, then one card per section (text beside a screen when it has one), the
 * workflow for team pages, the FAQ and related pages. Type uses the app's roles; surfaces differ by
 * background only. Styles: .ft-* in ./site.css.
 */

/** Bullets are one line of text with **bold** runs; render those as <strong>. */
export function inlineBold(text: string) {
  return text.split(/\*\*(.+?)\*\*/g).map((part, i) => (i % 2 ? <strong key={i}>{part}</strong> : part));
}

/** A static App Mock on a colour fill. Kept for older callers; the feature pages use the live screens. */
export function MockFrame({ view, bg = "#F7E6DE", alt }: { view: string; bg?: string; alt: string }) {
  return (
    <div className="ft-shot" style={{ marginTop: 0, background: bg }}>
      <div role="img" aria-label={alt} style={{ borderRadius: "var(--radius-card) var(--radius-card) 0 0", overflow: "hidden", background: "#EEF0EE", colorScheme: "light" }}>
        <AppMock view={view} chrome={view !== "task" && view !== "activity"} />
      </div>
    </div>
  );
}

function SectionBody({ body, bullets }: { body: string; bullets?: string[] }) {
  return (
    <>
      <div className="prose ft-prose"><Markdown text={body} /></div>
      {bullets?.length ? (
        <ul className="ft-ticks">
          {bullets.map((b) => <li key={b}><Icon name="check" size={16} /><span>{inlineBold(b)}</span></li>)}
        </ul>
      ) : null}
    </>
  );
}

export function FeatureTemplate({ page, all }: { page: FeaturePage; all: FeaturePage[] }) {
  const base = page.kind === "team" ? "/teams" : "/features";
  const related = page.related.map((s) => all.find((p) => p.slug === s)).filter((p): p is FeaturePage => !!p);
  const crumbs = [{ href: "/", label: "Home" }, { href: base, label: page.kind === "team" ? "Teams" : "Features" }, { href: `${base}/${page.slug}`, label: page.nav }];
  // Sections with a screen alternate sides and fill colours.
  const shotIndex = page.sections.map((s, i) => (s.mock ? page.sections.slice(0, i).filter((x) => x.mock).length : -1));
  return (
    <>
      <JsonLd data={{
        "@context": "https://schema.org",
        "@type": "BreadcrumbList",
        itemListElement: crumbs.map((c, i) => ({ "@type": "ListItem", position: i + 1, name: c.label, item: SITE_URL + (c.href === "/" ? "" : c.href) })),
      }} />
      {page.faq.length ? <JsonLd data={{ "@context": "https://schema.org", "@type": "FAQPage", mainEntity: page.faq.map((f) => ({ "@type": "Question", name: f.q, acceptedAnswer: { "@type": "Answer", text: f.a } })) }} /> : null}

      <PageHeader crumbs={crumbs} title={page.h1} intro={page.intro}
        actions={<>
          <StartButtons secondary={{ href: "/pricing", label: "See pricing" }} />
          {page.plan ? <p className="ft-plan"><Icon name="star" size={13} />{page.plan}</p> : null}
        </>}
      >
        {page.visual === "team"
          ? <div className="ft-shot" style={{ background: FILLS[0] }}><div className="feat-visual"><TeamScreen /></div></div>
          : page.mock ? <div className="ft-shot" style={{ background: FILLS[0] }}><FeatureShot view={page.mock} label={`Taskeni ${page.nav}, shown on a sample workspace`} /></div> : null}
        {page.highlights.length ? (
          <ul className="ft-points" style={{ marginTop: 8 }}>
            {page.highlights.map((h) => (
              <li key={h.title} className="ft-point">
                <h2 className="site-h4">{h.title}</h2>
                <p>{h.body}</p>
              </li>
            ))}
          </ul>
        ) : null}
      </PageHeader>

      {page.sections.map((s, i) => {
        const n = shotIndex[i];
        const flip = n % 2 === 1;
        return (
          <Section key={s.title}>
            {s.mock ? (
              <div className="ft-row" data-flip={flip ? "" : undefined}>
                <div className="ft-row-text">
                  <h2 className="site-h2">{s.title}</h2>
                  <SectionBody body={s.body} bullets={s.bullets} />
                </div>
                <div className="ft-row-media" style={{ background: FILLS[(n + 1) % FILLS.length] }}><FeatureShot view={s.mock} label={s.title} /></div>
              </div>
            ) : (
              <div className="ft-split">
                <h2 className="site-h2">{s.title}</h2>
                <div><SectionBody body={s.body} bullets={s.bullets} /></div>
              </div>
            )}
          </Section>
        );
      })}

      {page.workflow?.length ? (
        <Section labelledBy="wf-h">
          <h2 id="wf-h" className="site-h2">How the workflow runs</h2>
          <ol className="ft-points" style={{ marginTop: 28 }}>
            {page.workflow.map((w, i) => (
              <li key={w.title} className="ft-point">
                <span className="site-label">Step {i + 1}</span>
                <h3 className="site-h4" style={{ marginTop: 8 }}>{w.title}</h3>
                <p>{w.body}</p>
              </li>
            ))}
          </ol>
        </Section>
      ) : null}

      <Faq items={page.faq} />

      {related.length ? (
        <Section labelledBy="rel-h">
          <h2 id="rel-h" className="site-h2">Related</h2>
          <div className="ft-related">
            {related.map((r) => (
              <a key={r.slug} href={`${r.kind === "team" ? "/teams" : "/features"}/${r.slug}`} className="ft-rel">
                <span className="ft-rel-ic"><Icon name={r.icon} size={16} color="#1E2120" /></span>
                <span><b>{r.nav}</b><span>{r.intro}</span></span>
              </a>
            ))}
          </div>
        </Section>
      ) : null}
    </>
  );
}

/** Index of feature or team pages. */
export function FeatureIndex({ pages, base }: { pages: FeaturePage[]; base: string }) {
  return (
    <Section>
      <div className="fi-grid">
        {pages.map((p, i) => (
          <a key={p.slug} href={`${base}/${p.slug}`} className="fi-card">
            <span className="fi-ic" style={{ background: FILLS[i % FILLS.length] }}><Icon name={p.icon} size={17} color="#1E2120" /></span>
            <b>{p.nav}</b>
            <p>{p.intro}</p>
            <span className="fi-go">{p.plan ? p.plan.split(". ")[0].replace(/\.$/, "") : p.kind === "feature" ? "On every plan" : "See how it works"}<Icon name="arrow-right" size={13} /></span>
          </a>
        ))}
      </div>
    </Section>
  );
}
