import type { Metadata } from "next";
import { CREDIT_USD, PLANS, PLAN_ORDER, type Plan } from "@/shared/plans";
import { livePrices, withLivePrices, type LivePrices } from "@/site/livePrices";
import { AppsBand } from "@/site/AppsBand";
import { ButtonLink, CtaBand, Divider, Faq, Icon, JsonLd, PageHeader, Section, SectionHead, SIGNUP, SUPPORT_EMAIL, T } from "@/site/ui";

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
const FILL: Record<string, string> = { free: "var(--s-panel)", pro: "var(--s-panel)", business: "var(--s-band)" };

function PlanCard({ plan, trialDays }: { plan: Plan; trialDays: number }) {
  const dark = plan.id === "business";
  const ink = dark ? "#EEF0EE" : "var(--s-ink)";
  const soft = dark ? "#BFC6C1" : "var(--s-ink-2)";
  return (
    <article style={{ display: "flex", flexDirection: "column", gap: 18, padding: 28, borderRadius: "var(--radius-card)", background: FILL[plan.id], color: ink, border: plan.id === "free" ? "1px solid var(--s-line-2)" : plan.id === "pro" ? "2px solid var(--s-ink)" : "none", boxShadow: plan.id === "pro" ? "0 24px 48px -28px rgba(20,20,18,.35)" : "none" }}>
      <div style={{ display: "flex", alignItems: "center", gap: 10, justifyContent: "space-between" }}>
        <h2 style={{ margin: 0, font: "400 26px/1.1 var(--font-display)", letterSpacing: "-0.02em" }}>{plan.name}</h2>
        {!plan.available ? <span style={{ padding: "4px 10px", borderRadius: "var(--radius-pill)", background: dark ? "#2E3330" : "rgba(255,255,255,.6)", font: "var(--weight-medium) 12px/1.3 var(--font-core)", color: ink }}>Coming soon</span> : null}
      </div>
      <p style={{ margin: 0, font: "var(--type-body-sm)", color: soft }}>{plan.tagline}</p>
      <div>
        <div style={{ display: "flex", alignItems: "baseline", gap: 8 }}>
          <span style={{ font: "300 52px/1 var(--font-display)", letterSpacing: "-0.03em" }}>{plan.priceYearly ? money(plan.priceYearly) : "$0"}</span>
          <span style={{ font: "var(--type-body-sm)", color: soft }}>{plan.priceYearly ? "per member / month" : "forever"}</span>
        </div>
        <div style={{ marginTop: 6, font: "var(--type-meta)", color: soft }}>
          {plan.priceYearly ? `Billed yearly, or ${money(plan.priceMonthly!)} month to month` : plan.memberLimit ? `Up to ${plan.memberLimit} members` : ""}
        </div>
      </div>
      {plan.available && plan.id === "free" ? (
        <a href={SIGNUP} className="site-btn site-btn-dark" style={{ width: "100%" }}>Start free</a>
      ) : plan.available ? (
        <a href={`${SIGNUP}?next=${encodeURIComponent("/settings/billing")}`} className={`site-btn ${dark ? "site-btn-light" : "site-btn-dark"}`} style={{ width: "100%" }}>
          {plan.id === "pro" && trialDays > 0 ? `Start ${trialDays}-day free trial` : `Choose ${plan.name}`}
        </a>
      ) : (
        <a href={`/contact?topic=${plan.id}`} className={`site-btn ${dark ? "site-btn-light" : "site-btn-dark"}`} style={{ width: "100%" }}>Ask about {plan.name}</a>
      )}
      <ul style={{ listStyle: "none", margin: 0, padding: 0, display: "flex", flexDirection: "column", gap: 10 }}>
        {plan.highlights.map((h) => (
          <li key={h} style={{ display: "flex", gap: 10, font: "var(--type-body-sm)", color: ink }}>
            <Icon name="check" size={16} color={dark ? "#F7E6DE" : "#5E7A2E"} style={{ marginTop: 2 }} />{h}
          </li>
        ))}
      </ul>
    </article>
  );
}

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
  if (v === true) return <><Icon name="check" size={17} color="#5E7A2E" /><span className="sr-only">Included</span></>;
  if (v === false) return <span aria-label="Not included" style={{ color: "#AEAC96" }}>—</span>;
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
  return (
    <>
      <JsonLd data={{
        "@context": "https://schema.org", "@type": "Product", name: "Taskeni", description: "Task management for teams.", brand: { "@type": "Brand", name: "Taskeni" },
        offers: plans.map((p) => ({ "@type": "Offer", name: p.name, price: String(p.priceYearly ?? 0), priceCurrency: "USD", url: "https://taskeni.app/pricing", availability: p.available ? "https://schema.org/InStock" : "https://schema.org/PreOrder" })),
      }} />
      <PageHeader eyebrow="Pricing" title="Free for 10. Fair after that." intro="Every view, unlimited boards, the integrations and the apps for every screen are on every plan. Paid plans add room for more people, automations, reports, client links, and more Keni AI credits." />

      <Section style={{ paddingTop: 48 }}>
        <div style={{ display: "grid", gap: 14, gridTemplateColumns: "repeat(auto-fit, minmax(280px, 1fr))", alignItems: "start" }}>
          {plans.map((p) => <PlanCard key={p.id} plan={p} trialDays={p.id === "pro" ? live.plans.pro.trialDays : 0} />)}
        </div>
        <p style={{ ...T.meta, marginTop: 16 }}>Prices in US dollars, per member per month. Guests are free. Taxes may apply where you are.</p>
        <a href="/features/team-monitoring" className="price-team">
          <span className="price-team-ic"><Icon name="eye" size={18} /></span>
          <span className="price-team-t"><b>Team monitoring is on every plan, Free included.</b> See who’s on track and who needs support, today’s standup, hours against estimates, and alerts before work slips.</span>
          <span className="price-team-go">See how it works<Icon name="arrow-right" size={14} /></span>
        </a>
      </Section>

      <Divider />
      <Section labelledBy="free-h">
        <SectionHead id="free-h" eyebrow="Free plans side by side" title="What you get before you pay." intro="Taskeni Free next to Trello Free and Asana Personal, as published on their pricing pages in November 2026." />
        <div className="site-table-wrap" style={{ marginTop: 32 }}>
          <table className="site-table">
            <thead><tr><th scope="col" style={{ width: "34%" }}>On the free plan</th><th scope="col">Taskeni Free</th><th scope="col">Trello Free</th><th scope="col">Asana Personal</th></tr></thead>
            <tbody>
              {FREE_VS.map(([label, a, b, c]) => <tr key={label}><th scope="row">{label}</th><td>{a}</td><td>{b}</td><td>{c}</td></tr>)}
            </tbody>
          </table>
        </div>
        <p style={{ ...T.meta, marginTop: 14 }}>Checked November 2026. Sources and the full comparisons: <a href="/compare/trello">Taskeni vs Trello</a> and <a href="/compare/asana">Taskeni vs Asana</a>. Their plans may have changed since.</p>
      </Section>

      <Divider />
      <Section labelledBy="compare-h">
        <SectionHead id="compare-h" eyebrow="Compare plans" title="Everything in each plan." />
        <div className="site-table-wrap" style={{ marginTop: 32 }}>
          <table className="site-table">
            <thead>
              <tr><th scope="col" style={{ width: "40%" }}>Feature</th>{plans.map((p) => <th key={p.id} scope="col">{p.name}</th>)}</tr>
            </thead>
            {ROWS.map((g) => (
              <tbody key={g.group}>
                <tr><th scope="rowgroup" colSpan={4} style={{ background: "var(--s-page)", font: "var(--weight-medium) 13px/1 var(--font-core)", letterSpacing: ".04em", textTransform: "uppercase", color: "var(--s-ink-2)" }}>{g.group}</th></tr>
                {g.rows.map((r) => (
                  <tr key={r.label}><th scope="row">{r.label}</th>{plans.map((p) => <td key={p.id}><Cell v={r.values(p)} /></td>)}</tr>
                ))}
              </tbody>
            ))}
          </table>
        </div>
      </Section>

      <Divider />
      <Section labelledBy="ai-h">
        <div className="site-two">
          <div>
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img src="/brand/keni-ai-mark.svg" alt="" width={48} height={48} style={{ display: "block", marginBottom: 20 }} />
            <SectionHead id="ai-h" eyebrow="Keni AI, priced in the open" title="Credits that follow what Keni AI actually costs." intro="Instead of a vague limit, every Keni AI request uses credits in line with its real cost, so a quick helper costs little and a long recap costs more." />
            <div style={{ marginTop: 22 }}><ButtonLink href="/blog/how-we-price-ai" tone="light" icon="arrow-right">How we price Keni AI</ButtonLink></div>
          </div>
          <div style={{ display: "grid", gap: 10 }}>
            {[
              ["keni-ai", "Quick helpers", `About ${quickHelper} credits: turn notes into tasks, catch up on a task.`, "#F7E6DE"],
              ["file-text", "Recaps and bigger questions", `About ${longRecap} credits for a long weekly recap or a request with lots of context.`, "#A9D0D4"],
              ["repeat", "Monthly allowance", `Free: ${fmt(PLANS.free.aiCreditsPerWorkspace)} per workspace. Pro: ${fmt(PLANS.pro.aiCreditsPerMember)} per member. Business: ${fmt(PLANS.business.aiCreditsPerMember)} per member. Pooled across the workspace.`, "#B4D18E"],
              ["zap", "Top-ups", pack ? `From ${fmt(pack.credits)} credits for ${money(pack.priceUsd)}, used after the allowance. They don't expire.` : "Used after the allowance. They don't expire.", "#F0CDBF"],
            ].map(([icon, title, body, bg]) => (
              <div key={title} className="site-card" style={{ display: "flex", gap: 14, alignItems: "flex-start" }}>
                <span style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", width: 36, height: 36, borderRadius: "var(--radius-control)", background: bg, flex: "0 0 auto" }}><Icon name={icon} size={16} color="#1E2120" /></span>
                <div><h3 style={{ margin: 0, font: "var(--weight-medium) 16px/1.3 var(--font-core)" }}>{title}</h3><p style={{ ...T.body, marginTop: 4 }}>{body}</p></div>
              </div>
            ))}
          </div>
        </div>
      </Section>

      <Faq items={FAQ} />
      <AppsBand />
      <CtaBand />
    </>
  );
}
