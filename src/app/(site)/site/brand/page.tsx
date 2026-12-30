import type { Metadata } from "next";
import { LOGO_ART } from "@/site/brand/art";
import { HeroLogo } from "@/site/brand/Hero";
import { Applications, Colors, Logo, Merchandise, Motion, Overview, Social, Typography, VisualLanguage, Voice } from "@/site/brand/sections";
import { SectionNav } from "@/site/brand/SectionNav";
import { BreadcrumbLd, Icon, SUPPORT_EMAIL } from "@/site/ui";
import "@/site/brand/brand.css";
import "@/site/brand/merch.css";
import "@/site/brand/social.css";

/* taskeni.app/brand: how the brand looks, sounds and moves, documented from what ships.
   Files under /brand/… (the logos) are served from public/brand and keep their addresses. */

export const metadata: Metadata = {
  title: { absolute: "Taskeni brand guidelines" },
  description: "Taskeni’s logo, colors, typography, voice and motion, documented from the live website and app. For designers, developers, marketing and partners.",
  alternates: { canonical: "/brand" },
};

export default function BrandPage() {
  return (
    <>
      <BreadcrumbLd items={[{ href: "/", label: "Home" }, { href: "/brand", label: "Brand guidelines" }]} />
      <header className="bg-hero" id="top">
        <HeroLogo art={LOGO_ART} />
        <div className="bg-hero-copy">
          <h1 className="tl-h1">Taskeni brand guidelines</h1>
          <p>How Taskeni looks, sounds and moves, taken from the live website and app.</p>
        </div>
      </header>
      <div className="bg-layout">
        <SectionNav />
        <div className="bg-body">
          <Overview />
          <Voice />
          <Logo />
          <Colors />
          <Typography />
          <VisualLanguage />
          <Motion />
          <Applications />
          <Social />
          <Merchandise />
          <div className="bg-end">
            <p>Need something that isn’t here? Write to <a href={`mailto:${SUPPORT_EMAIL}`}>{SUPPORT_EMAIL}</a>.</p>
            <a href="#top" className="tl-btn tl-btn-soft"><Icon name="arrow-up" size={15} />Back to top</a>
          </div>
        </div>
      </div>
    </>
  );
}
