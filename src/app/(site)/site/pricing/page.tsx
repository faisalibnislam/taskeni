import type { Metadata } from "next";
import { CREDIT_USD, PLANS, PLAN_ORDER, type Plan } from "@/shared/plans";
import { livePrices, withLivePrices, type LivePrices } from "@/site/livePrices";
import { AppsBand } from "@/site/AppsBand";
import { Icon, JsonLd, Markdown, SIGNUP, SUPPORT_EMAIL } from "@/site/ui";
import { PricingPlans } from "@/site/landing/pricing/PricingPlans";
import { PaidTour } from "@/site/landing/pricing/PaidTour";
import { TeamPreview } from "@/site/landing/pricing/TeamPreview";
import "@/site/landing/pricing/pricing.css";

export async function generateMetadata(): Promise<Metadata> {
  const live = await livePrices();
  return {
    title: "Pricing",
    description: `Taskeni is free for teams of up to 10. Pro is ${money(live.plans.pro.priceYearly)} and Business ${money(live.plans.business.priceYearly)} per member a month, billed yearly, with Keni AI credits included and top-ups at a fixed price.`,
    alternates: { canonical: "/pricing" },
    openGraph: { title: "Taskeni pricing", url: "/pricing" },
  };
}

const money = (n: number) => "$" + (Number.isInteger(n) ? n : n.toFixed(2));
const fmt = (n: number) => n.toLocaleString("en-US");

/** Free plans compared. Competitor facts come from src/site/content/compare/{trello,asana}.ts (dated, with sources). */
const FREE_VS: [string, string, string, string][] = [
  ["People", "Up to 10 members; guests don't count", "Up to 10 collaborators per Workspace", "Up to 2 users"],
  ["Boards or projects", "Unlimited", "10 per Workspace", "Unlimited"],
  ["Table, Calendar and Timeline views", "All included", "Premium plan", "Timeline on Starter"],
  ["Custom fields", "Included", "Standard plan", "Starter plan"],
  ["Dependencies and time tracking", "Included", "Through Power-Ups", "Starter (dependencies), Advanced (time tracking)"],
];

type Row = { label: string; values: (p: Plan) => string | boolean };
const ROWS: { group: string; rows: Row[] }[] = [
  { group: "People", rows: [
    { label: "Members", values: (p) => (p.memberLimit ? `Up to ${p.memberLimit}` : "Unlimited") },
    { label: "Guests (clients, freelancers)", values: (p) => (p.guestsPerBoard ? `${p.guestsPerBoard} per board` : "Unlimited") },
    { label: "Private boards and roles", values: () => true },
  ] },
  { group: "Team monitoring", rows: [
    { label: "Team monitoring for owners and admins", values: () => true },
    { label: "Today's standup, board health, hours against estimates", values: () => true },
    { label: "High-load and at-risk alerts, Monday digest", values: () => true },
    { label: "Private 1:1 notes", values: () => true },
  ] },
  { group: "Planning", rows: [
    { label: "Boards and tasks", values: () => "Unlimited" },
    { label: "Board, List, Table, Calendar, Timeline", values: () => true },
    { label: "Subtasks, dependencies, checklists", values: () => true },
    { label: "Custom fields and templates", values: () => true },
    { label: "Time tracking with estimates", values: () => true },
    { label: "Recurring tasks and reminders", values: () => true },
    { label: "Board automations", values: (p) => p.features.automations },
    { label: "Reports: cycle time, throughput, overdue trend", values: (p) => p.features.reports },
    { label: "Read-only share links for clients", values: (p) => p.features.shareLinks },
  ] },
  { group: "Built in", rows: [
    { label: "Stale-work signals, snooze, number totals, roll-ups", values: () => true },
    { label: "Votes, swimlanes, board guide", values: () => true },
    { label: "Formula fields, one task on several boards", values: (p) => p.features.reports },
    { label: "Timesheets", values: (p) => p.features.reports },
    { label: "Votes on public request forms", values: (p) => p.features.shareLinks },
    { label: "Nightly backups, kept 30 days", values: (p) => p.features.auditLog },
  ] },
  { group: "Apps", rows: [
    { label: "Mac, Windows and Linux apps", values: () => true },
    { label: "iPhone, iPad and Android apps", values: () => true },
  ] },
  { group: "Keni AI", rows: [
    { label: "Keni AI credits each month", values: (p) => (p.aiCreditsPerMember ? `${fmt(p.aiCreditsPerMember)} per member, pooled` : `${fmt(p.aiCreditsPerWorkspace)} per workspace`) },
    { label: "Ask Keni AI", values: (p) => p.features.assistant },
    { label: "Keni AI search", values: (p) => p.features.semanticSearch },
    { label: "Top-ups", values: () => true },
  ] },
  { group: "Connect", rows: [
    { label: "MCP server for AI assistants", values: () => true },
    { label: "REST API and webhooks", values: () => true },
    { label: "Slack, GitHub, email to task, forms, calendar feed", values: () => true },
  ] },
  { group: "Security and support", rows: [
    { label: "Two-step verification", values: () => true },
    { label: "Data export any time", values: () => true },
    { label: "Audit log", values: (p) => p.features.auditLog },
    { label: "Support", values: (p) => (p.features.prioritySupport ? "Priority email" : "Email") },
  ] },
];

