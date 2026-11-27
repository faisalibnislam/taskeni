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
  title: { absolute: "Taskeni: task management for small teams" },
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
    `Yes for ${listNames(live)}: download ${live.length === 1 ? "it" : "them"} from the download page, in sync with the web. ` +
    (soon.length ? `${listNames(soon)} ${soon.length === 1 ? "is" : "are"} coming soon. ` : "") +
    "The Mac app adds a menu bar with quick add (⌃⌥Space), Today, Upcoming and your Inbox; Windows and Linux get a tray icon with quick add. Taskeni also runs in any browser at app.taskeni.app."];
}

const FAQ = [
  ["Is Taskeni a good Trello alternative?", "Yes. Taskeni uses the same boards, lists and cards, so your team keeps the way it already works. It adds Table, Calendar and Timeline views, subtasks with blocked-by links, time tracking, and the things Trello sells as Power-Ups, like votes, swimlanes, number totals and stale-work signals, on the free plan."],
  ["How do I move from Trello to Taskeni?", "Export a Trello board as JSON (board menu → Print, export and share → Export as JSON), then choose Import from Trello in Taskeni. Lists, cards, descriptions, checklists, labels, dates and matched assignees come across. Invite your team first so assignees match by email. From Asana or anywhere else, import a CSV into a board."],
  APPS_FAQ,
  ["How much does Taskeni cost?", "Free for up to 10 members, with every view. Pro and Business are billed per member, and guests are always free. Pro has a 14-day free trial. See the pricing page for the details."],
  ["Is Keni AI on by default?", "No. Keni AI is off until a workspace owner or admin turns it on, and nothing from your workspace is sent to the model provider before that. When Keni AI suggests changes, nothing happens until you review them and click Apply. Use is metered in credits, and you can see the count."],
  ["Can I invite clients or freelancers?", "Yes. Invite them as guests to a single board; guests only see the boards they're added to and don't count as members. On Pro, you can also share a read-only link to a board."],
  ["Is my data secure?", "Taskeni supports two-step verification with backup codes, private boards, expiring invite links, signed webhooks and sign-in protection against repeated wrong passwords. You can export your workspace or personal data at any time."],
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
            description: "Task management for small teams: boards with List, Table, Calendar and Timeline views, Keni AI, and apps for every screen.",
            offers, publisher: { "@id": SITE_URL + "/#org" },
          },
          ...(APP_STORE_URL ? [{ "@type": "MobileApplication", name: "Taskeni", operatingSystem: "iOS, iPadOS", applicationCategory: "BusinessApplication", installUrl: APP_STORE_URL, offers: { "@type": "Offer", price: "0", priceCurrency: "USD" }, publisher: { "@id": SITE_URL + "/#org" } }] : []),
          { "@type": "FAQPage", mainEntity: faq.map(([q, a]) => ({ "@type": "Question", name: q, acceptedAnswer: { "@type": "Answer", text: a } })) },
        ],
      }} />
      <Home prices={live} faq={faq} apps={apps} news={releases[0] ? { version: releases[0].version, title: releases[0].title } : null} />
    </>
  );
}
