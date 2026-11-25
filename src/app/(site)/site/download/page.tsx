import type { Metadata } from "next";
import { Suspense } from "react";
import { AppsShowcase } from "@/site/landing/home/Home";
import { macRelease, type MacRelease } from "@/site/macRelease";
import { LINUX_STORES_LIVE, linuxPackage, linuxRelease } from "@/site/linuxRelease";
import { windowsLabel, windowsRelease } from "@/site/windowsRelease";
import { siteApps } from "@/site/appStatus";
import { PLAY_STORE_URL, TESTFLIGHT_URL } from "@/site/apps";
import { androidLabel, androidRelease } from "@/site/androidRelease";
import { AppPills, DownloadButton } from "@/site/PlatformDownload";
import { APP_STORE_URL, APP_URL, ButtonLink, CtaBand, Divider, Faq, FILLS, Icon, JsonLd, PageHeader, Section, SectionHead, SITE_URL, T } from "@/site/ui";

export const metadata: Metadata = {
  title: "Taskeni apps for Mac, Windows, Linux, iPhone, iPad and Android",
  description: "Download Taskeni for Mac and Windows, with Linux, iPhone, iPad and Android on the way. The same boards on every screen, in sync with the web. Free on every plan.",
  alternates: { canonical: "/download" },
  openGraph: { title: "Taskeni on every screen", url: "/download" },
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

const IOS_FEATURES: { icon: string; title: string; body: string }[] = [
  { icon: "layout-grid", title: "Every board and view", body: "Board, List, Table, Calendar and Timeline, the same as on the web, laid out for iPhone and iPad." },
  { icon: "bell", title: "Notifications and a badge", body: "Mentions, assignments and reminders as notifications, with your unread count on the app icon." },
  { icon: "house", title: "Widgets and Siri", body: "Due Today, Due and Overdue and Quick Add widgets, plus Siri and Shortcuts to add, open and complete tasks." },
  { icon: "clock", title: "A Live Activity timer", body: "The running timer on the Lock Screen and in the Dynamic Island on iPhone." },
  { icon: "share-2", title: "Share into Taskeni", body: "Send a link or some text from Safari or any app with the Share sheet, and it becomes a task." },
  { icon: "plus", title: "Quick actions", body: "Touch and hold the app icon for New Task, Inbox, My Tasks and Search." },
];

const MAC_FEATURES: { icon: string; title: string; body: string }[] = [
  { icon: "plus", title: "Quick add from anywhere", body: "Press ⌃⌥Space in any app. Dates, times, people and labels are read as you type." },
  { icon: "sun", title: "Today, Upcoming and Inbox", body: "In the menu bar, with the running timer. Tick work off without opening a window." },
  { icon: "monitor", title: "Windows and tabs", body: "Open boards side by side in windows or tabs. Taskeni reopens them as you left them." },
  { icon: "bell", title: "Notifications and a badge", body: "Mentions, assignments and reminders as Mac notifications, with your unread count on the Dock icon." },
  { icon: "share-2", title: "Share to Taskeni", body: "Send a page or some text from Safari or any app to a board with the Share menu." },
  { icon: "rocket", title: "Shortcuts and Spotlight", body: "Add, open and complete tasks from Shortcuts, Siri and Spotlight." },
];

/** The header's buttons: the visitor's own download first (src/site/apps.ts), then every app. */
async function HeaderApps() {
  const apps = await siteApps();
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 16 }}>
      <div style={{ display: "flex", gap: 10, flexWrap: "wrap" }}>
        <DownloadButton apps={apps} className="site-btn site-btn-dark" style={{ height: 52, padding: "0 26px", fontSize: 17 }} iconSize={18}
          fallbackLabel="Open Taskeni in your browser" fallbackHref={APP_URL} />
      </div>
      <AppPills apps={apps} className="site-app-pills" soonClassName="site-soon" />
    </div>
  );
}

/** Android: Google Play once PLAY_STORE_URL is set (src/site/apps.ts); until then the APK from
    android/latest.json, read at request time; "Coming soon" before the first build. */
