import { Suspense } from "react";
import { siteApps } from "./appStatus";
import { availability, listNames } from "./apps";
import { AppPills, DownloadButton } from "./PlatformDownload";
import { Section, SectionHead } from "./ui";

/* "Taskeni on every screen": the visitor's download and every app, for the pricing and features
   pages (src/site/apps.ts holds the links, appStatus.ts which are out). */
async function Band() {
  const apps = await siteApps();
  const { live, soon } = availability(apps);
  return (
    <Section id="apps" labelledBy="apps-band-h" style={{ paddingTop: 88, scrollMarginTop: 80 }}>
      <SectionHead id="apps-band-h" eyebrow="Apps" title="Taskeni on every screen."
        intro={`Download it for ${listNames(live)}${soon.length ? `, with ${listNames(soon)} coming soon` : ""}. Or open it in any browser. The apps are on every plan, Free included.`} />
      <div style={{ display: "flex", flexDirection: "column", gap: 16, marginTop: 24 }}>
        <div style={{ display: "flex", gap: 10, flexWrap: "wrap" }}>
          <DownloadButton apps={apps} className="site-btn site-btn-dark" />
          <a href="/download" className="site-btn site-btn-light">All apps</a>
        </div>
        <AppPills apps={apps} className="site-app-pills" soonClassName="site-soon" />
      </div>
    </Section>
  );
}

export function AppsBand() {
  return <Suspense fallback={<div aria-hidden style={{ height: 260 }} />}><Band /></Suspense>;
}
