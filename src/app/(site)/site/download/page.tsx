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
import { CrumbsLd, PageTop, Questions } from "@/site/landing/pages/bits";
import { APP_STORE_URL, APP_URL, ButtonLink, Icon, JsonLd, Section, SITE_URL } from "@/site/ui";

export const metadata: Metadata = {
  title: { absolute: "Download Taskeni for Mac, Windows, Linux and mobile" },
  description: "Taskeni for Mac, Windows, Linux, iPhone, iPad, Android and the web. The same boards on every screen, kept in sync, and free with every Taskeni plan.",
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
  { icon: "layout-grid", title: "Every board and view", body: "Board, List, Table, Calendar and Timeline, laid out for iPhone and iPad." },
  { icon: "bell", title: "Notifications", body: "Mentions, assignments and reminders, with your unread count on the app icon." },
  { icon: "house", title: "Widgets and Siri", body: "Due Today, Due and Overdue and Quick Add widgets. Siri and Shortcuts add, open and complete tasks." },
  { icon: "clock", title: "Live Activity timer", body: "The running timer on the Lock Screen and in the Dynamic Island." },
  { icon: "share-2", title: "Share sheet", body: "Send a link or text from Safari or any app and it becomes a task." },
  { icon: "plus", title: "Quick actions", body: "Touch and hold the app icon for New Task, Inbox, My Tasks and Search." },
];

const MAC_FEATURES: { icon: string; title: string; body: string }[] = [
  { icon: "plus", title: "Quick add from anywhere", body: "Press ⌃⌥Space in any app. Dates, times, people and labels are read as you type." },
  { icon: "sun", title: "Menu bar", body: "Today, Upcoming, Inbox and the running timer, without opening a window." },
  { icon: "monitor", title: "Windows and tabs", body: "Boards side by side, reopened the way you left them." },
  { icon: "bell", title: "Notifications", body: "Mentions, assignments and reminders, with your unread count on the Dock icon." },
  { icon: "share-2", title: "Share menu", body: "Send a page or text from Safari or any app to a board." },
  { icon: "rocket", title: "Shortcuts and Spotlight", body: "Add, open and complete tasks from Shortcuts, Siri and Spotlight." },
];

/** The header's buttons: the visitor's own download first (src/site/apps.ts), then every app. */
async function HeaderApps() {
  const apps = await siteApps();
  return (
    <div className="mp-stack" style={{ gap: 16 }}>
      <div className="mp-btns">
        <DownloadButton apps={apps} className="site-btn site-btn-dark"
          fallbackLabel="Open Taskeni in your browser" fallbackHref={APP_URL} />
      </div>
      <AppPills apps={apps} className="site-app-pills mp-pills" soonClassName="site-soon" />
    </div>
  );
}

function TileHead({ icon, title }: { icon: string; title: string }) {
  return (
    <div className="mp-dl-mark">
      <span className="mp-mark"><Icon name={icon} size={16} color="var(--s-ink)" /></span>
      <h3 className="mp-h3">{title}</h3>
    </div>
  );
}

/** Android: Google Play once PLAY_STORE_URL is set (src/site/apps.ts); until then the APK from
    android/latest.json, read at request time; "Coming soon" before the first build. */