async function AndroidCard() {
  const release = PLAY_STORE_URL ? null : await androidRelease();
  return (
    <div id="android" className="site-card" style={{ scrollMarginTop: 80 }}>
      <Icon name="smartphone" size={20} color="var(--s-ink)" />
      <h3 style={{ ...T.h3, marginTop: 14, fontSize: 20 }}>Android</h3>
      {PLAY_STORE_URL ? (
        <>
          <p style={{ ...T.body, marginTop: 8 }}>Taskeni for Android phones, tablets and foldables, with widgets and sharing.</p>
          <div style={{ marginTop: 14 }}><ButtonLink href={PLAY_STORE_URL}>Get it on Google Play</ButtonLink></div>
        </>
      ) : release ? (
        <>
          <p style={{ ...T.body, marginTop: 8 }}>Version {release.version} for phones, tablets and foldables, with widgets and sharing.</p>
          <div style={{ display: "flex", gap: 8, flexWrap: "wrap", marginTop: 14 }}>
            <a href="/download/android" className="site-btn site-btn-dark site-btn-card" download>
              <Icon name="download" size={16} color="var(--s-on-ink)" />Download for Android{mb(release.apk.size) ? ` · ${mb(release.apk.size)}` : ""}
            </a>
          </div>
          <p style={{ ...T.body, marginTop: 12 }}>Open the downloaded file. Android asks you to allow installing unknown apps from your browser: allow it, then tap Install.</p>
          <p style={{ ...T.meta, marginTop: 10 }}>
            {androidLabel(release.minimumAndroid)}. Taskeni checks for a newer version once a day and offers it in a notification.
            This download and the Google Play version are signed differently, so to switch to Google Play later, uninstall this one first (you&apos;ll sign in again).
          </p>
        </>
      ) : (
        <>
          <p style={{ ...T.body, marginTop: 8 }}>Taskeni for Android phones, tablets and foldables, with widgets and sharing.</p>
          <p style={{ ...T.meta, marginTop: 10 }}>Coming soon</p>
        </>
      )}
    </div>
  );
}

/** The Windows card: the installers from windows/latest.json, "Coming soon" before the first release. */
async function WindowsCard() {
  const release = await windowsRelease();
  const main = release && (release.exe || release.msi);
  return (
    <div id="windows" className="site-card" style={{ scrollMarginTop: 80 }}>
      <Icon name="monitor" size={20} color="var(--s-ink)" />
      <h3 style={{ ...T.h3, marginTop: 14, fontSize: 20 }}>Windows</h3>
      {!release || !main ? (
        <>
          <p style={{ ...T.body, marginTop: 8 }}>A Taskeni app for Windows 10 and 11, with a tray icon, quick add and notifications.</p>
          <p style={{ ...T.meta, marginTop: 10 }}>Coming soon</p>
        </>
      ) : (
        <>
          <JsonLd data={{
            "@context": "https://schema.org",
            "@type": "SoftwareApplication",
            name: "Taskeni for Windows",
            operatingSystem: windowsLabel(release.minimumSystemVersion),
            applicationCategory: "BusinessApplication",
            softwareVersion: release.version,
            downloadUrl: `${SITE_URL}/download/windows`,
            fileSize: mb(main.size),
            offers: { "@type": "Offer", price: "0", priceCurrency: "USD" },
          }} />
          <p style={{ ...T.body, marginTop: 8 }}>Version {release.version}, with a tray icon, quick add and notifications.</p>
          <div style={{ display: "flex", gap: 8, flexWrap: "wrap", marginTop: 14 }}>
            <a href={release.exe ? "/download/windows" : "/download/windows?type=msi"} className="site-btn site-btn-dark site-btn-card" download>
              <Icon name="download" size={16} color="var(--s-on-ink)" />Download for Windows{mb(main.size) ? ` · ${mb(main.size)}` : ""}
            </a>
          </div>
          {release.exe && release.msi ? (
            <p style={{ ...T.body, marginTop: 12 }}>
              <a href="/download/windows?type=msi" style={{ color: "var(--s-ink)", textDecoration: "underline", textUnderlineOffset: 3 }}>MSI installer for IT</a> (installs for everyone on the PC)
            </p>
          ) : null}
          <p style={{ ...T.meta, marginTop: 10 }}>
            {windowsLabel(release.minimumSystemVersion)}, 64-bit. The installer isn&apos;t code-signed yet, so Windows may show a SmartScreen warning: choose More info, then Run anyway. Taskeni updates itself after that.
          </p>
        </>
      )}
    </div>
  );
}

