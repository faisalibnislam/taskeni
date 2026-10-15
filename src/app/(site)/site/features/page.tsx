import type { Metadata } from "next";
import { FEATURES } from "@/site/content/features";
import { FeatureIndex } from "@/site/FeatureTemplate";
import { CtaBand, PageHeader, StartButtons } from "@/site/ui";

export const metadata: Metadata = {
  title: "Features",
  description: "Boards with five views, tasks with subtasks and dependencies, time tracking, recurring work, automations, AI helpers, reports, and integrations, all in Taskeni.",
  alternates: { canonical: "/features" },
};

export default function FeaturesPage() {
  return (
    <>
      <PageHeader eyebrow="Features" title="The tools a working day needs, built in." intro="Everything below is part of Taskeni itself, not an add-on to install or license." actions={<StartButtons secondary={{ href: "/pricing", label: "See pricing" }} />} />
      <FeatureIndex pages={FEATURES} base="/features" />
      <CtaBand />
    </>
  );
}
