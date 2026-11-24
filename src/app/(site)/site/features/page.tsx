import type { Metadata } from "next";
import { FEATURES } from "@/site/content/features";
import { FeatureIndex } from "@/site/FeatureTemplate";
import { CtaBand, PageHeader, StartButtons } from "@/site/ui";
import { AppsBand } from "@/site/AppsBand";

export const metadata: Metadata = {
  title: "Features",
  description: "Five views, subtasks and dependencies, time tracking, built-in Power-Ups, Keni AI, automations, reports, integrations, and apps for Mac, Windows, Linux, iPhone, iPad and Android.",
  alternates: { canonical: "/features" },
};

export default function FeaturesPage() {
  return (
    <>
      <PageHeader eyebrow="Features" title="Everything a small team runs on." intro="Views, tasks, planning, the Power-Ups Trello sells separately, Keni AI and the integrations. All part of Taskeni itself, on every plan unless marked." actions={<StartButtons secondary={{ href: "/pricing", label: "See pricing" }} />} />
      <FeatureIndex pages={FEATURES} base="/features" />
      <AppsBand />
      <CtaBand />
    </>
  );
}