/** The Linux card: downloads once linux/latest.json lists a release, "Coming soon" before that. */
async function LinuxCard() {
  const release = await linuxRelease();
  const appimage = linuxPackage(release);
  const arm = linuxPackage(release, "appimage", "aarch64");
  const deb = linuxPackage(release, "deb");
  const rpm = linuxPackage(release, "rpm");
  const stores = release ? [
    LINUX_STORES_LIVE.flathub && release.stores.flathub ? { href: release.stores.flathub, label: "Get it on Flathub" } : null,
    LINUX_STORES_LIVE.snap && release.stores.snap ? { href: release.stores.snap, label: "Get it from the Snap Store" } : null,
  ].filter((x): x is { href: string; label: string } => !!x) : [];
  const link = { color: "var(--s-ink)", textDecoration: "underline", textUnderlineOffset: 3 } as const;
  return (
    <div id="linux" className="site-card" style={{ scrollMarginTop: 80 }}>
      <Icon name="monitor" size={20} color="var(--s-ink)" />
      <h3 style={{ ...T.h3, marginTop: 14, fontSize: 20 }}>Linux</h3>
      {!release || !appimage ? (
        <>
          <p style={{ ...T.body, marginTop: 8 }}>Taskeni as an AppImage, .deb and .rpm, and on Flathub and the Snap Store.</p>
          <p style={{ ...T.meta, marginTop: 10 }}>Coming soon</p>
        </>
      ) : (
        <>
          <p style={{ ...T.body, marginTop: 8 }}>Version {release.version}, with a tray icon, quick add and notifications.</p>
          <div style={{ display: "flex", gap: 8, flexWrap: "wrap", marginTop: 14 }}>
            <a href="/download/linux" className="site-btn site-btn-dark site-btn-card" download><Icon name="download" size={16} color="var(--s-on-ink)" />AppImage{mb(appimage.size) ? ` · ${mb(appimage.size)}` : ""}</a>
            {stores.map((st) => <ButtonLink key={st.href} href={st.href} tone="light">{st.label}</ButtonLink>)}
          </div>
          <p style={{ ...T.body, marginTop: 12, display: "flex", flexDirection: "column", gap: 4 }}>
            {arm ? <a href="/download/linux?arch=aarch64" style={link}>AppImage for ARM64</a> : null}
            {deb ? <a href="/download/linux?format=deb" style={link}>Ubuntu / Debian (.deb)</a> : null}
            {rpm ? <a href="/download/linux?format=rpm" style={link}>Fedora / openSUSE (.rpm)</a> : null}
          </p>
          {stores.length < 2 ? (
            <p style={{ ...T.meta, marginTop: 8 }}>
              {[!stores.some((x) => x.href.includes("flathub")) ? "Flatpak on Flathub" : "", !stores.some((x) => x.href.includes("snapcraft")) ? "the Snap Store" : ""].filter(Boolean).join(" and ")}: coming soon.
            </p>
          ) : null}
          <p style={{ ...T.meta, marginTop: 10 }}>AppImage: make it executable (chmod +x) and run it; the .deb and .rpm update themselves. 64-bit Linux with glibc 2.35 or newer (Ubuntu 22.04, Debian 12, Fedora 36 or later).</p>
        </>
      )}
    </div>
  );
}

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
          <Icon name="download" size={18} color="var(--s-on-ink)" />Download for Mac
        </a>
        <ButtonLink href={APP_URL} tone="light">Use it in the browser</ButtonLink>
      </div>
      <p style={T.meta}>{facts.join(" · ")}{release.publishedAt ? ` · Released ${dateOf(release.publishedAt)}` : ""}</p>
    </div>
  );
}

