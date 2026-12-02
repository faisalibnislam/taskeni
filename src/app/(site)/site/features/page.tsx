import type { Metadata } from "next";
import { FEATURES } from "@/site/content/features";
import { FeatureIndex } from "@/site/FeatureTemplate";
import { BreadcrumbLd, PageHeader, StartButtons } from "@/site/ui";

export const metadata: Metadata = {
  title: "Features: views, time tracking, Keni AI and apps",
  description: "Five views, subtasks, time tracking, built-in Power-Ups, Keni AI, automations, reports, integrations, and apps for every screen. Most of it on Free.",
  alternates: { canonical: "/features" },
};

export default function FeaturesPage() {
  return (
    <>
      <BreadcrumbLd items={[{ href: "/", label: "Home" }, { href: "/features", label: "Features" }]} />
      <PageHeader title="Everything your team runs on" intro="Views, tasks, planning, the Power-Ups Trello teams add, Keni AI and the integrations are all part of Taskeni. Each card says which plan it needs." actions={<StartButtons secondary={{ href: "/pricing", label: "See pricing" }} />} />
      <FeatureIndex pages={FEATURES} base="/features" />
    </>
  );
}
