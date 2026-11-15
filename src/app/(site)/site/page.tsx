import type { Metadata } from "next";
import Home from "@/site/landing/home/Home";
import { APP_STORE_URL, JsonLd, SITE_URL, SUPPORT_EMAIL } from "@/site/ui";
import { PLANS } from "@/shared/plans";
import { RELEASE_LABELS } from "@/shared/version";
import { CHANGELOG } from "@/site/content/changelog";
import { formatDate } from "@/site/content/load";
import { livePrices, withLivePrices } from "@/site/livePrices";

const DESCRIPTION = "Boards, five views, Keni AI and native iPhone, iPad and Mac apps. Every view on every plan, free for up to 10 members.";

export const metadata: Metadata = {
  title: { absolute: "Taskeni: task management for small teams" },
  description: DESCRIPTION,
  alternates: { canonical: "/" },
  openGraph: { title: "Taskeni: all the work, every view, every screen", description: DESCRIPTION, url: "/" },
};

const FAQ = [
  ["Is Taskeni a good Trello alternative?", "Yes. Taskeni uses the same boards, lists and cards, so your team keeps the way it already works. It adds Table, Calendar and Timeline views, subtasks with blocked-by links, time tracking, and the things Trello sells as Power-Ups, like votes, swimlanes, number totals and stale-work signals, on the free plan."],
  ["How do I move from Trello to Taskeni?", "Export a Trello board as JSON (board menu → Print, export and share → Export as JSON), then choose Import from Trello in Taskeni. Lists, cards, descriptions, checklists, labels, dates and matched assignees come across. Invite your team first so assignees match by email. From Asana or anywhere else, import a CSV into a board."],
  ["Are there iPhone, iPad and Mac apps?", "Yes. Native apps for iPhone, iPad and Mac are available now, in sync with the web. The Mac app adds a menu bar with quick add (⌃⌥Space), Today, Upcoming and your Inbox. Taskeni also runs in any browser."],
  ["How much does Taskeni cost?", "Free for up to 10 members, with every view. Pro and Business are billed per member, and guests are always free. Pro has a 14-day free trial. See the pricing page for the details."],
  ["Is Keni AI on by default?", "No. Keni AI is off until a workspace owner or admin turns it on, and nothing from your workspace is sent to the model provider before that. When Keni AI suggests changes, nothing happens until you review them and click Apply. Use is metered in credits, and you can see the count."],
  ["Can I invite clients or freelancers?", "Yes. Invite them as guests to a single board; guests only see the boards they're added to and don't count as members. On Pro, you can also share a read-only link to a board."],
  ["Is my data secure?", "Taskeni supports two-step verification with backup codes, private boards, expiring invite links, signed webhooks and sign-in protection against repeated wrong passwords. You can export your workspace or personal data at any time."],
];

export default async function HomePage() {
  const live = await livePrices();
  const offers = Object.values(PLANS).map((p) => withLivePrices(p, live)).map((p) => ({
    "@type": "Offer", name: p.name, price: String(p.priceYearly ?? 0), priceCurrency: "USD",
    availability: p.available ? "https://schema.org/InStock" : "https://schema.org/PreOrder",
    ...(p.priceYearly ? { priceSpecification: { "@type": "UnitPriceSpecification", price: p.priceYearly, priceCurrency: "USD", unitText: "member per month, billed yearly" } } : {}),
  }));
  // The three newest numbered releases, for the "shipped in the open" strip and the hero's version line.
  const releases = CHANGELOG.filter((e) => e.version).slice(0, 3).map((e) => ({
    version: e.version!, title: e.title, date: formatDate(e.date), releaseLabel: e.release ? RELEASE_LABELS[e.release] : "",
  }));
  return (
    <>
      <JsonLd data={{
        "@context": "https://schema.org",
        "@graph": [
          { "@type": "Organization", "@id": SITE_URL + "/#org", name: "Taskeni", url: SITE_URL, logo: SITE_URL + "/brand/taskeni-logo.svg", email: SUPPORT_EMAIL },
          { "@type": "WebSite", "@id": SITE_URL + "/#site", name: "Taskeni", url: SITE_URL, publisher: { "@id": SITE_URL + "/#org" } },
          {
            "@type": "SoftwareApplication", name: "Taskeni", applicationCategory: "BusinessApplication", applicationSubCategory: "Project management",
            operatingSystem: "Web, iOS, iPadOS, macOS", url: SITE_URL, ...(releases[0] ? { softwareVersion: releases[0].version } : {}),
            description: "Task management for small teams: boards with List, Table, Calendar and Timeline views, Keni AI, and native iPhone, iPad and Mac apps.",
            offers, publisher: { "@id": SITE_URL + "/#org" },
          },
          ...(APP_STORE_URL ? [{ "@type": "MobileApplication", name: "Taskeni", operatingSystem: "iOS, iPadOS", applicationCategory: "BusinessApplication", installUrl: APP_STORE_URL, offers: { "@type": "Offer", price: "0", priceCurrency: "USD" }, publisher: { "@id": SITE_URL + "/#org" } }] : []),
          { "@type": "FAQPage", mainEntity: FAQ.map(([q, a]) => ({ "@type": "Question", name: q, acceptedAnswer: { "@type": "Answer", text: a } })) },
        ],
      }} />
      <Home prices={live} faq={FAQ} releases={releases} appStoreUrl={APP_STORE_URL} />
    </>
  );
}
