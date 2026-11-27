import type { FeaturePage } from "./content/types";
import { AppMock } from "./AppMock";
import { TeamScreen } from "./landing/home/TeamScreen";
import { CtaBand, Divider, Faq, FILLS, Icon, JsonLd, Markdown, PageHeader, Section, SITE_URL, StartButtons, T } from "./ui";

/** Bullets are one line of text with **bold** runs; render those as <strong>. */
export function inlineBold(text: string) {
  return text.split(/\*\*(.+?)\*\*/g).map((part, i) => (i % 2 ? <strong key={i} style={{ color: "var(--s-ink)", fontWeight: 600 }}>{part}</strong> : part));
}

/** A framed App Mock, like the landing's screenshots. */
export function MockFrame({ view, bg = "#F7E6DE", alt }: { view: string; bg?: string; alt: string }) {
  return (
    <div style={{ padding: "22px 0 0 22px", borderRadius: "var(--radius-card)", background: bg, overflow: "hidden" }}>
      <div role="img" aria-label={alt} style={{ borderRadius: "var(--radius-card) 0 0 0", overflow: "hidden", border: "6px solid #FFFFFF", borderRight: "none", borderBottom: "none", boxShadow: "0 30px 60px -30px rgba(27,26,20,.4)", background: "#EEF0EE", colorScheme: "light" }}>
        <AppMock view={view} chrome={view !== "task" && view !== "activity"} />
      </div>
    </div>
  );
}

