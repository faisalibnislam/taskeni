/*
 * Every Taskeni app, in one place, for the site's download buttons, the landing page, the footer
 * and the download page. Switching a "coming soon" app to its store is one line here:
 *
 *   APP_STORE_URL   the iPhone and iPad app's App Store page (TestFlight only until then)
 *   PLAY_STORE_URL  the Android app's Google Play page (internal testing only until then)
 *
 * Mac, Windows and Linux are live when their release feeds list a build (src/site/appStatus.ts
 * reads them on the server), so a first release shows up on the site without a deploy.
 * No imports: src/site/ui.tsx re-exports from here.
 */

export const APP_STORE_URL = "";
export const PLAY_STORE_URL = "";

const WEB_APP = "https://app.taskeni.app";

export type Platform = "mac" | "windows" | "linux" | "ios" | "android" | "web";

/** Which desktop apps have a published build (from their feeds). */
export type DesktopStatus = { mac: boolean; windows: boolean; linux: boolean };

export type AppEntry = {
  id: Platform;
  /** "Mac", "iPhone and iPad", … */
  name: string;
  icon: string;
  live: boolean;
  /** Where its button goes: the download or store when live, its card on /download otherwise. */
  href: string;
  /** The button's words: "Download for Mac", "Coming soon to the App Store", … */
  action: string;
  /** A short line under it: requirements, or "Coming soon". */
  note: string;
};

/** The apps, in the site's usual order (the visitor's own platform is moved first on the page). */
export function appEntries(s: DesktopStatus): AppEntry[] {
  return [
    {
      id: "mac", name: "Mac", icon: "monitor", live: s.mac, href: s.mac ? "/download/mac" : "/download#mac",
      action: s.mac ? "Download for Mac" : "Mac: coming soon", note: s.mac ? "macOS 26 or later" : "Coming soon",
    },
    {
      id: "windows", name: "Windows", icon: "monitor", live: s.windows, href: s.windows ? "/download/windows" : "/download#windows",
      action: s.windows ? "Download for Windows" : "Windows: coming soon", note: s.windows ? "Windows 10 and 11" : "Coming soon",
    },
    {
      // Linux has three formats, so its button opens the card that offers them.
      id: "linux", name: "Linux", icon: "monitor", live: s.linux, href: "/download#linux",
      action: s.linux ? "Download for Linux" : "Linux: coming soon", note: s.linux ? "AppImage, .deb, .rpm" : "Coming soon",
    },
    {
      id: "ios", name: "iPhone and iPad", icon: "smartphone", live: APP_STORE_URL !== "", href: APP_STORE_URL || "/download#ios",
      action: APP_STORE_URL ? "Download on the App Store" : "Coming soon to the App Store", note: APP_STORE_URL ? "iOS and iPadOS 26.1 or later" : "Coming soon",
    },
    {
      id: "android", name: "Android", icon: "smartphone", live: PLAY_STORE_URL !== "", href: PLAY_STORE_URL || "/download#android",
      action: PLAY_STORE_URL ? "Get it on Google Play" : "Coming soon to Google Play", note: PLAY_STORE_URL ? "Android 12 or later" : "Coming soon",
    },
    {
      id: "web", name: "Browser", icon: "globe", live: true, href: WEB_APP,
      action: "Open in your browser", note: "app.taskeni.app",
    },
  ];
}

/**
 * The visitor's platform from what the browser says. iPads report themselves as a Mac with touch;
 * ChromeOS and anything unknown get null (the page then shows every app as usual).
 */
export function detectPlatform(ua: string, uaPlatform = "", touchPoints = 0): Platform | null {
  const p = uaPlatform.toLowerCase();
  if (/iphone|ipad|ipod/i.test(ua) || p === "ios") return "ios";
  if (/android/i.test(ua) || p === "android") return "android";
  if (/cros/i.test(ua) || p === "chrome os" || p === "chromeos") return null;
  if (/windows/i.test(ua) || p === "windows") return "windows";
  if (/macintosh|mac os x/i.test(ua) || p === "macos") return touchPoints > 1 ? "ios" : "mac";
  if (/linux|x11/i.test(ua) || p === "linux") return "linux";
  return null;
}

/** The apps with the visitor's own first (when it's known and has an app). */
export function ordered(apps: AppEntry[], platform: Platform | null): AppEntry[] {
  if (!platform) return apps;
  const mine = apps.find((a) => a.id === platform);
  return mine ? [mine, ...apps.filter((a) => a !== mine)] : apps;
}

/** "Mac", "Mac and Windows", "Mac, Windows and Linux". */
export function listNames(names: string[]): string {
  return names.length <= 1 ? names.join("") : `${names.slice(0, -1).join(", ")} and ${names[names.length - 1]}`;
}

/** The apps that are out and the ones still coming, by the names the copy uses (iPhone, iPad separately). */
export function availability(apps: AppEntry[]): { live: string[]; soon: string[] } {
  const names = (a: AppEntry) => (a.id === "ios" ? ["iPhone", "iPad"] : [a.name]);
  const apps_ = apps.filter((a) => a.id !== "web");
  return { live: apps_.filter((a) => a.live).flatMap(names), soon: apps_.filter((a) => !a.live).flatMap(names) };
}
