/*
 * The Keni AI feature page (/features/ai). Its own layout instead of the shared FeatureTemplate:
 * a hero with Keni AI docked beside a live board, the capability explorer, the control block, MCP,
 * credits, questions and a closing call to action. Copy and facts come from
 * src/site/content/features/ai.ts, ./data.js and src/shared/plans.ts. Styles: ./keni-page.css.
 */
import type { FeaturePage } from "../../content/types";
import { Breadcrumbs, ButtonLink, Icon, JsonLd, Markdown, SITE_URL, StartButtons } from "../../ui";
import { ApplyDemo, CreditsCalc, KeniExplorer, KeniHero, KeniSwitch, McpTabs } from "./KeniAiSections";
import { PLANS } from "@/shared/plans";
import "./keni-page.css";

const CONTROL = [
  { icon: "rotate-ccw", title: "Some changes are marked", body: "Invitations, role changes, settings, rules and share links are marked in the list, because Undo can’t take them back." },
  { icon: "archive", title: "It never deletes", body: "When you ask, it archives instead, and archived items can be restored. It never changes billing or who owns the workspace." },
  { icon: "eye", title: "It sees what you see", body: "Answers come from the work you can open, and it only proposes what your role allows." },
  { icon: "chart-column", title: "Credits you can see", body: "Owners and admins see this month’s Keni AI credits in Settings → Workspace." },
];

