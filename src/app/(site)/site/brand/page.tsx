import type { Metadata } from "next";
import { Applications, Colors, Img, Logo, Motion, Overview, Typography, VisualLanguage, Voice } from "@/site/brand/sections";
import { SectionNav } from "@/site/brand/SectionNav";
import { BreadcrumbLd, Icon, SUPPORT_EMAIL } from "@/site/ui";
import "@/site/brand/brand.css";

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
        <Img className="bg-hero-logo" src="/brand/taskeni-logo.svg" alt="Taskeni" w={1884} h={512} eager />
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
          <div className="bg-end">
            <p>Need something that isn’t here? Write to <a href={`mailto:${SUPPORT_EMAIL}`}>{SUPPORT_EMAIL}</a>.</p>
            <a href="#top" className="tl-btn tl-btn-soft"><Icon name="arrow-up" size={15} />Back to top</a>
          </div>
        </div>
      </div>
    </>
  );
}
