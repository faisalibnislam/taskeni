import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { COMPARES } from "@/site/content/compare";
import { TAGLINES } from "@/site/content/compare/taglines";
import { Breadcrumbs, Icon, JsonLd, Markdown, Section, SIGNUP, SITE_URL, StartButtons } from "@/site/ui";
import { diffsFor, quickFor } from "@/site/landing/compare/match";
import { Mono, TaskeniMark } from "@/site/landing/compare/bits";
import { DiffSwitcher } from "@/site/landing/compare/DiffSwitcher";
import { CompareTable } from "@/site/landing/compare/CompareTable";
import { Picker } from "@/site/landing/compare/Picker";
import "@/site/landing/compare/compare.css";
import { BlogLinks } from "@/site/BlogLinks";

export function generateStaticParams() {
  return COMPARES.map((c) => ({ slug: c.slug }));
}

export async function generateMetadata({ params }: { params: Promise<{ slug: string }> }): Promise<Metadata> {
  const { slug } = await params;
  const c = COMPARES.find((x) => x.slug === slug);
  if (!c) return {};
  const title = `Taskeni vs ${c.name}: ${c.titleSuffix}`;
  return { title: { absolute: title }, description: c.metaDescription, alternates: { canonical: `/compare/${c.slug}` }, openGraph: { title, description: c.metaDescription, url: `/compare/${c.slug}` } };
}

/*
 * One comparison, from src/site/content/compare/<slug>.ts: the verdict and prices, the reasons to
 * pick Taskeni each shown in the app, the dated feature table with its sources, where the other
 * tool fits better, how to move over, questions, and the other comparisons. Every claim about the
 * other tool comes from that file.
 */
export default async function ComparePage({ params }: { params: Promise<{ slug: string }> }) {
  const { slug } = await params;
  const at = COMPARES.findIndex((x) => x.slug === slug);
  if (at < 0) notFound();
  const c = COMPARES[at];
  const crumbs = [{ href: "/", label: "Home" }, { href: "/compare", label: "Compare" }, { href: `/compare/${c.slug}`, label: `Taskeni vs ${c.name}` }];
  const others = COMPARES.map((x, i) => ({ slug: x.slug, name: x.name, tagline: TAGLINES[x.slug] ?? "", asOf: x.asOf, quick: quickFor(x), i })).filter((x) => x.slug !== c.slug);
  return (
    <>
      <JsonLd data={{ "@context": "https://schema.org", "@type": "BreadcrumbList", itemListElement: crumbs.map((x, i) => ({ "@type": "ListItem", position: i + 1, name: x.label, item: SITE_URL + (x.href === "/" ? "" : x.href) })) }} />
      <JsonLd data={{ "@context": "https://schema.org", "@type": "FAQPage", mainEntity: c.faq.map((f) => ({ "@type": "Question", name: f.q, acceptedAnswer: { "@type": "Answer", text: f.a } })) }} />

      <header className="site-sec site-sec-head"><div className="site-sec-in" style={{ maxWidth: 1180 }}>
        <Breadcrumbs items={crumbs} />
        <div className="cp-hero">
          <div className="cp-hero-text">
            <h1 className="cp-h1">Taskeni vs {c.name}</h1>
            <p className="cp-lead">{c.intro}</p>
            <div className="cp-hero-acts"><StartButtons secondary={{ href: "#comparison", label: "See the comparison" }} /></div>
          </div>
          <div className="cp-price">
            <div className="cp-price-row">
              <TaskeniMark size={36} />
              <div><b>Taskeni</b><p>{c.pricing.taskeni}</p></div>
            </div>
            <div className="cp-price-row">
              <Mono name={c.name} i={at} size={36} />
              <div><b>{c.name}</b><p>{c.pricing.them}</p></div>
            </div>
            <p className="cp-meta">{c.name} plans and prices checked {c.asOf}.</p>
          </div>
        </div>
      </div></header>

      <Section labelledBy="why-h">
        <h2 id="why-h" className="cp-h2">When Taskeni fits better</h2>
        <p className="cp-intro">Pick a reason to see it in the app, with sample data.</p>
        <DiffSwitcher name={c.name} items={diffsFor(c)} />
      </Section>

      <Section id="comparison" labelledBy="table-h">
        <h2 id="table-h" className="cp-h2">Feature by feature</h2>
        <p className="cp-intro">{c.name} details come from its public plans as of {c.asOf}. Check the sources for current terms.</p>
        <CompareTable name={c.name} rows={c.rows} pricing={c.pricing} tint={at} />
        <div className="cp-sources">
          <h3 className="cp-label">Sources (checked {c.asOf})</h3>
          <ul>{c.sources.map((s) => <li key={s.url}><a href={s.url} rel="noopener nofollow">{s.label}</a></li>)}</ul>
          <p className="cp-meta">Product names are trademarks of their owners. Taskeni isn&apos;t affiliated with {c.name}.</p>
        </div>
      </Section>

      <Section labelledBy="them-h">
        <h2 id="them-h" className="cp-h2">When {c.name} fits better</h2>
        <p className="cp-intro">If these matter most, {c.name} may be the better pick.</p>
        <div className="cp-two">
          <div className="cp-panel">
            <h3 className="cp-h4">{c.name} may suit you when</h3>
            <ul className="cp-list">{c.chooseThem.map((x) => <li key={x}><Icon name="arrow-right" size={16} />{x}</li>)}</ul>
          </div>
          <div className="cp-panel cp-panel-ink">
            <h3 className="cp-h4">What stays the same</h3>
            <p>{c.same}</p>
          </div>
        </div>
      </Section>

      {c.switchSteps.length ? (
        <Section labelledBy="switch-h">
          <h2 id="switch-h" className="cp-h2">Moving from {c.name}</h2>
          <ol className="cp-steps">
            {c.switchSteps.map((s, i) => (
              <li key={s.title}>
                <span className="cp-step-n" aria-hidden="true">{String(i + 1).padStart(2, "0")}</span>
                <h3 className="cp-h4">{s.title}</h3>
                <div className="prose"><Markdown text={s.body} /></div>
              </li>
            ))}
          </ol>
        </Section>
      ) : null}

      {c.faq.length ? (
        <Section labelledBy="faq-h">
          <h2 id="faq-h" className="cp-h2">Common questions</h2>
          <div className="cp-faq">
            {c.faq.map((f) => (
              <details key={f.q}>
                <summary>{f.q}</summary>
                <div className="prose"><Markdown text={f.a} /></div>
              </details>
            ))}
          </div>
        </Section>
      ) : null}

      <Section labelledBy="cta-h" style={{ background: "var(--s-band)", color: "#FFFFFF" }}>
        <div className="cp-cta">
          <div>
            <h2 id="cta-h" className="cp-h2">Try Taskeni with your own work</h2>
            <p>Free for up to 10 members, with every view. No card needed.</p>
          </div>
          <div className="cp-cta-acts">
            <a className="site-btn site-btn-white" href={SIGNUP}>Start free<Icon name="arrow-right" size={16} /></a>
            <a className="site-btn site-btn-ghost" href="/pricing">See pricing</a>
          </div>
        </div>
      </Section>

      <BlogLinks path={`/compare/${c.slug}`} />

      <Section labelledBy="more-h">
        <h2 id="more-h" className="cp-h2">Other comparisons</h2>
        <Picker items={others} small />
      </Section>
    </>
  );
}
