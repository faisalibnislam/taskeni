import type { Metadata } from "next";
import { TEAMS } from "@/site/content/teams";
import { FeatureIndex } from "@/site/FeatureTemplate";
import { CtaBand, PageHeader, StartButtons } from "@/site/ui";

export const metadata: Metadata = {
  title: "Taskeni for teams",
  description: "How marketing, design, development, and agency teams run their work in Taskeni: boards, timelines, reviews, sprints, and client sharing.",
  alternates: { canonical: "/teams" },
};

export default function TeamsPage() {
  return (
    <>
      <PageHeader eyebrow="Teams" title="One board, run the way your team works." intro="Real workflows for the teams Taskeni is built for." actions={<StartButtons secondary={{ href: "/features", label: "All features" }} />} />
      <FeatureIndex pages={TEAMS} base="/teams" />
      <CtaBand />
    </>
  );
}
