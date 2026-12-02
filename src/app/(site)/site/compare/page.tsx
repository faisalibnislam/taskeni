import type { Metadata } from "next";
import { COMPARES } from "@/site/content/compare";
import { TAGLINES } from "@/site/content/compare/taglines";
import { BreadcrumbLd, Icon, Section, StartButtons } from "@/site/ui";
import { quickFor } from "@/site/landing/compare/match";
import { Picker } from "@/site/landing/compare/Picker";
import { ViewsShowcase } from "@/site/landing/compare/ViewsShowcase";
import "@/site/landing/compare/compare.css";

export const metadata: Metadata = {
  title: { absolute: "Taskeni vs Trello, Asana, ClickUp and more" },
  description: "Taskeni compared with Trello, Asana, ClickUp, monday.com, Notion, Linear, Basecamp, and Plane: features, plans, and where each fits best.",
  alternates: { canonical: "/compare" },
};

/*
 * The comparisons at a glance. Each card's line comes from src/site/content/compare/taglines.ts and
 * its quick row from that tool's own dated table (src/site/content/compare/<slug>.ts), so nothing
 * here is a new claim. "On every plan" restates the Taskeni side of those tables.
 */
const EVERY_PLAN: [string, string][] = [
  ["layout-grid", "Board, List, Table, Calendar, and Timeline views"],
  ["sliders-horizontal", "Custom fields"],
  ["link", "Subtasks and blocked-by links"],
  ["clock", "Time tracking with estimates"],
  ["repeat", "Recurring tasks"],
  ["code", "MCP server, REST API, and webhooks"],
  ["keni-ai", "Keni AI, off until an owner turns it on (100 credits a month on Free)"],
];

export default function CompareIndex() {
  const items = COMPARES.map((c, i) => ({ slug: c.slug, name: c.name, tagline: TAGLINES[c.slug] ?? "", asOf: c.asOf, quick: quickFor(c), i }));
  return (
    <>
      <BreadcrumbLd items={[{ href: "/", label: "Home" }, { href: "/compare", label: "Compare" }]} />
      <header className="site-sec site-sec-head"><div className="site-sec-in" style={{ maxWidth: 1180 }}>
        <h1 className="cp-h1" style={{ maxWidth: "16ch" }}>How Taskeni compares</h1>
        <p className="cp-lead">Dated comparisons with sources, including where the other tool fits better.</p>
        <Picker items={items} quick />
      </div></header>

      <Section labelledBy="plan-h">
        <div className="cp-plan">
          <div>
            <h2 id="plan-h" className="cp-h2">On every Taskeni plan</h2>
            <p className="cp-intro">Free for up to 10 members, and guests don&apos;t count.</p>
            <ul className="cp-plan-list">
              {EVERY_PLAN.map(([icon, text]) => <li key={text}><Icon name={icon} size={18} />{text}</li>)}
            </ul>
            <div style={{ marginTop: 28 }}><StartButtons secondary={{ href: "/pricing", label: "See pricing" }} /></div>
          </div>
          <ViewsShowcase />
        </div>
      </Section>
    </>
  );
}