function Cell({ v }: { v: string | boolean }) {
  if (v === true) return <><Icon name="check" size={17} strokeWidth={2} style={{ color: "#5E7A2E" }} /><span className="sr-only">Included</span></>;
  if (v === false) return <><span className="pz-no" aria-hidden /><span className="sr-only">Not included</span></>;
  return <>{v}</>;
}

const quickHelper = 0.4;
const longRecap = 6;

const faq = (live: LivePrices) => [
  { q: "Is the Free plan really free?", a: "Yes. Up to 10 members, unlimited boards and tasks, every view, and the integrations. No card needed, and there's no trial clock." },
  { q: "How does billing work?", a: `Pro and Business are billed per member, monthly or yearly, and guests are free. When someone joins, the next bill adds them for the rest of the period; when someone leaves, you get the difference back as a credit. Change plans, cancel, or download invoices any time from Settings → Plan & billing. Payments are handled by Polar, our merchant of record, who also takes care of sales tax and VAT.` },
  { q: "How does the Pro trial work?", a: `Pro starts with a ${live.plans.pro.trialDays}-day free trial, once per workspace. You add a card at checkout and nothing is charged until the trial ends; cancel before then and you pay nothing. Questions? Email [${SUPPORT_EMAIL}](mailto:${SUPPORT_EMAIL}).` },
  { q: "What are Keni AI credits?", a: `Keni AI runs on hosted models, and each request has a real cost. We measure it in Keni AI credits: one credit is about $${CREDIT_USD} of model cost. A quick helper, like turning notes into tasks, uses a fraction of a credit; a long recap or a question with lots of context uses several. The allowance renews on the 1st of each month.` },
  { q: "What happens when we run out of Keni AI credits?", a: `Keni AI pauses until the 1st, and everything else keeps working. An owner or admin can buy a top-up on any plan: ${live.packs.map((p) => `${fmt(p.credits)} credits for ${money(p.priceUsd)}`).join(", ")}. Top-ups are used after the monthly allowance, and they don't expire.` },
  { q: "Is Keni AI on by default?", a: "No. Keni AI is off until a workspace owner or admin turns it on. While it's off, nothing from your workspace is sent to the model provider." },
  { q: "Do guests count as members?", a: "No. Guests see only the boards you add them to and don't count toward the Free plan's 10 members." },
  { q: "Can I leave with my data?", a: "Yes, on every plan. Export a workspace or your personal data whenever you like." },
];

