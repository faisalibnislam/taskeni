import type { Metadata } from "next";
import { Suspense } from "react";
import { MockFrame } from "@/site/FeatureTemplate";
import { macRelease, type MacRelease } from "@/site/macRelease";
import { APP_URL, ButtonLink, CtaBand, Divider, Faq, FILLS, Icon, JsonLd, PageHeader, Section, SectionHead, SITE_URL, T } from "@/site/ui";

export const metadata: Metadata = {
  title: "Download Taskeni for Mac",
  description: "The Taskeni Mac app: every board in its own window, quick add from the menu bar, notifications and a Dock badge. Free, notarized by Apple, and it keeps itself up to date.",
  alternates: { canonical: "/download" },
  openGraph: { title: "Download Taskeni for Mac", url: "/download" },
};

const MACOS_NAMES: Record<string, string> = { "15": "Sequoia", "26": "Tahoe", "27": "27" };
const macosLabel = (min: string) => {
  const major = min.split(".")[0];
  return `macOS ${major}${MACOS_NAMES[major] && MACOS_NAMES[major] !== major ? ` ${MACOS_NAMES[major]}` : ""} or later`;
};
const mb = (bytes: number) => (bytes ? `${(bytes / 1024 / 1024).toFixed(1)} MB` : "");
const dateOf = (iso: string) => {
  const d = new Date(iso);
  return Number.isNaN(d.getTime()) ? "" : d.toLocaleDateString("en-US", { month: "long", day: "numeric", year: "numeric", timeZone: "UTC" });
};

const MAC_FEATURES: { icon: string; title: string; body: string }[] = [
  { icon: "plus", title: "Quick add from anywhere", body: "Press ⌃⌥Space in any app to add a task with dates, priority and people, without switching windows." },
  { icon: "monitor", title: "Windows and tabs", body: "Open boards side by side in windows or tabs. Taskeni reopens them as you left them." },
  { icon: "bell", title: "Notifications and a badge", body: "Mentions, assignments and reminders as Mac notifications, with your unread count on the Dock icon." },
  { icon: "sun", title: "Due today in the menu bar", body: "Tick off today's tasks from the menu bar, and see the running timer at a glance." },
  { icon: "share-2", title: "Share to Taskeni", body: "Send a page or some text from Safari or any app to a board with the Share menu." },
  { icon: "rocket", title: "Shortcuts and Spotlight", body: "Add, open and complete tasks from Shortcuts, Siri and Spotlight." },
];

/** The download button and what's in the newest release (read from the store, so it streams in). */
async function MacDownloadLive() {
  const release = await macRelease();
  return (
    <>
      {release ? (
        <JsonLd data={{
          "@context": "https://schema.org",
          "@type": "SoftwareApplication",
          name: "Taskeni for Mac",
          operatingSystem: macosLabel(release.minimumSystemVersion),
          applicationCategory: "BusinessApplication",
          softwareVersion: release.version,
          downloadUrl: `${SITE_URL}/download/mac`,
          fileSize: mb(release.size),
          offers: { "@type": "Offer", price: "0", priceCurrency: "USD" },
        }} />
      ) : null}
      <MacDownload release={release} />
    </>
  );
}

function MacDownload({ release }: { release: MacRelease | null }) {
  if (!release) {
    return (
      <div style={{ display: "flex", flexDirection: "column", gap: 12 }}>
        <div style={{ display: "flex", gap: 10, flexWrap: "wrap" }}>
          <ButtonLink href={APP_URL} icon="arrow-right">Open Taskeni in your browser</ButtonLink>
        </div>
        <p style={T.meta}>The Mac app is almost ready to download. Until then, Taskeni works in any browser, and you can add it to your Dock from Safari (File › Add to Dock).</p>
      </div>
    );
  }
  const facts = [`Version ${release.version}`, mb(release.size), macosLabel(release.minimumSystemVersion), "Apple silicon and Intel"].filter(Boolean);
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 12 }}>
      <div style={{ display: "flex", gap: 10, flexWrap: "wrap" }}>
        <a href="/download/mac" className="site-btn site-btn-dark" style={{ height: 52, padding: "0 26px", fontSize: 17 }} download>
          <Icon name="download" size={18} color="#EEF0EE" />Download for Mac
        </a>
        <ButtonLink href={APP_URL} tone="light">Use it in the browser</ButtonLink>
      </div>
      <p style={T.meta}>{facts.join(" · ")}{release.publishedAt ? ` · Released ${dateOf(release.publishedAt)}` : ""}</p>
    </div>
  );
}

