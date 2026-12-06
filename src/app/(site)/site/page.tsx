import type { Metadata } from "next";
import TailorHome from "@/site/landing/tailor/TailorHome";
import { APP_STORE_URL, JsonLd, SITE_URL, SUPPORT_EMAIL } from "@/site/ui";
import { PLANS } from "@/shared/plans";
import { RELEASE_LABELS } from "@/shared/version";
import { CHANGELOG } from "@/site/content/changelog";
import { formatDate } from "@/site/content/load";
import { livePrices, withLivePrices } from "@/site/livePrices";
import { siteApps } from "@/site/appStatus";
import { homeFaq } from "@/site/landing/home/faq";
import { COMPANY } from "@/shared/company";

const DESCRIPTION = "Boards, five views, Keni AI, and apps for Mac, iPhone and iPad. Every view on every plan, free for up to 10 members.";

export const metadata: Metadata = {
  title: { absolute: "Taskeni: task management for every team" },
  description: DESCRIPTION,
  alternates: { canonical: "/" },
  openGraph: { title: "Taskeni: all the work, every view, every screen", description: DESCRIPTION, url: "/" },
};

export default async function HomePage() {
  const [live, apps] = await Promise.all([livePrices(), siteApps()]);
  const faq = homeFaq(apps);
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
      <TailorHome prices={live} faq={faq} />
    </>
  );
}
