import { Suspense } from "react";
import { siteApps } from "./appStatus";
import { availability, listNames } from "./apps";
import { AppPills, DownloadButton } from "./PlatformDownload";
import { Section } from "./ui";
import "./landing/pages/pages.css";

/* "Taskeni on every screen": the visitor's download and every app, for the pricing and features
   pages (src/site/apps.ts holds the links, appStatus.ts which are out). Styles: landing/pages/pages.css. */
async function Band() {
  const apps = await siteApps();
  const { live, soon } = availability(apps);
  return (
    <Section id="apps" labelledBy="apps-band-h" style={{ scrollMarginTop: 80 }}>
      <div className="mp-head">
        <h2 id="apps-band-h" className="mp-h2">Taskeni on every screen</h2>
        <p className="mp-lead">
          Apps for {listNames(live)}{soon.length ? `, with ${listNames(soon)} coming soon` : ""}. They&apos;re on every plan, Free included, and Taskeni also runs in any browser.
        </p>
      </div>
      <div className="mp-stack" style={{ gap: 16, marginTop: 24 }}>
        <div className="mp-btns">
          <DownloadButton apps={apps} className="site-btn site-btn-dark" />
          <a href="/download" className="site-btn site-btn-light">All apps</a>
        </div>
        <AppPills apps={apps} className="site-app-pills mp-pills" soonClassName="site-soon" />
      </div>
    </Section>
  );
}

export function AppsBand() {
  return <Suspense fallback={<div aria-hidden style={{ height: 260 }} />}><Band /></Suspense>;
}