/** The iPhone and iPad button: the App Store page once its link is set, the public TestFlight beta
    before that (src/site/apps.ts), and "coming soon" until either exists. */
function IosGet() {
  if (!APP_STORE_URL && TESTFLIGHT_URL) {
    return (
      <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
        <div><a href={TESTFLIGHT_URL} className="site-btn site-btn-dark" style={{ height: 52, padding: "0 26px", fontSize: 17 }}>
          <Icon name="smartphone" size={18} color="var(--s-on-ink)" />Join the beta on TestFlight
        </a></div>
        <p style={T.meta}>Needs Apple&apos;s TestFlight app (free on the App Store). iOS and iPadOS 26.1 or later.</p>
      </div>
    );
  }
  return APP_STORE_URL ? (
    <a href={APP_STORE_URL} className="site-btn site-btn-dark" style={{ height: 52, padding: "0 26px", fontSize: 17 }}>
      <Icon name="smartphone" size={18} color="var(--s-on-ink)" />Download on the App Store
    </a>
  ) : (
    <p style={{ ...T.body, display: "flex", alignItems: "center", gap: 10 }}>
      <Icon name="smartphone" size={18} color="var(--s-ink)" />The iPhone and iPad app is coming soon to the App Store.
    </p>
  );
}

function FeatureGrid({ items }: { items: { icon: string; title: string; body: string }[] }) {
  return (
    <div className="site-grid" style={{ marginTop: 32 }}>
      {items.map((f, i) => (
        <div key={f.title} className="site-card">
          <span style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", width: 36, height: 36, borderRadius: "var(--radius-control)", background: FILLS[i % FILLS.length] }}>
            <Icon name={f.icon} size={17} color="#1E2120" />
          </span>
          <h3 style={{ ...T.h3, marginTop: 14, fontSize: 20 }}>{f.title}</h3>
          <p style={{ ...T.body, marginTop: 8 }}>{f.body}</p>
        </div>
      ))}
    </div>
  );
}