export default async function PricingPage() {
  const live = await livePrices();
  const plans = PLAN_ORDER.map((id) => withLivePrices(PLANS[id], live));
  const FAQ = faq(live);
  const pack = live.packs[0];
  const trialDays = live.plans.pro.trialDays;
  return (
    <>
      <JsonLd data={{
        "@context": "https://schema.org", "@type": "Product", name: "Taskeni", description: "Task management for teams.", brand: { "@type": "Brand", name: "Taskeni" },
        offers: plans.map((p) => ({ "@type": "Offer", name: p.name, price: String(p.priceYearly ?? 0), priceCurrency: "USD", url: "https://taskeni.app/pricing", availability: p.available ? "https://schema.org/InStock" : "https://schema.org/PreOrder" })),
      }} />

      {/* Title, billing toggle, the three plans, and the team-size calculator (two sections, one toggle). */}
      <PricingPlans plans={plans} trialDays={trialDays} />

      <section className="site-sec" aria-labelledby="tour-h">
        <div className="site-sec-in" style={{ maxWidth: 1280 }}>
          <div className="pz-head">
            <h2 id="tour-h" className="pz-h2">What paid plans add.</h2>
            <p className="pz-lead">Everything here runs inside the boards you already have. Pick one to see it in the app.</p>
          </div>
          <PaidTour />
        </div>
      </section>

      <section className="site-sec" aria-labelledby="team-h">
        <div className="site-sec-in pz-team" style={{ maxWidth: 1280 }}>
          <div>
            <h2 id="team-h" className="pz-h2">Team monitoring on every plan.</h2>
            <p className="pz-lead">Free included. Owners and admins see who’s on track and who needs support, before work slips.</p>
            <ul>
              <li><Icon name="check" size={16} strokeWidth={2} />Today’s standup, board health, and hours against estimates</li>
              <li><Icon name="check" size={16} strokeWidth={2} />High-load and at-risk alerts, and a Monday digest</li>
              <li><Icon name="check" size={16} strokeWidth={2} />Private 1:1 notes</li>
            </ul>
            <a href="/features/team-monitoring" className="site-btn site-btn-light">See how it works<Icon name="arrow-right" size={16} /></a>
          </div>
          <TeamPreview />
        </div>
      </section>

      <section className="site-sec" aria-labelledby="compare-h" id="compare" style={{ scrollMarginTop: 96 }}>
        <div className="site-sec-in" style={{ maxWidth: 1180 }}>
          <div className="pz-head">
            <h2 id="compare-h" className="pz-h2" style={{ scrollMarginTop: 96 }}>Everything in each plan.</h2>
            <p className="pz-lead">Prices are per member a month, billed yearly.</p>
          </div>
          <div className="pz-table-wrap">
            <table className="pz-table pz-table-plans">
              <thead>
                <tr>
                  <th scope="col" style={{ width: "40%" }}>Feature</th>
                  {plans.map((p) => <th key={p.id} scope="col">{p.name}<span>{p.priceYearly ? `${money(p.priceYearly)} a member` : "Free"}</span></th>)}
                </tr>
              </thead>
              {ROWS.map((g) => (
                <tbody key={g.group}>
                  <tr className="pz-group"><th scope="rowgroup" colSpan={4}>{g.group}</th></tr>
                  {g.rows.map((r) => (
                    <tr key={r.label}><th scope="row">{r.label}</th>{plans.map((p) => <td key={p.id}><Cell v={r.values(p)} /></td>)}</tr>
                  ))}
                </tbody>
              ))}
            </table>
          </div>
        </div>
      </section>

      <section className="site-sec" aria-labelledby="free-h">
        <div className="site-sec-in" style={{ maxWidth: 1180 }}>
          <div className="pz-head">
            <h2 id="free-h" className="pz-h2">What you get before you pay.</h2>
            <p className="pz-lead">Taskeni Free next to Trello Free and Asana Personal, as published on their pricing pages in November 2026.</p>
          </div>
          <div className="pz-table-wrap">
            <table className="pz-table pz-table-vs">
              <thead><tr><th scope="col" style={{ width: "34%" }}>On the free plan</th><th scope="col">Taskeni Free</th><th scope="col">Trello Free</th><th scope="col">Asana Personal</th></tr></thead>
              <tbody>
                {FREE_VS.map(([label, a, b, c]) => <tr key={label}><th scope="row">{label}</th><td>{a}</td><td>{b}</td><td>{c}</td></tr>)}
              </tbody>
            </table>
          </div>
          <p className="pz-meta" style={{ marginTop: 14 }}>Checked November 2026. Sources and the full comparisons: <a href="/compare/trello">Taskeni vs Trello</a> and <a href="/compare/asana">Taskeni vs Asana</a>. Their plans may have changed since.</p>
        </div>
      </section>

      <section className="site-sec" aria-labelledby="ai-h">
        <div className="site-sec-in pz-ai" style={{ maxWidth: 1180 }}>
          <div>
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img src="/brand/keni-ai-mark.svg" alt="" width={48} height={48} style={{ display: "block", marginBottom: 20 }} />
            <h2 id="ai-h" className="pz-h2">Keni AI credits follow what it costs.</h2>
            <p className="pz-lead">Each Keni AI request uses credits in line with its real cost, so a quick helper costs little and a long recap costs more.</p>
            <div style={{ marginTop: 24 }}><a href="/blog/how-we-price-ai" className="site-btn site-btn-light">How we price Keni AI<Icon name="arrow-right" size={16} /></a></div>
          </div>
          <div className="pz-ai-cards">
            {[
              ["keni-ai", "Quick helpers", `About ${quickHelper} credits: turn notes into tasks, catch up on a task.`, "#F7E6DE"],
              ["file-text", "Recaps and bigger questions", `About ${longRecap} credits for a long weekly recap or a request with lots of context.`, "#A9D0D4"],
              ["repeat", "Monthly allowance", `Free: ${fmt(PLANS.free.aiCreditsPerWorkspace)} per workspace. Pro: ${fmt(PLANS.pro.aiCreditsPerMember)} per member. Business: ${fmt(PLANS.business.aiCreditsPerMember)} per member. Pooled across the workspace.`, "#B4D18E"],
              ["zap", "Top-ups", pack ? `From ${fmt(pack.credits)} credits for ${money(pack.priceUsd)}, used after the allowance. They don't expire.` : "Used after the allowance. They don't expire.", "#F0CDBF"],
            ].map(([icon, title, body, bg]) => (
              <div key={title} className="pz-tile">
                <span className="pz-tile-ic" style={{ background: bg }}><Icon name={icon} size={16} /></span>
                <div><h3>{title}</h3><p>{body}</p></div>
              </div>
            ))}
          </div>
        </div>
      </section>

      <section className="site-sec" aria-labelledby="faq-h">
        <div className="site-sec-in pz-qa" style={{ maxWidth: 1180 }}>
          <div>
            <h2 id="faq-h" className="pz-h2">Common questions</h2>
            <div className="pz-qa-help">
              <b>Still deciding?</b>
              <span>A person reads every message.</span>
              <a href="/contact" className="site-btn site-btn-dark site-btn-sm">Talk to a person<Icon name="arrow-right" size={14} /></a>
            </div>
          </div>
          <div className="pz-qa-list">
            {FAQ.map((f) => (
              <details key={f.q}>
                <summary>{f.q}</summary>
                <div className="prose"><Markdown text={f.a} /></div>
              </details>
            ))}
          </div>
        </div>
      </section>

      <section className="site-sec site-sec-ink" aria-labelledby="close-h">
        <div className="site-sec-in pz-close" style={{ maxWidth: 880 }}>
          <h2 id="close-h" className="pz-h2">Start on Free and move up when you need to.</h2>
          <p className="pz-lead">{trialDays > 0 ? `No card for Free. Pro comes with a ${trialDays}-day free trial.` : "No card for Free. Change plans or cancel any time."}</p>
          <div className="pz-close-btns">
            <a href={SIGNUP} className="site-btn site-btn-white">Start free<Icon name="arrow-right" size={16} /></a>
            <a href="/contact" className="site-btn site-btn-ghost">Talk to a person</a>
          </div>
        </div>
      </section>

      <AppsBand />
    </>
  );
}