export function FeatureTemplate({ page, all }: { page: FeaturePage; all: FeaturePage[] }) {
  const base = page.kind === "team" ? "/teams" : "/features";
  const related = page.related.map((s) => all.find((p) => p.slug === s)).filter((p): p is FeaturePage => !!p);
  const crumbs = [{ href: "/", label: "Home" }, { href: base, label: page.kind === "team" ? "Teams" : "Features" }, { href: `${base}/${page.slug}`, label: page.nav }];
  return (
    <>
      <JsonLd data={{
        "@context": "https://schema.org",
        "@type": "BreadcrumbList",
        itemListElement: crumbs.map((c, i) => ({ "@type": "ListItem", position: i + 1, name: c.label, item: SITE_URL + (c.href === "/" ? "" : c.href) })),
      }} />
      {page.faq.length ? <JsonLd data={{ "@context": "https://schema.org", "@type": "FAQPage", mainEntity: page.faq.map((f) => ({ "@type": "Question", name: f.q, acceptedAnswer: { "@type": "Answer", text: f.a } })) }} /> : null}
      <PageHeader crumbs={crumbs} eyebrow={page.eyebrow} title={page.h1} intro={page.intro}
        actions={<>
          <StartButtons secondary={{ href: "/pricing", label: "See pricing" }} />
          {page.plan ? <p style={{ ...T.meta, marginTop: 12, display: "flex", alignItems: "center", gap: 6 }}><Icon name="star" size={13} color="var(--s-ink-2)" />{page.plan}</p> : null}
        </>}
      />

      {page.mock ? <Section style={{ paddingTop: 44 }}><MockFrame view={page.mock} alt={`Taskeni ${page.nav}`} /></Section> : null}
      {page.visual === "team" ? <Section style={{ paddingTop: 44 }}><div className="feat-visual"><TeamScreen /></div></Section> : null}

      {page.highlights.length ? (
        <Section style={{ paddingTop: 40 }}>
          <div className="site-grid">
            {page.highlights.map((h, i) => (
              <div key={h.title} className="site-card">
                <span style={{ display: "inline-flex", width: 10, height: 10, borderRadius: 3, background: FILLS[i % FILLS.length] }} />
                <h2 style={{ ...T.h3, marginTop: 14, fontSize: 20 }}>{h.title}</h2>
                <p style={{ ...T.body, marginTop: 8 }}>{h.body}</p>
              </div>
            ))}
          </div>
        </Section>
      ) : null}

      {page.sections.map((s, i) => (
        <div key={s.title}>
          <Divider top={88} />
          <Section style={{ paddingTop: 56 }}>
            <div className="site-two" style={s.mock ? undefined : { gridTemplateColumns: "minmax(0, 1fr)" }}>
              <div style={{ order: s.mock && i % 2 ? 2 : 1, maxWidth: s.mock ? undefined : 760 }}>
                <h2 style={{ ...T.h2, fontSize: "clamp(28px, 3.6vw, 42px)" }}>{s.title}</h2>
                <div className="prose" style={{ marginTop: 16 }}><Markdown text={s.body} /></div>
                {s.bullets?.length ? (
                  <ul style={{ listStyle: "none", margin: "20px 0 0", padding: 0, display: "flex", flexDirection: "column", gap: 10 }}>
                    {s.bullets.map((b) => <li key={b} style={{ display: "flex", gap: 10, font: "var(--type-body)", color: "var(--s-ink-2)" }}><Icon name="check" size={17} color="#5E7A2E" style={{ marginTop: 3 }} /><span>{inlineBold(b)}</span></li>)}
                  </ul>
                ) : null}
              </div>
              {s.mock ? <div style={{ order: i % 2 ? 1 : 2, minWidth: 0 }}><MockFrame view={s.mock} bg={FILLS[(i + 1) % FILLS.length]} alt={s.title} /></div> : null}
            </div>
          </Section>
        </div>
      ))}

      {page.workflow?.length ? (
        <>
          <Divider top={88} />
          <Section labelledBy="wf-h" style={{ paddingTop: 56 }}>
            <h2 id="wf-h" style={T.h2}>How the workflow runs</h2>
            <ol style={{ listStyle: "none", margin: "32px 0 0", padding: 0, display: "grid", gap: 14, gridTemplateColumns: "repeat(auto-fit, minmax(240px, 1fr))" }}>
              {page.workflow.map((w, i) => (
                <li key={w.title} className="site-card">
                  <span style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", width: 30, height: 30, borderRadius: "var(--radius-control)", background: FILLS[i % FILLS.length], font: "var(--weight-medium) 14px/1 var(--font-core)" }}>{i + 1}</span>
                  <h3 style={{ ...T.h3, marginTop: 14, fontSize: 19 }}>{w.title}</h3>
                  <p style={{ ...T.body, marginTop: 6 }}>{w.body}</p>
                </li>
              ))}
            </ol>
          </Section>
        </>
      ) : null}

      <Faq items={page.faq} />

      {related.length ? (
        <Section labelledBy="rel-h" style={{ paddingTop: 88 }}>
          <h2 id="rel-h" style={{ ...T.h3, fontSize: 24 }}>Related</h2>
          <div className="site-grid" style={{ marginTop: 18 }}>
            {related.map((r) => (
              <a key={r.slug} href={`${r.kind === "team" ? "/teams" : "/features"}/${r.slug}`} className="site-card" style={{ display: "flex", gap: 14, alignItems: "flex-start" }}>
                <span style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", width: 36, height: 36, borderRadius: "var(--radius-control)", background: "var(--s-page)", flex: "0 0 auto" }}><Icon name={r.icon} size={16} color="#1E2120" /></span>
                <span><span style={{ display: "block", font: "var(--weight-medium) 16px/1.3 var(--font-core)" }}>{r.nav}</span><span style={{ display: "block", ...T.body, marginTop: 4 }}>{r.intro}</span></span>
              </a>
            ))}
          </div>
        </Section>
      ) : null}

      <CtaBand />
    </>
  );
}

/** Index of feature or team pages. */
export function FeatureIndex({ pages, base }: { pages: FeaturePage[]; base: string }) {
  return (
    <Section style={{ paddingTop: 48 }}>
      <div className="site-grid">
        {pages.map((p, i) => (
          <a key={p.slug} href={`${base}/${p.slug}`} className="site-card" style={{ display: "flex", flexDirection: "column", gap: 12 }}>
            <span style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", width: 40, height: 40, borderRadius: "var(--radius-control)", background: FILLS[i % FILLS.length] }}><Icon name={p.icon} size={17} color="#1E2120" /></span>
            <span style={{ font: "400 22px/1.2 var(--font-display)", letterSpacing: "-0.02em" }}>{p.nav}</span>
            <span style={T.body}>{p.intro}</span>
            {p.plan ? <span style={{ ...T.meta, marginTop: "auto" }}>{p.plan}</span> : null}
          </a>
        ))}
      </div>
    </Section>
  );
}