export function KeniAiPage({ page }: { page: FeaturePage }) {
  const crumbs = [{ href: "/", label: "Home" }, { href: "/features", label: "Features" }, { href: "/features/ai", label: page.nav }];
  const sent = page.sections.find((s) => s.title.startsWith("What gets sent"));
  return (
    <>
      <JsonLd data={{
        "@context": "https://schema.org",
        "@type": "BreadcrumbList",
        itemListElement: crumbs.map((c, i) => ({ "@type": "ListItem", position: i + 1, name: c.label, item: SITE_URL + (c.href === "/" ? "" : c.href) })),
      }} />
      <JsonLd data={{ "@context": "https://schema.org", "@type": "FAQPage", mainEntity: page.faq.map((f) => ({ "@type": "Question", name: f.q, acceptedAnswer: { "@type": "Answer", text: f.a } })) }} />

      {/* Hero */}
      <header className="site-sec site-sec-head kp">
        <div className="site-sec-in kp-in">
          <Breadcrumbs items={crumbs} />
          <div className="kp-hero-head">
            <h1 className="kp-display">{page.h1}</h1>
            <div className="kp-hero-side">
              <p className="kp-lead">{page.intro}</p>
              <div className="kp-hero-actions"><StartButtons secondary={{ href: "/pricing", label: "See pricing" }} /></div>
            </div>
          </div>
          <KeniHero />
          <p className="kp-note"><kbd>⌘</kbd><kbd>J</kbd> opens Keni AI from any page. The tasks here are sample data.</p>
        </div>
      </header>

      {/* Capability explorer */}
      <section className="site-sec kp" aria-labelledby="kp-explore-h">
        <div className="site-sec-in kp-in">
          <div className="kp-head">
            <h2 id="kp-explore-h" className="kp-h2">Each helper sits where you already work</h2>
            <p className="kp-lead">Pick one and watch it run on a sample workspace. Where it proposes changes, untick any you don’t want and try Apply and Undo yourself.</p>
          </div>
          <KeniExplorer />
        </div>
      </section>

      {/* You stay in control */}
      <section className="site-sec kp" aria-labelledby="kp-control-h">
        <div className="site-sec-in kp-in">
          <div className="kp-head">
            <h2 id="kp-control-h" className="kp-h2">You stay in control</h2>
            <p className="kp-lead">Keni AI is off until a workspace owner or admin turns it on. After that it still asks before it changes anything.</p>
          </div>
          <div className="kp-control">
            <div className="kp-tile kp-tile-wide">
              <h3 className="kp-h4">Off until an owner or admin turns it on</h3>
              <p className="kp-body">Try the switch. While Keni AI is off, nothing from your workspace is sent to the model provider.</p>
              <KeniSwitch />
            </div>
            <div className="kp-tile kp-tile-wide">
              <h3 className="kp-h4">Try Apply, then Undo</h3>
              <p className="kp-body">Keni AI proposes changes as a list, and nothing changes until you click Apply. One Undo (⌘Z) reverts the whole batch.</p>
              <ApplyDemo />
            </div>
            {CONTROL.map((c) => (
              <div key={c.title} className="kp-tile">
                <span className="kp-tile-icon"><Icon name={c.icon} size={17} /></span>
                <h3 className="kp-h4">{c.title}</h3>
                <p className="kp-body">{c.body}</p>
              </div>
            ))}
          </div>
          {sent ? (
            <div className="kp-sent">
              <h3 className="kp-h4">{sent.title}</h3>
              <div className="kp-prose"><Markdown text={sent.body} /></div>
            </div>
          ) : null}
        </div>
      </section>

      {/* MCP */}
      <section className="site-sec kp" aria-labelledby="kp-mcp-h">
        <div className="site-sec-in kp-in">
          <div className="kp-split">
            <div>
              <h2 id="kp-mcp-h" className="kp-h2">Bring your own assistant through MCP</h2>
              <p className="kp-lead">Claude, ChatGPT, Cursor and Claude Code can work with your tasks through the Taskeni MCP server. They act as you and go through the same permission checks as the web app.</p>
              <ul className="kp-facts">
                <li><Icon name="check" size={16} />On every plan. It runs on your assistant’s own subscription, so it uses no Keni AI credits.</li>
                <li><Icon name="check" size={16} />Ten tools: five read and five write. None of them can delete.</li>
                <li><Icon name="check" size={16} />Tasks an assistant creates say “via AI assistant” in their activity.</li>
              </ul>
              <div className="kp-actions-row"><ButtonLink href="/features/mcp" tone="light" icon="arrow-right">How the MCP server works</ButtonLink></div>
            </div>
            <McpTabs />
          </div>
        </div>
      </section>

      {/* Credits */}
      <section className="site-sec kp" aria-labelledby="kp-credits-h">
        <div className="site-sec-in kp-in">
          <div className="kp-split">
            <div>
              <h2 id="kp-credits-h" className="kp-h2">Credits you can count</h2>
              <p className="kp-lead">Keni AI credits follow what each request costs the model provider. A quick helper uses a fraction of a credit, and a long recap uses several.</p>
              <ul className="kp-facts">
                <li><Icon name="check" size={16} />Allowances renew on the 1st.</li>
                <li><Icon name="check" size={16} />Keni AI search uses no credits.</li>
                <li><Icon name="check" size={16} />Owners and admins see this month’s usage in Settings → Workspace. Everyone sees a notice if the allowance runs out.</li>
              </ul>
              <div className="kp-actions-row"><ButtonLink href="/pricing" tone="light" icon="arrow-right">See pricing</ButtonLink></div>
            </div>
            <CreditsCalc />
          </div>
        </div>
      </section>

      {/* Questions */}
      <section className="site-sec kp" aria-labelledby="kp-faq-h">
        <div className="site-sec-in kp-in kp-faq-in">
          <h2 id="kp-faq-h" className="kp-h2">Questions</h2>
          <div className="kp-faq">
            {page.faq.map((f) => (
              <details key={f.q}>
                <summary>{f.q}</summary>
                <div className="kp-prose"><Markdown text={f.a} /></div>
              </details>
            ))}
          </div>
        </div>
      </section>

      {/* Closing call to action */}
      <section className="site-sec kp" aria-labelledby="kp-cta-h">
        <div className="site-sec-in kp-in kp-cta">
          <Mark />
          <h2 id="kp-cta-h" className="kp-h2">Turn on Keni AI when your team is ready</h2>
          <p className="kp-lead">Start free. The Free plan includes {PLANS.free.aiCreditsPerWorkspace} Keni AI credits a month for the workspace to try it.</p>
          <StartButtons align="center" secondary={{ href: "/pricing", label: "See pricing" }} />
        </div>
      </section>
    </>
  );
}

function Mark() {
  // eslint-disable-next-line @next/next/no-img-element
  return <img src="/brand/keni-ai-mark.svg" alt="" width={44} height={44} className="kp-cta-mark" />;
}
