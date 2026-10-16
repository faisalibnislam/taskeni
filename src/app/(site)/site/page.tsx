import type { Metadata } from "next";
import Landing from "@/site/landing/Landing";
import { JsonLd, SITE_URL, SUPPORT_EMAIL } from "@/site/ui";
import { PLANS } from "@/shared/plans";
import { livePrices, withLivePrices } from "@/site/livePrices";

export const metadata: Metadata = {
  title: { absolute: "Taskeni: team task management with Board, Table, and Timeline views built in" },
  description: "Taskeni is task management for small teams: Kanban boards plus List, Table, Calendar, and Timeline views, with subtasks, time tracking, reminders, and recurring tasks built in. Free to start.",
  alternates: { canonical: "/" },
  openGraph: { title: "Taskeni: the Trello alternative with every view built in", description: "Kanban boards plus Table and Timeline views, subtasks, time tracking, and custom fields for design, development, and marketing teams.", url: "/" },
};

const FAQ = [
  ["Is Taskeni a good Trello alternative?", "Yes. Taskeni uses the same boards, lists, and cards, so your team keeps the way it already works. It adds Table and Timeline views, subtasks with blocked-by links, time tracking, custom fields, and recurring tasks without extra add-ons."],
  ["How do I move from Trello to Taskeni?", "Create a workspace, add a board for each Trello board, and recreate your lists. Invite your team by email, then move open cards over as tasks. Most teams start with one active board and bring the rest across as they finish."],
  ["Does Taskeni have a Kanban board?", "Yes. Board view is a Kanban board with drag-and-drop cards, task limits per list, and a completion list that closes tasks when they land in it."],
  ["Can I invite clients or freelancers?", "Yes. Invite them as guests to a single board. Guests only see the boards they are added to."],
  ["Is AI on by default?", "No. AI helpers are off until a workspace owner or admin turns them on, and nothing from your workspace is sent to the model provider before that. When the assistant suggests changes, nothing happens until you review them and click Apply."],
  ["Is my data secure?", "Taskeni supports two-step verification with backup codes, private boards, expiring invite links, and sign-in protection against repeated wrong passwords. You can export your workspace or personal data at any time."],
];

export default async function HomePage() {
  const live = await livePrices();
  const offers = Object.values(PLANS).map((p) => withLivePrices(p, live)).map((p) => ({
    "@type": "Offer", name: p.name, price: String(p.priceYearly ?? 0), priceCurrency: "USD",
    availability: p.available ? "https://schema.org/InStock" : "https://schema.org/PreOrder",
    ...(p.priceYearly ? { priceSpecification: { "@type": "UnitPriceSpecification", price: p.priceYearly, priceCurrency: "USD", unitText: "member per month, billed yearly" } } : {}),
  }));
  return (
    <>
      <JsonLd data={{
        "@context": "https://schema.org",
        "@graph": [
          { "@type": "Organization", "@id": SITE_URL + "/#org", name: "Taskeni", url: SITE_URL, logo: SITE_URL + "/brand/taskeni-logo.svg", email: SUPPORT_EMAIL },
          { "@type": "WebSite", "@id": SITE_URL + "/#site", name: "Taskeni", url: SITE_URL, publisher: { "@id": SITE_URL + "/#org" } },
          { "@type": "SoftwareApplication", name: "Taskeni", applicationCategory: "BusinessApplication", applicationSubCategory: "Project management", operatingSystem: "Web, iOS, macOS", url: SITE_URL, description: "Task management for teams: Kanban boards plus List, Table, Calendar, and Timeline views, subtasks, time tracking, custom fields, and recurring tasks.", offers, publisher: { "@id": SITE_URL + "/#org" } },
          { "@type": "FAQPage", mainEntity: FAQ.map(([q, a]) => ({ "@type": "Question", name: q, acceptedAnswer: { "@type": "Answer", text: a } })) },
        ],
      }} />
      <Landing prices={live} faq={FAQ} />
    </>
  );
}
