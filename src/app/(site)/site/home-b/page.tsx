import type { Metadata } from "next";
import TailorHome from "@/site/landing/tailor/TailorHome";

/*
 * Landing variant B, for review beside the current home page (/). Laid out after teamtailor.com's
 * section rhythm in Taskeni's palette; see src/site/landing/tailor/TailorHome.jsx. Not in the
 * sitemap and not indexed until the owner picks a variant.
 */
export const metadata: Metadata = {
  title: { absolute: "Taskeni: task management for every team (variant B)" },
  description: "Boards, five views, Keni AI, and apps for Mac, iPhone and iPad. Free for up to 10 members.",
  alternates: { canonical: "/" },
  robots: { index: false, follow: true },
};

export default function HomeVariantB() {
  return <TailorHome />;
}
