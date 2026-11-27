import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { formatDate, legalDocs } from "@/site/content/load";
import { CrumbsLd, PageTop } from "@/site/landing/pages/bits";
import { Markdown, Section } from "@/site/ui";

const doc = () => legalDocs().find((d) => d.slug === "security");

export function generateMetadata(): Metadata {
  const d = doc();
  return d ? { title: { absolute: "Taskeni security: accounts, access and your data" }, description: d.description, alternates: { canonical: "/security" } } : {};
}

type Part = { title: string; body: string };
type Group = { id: string; title: string; intro: string; parts: Part[] };

const slug = (s: string) => s.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/(^-|-$)/g, "");

/** src/site/content/legal/security.md: text before the first "# " is the intro, each "# " is a
    section of the page, and each "## " inside it is a tile. */
function parse(body: string) {
  const groups: Group[] = [];
  let intro = "";
  let part: Part | null = null;
  for (const line of body.split("\n")) {
    const g = /^# (.+)$/.exec(line);
    const p = /^## (.+)$/.exec(line);
    const group = groups[groups.length - 1];
    if (g) { groups.push({ id: slug(g[1]), title: g[1].trim(), intro: "", parts: [] }); part = null; }
    else if (p && group) { part = { title: p[1].trim(), body: "" }; group.parts.push(part); }
    else if (part) part.body += line + "\n";
    else if (group) group.intro += line + "\n";
    else intro += line + "\n";
  }
  return { intro: intro.trim(), groups };
}

const CRUMBS = [{ href: "/", label: "Home" }, { href: "/security", label: "Security" }];

export default function SecurityPage() {
  const d = doc();
  if (!d) notFound();
  const { intro, groups } = parse(d.body);
  return (
    <>
      <CrumbsLd crumbs={CRUMBS} />
      <PageTop crumbs={CRUMBS} title={d.title} intro={intro || undefined}>
        {d.meta.date ? <p className="mp-meta" style={{ marginTop: 14 }}>Last updated {formatDate(d.meta.date)}</p> : null}
        <nav aria-label="On this page">
          <ul className="mp-toc">{groups.map((g) => <li key={g.id}><a href={`#${g.id}`}>{g.title}</a></li>)}</ul>
        </nav>
      </PageTop>
      {groups.map((g) => (
        <Section key={g.id} id={g.id} labelledBy={`${g.id}-h`} style={{ scrollMarginTop: 80 }}>
          <div className="mp-head">
            <h2 id={`${g.id}-h`} className="mp-h2">{g.title}</h2>
            {g.intro.trim() ? <div className="mp-md" style={{ marginTop: 16, font: "var(--type-body)" }}><Markdown text={g.intro.trim()} /></div> : null}
          </div>
          {g.parts.length ? (
            <div className="mp-grid mp-grid-2">
              {g.parts.map((p) => (
                <div key={p.title} className="mp-tile">
                  <h3 className="mp-h3">{p.title}</h3>
                  <div className="mp-md" style={{ marginTop: 10 }}><Markdown text={p.body.trim()} /></div>
                </div>
              ))}
            </div>
          ) : null}
        </Section>
      ))}
    </>
  );
}