export default async function DownloadPage() {
  // The FAQ names Android once its APK (or Play listing) is out.
  const androidOut = !!PLAY_STORE_URL || !!(await androidRelease());
  return (
    <>
      <PageHeader crumbs={[{ href: "/", label: "Home" }, { href: "/download", label: "Apps" }]} eyebrow="Mac · Windows · Linux · iPhone · iPad · Android" title="Taskeni on every screen."
        intro="The same boards on your computer, your phone and the web, always in sync. Free with any Taskeni account."
        actions={<Suspense fallback={<div style={{ height: 120 }} aria-hidden />}><HeaderApps /></Suspense>}
      />

      <Section style={{ paddingTop: 48 }}>
        <AppsShowcase />
      </Section>

      <Section id="ios" labelledBy="ios-h" style={{ paddingTop: 88, scrollMarginTop: 80 }}>
        <SectionHead id="ios-h" eyebrow="iPhone and iPad" title="Your day, in your pocket." intro="All of Taskeni from the web, with your boards, tasks, Inbox and Keni AI, plus the things only a phone does: widgets, notifications and the Share sheet." />
        <FeatureGrid items={IOS_FEATURES} />
        <div style={{ marginTop: 26 }}><IosGet /></div>
      </Section>

      <Divider top={88} />
      <Section id="mac" labelledBy="mac-h" style={{ paddingTop: 56, scrollMarginTop: 80 }}>
        <SectionHead id="mac-h" eyebrow="Made for the Mac" title="More than a browser tab." intro="A real Mac app, signed and notarized by Apple, that keeps itself up to date. Taskeni lives in your menu bar." />
        <FeatureGrid items={MAC_FEATURES} />
        <div style={{ marginTop: 26 }}><Suspense fallback={<div style={{ height: 84 }} aria-hidden />}><MacDownloadLive /></Suspense></div>
      </Section>

      <Section labelledBy="install-h" style={{ paddingTop: 72 }}>
        <h2 id="install-h" style={{ ...T.h3, fontSize: 26 }}>Installing on a Mac takes a minute</h2>
        <ol style={{ listStyle: "none", margin: "24px 0 0", padding: 0, display: "grid", gap: 14, gridTemplateColumns: "repeat(auto-fit, minmax(240px, 1fr))" }}>
          {[
            { title: "Open the download", body: "Open Taskeni.dmg from your Downloads folder." },
            { title: "Drag to Applications", body: "Drag Taskeni onto the Applications folder, then open it from there." },
            { title: "Sign in", body: "Email and password, Continue with Google, or Continue with Apple. Your boards are there, the same as on the web." },
          ].map((st, i) => (
            <li key={st.title} className="site-card">
              <span style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", width: 30, height: 30, borderRadius: "var(--radius-control)", background: FILLS[i % FILLS.length], color: "#1E2120", font: "var(--weight-medium) 14px/1 var(--font-core)" }}>{i + 1}</span>
              <h3 style={{ ...T.h3, marginTop: 14, fontSize: 19 }}>{st.title}</h3>
              <p style={{ ...T.body, marginTop: 6 }}>{st.body}</p>
            </li>
          ))}
        </ol>
      </Section>

      <Divider top={88} />
      <Section id="all" labelledBy="other-h" style={{ paddingTop: 56, scrollMarginTop: 80 }}>
        <SectionHead id="other-h" eyebrow="Every platform" title="Windows, Linux, Android and any browser." />
        <div className="site-grid" style={{ marginTop: 32 }}>
          <a id="web" href={APP_URL} className="site-card" style={{ display: "block", scrollMarginTop: 80 }}>
            <Icon name="globe" size={20} color="var(--s-ink)" />
            <h3 style={{ ...T.h3, marginTop: 14, fontSize: 20 }}>Any browser</h3>
            <p style={{ ...T.body, marginTop: 8 }}>Taskeni runs at app.taskeni.app, on Chromebooks too. Install it from Chrome or Edge to get its own window and notifications.</p>
          </a>
          <Suspense fallback={<div className="site-card" aria-hidden style={{ minHeight: 180 }} />}><WindowsCard /></Suspense>
          <Suspense fallback={<div className="site-card" aria-hidden style={{ minHeight: 180 }} />}><LinuxCard /></Suspense>
          <Suspense fallback={<div className="site-card" aria-hidden style={{ minHeight: 180 }} />}><AndroidCard /></Suspense>
        </div>
      </Section>

      <Faq items={[
        { q: "Do the apps cost anything?", a: "No. They're free with every Taskeni plan, Free included, and use the same account, workspaces and boards as the web app." },
        { q: "Which devices are supported?", a: "iPhone and iPad on iOS and iPadOS 26.1 or later, Macs with Apple silicon or an Intel processor on macOS 26 Tahoe or later, and 64-bit PCs on Windows 10 version 1809 or later, including Windows 11. Linux needs a 64-bit system with glibc 2.35 or newer (Ubuntu 22.04, Debian 12, Fedora 36 or later). " + (androidOut ? "Android phones, tablets and foldables need Android 12 or later." : "Android is coming soon.") },
        { q: "How does the Mac app stay up to date?", a: "Taskeni checks for a new version once a day and asks before installing it. You can also choose Taskeni › Check for Updates… at any time. The iPhone and iPad app updates through " + (APP_STORE_URL ? "the App Store." : TESTFLIGHT_URL ? "TestFlight during the beta." : "the App Store.") },
        { q: "Is the Mac app safe to install?", a: "Yes. It's signed with our Apple Developer ID and notarized by Apple, so macOS checks it before it opens. Updates are signed too." },
        { q: "Is everything from the web in the apps?", a: "Yes. Every app runs the same Taskeni as app.taskeni.app, so new features reach the apps the day they ship on the web, with no update to install." },
      ]} />

      <CtaBand />
    </>
  );
}
