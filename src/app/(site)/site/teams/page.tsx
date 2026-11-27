import type { Metadata } from "next";
import { TEAMS } from "@/site/content/teams";
import { CrumbsLd, PageTop, Screen } from "@/site/landing/pages/bits";
import { TeamIndex } from "@/site/landing/pages/TeamPage";
import { Section, StartButtons } from "@/site/ui";

export const metadata: Metadata = {
  title: { absolute: "Taskeni for marketing, design, dev and agency teams" },
  description: "How marketing, design, development and agency teams plan and ship work in Taskeni, with timelines, design reviews, sprints and client sharing on one board.",
  alternates: { canonical: "/teams" },
};

const CRUMBS = [{ href: "/", label: "Home" }, { href: "/teams", label: "Teams" }];

export default function TeamsPage() {
  return (
    <>
      <CrumbsLd crumbs={CRUMBS} />
      <PageTop crumbs={CRUMBS} title="Set up the board the way your team works"
        intro="Pages for marketing, design, development and agency work, each with the lists, views and settings that kind of team starts with."
        actions={<StartButtons secondary={{ href: "/features", label: "All features" }} />}
      >
        <Screen view="board" label="A Taskeni board with lists for each stage of the work" />
      </PageTop>
      <Section><TeamIndex pages={TEAMS} /></Section>
    </>
  );
}