async function AndroidCard() {
  const release = PLAY_STORE_URL ? null : await androidRelease();
  return (
    <div id="android" className="mp-tile mp-dl-tile">
      <TileHead icon="smartphone" title="Android" />
      {PLAY_STORE_URL ? (
        <>
          <p className="mp-body">For Android phones, tablets and foldables, with widgets and sharing.</p>
          <div className="mp-btns"><ButtonLink href={PLAY_STORE_URL}>Get it on Google Play</ButtonLink></div>
        </>
      ) : release ? (
        <>
          <p className="mp-body">Version {release.version} for phones, tablets and foldables, with widgets and sharing.</p>
          <div className="mp-btns">
            <a href="/download/android" className="site-btn site-btn-dark site-btn-card" download>
              <Icon name="download" size={16} color="var(--s-on-ink)" />Download for Android{mb(release.apk.size) ? ` · ${mb(release.apk.size)}` : ""}
            </a>
          </div>
          <p className="mp-body">Open the downloaded file. When Android asks, allow installs from your browser, then tap Install.</p>
          <p className="mp-meta">
            {androidLabel(release.minimumAndroid)}. Taskeni checks for a new version once a day and offers it in a notification.
            This download is signed differently from the Google Play version, so uninstall it before you switch to Google Play. You&apos;ll sign in again.
          </p>
        </>
      ) : (
        <>
          <p className="mp-body">For Android phones, tablets and foldables, with widgets and sharing.</p>
          <span className="mp-soon">Coming soon</span>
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
    <div id="windows" className="mp-tile mp-dl-tile">
      <TileHead icon="monitor" title="Windows" />
      {!release || !main ? (
        <>
          <p className="mp-body">For Windows 10 and 11, with a tray icon, quick add and notifications.</p>
          <span className="mp-soon">Coming soon</span>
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
          <p className="mp-body">Version {release.version}, with a tray icon, quick add and notifications.</p>
          <div className="mp-btns">
            <a href={release.exe ? "/download/windows" : "/download/windows?type=msi"} className="site-btn site-btn-dark site-btn-card" download>
              <Icon name="download" size={16} color="var(--s-on-ink)" />Download for Windows{mb(main.size) ? ` · ${mb(main.size)}` : ""}
            </a>
          </div>
          {release.exe && release.msi ? (
            <p className="mp-body"><a href="/download/windows?type=msi" style={{ color: "var(--s-ink)" }}>MSI installer for IT</a>, which installs for everyone on the PC.</p>
          ) : null}
          <p className="mp-meta">
            {windowsLabel(release.minimumSystemVersion)}, 64-bit. The installer isn&apos;t code-signed yet, so Windows may show a SmartScreen warning. Choose More info, then Run anyway. Taskeni updates itself after that.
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
  return (
    <div id="linux" className="mp-tile mp-dl-tile">
      <TileHead icon="monitor" title="Linux" />
      {!release || !appimage ? (
        <>
          <p className="mp-body">An AppImage, .deb and .rpm, plus Flathub and the Snap Store.</p>
          <span className="mp-soon">Coming soon</span>
        </>
      ) : (
        <>
          <p className="mp-body">Version {release.version}, with a tray icon, quick add and notifications.</p>
          <div className="mp-btns">
            <a href="/download/linux" className="site-btn site-btn-dark site-btn-card" download><Icon name="download" size={16} color="var(--s-on-ink)" />AppImage{mb(appimage.size) ? ` · ${mb(appimage.size)}` : ""}</a>
            {stores.map((st) => <ButtonLink key={st.href} href={st.href} tone="light">{st.label}</ButtonLink>)}
          </div>
          {arm || deb || rpm ? (
            <p className="mp-dl-links" style={{ margin: 0 }}>
              {arm ? <a href="/download/linux?arch=aarch64">AppImage for ARM64</a> : null}
              {deb ? <a href="/download/linux?format=deb">Ubuntu and Debian (.deb)</a> : null}
              {rpm ? <a href="/download/linux?format=rpm">Fedora and openSUSE (.rpm)</a> : null}
            </p>
          ) : null}
          {stores.length < 2 ? (
            <p className="mp-meta">
              {[!stores.some((x) => x.href.includes("flathub")) ? "Flatpak on Flathub" : "", !stores.some((x) => x.href.includes("snapcraft")) ? "the Snap Store" : ""].filter(Boolean).join(" and ")}: coming soon.
            </p>
          ) : null}
          <p className="mp-meta">Make the AppImage executable (chmod +x) and run it. The .deb and .rpm update themselves. Needs 64-bit Linux with glibc 2.35 or newer (Ubuntu 22.04, Debian 12, Fedora 36 or later).</p>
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
      <div className="mp-stack">
        <div className="mp-btns">
          <ButtonLink href={APP_URL} icon="arrow-right">Open Taskeni in your browser</ButtonLink>
        </div>
        <p className="mp-meta">The Mac app is almost ready. Until then, Taskeni works in any browser, and Safari can add it to your Dock (File › Add to Dock).</p>
      </div>
    );
  }
  const facts = [`Version ${release.version}`, mb(release.size), macosLabel(release.minimumSystemVersion), "Apple silicon and Intel"].filter(Boolean);
  return (
    <div className="mp-stack">
      <div className="mp-btns">
        <a href="/download/mac" className="site-btn site-btn-dark" download>
          <Icon name="download" size={16} color="var(--s-on-ink)" />Download for Mac
        </a>
        <ButtonLink href={APP_URL} tone="light">Use it in the browser</ButtonLink>
      </div>
      <p className="mp-meta">{facts.join(" · ")}{release.publishedAt ? ` · Released ${dateOf(release.publishedAt)}` : ""}</p>
    </div>
  );
}

/** The iPhone and iPad button: the App Store page once its link is set, the public TestFlight beta
    before that (src/site/apps.ts), and "coming soon" until either exists. */
function IosGet() {
  if (!APP_STORE_URL && TESTFLIGHT_URL) {
    return (
      <div className="mp-stack">
        <div className="mp-btns"><a href={TESTFLIGHT_URL} className="site-btn site-btn-dark">
          <Icon name="smartphone" size={16} color="var(--s-on-ink)" />Join the beta on TestFlight
        </a></div>
        <p className="mp-meta">Needs Apple&apos;s free TestFlight app. iOS and iPadOS 26.1 or later.</p>
      </div>
    );
  }
  return APP_STORE_URL ? (
    <div className="mp-btns"><a href={APP_STORE_URL} className="site-btn site-btn-dark">
      <Icon name="smartphone" size={16} color="var(--s-on-ink)" />Download on the App Store
    </a></div>
  ) : (
    <p className="mp-body" style={{ display: "flex", alignItems: "center", gap: 10, margin: 0 }}>
      <Icon name="smartphone" size={16} color="var(--s-ink)" />The iPhone and iPad app is coming soon to the App Store.
    </p>
  );
}

function Points({ items }: { items: { icon: string; title: string; body: string }[] }) {
  return (
    <ul className="mp-points">
      {items.map((f) => (
        <li key={f.title}>
          <Icon name={f.icon} size={18} />
          <div><h3 className="mp-h4">{f.title}</h3><p className="mp-body" style={{ marginTop: 2 }}>{f.body}</p></div>
        </li>
      ))}
    </ul>
  );
}

const CRUMBS = [{ href: "/", label: "Home" }, { href: "/download", label: "Apps" }];

export default async function DownloadPage() {
  // The FAQ names Android once its APK (or Play listing) is out.
  const androidOut = !!PLAY_STORE_URL || !!(await androidRelease());
  return (
    <>
      <CrumbsLd crumbs={CRUMBS} />
      <PageTop crumbs={CRUMBS} title="Taskeni on every screen"
        intro="The same boards on your computer, your phone and the web, always in sync. The apps are free with any Taskeni account."
        actions={<Suspense fallback={<div style={{ height: 120 }} aria-hidden />}><HeaderApps /></Suspense>}
      >
        <div style={{ marginTop: 36 }}><AppsShowcase /></div>
      </PageTop>

      <Section id="ios" labelledBy="ios-h" style={{ scrollMarginTop: 80 }}>
        <div className="mp-head">
          <h2 id="ios-h" className="mp-h2">iPhone and iPad</h2>
          <p className="mp-lead">Your boards, tasks, Inbox and Keni AI, plus widgets, notifications and the Share sheet.</p>
        </div>
        <Points items={IOS_FEATURES} />
        <div style={{ marginTop: 32 }}><IosGet /></div>
      </Section>

      <Section id="mac" labelledBy="mac-h" style={{ scrollMarginTop: 80 }}>
        <div className="mp-head">
          <h2 id="mac-h" className="mp-h2">Mac</h2>
          <p className="mp-lead">Signed and notarized by Apple. It keeps itself up to date and lives in your menu bar.</p>
        </div>
        <Points items={MAC_FEATURES} />
        <div style={{ marginTop: 32 }}><Suspense fallback={<div style={{ height: 84 }} aria-hidden />}><MacDownloadLive /></Suspense></div>
        <h3 className="mp-h3" style={{ marginTop: 44 }}>Install on a Mac</h3>
        <ol className="mp-steps">
          <li><p className="mp-h4">Open Taskeni.dmg</p><p className="mp-body">It&apos;s in your Downloads folder.</p></li>
          <li><p className="mp-h4">Drag it to Applications</p><p className="mp-body">Then open Taskeni from there.</p></li>
          <li><p className="mp-h4">Sign in</p><p className="mp-body">With email and password, Google or Apple. Your boards are already there.</p></li>
        </ol>
      </Section>

      <Section id="all" labelledBy="other-h" style={{ scrollMarginTop: 80 }}>
        <h2 id="other-h" className="mp-h2">Windows, Linux, Android and the web</h2>
        <div className="mp-grid mp-grid-2">
          <a id="web" href={APP_URL} className="mp-tile mp-dl-tile">
            <TileHead icon="globe" title="Any browser" />
            <p className="mp-body">Taskeni runs at app.taskeni.app, on Chromebooks too. Install it from Chrome or Edge for its own window and notifications.</p>
          </a>
          <Suspense fallback={<div className="mp-tile" aria-hidden style={{ minHeight: 180 }} />}><WindowsCard /></Suspense>
          <Suspense fallback={<div className="mp-tile" aria-hidden style={{ minHeight: 180 }} />}><LinuxCard /></Suspense>
          <Suspense fallback={<div className="mp-tile" aria-hidden style={{ minHeight: 180 }} />}><AndroidCard /></Suspense>
        </div>
      </Section>

      <Questions items={[
        { q: "Do the apps cost anything?", a: "No. They're free on every plan, Free included, and use the same account, workspaces and boards as the web app." },
        { q: "Which devices are supported?", a: "iPhone and iPad on iOS and iPadOS 26.1 or later. Macs with Apple silicon or Intel on macOS 26 Tahoe or later. 64-bit PCs on Windows 10 version 1809 or later, including Windows 11. 64-bit Linux with glibc 2.35 or newer (Ubuntu 22.04, Debian 12, Fedora 36 or later). " + (androidOut ? "Android phones, tablets and foldables on Android 12 or later." : "Android is coming soon.") },
        { q: "How does the Mac app stay up to date?", a: "Taskeni checks for a new version once a day and asks before installing it. You can also choose Taskeni › Check for Updates… at any time. The iPhone and iPad app updates through " + (APP_STORE_URL ? "the App Store." : TESTFLIGHT_URL ? "TestFlight during the beta." : "the App Store.") },
        { q: "Is the Mac app safe to install?", a: "It's signed with our Apple Developer ID and notarized by Apple, so macOS checks it before it opens. Updates are signed too." },
        { q: "Is everything from the web in the apps?", a: "Yes. Every app runs the same Taskeni as app.taskeni.app, so new features reach the apps the day they ship on the web, without an update." },
      ]} />
    </>
  );
}
