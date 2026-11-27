import type { Metadata } from "next";
import Home from "@/site/landing/home/Home";
import { APP_STORE_URL, JsonLd, SITE_URL, SUPPORT_EMAIL } from "@/site/ui";
import { PLANS } from "@/shared/plans";
import { RELEASE_LABELS } from "@/shared/version";
import { CHANGELOG } from "@/site/content/changelog";
import { formatDate } from "@/site/content/load";
import { livePrices, withLivePrices } from "@/site/livePrices";
import { siteApps } from "@/site/appStatus";
import { availability, listNames, type AppEntry } from "@/site/apps";
import { COMPANY } from "@/shared/company";

const DESCRIPTION = "Boards, five views, Keni AI, and apps for the Mac, Windows and more. Every view on every plan, free for up to 10 members.";

export const metadata: Metadata = {
  title: { absolute: "Taskeni: task management for every team" },
  description: DESCRIPTION,
  alternates: { canonical: "/" },
  openGraph: { title: "Taskeni: all the work, every view, every screen", description: DESCRIPTION, url: "/" },
};

/** Placeholder in FAQ for the apps answer, which depends on which apps are out (see appsFaq). */
const APPS_FAQ = ["", ""];

/** "Is there an app for …?", answered from the apps that are out today. */
function appsFaq(apps: AppEntry[]): [string, string] {
  const { live, soon } = availability(apps);
  return ["Is there a Taskeni app for my computer and phone?",
    `Yes for ${listNames(live)}, synced with the web. ` +
    (soon.length ? `${listNames(soon)} ${soon.length === 1 ? "is" : "are"} coming soon. ` : "") +
    "Taskeni also runs in any browser at app.taskeni.app."];
}

const FAQ = [
  ["Is Taskeni a good Trello alternative?", "Yes. It has the same boards, lists and cards, plus Table, Calendar and Timeline views, subtasks, time tracking, votes and swimlanes on the free plan."],
  ["How do I move from Trello to Taskeni?", "Export the board as JSON in Trello, then choose Import from Trello in Taskeni. Lists, cards, checklists, labels, dates and assignees come across. Anything else imports from a CSV."],
  APPS_FAQ,
  ["How much does Taskeni cost?", "Free for up to 10 members, with every view. Pro and Business are billed per member, guests are free, and Pro has a 14-day trial."],
  ["Is Keni AI on by default?", "No. An owner or admin has to turn it on, and no workspace data reaches the model before then. Suggested changes wait until you click Apply."],
];

export default async function HomePage() {
  const [live, apps] = await Promise.all([livePrices(), siteApps()]);
  const faq = FAQ.map((f) => (f === APPS_FAQ ? appsFaq(apps) : f)) as [string, string][];
  const osNames: Record<string, string> = { mac: "macOS", windows: "Windows", linux: "Linux", ios: "iOS, iPadOS", android: "Android" };
  const operatingSystem = ["Web", ...apps.filter((a) => a.live && osNames[a.id]).map((a) => osNames[a.id])].join(", ");
  const offers = Object.values(PLANS).map((p) => withLivePrices(p, live)).map((p) => ({
    "@type": "Offer", name: p.name, price: String(p.priceYearly ?? 0), priceCurrency: "USD",
    availability: p.available ? "https://schema.org/InStock" : "https://schema.org/PreOrder",
    ...(p.priceYearly ? { priceSpecification: { "@type": "UnitPriceSpecification", price: p.priceYearly, priceCurrency: "USD", unitText: "member per month, billed yearly" } } : {}),
  }));
  // The newest numbered release, for the JSON-LD version.
  const releases = CHANGELOG.filter((e) => e.version).slice(0, 3).map((e) => ({
    version: e.version!, title: e.title, date: formatDate(e.date), releaseLabel: e.release ? RELEASE_LABELS[e.release] : "",
  }));
  return (
    <>
      <JsonLd data={{
        "@context": "https://schema.org",
        "@graph": [
          { "@type": "Organization", "@id": SITE_URL + "/#org", name: "Taskeni", legalName: COMPANY.name, url: SITE_URL, logo: SITE_URL + "/brand/taskeni-logo.svg", email: SUPPORT_EMAIL,
            address: { "@type": "PostalAddress", streetAddress: COMPANY.street, addressLocality: COMPANY.city, addressRegion: COMPANY.region, postalCode: COMPANY.postalCode, addressCountry: COMPANY.countryCode },
            parentOrganization: { "@type": "Organization", name: COMPANY.name, url: COMPANY.website } },
          { "@type": "WebSite", "@id": SITE_URL + "/#site", name: "Taskeni", url: SITE_URL, publisher: { "@id": SITE_URL + "/#org" } },
          {
            "@type": "SoftwareApplication", name: "Taskeni", applicationCategory: "BusinessApplication", applicationSubCategory: "Project management",
            operatingSystem, url: SITE_URL, ...(releases[0] ? { softwareVersion: releases[0].version } : {}),
            description: "Task management for teams of any size: boards with List, Table, Calendar and Timeline views, Keni AI, and apps for every screen.",
            offers, publisher: { "@id": SITE_URL + "/#org" },
          },
          ...(APP_STORE_URL ? [{ "@type": "MobileApplication", name: "Taskeni", operatingSystem: "iOS, iPadOS", applicationCategory: "BusinessApplication", installUrl: APP_STORE_URL, offers: { "@type": "Offer", price: "0", priceCurrency: "USD" }, publisher: { "@id": SITE_URL + "/#org" } }] : []),
          { "@type": "FAQPage", mainEntity: faq.map(([q, a]) => ({ "@type": "Question", name: q, acceptedAnswer: { "@type": "Answer", text: a } })) },
        ],
      }} />
      <Home prices={live} faq={faq} apps={apps} />
    </>
  );
}