export default function DownloadPage() {
  return (
    <>
      <PageHeader crumbs={[{ href: "/", label: "Home" }, { href: "/download", label: "Download" }]} eyebrow="Download" title="Taskeni for your Mac."
        intro="Every board in its own window, quick add from the menu bar, and notifications that reach you. Free with any Taskeni account, notarized by Apple, and it keeps itself up to date."
        actions={<Suspense fallback={<div style={{ height: 84 }} aria-hidden />}><MacDownloadLive /></Suspense>}
      />

      <Section style={{ paddingTop: 44 }}>
        <MockFrame view="board" bg={FILLS[1]} alt="A Taskeni board in the Mac app" />
      </Section>

      <Section labelledBy="mac-h" style={{ paddingTop: 88 }}>
        <SectionHead id="mac-h" eyebrow="Made for the Mac" title="More than a browser tab." />
        <div className="site-grid" style={{ marginTop: 32 }}>
          {MAC_FEATURES.map((f, i) => (
            <div key={f.title} className="site-card">
              <span style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", width: 36, height: 36, borderRadius: 10, background: FILLS[i % FILLS.length] }}>
                <Icon name={f.icon} size={17} color="#1E2120" />
              </span>
              <h3 style={{ ...T.h3, marginTop: 14, fontSize: 20 }}>{f.title}</h3>
              <p style={{ ...T.body, marginTop: 8 }}>{f.body}</p>
            </div>
          ))}
        </div>
      </Section>

      <Divider top={88} />
      <Section labelledBy="install-h" style={{ paddingTop: 56 }}>
        <h2 id="install-h" style={T.h2}>Installing takes a minute</h2>
        <ol style={{ listStyle: "none", margin: "32px 0 0", padding: 0, display: "grid", gap: 14, gridTemplateColumns: "repeat(auto-fit, minmax(240px, 1fr))" }}>
          {[
            { title: "Open the download", body: "Open Taskeni.dmg from your Downloads folder." },
            { title: "Drag to Applications", body: "Drag Taskeni onto the Applications folder, then open it from there." },
            { title: "Sign in", body: "Continue with Google or your email. Your boards are there, the same as on the web." },
          ].map((s, i) => (
            <li key={s.title} className="site-card">
              <span style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", width: 30, height: 30, borderRadius: 9, background: FILLS[i % FILLS.length], font: "var(--weight-medium) 14px/1 var(--font-core)" }}>{i + 1}</span>
              <h3 style={{ ...T.h3, marginTop: 14, fontSize: 19 }}>{s.title}</h3>
              <p style={{ ...T.body, marginTop: 6 }}>{s.body}</p>
            </li>
          ))}
        </ol>
      </Section>

      <Divider top={88} />
      <Section labelledBy="other-h" style={{ paddingTop: 56 }}>
        <SectionHead id="other-h" eyebrow="Other devices" title="On your phone and in any browser." />
        <div className="site-grid" style={{ marginTop: 32 }}>
          <div className="site-card">
            <Icon name="smartphone" size={20} color="#1E2120" />
            <h3 style={{ ...T.h3, marginTop: 14, fontSize: 20 }}>iPhone and iPad</h3>
            <p style={{ ...T.body, marginTop: 8 }}>The iPhone and iPad app is coming to the App Store. Until then, open Taskeni in Safari and choose Share › Add to Home Screen.</p>
          </div>
          <a href={APP_URL} className="site-card" style={{ display: "block" }}>
            <Icon name="globe" size={20} color="#1E2120" />
            <h3 style={{ ...T.h3, marginTop: 14, fontSize: 20 }}>Any browser</h3>
            <p style={{ ...T.body, marginTop: 8 }}>Taskeni runs at app.taskeni.app on Windows, Linux, Chromebooks and Android. Install it from Chrome or Edge to get its own window and notifications.</p>
          </a>
        </div>
      </Section>

      <Faq items={[
        { q: "Does the Mac app cost anything?", a: "No. It's free with every Taskeni plan, Free included, and uses the same account, workspaces and boards as the web app." },
        { q: "Which Macs does it run on?", a: "Macs with Apple silicon or an Intel processor, on macOS 15 Sequoia or later." },
        { q: "How does it stay up to date?", a: "Taskeni checks for a new version once a day and asks before installing it. You can also choose Taskeni › Check for Updates… at any time." },
        { q: "Is it safe to install?", a: "Yes. The app is signed with our Apple Developer ID and notarized by Apple, so macOS checks it before it opens. Updates are signed too." },
        { q: "How do I remove it?", a: "Quit Taskeni and drag it from Applications to the Trash. Your boards stay in your Taskeni account." },
      ]} />

      <CtaBand />
    </>
  );
}
